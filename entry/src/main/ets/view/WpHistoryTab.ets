import { WpScroll } from '../common/WpScroll';
import { WpTopBus } from '../common/WpTopBus';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WpStore } from '../model/WpStore';
import { WpApi } from '../model/WpApi';
import { WpArticleParam, WpHistoryEntry, WpReadLogEntry, WpSavedEntry, WpSavedList } from '../model/WpModels';
import { WpFormat, WpNav } from '../common/WpNav';
import { WpIcon } from '../common/WpIcon';
import { WpHz } from '../common/WpHz';

class WpHistoryGroup {
  label: string = '';
  items: WpHistoryEntry[] = [];
}

class WpCatItem {
  name: string = '';
  lang: string = '';
}

@Component
export struct WpHistoryTab {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpAuthUser') authUser: string = '';
  @StorageLink('wpHistoryRev') historyRev: number = 0;
  @State groups: WpHistoryGroup[] = [];
  @State total: number = 0;
  @State recentRows: WpHistoryEntry[] = [];
  /** 浏览记录关键词筛选（对齐官方历史页筛选） */
  @State histQuery: string = '';
  /** 洞察卡：本周 / 今日 / 常读语言 */
  @State weekCount: number = 0;
  @State todayCount: number = 0;
  @State topLang: string = '';
  /** 活动页仪表盘：本周阅读时长 / 本月阅读条目 / 本月保存条目 / 热门分类 */
  @State weekSeconds: number = 0;
  @State monthReadCount: number = 0;
  @State monthLastLabel: string = '';
  @State monthSavedCount: number = 0;
  @State monthSavedLabel: string = '';
  @State savedThumbs: string[] = [];
  @State weekBars: number[] = [0, 0, 0, 0];
  @State topCats: WpCatItem[] = [];
  @State catReady: boolean = false;
  private catKey: string = '';
  /** 主列表滚动容器：双击底栏「活动」页签时回顶 */
  private mainScroller: Scroller = new Scroller();
  /** 双击派发由主页面注入 */
  topBus: WpTopBus = new WpTopBus();

  /** 列表回到顶部（顶部三块已经并进列表，滚到顶就全复位） */
  private backToTop(): void {
    try {
      // List 上用 scrollToIndex 回顶：scrollEdge 在这套 ListItemGroup 结构里会把外层 Tabs 的索引顶回 0
      this.mainScroller.scrollToIndex(0);
    } catch (e) {
    }
  }

  aboutToAppear(): void {
    this.topBus.onTab(3, () => {
      this.backToTop();
    });
    this.topBus.onBar(3, () => {
      this.backToTop();
    });
    hilog.info(0x0000, 'WpTabs', 'WpHistoryTab mount');
    this.refresh();
  }

  /** 按日期分组；有筛选词时按标题或摘要过滤，不改动上方统计 */
  private rebuildGroups(): void {
    const all: WpHistoryEntry[] = WpStore.getHistory();
    const q: string = this.histQuery.trim().toLowerCase();
    const groups: WpHistoryGroup[] = [];
    let currentLabel: string = '';
    let currentGroup: WpHistoryGroup | null = null;
    for (let i = 0; i < all.length; i++) {
      const e: WpHistoryEntry = all[i];
      if (q.length > 0) {
        const hay: string = (WpApi.display(e.title) + ' ' + e.description + ' ' + e.lang).toLowerCase();
        if (hay.indexOf(q) < 0) {
          continue;
        }
      }
      const label: string = WpFormat.dayLabel(e.viewedAt);
      if (label !== currentLabel || currentGroup === null) {
        currentGroup = new WpHistoryGroup();
        currentGroup.label = label;
        groups.push(currentGroup);
        currentLabel = label;
      }
      currentGroup.items.push(e);
    }
    this.groups = groups;
  }

