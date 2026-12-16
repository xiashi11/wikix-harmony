import { WpStore } from './WpStore';
import { WpApi } from './WpApi';
import { WpHistoryEntry, WpInterest, WpQueryPage, WpRecOffset, WpRecState, WpSavedEntry, WpSavedList } from './WpModels';

const REC_FETCH_LIMIT: number = 50;
const REC_MAX_RETRY: number = 10;

/**
 * Discover 推荐阅读列表（对应官方 RecommendedReadingListHelper）：
 * 按来源（兴趣 / 已保存 / 历史）取种子，用 morelike 检索生成一组条目并持久化。
 * 每个来源每次取 50 条、最多重试 10 次，并持久化来源 offset；
 * 设置项变更时把旧推荐移入过期池，新内容不足时再从过期池补齐。
 */
export class WpRecList {
  private static generating: boolean = false;

  static isGenerating(): boolean {
    return WpRecList.generating;
  }

  private static shuffleStrings(src: string[]): string[] {
    const list: string[] = src.slice(0);
    for (let i = list.length - 1; i > 0; i--) {
      const j: number = Math.floor(Math.random() * (i + 1));
      const t: string = list[i];
      list[i] = list[j];
      list[j] = t;
    }
    return list;
  }

  private static shuffleEntries(src: WpSavedEntry[]): WpSavedEntry[] {
    const list: WpSavedEntry[] = src.slice(0);
    for (let i = list.length - 1; i > 0; i--) {
      const j: number = Math.floor(Math.random() * (i + 1));
      const t: WpSavedEntry = list[i];
      list[i] = list[j];
      list[j] = t;
    }
    return list;
  }

  private static enCatalog(): WpInterest[] {
    return [
      { id: 'history', label: '历史', seeds: ['History', 'Silk Road', 'Roman Empire'] },
      { id: 'science', label: '科学', seeds: ['Physics', 'DNA', 'Quantum mechanics'] },
      { id: 'tech', label: '技术', seeds: ['Internet', 'Steam engine', 'Semiconductor'] },
      { id: 'art', label: '艺术', seeds: ['Renaissance', 'Oil painting', 'Ludwig van Beethoven'] },
      { id: 'geo', label: '地理', seeds: ['Yangtze', 'Himalayas', 'Sahara'] },
      { id: 'people', label: '人物', seeds: ['Albert Einstein', 'Li Bai', 'Marie Curie'] },
      { id: 'nature', label: '自然', seeds: ['Giant panda', 'Coral reef', 'Amazon rainforest'] },
      { id: 'sport', label: '体育', seeds: ['Olympic Games', 'Football', 'Marathon'] }
    ];
  }

  private static uniquePush(out: string[], title: string): void {
    if (title.length > 0 && out.indexOf(title) < 0) {
      out.push(title);
    }
  }

  /** 指定来源的候选种子；不跨来源兜底，来源为空时返回空数组 */
  static sourceSeeds(lang: string, src: string): string[] {
    const out: string[] = [];
    if (src === 'saved') {
      const lists: WpSavedList[] = WpStore.getLists();
      for (let i = 0; i < lists.length; i++) {
        const entries: WpSavedEntry[] = lists[i].entries;
        for (let j = 0; j < entries.length; j++) {
          if (entries[j].lang === lang) {
            WpRecList.uniquePush(out, entries[j].title);
          }
        }
      }
      return out;
    }
    if (src === 'history') {
      const hist: WpHistoryEntry[] = WpStore.getHistory();
      for (let i = 0; i < hist.length; i++) {
        if (hist[i].lang === lang) {
          WpRecList.uniquePush(out, hist[i].title);
        }
      }
      return out;
    }
    const picked: string[] = WpStore.interests();
    const cat: WpInterest[] = lang === 'zh' ? WpStore.interestCatalog() : WpRecList.enCatalog();
    for (let i = 0; i < picked.length; i++) {
      for (let j = 0; j < cat.length; j++) {
        if (cat[j].id === picked[i]) {
          for (let k = 0; k < cat[j].seeds.length; k++) {
            WpRecList.uniquePush(out, cat[j].seeds[k]);
          }
          break;
        }
      }
    }
    return out;
  }

