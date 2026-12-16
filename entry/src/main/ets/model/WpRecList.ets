import { WpStore } from './WpStore';
import { WpApi } from './WpApi';
import { WpHistoryEntry, WpQueryPage, WpSavedEntry, WpSavedList } from './WpModels';

/**
 * Discover 推荐阅读列表（对应官方 RecommendedReadingListHelper）：
 * 按来源（兴趣 / 已保存 / 历史）取种子，用 morelike 检索生成一组条目并持久化。
 */
export class WpRecList {
  private static generating: boolean = false;

  private static seeds(lang: string): string[] {
    const out: string[] = [];
    const src: string = WpStore.recSource();
    if (src === 'saved') {
      const lists: WpSavedList[] = WpStore.getLists();
      for (let i = 0; i < lists.length; i++) {
        const entries: WpSavedEntry[] = lists[i].entries;
        for (let j = 0; j < entries.length && out.length < 6; j++) {
          if (entries[j].lang === lang && out.indexOf(entries[j].title) < 0) {
            out.push(entries[j].title);
          }
        }
      }
    } else if (src === 'history') {
      const hist: WpHistoryEntry[] = WpStore.getHistory();
      for (let i = 0; i < hist.length && out.length < 6; i++) {
        if (hist[i].lang === lang && out.indexOf(hist[i].title) < 0) {
          out.push(hist[i].title);
        }
      }
    } else {
      if (lang === 'zh') {
        const ints: string[] = WpStore.interestSeeds();
        for (let i = 0; i < ints.length; i++) {
          out.push(ints[i]);
        }
      } else {
        const defs: string[] = ['History', 'Science', 'Art'];
        for (let i = 0; i < defs.length; i++) {
          out.push(defs[i]);
        }
      }
    }
    // 当前来源没有种子时按历史 → 已保存 → 兴趣兜底
    if (out.length === 0) {
      const hist: WpHistoryEntry[] = WpStore.getHistory();
      for (let i = 0; i < hist.length && out.length < 4; i++) {
        if (hist[i].lang === lang && out.indexOf(hist[i].title) < 0) {
          out.push(hist[i].title);
        }
      }
      const lists: WpSavedList[] = WpStore.getLists();
      for (let i = 0; i < lists.length; i++) {
        for (let j = 0; j < lists[i].entries.length && out.length < 4; j++) {
          const e: WpSavedEntry = lists[i].entries[j];
          if (e.lang === lang && out.indexOf(e.title) < 0) {
            out.push(e.title);
          }
        }
      }
    }
    if (out.length === 0) {
      const ints: string[] = WpStore.interestSeeds();
      for (let i = 0; i < ints.length; i++) {
        out.push(ints[i]);
      }
    }
    if (out.length === 0) {
      out.push(lang === 'zh' ? '维基百科' : 'Wikipedia');
    }
    return out;
  }

  /** 生成推荐列表；返回条数，失败返回 -1 */
  static async generate(keepOldOnFail: boolean = false): Promise<number> {
    if (WpRecList.generating) {
      return -2;
    }
    WpRecList.generating = true;
    const lang: string = WpStore.lang;
    const want: number = WpStore.recCount();
    const seeds: string[] = WpRecList.seeds(lang);
    const picked: WpQueryPage[] = [];
    const seen: string[] = [];
    // 已保存的条目不再推荐
    const lists: WpSavedList[] = WpStore.getLists();
    for (let i = 0; i < lists.length; i++) {
      for (let j = 0; j < lists[i].entries.length; j++) {
        const e: WpSavedEntry = lists[i].entries[j];
        if (e.lang === lang) {
          seen.push(e.title);
        }
      }
    }
    const offsets: number[] = [0, 0, 0, 0, 0, 0, 0, 0];
    let guard: number = 0;
    while (picked.length < want && guard < seeds.length * 3) {
      const si: number = guard % seeds.length;
      const off: number = offsets[si];
      offsets[si] = off + 15;
      guard++;
      const pages: WpQueryPage[] = await WpApi.related(lang, seeds[si], 14, off);
      if (pages.length === 0) {
        offsets[si] = 1000;
      }
      for (let i = 0; i < pages.length && picked.length < want; i++) {
        const p: WpQueryPage = pages[i];
        if (p.title.length === 0 || p.ns === 14 || seen.indexOf(p.title) >= 0) {
          continue;
        }
        seen.push(p.title);
        picked.push(p);
      }
    }
    if (picked.length === 0) {
      WpRecList.generating = false;
      if (keepOldOnFail && WpStore.getRecState().items.length > 0) {
        return 0;
      }
      return -1;
    }
    const now: number = Date.now();
    const items: WpSavedEntry[] = [];
    for (let i = 0; i < picked.length; i++) {
      const p: WpQueryPage = picked[i];
      items.push({
        title: p.title,
        lang: lang,
        description: p.description === undefined ? '' : p.description,
        thumb: p.thumbnail === undefined ? '' : p.thumbnail.source,
        savedAt: now,
        offlinePath: ''
      });
    }
    await WpStore.setRecState(items, true);
    WpRecList.generating = false;
    return items.length;
  }

  /** 达到更新周期就后台重生成；返回是否重生成 */
  static async ensureFresh(): Promise<boolean> {
    if (!WpStore.recEnabled() || WpRecList.generating) {
      return false;
    }
    if (WpStore.getRecState().items.length === 0) {
      return false;
    }
    if (!WpStore.recDue(Date.now())) {
      return false;
    }
    const n: number = await WpRecList.generate(true);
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
      return '您的每日精选收藏。探索专为您挑选的新主题。每天更新。';
    }
    if (freq === 'monthly') {
      return '您的每月精选收藏。探索专为您挑选的新主题。每月更新。';
    }
    return '您的每周精选收藏。探索专为您挑选的新主题。每周更新。';
  }
}