  private refresh(): void {
    const all: WpHistoryEntry[] = WpStore.getHistory();
    this.total = all.length;
    this.rebuildGroups();
    this.recentRows = all.slice(0, 6);

    // 洞察卡：本周 / 今日 / 常读语言，都从本机历史里算，不再发请求
    const now: number = Date.now();
    let week: number = 0;
    let today: number = 0;
    const langCount: Map<string, number> = new Map<string, number>();
    const todayLabel: string = WpFormat.dayLabel(now);
    for (let i = 0; i < all.length; i++) {
      const e: WpHistoryEntry = all[i];
      if (now - e.viewedAt <= 7 * 86400000) {
        week++;
      }
      if (WpFormat.dayLabel(e.viewedAt) === todayLabel) {
        today++;
      }
      const c: number | undefined = langCount.get(e.lang);
      langCount.set(e.lang, c === undefined ? 1 : c + 1);
    }
    this.weekCount = week;
    this.todayCount = today;
    let best: string = '';
    let bestCount: number = 0;
    langCount.forEach((v: number, k: string) => {
      if (v > bestCount) {
        bestCount = v;
        best = k;
      }
    });
    this.topLang = best;
    this.computeActivity(now);
  }

  /**
   * 官方 ActivityTabViewModel 的口径：
   * - 本月 = 滚动近 30 天；本周 = 滚动近 7 天（不是自然周/自然月）
   * - 4 根周柱 = 近 7 天、7–14 天、14–21 天、21–28 天内的去重阅读条目数
   * - 最近阅读时间取全量历史最近一条（今天显示时刻，否则显示日期）
   * - 保存头像取近 30 天保存的前 4 篇，>4 时界面显示前 3 + 「+N」
   */
  private computeActivity(now: number): void {
    const dayMs: number = 86400000;
    const weekAgo: number = now - 7 * dayMs;
    const monthAgo: number = now - 30 * dayMs;
    const history: WpHistoryEntry[] = WpStore.getHistory();
    const bars: number[] = [0, 0, 0, 0];
    let monthRead: number = 0;
    const catSamples: WpHistoryEntry[] = [];
    for (let i = 0; i < history.length; i++) {
      const e: WpHistoryEntry = history[i];
      if (e.viewedAt >= monthAgo && e.viewedAt <= now) {
        monthRead++;
        if (catSamples.length < 8) {
          catSamples.push(e);
        }
        const idx: number = Math.floor((now - e.viewedAt) / (7 * dayMs));
        if (idx >= 0 && idx <= 3) {
          bars[idx]++;
        }
      }
    }
    this.monthReadCount = monthRead;
    this.weekBars = bars;
    this.monthLastLabel = history.length > 0 ? this.activityTimeLabel(history[0].viewedAt, now) : '';
    this.weekCount = 0;
    for (let i = 0; i < history.length; i++) {
      if (history[i].viewedAt >= weekAgo) {
        this.weekCount++;
      }
    }

    const logs: WpReadLogEntry[] = WpStore.getReadLog();
    let weekSec: number = 0;
    for (let i = 0; i < logs.length; i++) {
      if (logs[i].ts >= weekAgo) {
        weekSec += logs[i].seconds;
      }
    }
    this.weekSeconds = weekSec;

    // 保存：近 30 天去重计数，头像按保存时间倒序取前 4；最近保存时间取全量
    const lists: WpSavedList[] = WpStore.getLists();
    const savedKeys: string[] = [];
    const savedRows: WpSavedEntry[] = [];
    let savedLast: number = 0;
    for (let i = 0; i < lists.length; i++) {
      const entries: WpSavedEntry[] = lists[i].entries;
      for (let j = 0; j < entries.length; j++) {
        const e: WpSavedEntry = entries[j];
        if (e.savedAt > savedLast) {
          savedLast = e.savedAt;
        }
        if (e.savedAt >= monthAgo) {
          const k: string = e.lang + '|' + e.title;
          if (savedKeys.indexOf(k) < 0) {
            savedKeys.push(k);
            savedRows.push(e);
          }
        }
      }
    }
    savedRows.sort((a: WpSavedEntry, b: WpSavedEntry) => b.savedAt - a.savedAt);
    const avatars: string[] = [];
    for (let i = 0; i < savedRows.length && i < 4; i++) {
      avatars.push(savedRows[i].thumb);
    }
    this.monthSavedCount = savedKeys.length;
    this.savedThumbs = avatars;
    this.monthSavedLabel = savedLast > 0 ? this.activityTimeLabel(savedLast, now) : '';

    // 热门分类：按近 30 天读过的条目归类，取出现最多的前 3 个
    const keyNow: string = monthAgo.toString().substring(0, 6) + '_' + monthRead.toString();
    if (keyNow !== this.catKey && catSamples.length > 0) {
      this.catKey = keyNow;
      this.loadCategories(catSamples);
    } else if (catSamples.length === 0) {
      this.topCats = [];
      this.catReady = true;
    }
  }