  /** 当前来源是否有足够条件生成（兴趣至少选了一个领域；保存/历史非空） */
  static readyToGenerate(): boolean {
    if (!WpStore.recEnabled()) {
      return false;
    }
    const lang: string = WpStore.lang;
    return WpRecList.sourceSeeds(lang, WpStore.recSource()).length > 0;
  }

  static hasSourceData(lang: string, src: string): boolean {
    return WpRecList.sourceSeeds(lang, src).length > 0;
  }

  private static offsetOf(list: WpRecOffset[], title: string): number {
    for (let i = 0; i < list.length; i++) {
      if (list[i].title === title) {
        return list[i].offset;
      }
    }
    return 0;
  }

  private static setOffset(list: WpRecOffset[], title: string, offset: number): void {
    for (let i = 0; i < list.length; i++) {
      if (list[i].title === title) {
        list[i].offset = offset;
        return;
      }
    }
    list.push({ title: title, offset: offset });
  }

  private static toEntry(p: WpQueryPage, lang: string, now: number): WpSavedEntry {
    return {
      title: p.title,
      lang: lang,
      description: p.description === undefined ? '' : p.description,
      thumb: p.thumbnail === undefined ? '' : p.thumbnail.source,
      savedAt: now,
      offlinePath: ''
    };
  }

  private static hasEntry(list: WpSavedEntry[], e: WpSavedEntry): boolean {
    for (let i = 0; i < list.length; i++) {
      if (list[i].lang === e.lang && list[i].title === e.title) {
        return true;
      }
    }
    return false;
  }

  /**
   * 生成推荐列表。
   * 返回条数；未开启/来源不足返回 0；生成失败返回 -1；正在生成返回 -2。
   * shouldExpireOld=true 时先把旧推荐移入过期池（设置变更或周期到期）。
   */
  static async generate(shouldExpireOld: boolean = false): Promise<number> {
    if (WpRecList.generating) {
      return -2;
    }
    if (!WpStore.recEnabled()) {
      return 0;
    }
    const lang: string = WpStore.lang;
    const want: number = WpStore.recCount();
    const allSeeds: string[] = WpRecList.sourceSeeds(lang, WpStore.recSource());
    if (allSeeds.length === 0 || want <= 0) {
      return 0;
    }
    WpRecList.generating = true;
    try {
      const reset: boolean = shouldExpireOld || WpStore.recResetPending();
      const prev: WpRecState = WpStore.getRecState();
      let active: WpSavedEntry[] = reset ? [] : prev.items.slice(0);
      const pool: WpSavedEntry[] = prev.expired === undefined ? [] : prev.expired.slice(0);
      if (reset && prev.items.length > 0) {
        // 旧推荐先移除，再放进过期池尾部，后续新内容不足时再补充
        const merged: WpSavedEntry[] = [];
        for (let i = 0; i < prev.items.length; i++) {
          if (!WpRecList.hasEntry(merged, prev.items[i])) {
            merged.push(prev.items[i]);
          }
        }
        for (let i = 0; i < pool.length; i++) {
          if (!WpRecList.hasEntry(merged, pool[i])) {
            merged.push(pool[i]);
          }
        }
        pool.length = 0;
        for (let i = 0; i < merged.length && i < 120; i++) {
          pool.push(merged[i]);
        }
      }
      if (active.length >= want && !reset) {
        return active.length;
      }
      const need: number = want - active.length;
      const pickedSeeds: string[] = WpRecList.shuffleStrings(allSeeds).slice(0, Math.min(allSeeds.length, need));
      const perSeed: number = Math.max(1, Math.ceil(need / pickedSeeds.length));

      // 已保存条目、当前推荐与过期池都不再重复推荐
      const seen: string[] = [];
      const lists: WpSavedList[] = WpStore.getLists();
      for (let i = 0; i < lists.length; i++) {
        for (let j = 0; j < lists[i].entries.length; j++) {
          const e: WpSavedEntry = lists[i].entries[j];
          if (e.lang === lang) {
            WpRecList.uniquePush(seen, e.title);
          }
        }
      }
      for (let i = 0; i < active.length; i++) {
        if (active[i].lang === lang) {
          WpRecList.uniquePush(seen, active[i].title);
        }
      }
      for (let i = 0; i < pool.length; i++) {
        if (pool[i].lang === lang) {
          WpRecList.uniquePush(seen, pool[i].title);
        }
      }

      const offsets: WpRecOffset[] = WpStore.recOffsets();
      const fresh: WpQueryPage[] = [];
      for (let si = 0; si < pickedSeeds.length; si++) {
        if (active.length + fresh.length >= want) {
          break;
        }
        const seed: string = pickedSeeds[si];
        let got: number = 0;
        let retry: number = 0;
        let off: number = WpRecList.offsetOf(offsets, seed);
        while (got < perSeed && retry < REC_MAX_RETRY && active.length + fresh.length < want) {
          const pages: WpQueryPage[] = await WpApi.related(lang, seed, REC_FETCH_LIMIT, off);
          let added: number = 0;
          for (let i = 0; i < pages.length && active.length + fresh.length < want; i++) {
            const p: WpQueryPage = pages[i];
            if (p.title.length === 0) {
              continue;
            }
            if (p.ns !== undefined && p.ns !== 0) {
              continue;
            }
            if (seen.indexOf(p.title) >= 0) {
              continue;
            }
            seen.push(p.title);
            fresh.push(p);
            added++;
            got++;
            if (got >= perSeed) {
              break;
            }
          }
          if (got >= perSeed) {
            break;
          }
          // 本页没有足够新条目：按官方逻辑把来源 offset 推进 50 条重试
          retry++;
          if (pages.length < REC_FETCH_LIMIT || added === 0) {
            off += REC_FETCH_LIMIT;
          } else {
            off += REC_FETCH_LIMIT;
          }
        }
        WpRecList.setOffset(offsets, seed, off);
      }
      await WpStore.setRecOffsets(offsets);

      const now: number = Date.now();
      const mergedItems: WpSavedEntry[] = active.slice(0);
      for (let i = 0; i < fresh.length; i++) {
        mergedItems.push(WpRecList.toEntry(fresh[i], lang, now));
      }
      // 新内容不足时，从过期池里按原顺序补齐
      const leftPool: WpSavedEntry[] = [];
      for (let i = 0; i < pool.length; i++) {
        const e: WpSavedEntry = pool[i];
        if (mergedItems.length < want && !WpRecList.hasEntry(mergedItems, e)) {
          mergedItems.push(e);
        } else if (!WpRecList.hasEntry(leftPool, e)) {
          leftPool.push(e);
        }
      }
      if (mergedItems.length === 0) {
        // 没拿到任何条目：保留旧状态和 reset 标记，下次进入可重试
        return -1;
      }
      const finalItems: WpSavedEntry[] = WpRecList.shuffleEntries(mergedItems).slice(0, want);
      await WpStore.setRecState(finalItems, true, leftPool);
      await WpStore.clearRecReset();
      return finalItems.length;
    } catch (err) {
      return -1;
    } finally {
      WpRecList.generating = false;
    }
  }