  /** 官方：今天是 hh:mm a（上午/下午），否则显示几月几日；无时间返回空串不显示副标题 */
  private activityTimeLabel(ts: number, now: number): string {
    if (ts <= 0) {
      return '';
    }
    const d: Date = new Date(ts);
    const n: Date = new Date(now);
    if (d.getFullYear() === n.getFullYear() && d.getMonth() === n.getMonth() && d.getDate() === n.getDate()) {
      const h: number = d.getHours();
      const suffix: string = h < 12 ? '上午' : '下午';
      let h12: number = h % 12;
      if (h12 === 0) {
        h12 = 12;
      }
      return suffix + h12.toString() + ':' + WpFormat.pad(d.getMinutes());
    }
    return (d.getMonth() + 1).toString() + '月' + d.getDate().toString() + '日';
  }

  private async loadCategories(samples: WpHistoryEntry[]): Promise<void> {
    const counts: Map<string, number> = new Map<string, number>();
    const langs: Map<string, string> = new Map<string, string>();
    for (let i = 0; i < samples.length; i++) {
      const cat: string = await WpApi.firstCategory(samples[i].lang, samples[i].title);
      if (cat.length > 0) {
        const c: number | undefined = counts.get(cat);
        counts.set(cat, c === undefined ? 1 : c + 1);
        if (!langs.has(cat)) {
          langs.set(cat, samples[i].lang);
        }
      }
    }
    const keys: string[] = [];
    counts.forEach((v: number, k: string) => {
      keys.push(k);
    });
    keys.sort((a: string, b: string) => {
      const ca: number | undefined = counts.get(a);
      const cb: number | undefined = counts.get(b);
      return (cb === undefined ? 0 : cb) - (ca === undefined ? 0 : ca);
    });
    const items: WpCatItem[] = [];
    for (let i = 0; i < keys.length && i < 3; i++) {
      const it: WpCatItem = new WpCatItem();
      const lg: string | undefined = langs.get(keys[i]);
      it.name = WpStore.variant === 'zh-tw' ? keys[i] : WpHz.toSimplified(keys[i]);
      it.lang = lg === undefined ? 'zh' : lg;
      items.push(it);
    }
    this.topCats = items;
    this.catReady = true;
  }

  private weekTimeLabel(): string {
    const s: number = Math.floor(this.weekSeconds);
    if (s <= 0) {
      return '0分';
    }
    if (s < 60) {
      return s.toString() + '秒';
    }
    const h: number = Math.floor(s / 3600);
    const m: number = Math.floor((s % 3600) / 60);
    if (h > 0) {
      return h.toString() + '时 ' + m.toString() + '分';
    }
    return m.toString() + '分';
  }

  private displayName(): string {
    return this.authUser.length > 0 ? this.authUser : '你';
  }

  private barHeight(idx: number): number {
    let max: number = 0;
    for (let i = 0; i < this.weekBars.length; i++) {
      if (this.weekBars[i] > max) {
        max = this.weekBars[i];
      }
    }
    if (max <= 0) {
      return 4;
    }
    if (this.weekBars[idx] <= 0) {
      return 4;
    }
    return Math.max(6, Math.round(this.weekBars[idx] / max * 44));
  }

  private isMaxBar(idx: number): boolean {
    let max: number = 0;
    for (let i = 0; i < this.weekBars.length; i++) {
      if (this.weekBars[i] > max) {
        max = this.weekBars[i];
      }
    }
    return max > 0 && this.weekBars[idx] === max;
  }