  /** 达到更新周期、有重置标记或列表为空时自动重生成；返回本次是否有更新 */
  static async ensureFresh(): Promise<boolean> {
    if (!WpStore.recEnabled() || WpRecList.generating) {
      return false;
    }
    const st: WpRecState = WpStore.getRecState();
    const reset: boolean = WpStore.recResetPending();
    const due: boolean = WpStore.recDue(Date.now());
    const empty: boolean = st.items.length === 0;
    if (!reset && !due && !empty) {
      return false;
    }
    if (!WpRecList.readyToGenerate()) {
      return false;
    }
    const n: number = await WpRecList.generate(reset || due || empty);
    return n > 0;
  }

  static frequencyLabel(freq: string): string {
    if (freq === 'daily') {
      return '每天';
    }
    if (freq === 'monthly') {
      return '每月';
    }
    return '每周';
  }

  static frequencyDesc(freq: string): string {
    if (freq === 'daily') {
      return '你的每日阅读列表。了解为你精心挑选的新主题。每天午夜更新。';
    }
    if (freq === 'monthly') {
      return '你的每月阅读列表。了解为你精心挑选的新主题。每月 1 日更新。';
    }
    return '你的每周阅读列表。了解为你精心挑选的新主题。每周初更新。';
  }

  static sourceTitle(src: string): string {
    if (src === 'saved') {
      return '已保存的条目';
    }
    if (src === 'history') {
      return '浏览历史';
    }
    return '兴趣领域';
  }

  static sourceSubtitle(src: string): string {
    if (src === 'saved') {
      return '基于你保存的条目';
    }
    if (src === 'history') {
      return '基于你的阅读历史';
    }
    return '基于你的兴趣领域';
  }
}