  /** 官方活动页顶部仪表盘：用户名 + 品牌胶囊 + 本周阅读时间 */
  @Builder
  dashboard() {
    Column({ space: 4 }) {
      Text(this.displayName() + '的阅读')
        .fontSize(24)
        .fontFamily('serif')
        .fontWeight(FontWeight.Bold)
        .fontColor($r('sys.color.font_primary'))
      Text('在维基百科 HARMONYOS 上')
        .fontSize(10)
        .fontFamily('monospace')
        .letterSpacing(0.8)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
        .borderRadius(8)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .margin({ top: 2, bottom: 10 })
      Text(this.weekTimeLabel())
        .fontSize(38)
        .fontWeight(FontWeight.Bold)
        .fontColor('#D9822B')
        .letterSpacing(0.5)
      Text('本周阅读时间')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .margin({ top: 2, bottom: 6 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({ top: 8, bottom: 10 })
  }

  @Builder
  dashCardHead(iconName: string, title: string, sub: string) {
    Row({ space: 8 }) {
      WpIcon({ iconName: iconName, iconSize: 16, iconColor: $r('sys.color.font_primary') })
      Column({ space: 1 }) {
        Text(title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
        if (sub.length > 0) {
          Text(sub)
            .fontSize(11)
            .fontColor($r('sys.color.font_secondary'))
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text('›')
        .fontSize(20)
        .fontColor($r('sys.color.font_tertiary'))
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  /** 无阅读记录时官方显示鼓励文案 + 「探索维基百科」按钮 */
  @Builder
  emptyReadingCard() {
    Column({ space: 12 }) {
      Text('还没有阅读记录')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
      Text('去探索维基百科，找到你感兴趣的条目，阅读记录会出现在这里。')
        .fontSize(13)
        .lineHeight(20)
        .fontColor($r('sys.color.font_secondary'))
        .textAlign(TextAlign.Center)
      Button('探索维基百科')
        .height(40)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .backgroundColor($r('app.color.wp_brand'))
        .fontColor($r('app.color.wp_on_brand'))
        .onClick(() => {
          AppStorage.setOrCreate('wpJumpTab', 0);
        })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 24, bottom: 22 })
    .borderRadius(16)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .border({ width: 1, color: $r('sys.color.comp_divider') })
  }

  @Builder
  readStatCard() {
    Column({ space: 6 }) {
      this.dashCardHead('clock', '本月阅读的条目', this.monthLastLabel)
      Row() {
        Text(this.monthReadCount.toString())
          .fontSize(30)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
          .layoutWeight(1)
        Row({ space: 6 }) {
          ForEach([0, 1, 2, 3], (idx: number) => {
            Column()
              .width(10)
              .height(this.barHeight(idx))
              .borderRadius(3)
              .backgroundColor(this.isMaxBar(idx) ? '#12A594' : $r('sys.color.comp_background_tertiary'))
          }, (idx: number) => 'bar_' + idx.toString())
        }
        .height(48)
        .alignItems(VerticalAlign.Bottom)
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .border({ width: 1, color: $r('sys.color.comp_divider') })
    .onClick(() => {
      WpNav.openInsights();
    })
  }

  @Builder
  savedAvatar(thumb: string, idx: number) {
    Stack({ alignContent: Alignment.Center }) {
      if (thumb.length > 0) {
        Image(WpApi.imageUrl(thumb))
          .width(38)
          .height(38)
          .borderRadius(19)
          .objectFit(ImageFit.Cover)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
      } else {
        Column() {
          Text('W')
            .fontSize(16)
            .fontFamily('serif')
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.wp_brand'))
        }
        .width(38)
        .height(38)
        .borderRadius(19)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(Color.White)
        .border({ width: 1, color: $r('sys.color.comp_divider') })
      }
    }
    .width(38)
    .height(38)
    .margin({ left: 4 })
  }

  @Builder
  savedStatCard() {
    Column({ space: 6 }) {
      this.dashCardHead('bookmark', '本月保存的条目', this.monthSavedLabel)
      Row() {
        Text(this.monthSavedCount.toString())
          .fontSize(30)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
          .layoutWeight(1)
        Row() {
          if (this.monthSavedCount > 4) {
            ForEach([0, 1, 2], (idx: number) => {
              this.savedAvatar(idx < this.savedThumbs.length ? this.savedThumbs[idx] : '', idx)
            }, (idx: number) => 'av_' + idx.toString() + '_' + (idx < this.savedThumbs.length ? this.savedThumbs[idx] : 'w'))
            Stack({ alignContent: Alignment.Center }) {
              Text('+' + (this.monthSavedCount - 3).toString())
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('sys.color.font_primary'))
            }
            .width(38)
            .height(38)
            .borderRadius(19)
            .margin({ left: 4 })
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .border({ width: 1, color: $r('sys.color.comp_divider') })
          } else {
            ForEach(this.savedThumbs, (thumb: string, idx: number) => {
              this.savedAvatar(thumb, idx)
            }, (thumb: string, idx: number) => 'av_' + idx.toString() + '_' + thumb)
          }
        }
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .border({ width: 1, color: $r('sys.color.comp_divider') })
    .onClick(() => {
      AppStorage.setOrCreate('wpJumpTab', 1);
    })
  }

  @Builder
  categoryCard() {
    Column({ space: 4 }) {
      this.dashCardHead('dots', '本月的热门分类', '')
      ForEach(this.topCats, (cat: WpCatItem, idx: number) => {
        Column() {
          if (idx > 0) {
            Divider()
              .color($r('sys.color.comp_divider'))
              .margin({ top: 2, bottom: 2 })
          }
          Row() {
            Text(cat.name)
              .fontSize(17)
              .fontFamily('serif')
              .fontWeight(FontWeight.Bold)
              .fontColor($r('sys.color.font_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Text('›')
              .fontSize(20)
              .fontColor($r('sys.color.font_tertiary'))
          }
          .width('100%')
          .padding({ top: 10, bottom: 10 })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .onClick(() => {
          WpNav.openArticle(new WpArticleParam('Category:' + cat.name, cat.lang, '', ''));
        })
      }, (cat: WpCatItem) => 'cat_' + cat.lang + cat.name)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 8 })
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .border({ width: 1, color: $r('sys.color.comp_divider') })
  }

  @Builder
  insightCell(value: string, label: string) {
    Column({ space: 2 }) {
      Text(value)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('sys.color.font_primary'))
        .maxLines(1)
      Text(label)
        .fontSize(11)
        .fontColor($r('sys.color.font_secondary'))
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  insightCard() {
    Row() {
      this.insightCell(this.weekCount.toString(), '本周阅读')
      Divider()
        .vertical(true)
        .height(30)
        .color($r('sys.color.comp_divider'))
      this.insightCell(this.todayCount.toString(), '今日')
      Divider()
        .vertical(true)
        .height(30)
        .color($r('sys.color.comp_divider'))
      this.insightCell(this.topLang.length > 0 ? WpStore.langLabel(this.topLang) : '—', '常读语言')
    }
    .width('100%')
    .padding({ top: 14, bottom: 14 })
    .borderRadius(16)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .margin({ left: 0, right: 0, bottom: 12 })
    .onClick(() => {
      WpNav.openInsights();
    })
  }

  @Builder
  recentTitleRow() {
    Row() {
      Text('最近浏览')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_secondary'))
        .layoutWeight(1)

      Text('清除')
        .fontSize(13)
        .fontColor($r('app.color.wp_brand'))
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .borderRadius(16)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .onClick(() => {
          this.getUIContext().showAlertDialog({
            title: '清除浏览历史',
            message: '将删除本机全部浏览记录，已保存的条目不受影响。',
            primaryButton: {
              value: '取消',
              action: () => {
              }
            },
            secondaryButton: {
              value: '清除',
              fontColor: Color.Red,
              action: () => {
                WpStore.clearHistory().then(() => {
                  this.refresh();
                });
              }
            }
          });
        })
    }
    .width('100%')
    .padding({ top: 0, bottom: 8 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  recentStrip() {
    Scroll() {
      Row({ space: 10 }) {
        ForEach(this.recentRows, (item: WpHistoryEntry) => {
          Column({ space: 6 }) {
            Text(WpApi.display(item.title))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(WpStore.langName(item.lang) + ' · ' + WpFormat.timeLabel(item.viewedAt))
              .fontSize(10)
              .fontColor($r('sys.color.font_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .justifyContent(FlexAlign.Start)
          .width(148)
          .height(88)
          .padding(12)
          .borderRadius(14)
          .backgroundColor($r('sys.color.comp_background_list_card'))
    .shadow({ radius: 10, color: '#12000000', offsetY: 2 })
    .onClick(() => {
            WpNav.openArticle(new WpArticleParam(item.title, item.lang, item.description, item.thumb));
          })
        }, (item: WpHistoryEntry) => 'r_' + item.lang + item.title + item.viewedAt.toString())
      }
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .height(100)
    .margin({ bottom: 8 })
  }

  build() {
    Column() {
      // 顶部仪表盘与最近浏览并进列表第一项，跟着内容一起向上滚走
      List({ scroller: this.mainScroller }) {
          ListItem() {
            Column() {
              this.dashboard()
              if (this.monthReadCount > 0) {
                this.readStatCard()
              } else {
                this.emptyReadingCard()
              }
              if (this.monthSavedCount > 0) {
                Column() {
                  this.savedStatCard()
                }
                .margin({ top: 10 })
              }
              if (this.catReady && this.topCats.length > 0) {
                Column() {
                  this.categoryCard()
                }
                .margin({ top: 10 })
              }
              if (this.total > 0) {
                Column() {
                  this.insightCard()
                  this.recentTitleRow()
                  this.recentStrip()
                }
                .margin({ top: 12 })
              }
            }
            .width('100%')
          }

          if (this.total > 0) {
            ListItem() {
              Search({ value: this.histQuery, placeholder: '筛选浏览记录' })
                .width('100%')
                .height(38)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .borderRadius(19)
                .textFont({ size: 13 })
                .placeholderColor($r('sys.color.font_tertiary'))
                .onChange((value: string) => {
                  this.histQuery = value;
                  this.rebuildGroups();
                })
            }
            .padding({ top: 2, bottom: 8 })
          }

          if (this.total > 0 && this.groups.length === 0) {
            ListItem() {
              Column({ space: 10 }) {
                Text('没有匹配的浏览记录')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('sys.color.font_primary'))
                Text('换个关键词或清除筛选')
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
                Text('清除筛选')
                  .fontSize(13)
                  .fontColor($r('app.color.wp_brand'))
                  .padding({ left: 14, right: 14, top: 7, bottom: 7 })
                  .borderRadius(16)
                  .backgroundColor($r('sys.color.comp_background_tertiary'))
                  .onClick(() => {
                    this.histQuery = '';
                    this.rebuildGroups();
                  })
              }
              .width('100%')
              .padding({ top: 26, bottom: 20 })
              .alignItems(HorizontalAlign.Center)
            }
          }

          ForEach(this.groups, (group: WpHistoryGroup) => {
            ListItemGroup({ header: this.groupHeader(group.label) }) {
              ForEach(group.items, (item: WpHistoryEntry) => {
                ListItem() {
                  Row({ space: 12 }) {
                    if (item.thumb.length > 0) {
                      Image(WpApi.imageUrl(item.thumb))
                        .width(52)
                        .height(52)
                        .borderRadius(10)
                        .objectFit(ImageFit.Cover)
                        .backgroundColor($r('sys.color.comp_background_tertiary'))
                    }
                    Column({ space: 3 }) {
                      Text(WpApi.display(item.title))
                        .fontSize(15)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('sys.color.font_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(WpStore.langName(item.lang) + ' · ' + WpFormat.timeLabel(item.viewedAt))
                        .fontSize(11)
                        .fontColor($r('sys.color.font_secondary'))
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)
                  }
                  .width('100%')
                  .padding({ top: 12, bottom: 12 })
                  .onClick(() => {
                    WpNav.openArticle(new WpArticleParam(item.title, item.lang, item.description, item.thumb));
                  })
                }
                .swipeAction({ end: this.swipeDelete(item) })
              }, (item: WpHistoryEntry) => 'h_' + item.lang + item.title + item.viewedAt.toString())
            }
          }, (group: WpHistoryGroup) => 'g_' + group.label + '_' + group.items.length.toString() + '_' +
            (group.items.length > 0 ? group.items[0].viewedAt.toString() : '0') + '_' +
            this.histQuery.length.toString())
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .clip(true)
        .edgeEffect(EdgeEffect.Spring)
        .onScroll((offset: number, state: ScrollState) => {
          // 用绝对偏移判断，回顶后标题栏自动恢复透明
          let y: number = offset;
          try {
            y = this.mainScroller.currentOffset().yOffset;
          } catch (e) {
          }
          WpScroll.headSolid(y > 6);
          WpScroll.observe(y);
        })
        .sticky(StickyStyle.None)
        .contentEndOffset(this.bottomInset + 96)
        .divider({ strokeWidth: 1, color: $r('sys.color.comp_divider'), startMargin: 64 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: this.topInset + 58 })
    .backgroundColor($r('sys.color.background_primary'))
  }

  @Builder
  swipeDelete(item: WpHistoryEntry) {
    Row() {
      Text('移除')
        .fontSize(13)
        .fontColor(Color.White)
    }
    .width(76)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#C9302C')
    .onClick(() => {
      WpStore.removeHistory(item.lang, item.title, item.viewedAt).then(() => {
        this.refresh();
      });
    })
  }

  @Builder
  groupHeader(label: string) {
    Row() {
      Text(label)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_secondary'))
        .padding({ top: 14, bottom: 6 })
    }
    .width('100%')
    .backgroundColor($r('sys.color.background_primary'))
  }
}