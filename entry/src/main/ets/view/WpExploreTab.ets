import { WpScroll } from '../common/WpScroll';
import { WpTopBus } from '../common/WpTopBus';
import { wpSearchMaterial, wpSurfaceLevel } from '../common/WpGlass';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { wpDecodeText } from '../common/WpWikiDoc';
import { WpApi } from '../model/WpApi';
import { WpHtmlBuilder } from '../common/WpHtmlBuilder';
import { WpStore } from '../model/WpStore';
import { WpWiki } from '../model/WpWiki';
import {
  WpArticleParam,
  WpFeed,
  WpFeedImage,
  WpFeedImageDesc,
  WpHistoryEntry,
  WpMostRead,
  WpMostReadArticle,
  WpNewsItem,
  WpNewsStory,
  WpOnThisDayItem,
  WpQueryPage,
  WpSummary,
  WpLocalized
} from '../model/WpModels';
import { WpFormat, WpImageParam, WpNav } from '../common/WpNav';
import { WpHaptic, WpMotion } from '../common/WpMotion';
import { display } from '@kit.ArkUI';
import { WpFont } from '../common/WpFont';
import { WpHz } from '../common/WpHz';
import { WpSectionHeader, WpSkeletonBlock } from '../components/WpCommon';
import { WpIcon } from '../common/WpIcon';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';

class ExploreRow {
  /** 展示用标题（可能已转成简体） */
  title: string = '';
  /** 页面真名：请求 API 必须用它，简繁变体不能当标题用 */
  page: string = '';
  description: string = '';
  thumb: string = '';
  /** 条目正文摘要：推荐卡文字卡 / 图+摘录用 */
  extract: string = '';
  /** 推荐种子：「因你而读：xxx」 */
  reason: string = '';
}

/** 历史上的今天的一条 */
class OtdRow {
  year: string = '';
  text: string = '';
  title: string = '';
  page: string = '';
  thumb: string = '';
}

/** 官方 For You 的一个模块（整屏纵向分页的一页），内部再横向翻卡 */
class ForYouModule {
  key: string = '';
  /** continue / because / interest / random */
  kind: string = '';
  footer: string = '';
  cards: ExploreRow[] = [];
  bgIndex: number = 0;
  /** 模块内当前横向页 */
  page: number = 0;
}

/** 官方 For You 卡片的三套配色（无图 / 文字卡）：深色底 + 浅色前景卡 */
class FyPalette {
  bg: string = '#7A1F33';
  fg: string = '#F7D9DF';
  fgText: string = '#2B1218';
}

@Component
export struct WpExploreTab {
  onOpenSearch: () => void = () => {
  };
  /** 首页搜索框回车：把关键词交给父组件切到搜索页 */
  onSubmitSearch: (q: string) => void = () => {
  };
  @State quickQuery: string = '';
  @StorageProp('wpLang') @Watch('onLangChanged') lang: string = 'zh';
  @StorageProp('wpVariant') @Watch('onVariantChanged') variant: string = 'zh-cn';
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @StorageProp('wpMatHeader') matHeader: string = 'auto';
  @StorageProp('wpGlassStrength') glassStrength: number = 70;
  @StorageProp('wpDark') dark: boolean = false;
  @StorageLink('wpHistoryRev') historyRev: number = 0;
  /** 探索页分区顺序与隐藏项：设置页「探索页内容」里改，首页据此排序 */
  @StorageProp('wpExploreOrder') @Watch('onLayoutChanged') exploreOrder: string = 'featured,news,onthisday,picture,mostread';
  @StorageProp('wpExploreHidden') @Watch('onLayoutChanged') exploreHidden: string = '';
  @State loading: boolean = true;
  /** 主滚动容器：双击底栏「探索」页签时用它回到顶部 */
  mainScroller: Scroller = new Scroller();
  /** 双击派发由主页面注入，普通成员，不参与状态刷新 */
  topBus: WpTopBus = new WpTopBus();
  @State failed: boolean = false;
  @State refreshing: boolean = false;
  @State tfaTitle: string = '';
  /** 每日精选的页面真名（请求与收藏都用它，展示用 tfaTitle） */
  @State tfaPage: string = '';
  @State tfaExtract: string = '';
  @State tfaDesc: string = '';
  @State tfaThumb: string = '';
  @State tfaSaved: boolean = false;
  @State newsRows: ExploreRow[] = [];
  @State otdRows: OtdRow[] = [];
  @State potdThumb: string = '';
  @State potdCaption: string = '';
  @State potdTitle: string = '';
  @State mostReadRows: ExploreRow[] = [];
  /** For You：整屏纵向分页的模块流（官方 ForYouContentTab） */
  @State forYouModules: ForYouModule[] = [];
  /** 每个模块当前横向页下标（保留字段，圆点高亮用 fyModuleIndex + fyActivePage） */
  @State fyPages: number[] = [];
  /** 当前可见模块下标与模块内横向页（圆点高亮直接依赖这两个状态，保证翻页即重绘） */
  @State fyActiveModule: number = 0;
  @State fyActivePage: number = 0;
  /** 当前纵向模块下标（底部无点，仅供回顶等用） */
  @State fyModuleIndex: number = 0;
  @State continueRows: WpHistoryEntry[] = [];
  /** 首页两栏：community（社群维护的内容）/ foryou（按阅读历史推荐） */
  @State homeMode: string = 'community';
  /** 横向页面容器宽度与当前位移（0=社群，-pageW=推荐给你），拖动/切换都靠它做真实位移动画 */
  @State pageW: number = 360;
  @State pageShift: number = 0;
  /** 推荐用的阅读种子数量：显示在副标题上，让排序依据可见 */
  @State recSeedCount: number = 0;
  @State recLoading: boolean = false;
  @State headT: number = 0;
  @State pullT: number = 0;
  /** 分区顺序变化时递增，让 ForEach 重建 */
  @State feedRev: number = 0;
  private scrollAcc: number = 0;
  private loadedLang: string = '';
  /** 横向滑动开始时的卡片页：从推荐给你右滑回社群只在第一张卡时生效 */
  private swipeStartPage: number = 0;
  private swipeAllowed: boolean = false;

  aboutToAppear(): void {
    try {
      this.pageW = px2vp(display.getDefaultDisplaySync().width);
    } catch (e) {
      this.pageW = 360;
    }
    // 双击页签：回顶并重新拉取首页；双击标题栏：只回顶
    this.topBus.onTab(0, () => {
      this.backToTop();
      this.refreshing = true;
      this.load(false);
    });
    this.topBus.onBar(0, () => {
      this.backToTop();
    });
    hilog.info(0x0000, 'WpTabs', 'WpExploreTab mount');
    this.loadContinue();
    this.load(true);
    // 首次进入只问一次兴趣：问过就不再打扰，之后可在更多页改
    if (WpStore.interests().length === 0 && !WpStore.interestsAsked()) {
      WpStore.markInterestsAsked();
      setTimeout(() => {
        WpNav.openInterests();
      }, 600);
    }
  }

  private loadContinue(): void {
    const all: WpHistoryEntry[] = WpStore.getHistory();
    this.continueRows = all.slice(0, 6);
  }

  private onLangChanged(): void {
    if (this.lang !== this.loadedLang) {
      this.loading = true;
      this.load(true);
    }
  }

  private onVariantChanged(): void {
    if (this.lang === 'zh') {
      this.loading = true;
      this.load(true);
    }
  }

  /** 设置里改了分区顺序/隐藏项：只重排，不重新拉接口 */
  private onLayoutChanged(): void {
    this.feedRev = this.feedRev + 1;
  }

  /** 回到顶部：滚到顶 + 复位首屏标题栏的渐变进度 */
  private backToTop(): void {
    this.scrollAcc = 0;
    this.headT = 0;
    try {
      this.mainScroller.scrollEdge(Edge.Top);
    } catch (err) {
      // 滚动容器尚未绑定时忽略
    }
  }

  /** 当前要渲染的分区键：按用户顺序过滤掉隐藏项 */
  private sections(): string[] {
    const out: string[] = [];
    const hidden: string[] = [];
    const hRaw: string = this.exploreHidden;
    for (const raw of hRaw.split(',')) {
      const k: string = raw.trim();
      if (k.length > 0) {
        hidden.push(k);
      }
    }
    const oRaw: string = this.exploreOrder.length > 0 ? this.exploreOrder : 'featured,news,onthisday,picture,mostread';
    for (const raw of oRaw.split(',')) {
      const k: string = raw.trim();
      if (k.length > 0 && hidden.indexOf(k) < 0) {
        out.push(k);
      }
    }
    return out;
  }

  /** 解析 -{zh-hans:…;zh-tw:…}- 这类简繁转换标记，按当前中文变体取对应文本 */
  private static pickVariant(inner: string, variant: string): string {
    const values: Map<string, string> = new Map<string, string>();
    let plain: string = '';
    let first: string = '';
    for (const raw of inner.split(';')) {
      const part: string = raw.trim();
      if (part.length === 0) {
        continue;
      }
      const c1: number = part.indexOf(':');
      const c2: number = part.indexOf('：');
      const colon: number = c1 < 0 ? c2 : (c2 < 0 ? c1 : Math.min(c1, c2));
      if (colon < 0) {
        if (plain.length === 0) {
          plain = part;
        }
        continue;
      }
      const code: string = part.substring(0, colon).trim().toLowerCase();
      const val: string = part.substring(colon + 1).trim();
      if (first.length === 0) {
        first = val;
      }
      values.set(code, val);
    }
    const want: string[] = variant === 'zh-tw'
      ? ['zh-tw', 'zh-hant', 'zh-hant-tw']
      : ['zh-cn', 'zh-hans', 'zh-hans-cn', 'zh-sg', 'zh-my'];
    for (const code of want) {
      const hit: string | undefined = values.get(code);
      if (hit !== undefined && hit.length > 0) {
        return hit;
      }
    }
    if (plain.length > 0) {
      return plain;
    }
    return first.length > 0 ? first : inner;
  }

  private static resolveVariants(text: string, variant: string): string {
    let out: string = text;
    for (let k = 0; k < 8; k++) {
      const start: number = out.indexOf('-{');
      if (start < 0) {
        break;
      }
      const end: number = out.indexOf('}-', start + 2);
      if (end < 0) {
        break;
      }
      const inner: string = out.substring(start + 2, end);
      out = out.substring(0, start) + WpExploreTab.pickVariant(inner, variant) + out.substring(end + 2);
    }
    return out;
  }

  /** 把 Template:Itn 的 wikitext 拆成一条条新闻：日期 + 正文 + 跳转条目 */
  private static parseItn(src: string): ExploreRow[] {
    const out: ExploreRow[] = [];
    const lines: string[] = src.split('\n');
    for (let i = 0; i < lines.length && out.length < 6; i++) {
      const line: string = lines[i];
      const at: number = line.indexOf('{{*mp');
      if (at < 0) {
        continue;
      }
      let body: string = line.substring(at);
      const close: number = body.indexOf('}}');
      let date: string = '';
      if (close > 0) {
        date = body.substring(5, close).replace('|', '').trim();
        body = body.substring(close + 2);
      }
      const m: RegExpMatchArray | null = body.match(/\[\[([^\]|]+)(?:\|[^\]]*)?\]\]/);
      const page: string = m === null ? '' : m[1].trim();
      let text: string = body;
      text = text.replace(/\{\{M\|[^}]*\}\}/g, '');
      text = text.replace(/<small>[\s\S]*?<\/small>/g, '');
      text = text.replace(/\[\[(?:File|Image|文件|图像|圖片|档案|档案)[^\]]*\]\]/gi, '');
      text = text.replace(/\[\[[^\]|]*\|([^\]]+)\]\]/g, '$1');
      text = text.replace(/\[\[([^\]]+)\]\]/g, '$1');
      text = text.replace(/'''/g, '').replace(/''/g, '');
      text = text.replace(/\[https?:[^\]]*\]/g, '');
      text = WpExploreTab.resolveVariants(text, WpStore.variant);
      if (WpStore.variant !== 'zh-tw') {
        text = WpHz.toSimplified(text);
      }
      text = text.replace(/\s+/g, ' ').trim();
      if (text.length === 0) {
        continue;
      }
      const row: ExploreRow = new ExploreRow();
      row.title = date.length > 0 ? date + ' · ' + text : text;
      row.page = page;
      row.description = '';
      row.thumb = '';
      out.push(row);
    }
    return out;
  }

  private async load(showSkeleton: boolean): Promise<void> {
    if (showSkeleton) {
      this.loading = true;
    }
    this.failed = false;
    const feed: WpFeed | null = await WpApi.feed(this.lang, new Date());
    if (feed === null) {
      this.loading = false;
      this.refreshing = false;
      this.pullT = 0;
      this.failed = true;
      return;
    }
    const tfa: WpSummary | undefined = feed.tfa;
    if (tfa !== undefined) {
      this.tfaTitle = tfa.title;
      this.tfaPage = tfa.title;
      this.tfaDesc = tfa.description ?? '';
      this.tfaExtract = tfa.extract ?? '';
      this.tfaThumb = tfa.thumbnail === undefined ? '' : tfa.thumbnail.source;
      this.tfaSaved = WpStore.isSaved(this.lang, tfa.title);
    }
    const newsRows: ExploreRow[] = [];
    const news: WpNewsItem[] | undefined = feed.news;
    if (news !== undefined) {
      for (let i = 0; i < news.length; i++) {
        const item: WpNewsItem = news[i];
        const story: WpNewsStory | undefined = item.story;
        if (story !== undefined) {
          const row: ExploreRow = new ExploreRow();
          row.title = story.title;
          row.page = story.title;
          row.description = story.extract ?? '';
          row.thumb = story.thumbnail === undefined ? '' : story.thumbnail.source;
          newsRows.push(row);
        }
      }
    }
    this.newsRows = newsRows;

    // featured 流在中文维基不带 news 字段，改取「新闻动态」模板（Template:Itn）当新闻源
    if (this.newsRows.length === 0) {
      const itn: string = await WpApi.itn(this.lang);
      if (itn.length > 0) {
        this.newsRows = WpExploreTab.parseItn(itn);
      }
    }

    const otd: WpOnThisDayItem[] | undefined = feed.onthisday;
    const otdRows: OtdRow[] = [];
    if (otd !== undefined) {
      for (let i = 0; i < otd.length && otdRows.length < 3; i++) {
        const item: WpOnThisDayItem = otd[i];
        const text: string = wpDecodeText(item.text ?? '');
        if (text.length === 0) {
          continue;
        }
        const row: OtdRow = new OtdRow();
        row.year = item.year === undefined ? '' : item.year.toString() + '年';
        row.text = text;
        const pages: WpSummary[] | undefined = item.pages;
        if (pages !== undefined && pages.length > 0) {
          // pages 第一项常是「1995年」这类年份页，点进去不是事件本身；跳过年份页取具体条目
          let picked: WpSummary = pages[0];
          for (let j = 0; j < pages.length; j++) {
            const p: WpSummary = pages[j];
            const isYear: boolean = /^\d+年?$/.test(p.title) ||
              (p.description !== undefined && p.description.indexOf('年份') >= 0);
            if (!isYear) {
              picked = p;
              break;
            }
          }
          row.title = wpDecodeText(picked.title);
          row.page = wpDecodeText(picked.title);
          row.thumb = picked.thumbnail === undefined ? '' : picked.thumbnail.source;
        }
        otdRows.push(row);
      }
    }
    this.otdRows = otdRows;

    const image: WpFeedImage | undefined = feed.image;
    if (image !== undefined) {
      this.potdTitle = wpDecodeText(image.title.replace('File:', '').replace(/\.(jpg|jpeg|png|gif|svg)$/i, ''));
      this.potdThumb = image.thumbnail === undefined ? '' : image.thumbnail.source;
      const desc: WpFeedImageDesc | undefined = image.description;
      this.potdCaption = desc === undefined ? '' : wpDecodeText(desc.text ?? '');
    }

    const mostReadRows: ExploreRow[] = [];
    const mostread: WpMostRead | undefined = feed.mostread;
    if (mostread !== undefined) {
      const articles: WpMostReadArticle[] | undefined = mostread.articles;
      if (articles !== undefined) {
        for (let i = 0; i < articles.length && i < 6; i++) {
          const art: WpMostReadArticle = articles[i];
          const row: ExploreRow = new ExploreRow();
          row.title = art.title;
          row.page = art.title;
          row.description = art.description ?? '';
          row.thumb = art.thumbnail === undefined ? '' : art.thumbnail.source;
          mostReadRows.push(row);
        }
      }
    }
    // 当天的 featured 流还没聚合出 mostread 时，往昨天退一天，别让「最多阅读」空着
    if (mostReadRows.length === 0) {
      const yesterday: Date = new Date(new Date().getTime() - 86400000);
      const prev: WpFeed | null = await WpApi.feed(this.lang, yesterday);
      const pm: WpMostRead | undefined = prev === null ? undefined : prev.mostread;
      const pa: WpMostReadArticle[] | undefined = pm === undefined ? undefined : pm.articles;
      if (pa !== undefined) {
        for (let i = 0; i < pa.length && i < 6; i++) {
          const art: WpMostReadArticle = pa[i];
          const row: ExploreRow = new ExploreRow();
          row.title = art.title;
          row.page = art.title;
          row.description = art.description ?? '';
          row.thumb = art.thumbnail === undefined ? '' : art.thumbnail.source;
          mostReadRows.push(row);
        }
      }
    }
    this.mostReadRows = mostReadRows;
    // 中文：标题与摘要统一成所选简/繁，再收骨架屏
    await this.localizeHead();
    // API 给的标题是带下划线的规范名（如 xxx_(电视剧)），展示时换成空格
    for (let i = 0; i < this.mostReadRows.length; i++) {
      const mr: ExploreRow = this.mostReadRows[i];
      mr.title = mr.title.replace(/_/g, ' ');
    }
    this.loading = false;
    this.refreshing = false;
    // 刷新结束时把下拉进度归零，否则胶囊会一直挂着
    this.pullT = 0;
    this.loadedLang = this.lang;
    this.loadForYou();
  }

  private static clip(text: string, max: number): string {
    return text.length > max ? text.substring(0, max) + '…' : text;
  }

  /** 简体文本里不会出现的繁体专用字，用来判断句子是否需要重拟 */
  private static looksTraditional(text: string): boolean {
    const marks: string[] = ['臺', '體', '國', '灣', '爾', '與', '為', '這', '個', '們',
      '來', '對', '開', '關', '麼', '樣', '學', '會', '時', '產'];
    for (let i = 0; i < marks.length; i++) {
      if (text.includes(marks[i])) {
        return true;
      }
    }
    return false;
  }

  /** 从摘要反推出来的「标题」可能是正文首句，这种不要拿来当条目名 */
  private static looksLikeTitle(text: string): boolean {
    if (text.length === 0 || text.length > 22) {
      return false;
    }
    if (text.includes('。') || text.includes('，') || text.includes('；') || text.includes('：')) {
      return false;
    }
    const heads: string[] = ['根据', '在', '此', '该', '这', '从', '对', '由'];
    for (let i = 0; i < heads.length; i++) {
      if (text.startsWith(heads[i])) {
        return false;
      }
    }
    return true;
  }

  /** 从摘要里拧出一句短的副标题：跳过括号注释，取「是…，」里的谓词短语 */
  private static simpleDesc(extract: string): string {
    const s: string = extract.trim();
    const p: number = Math.max(s.indexOf('）'), s.indexOf(')'));
    let tail: string = (p > 0 && p < 120) ? s.substring(p + 1) : s;
    if (tail.startsWith('是')) {
      tail = tail.substring(1);
    }
    let stop: number = -1;
    const cands: number[] = [tail.indexOf('，'), tail.indexOf('。'), tail.indexOf('；')];
    for (let i = 0; i < cands.length; i++) {
      if (cands[i] > 0 && (stop < 0 || cands[i] < stop)) {
        stop = cands[i];
      }
    }
    if (stop > 0) {
      tail = tail.substring(0, stop);
    }
    tail = tail.trim();
    if (tail.length === 0 || tail.length > 40) {
      tail = WpExploreTab.clip(s, 40);
    }
    return tail;
  }

  /** 中文：把首页标题与摘要统一成所选简体/繁體，避免和条目正文简繁混排 */
  private async localizeHead(): Promise<void> {
    if (this.lang !== 'zh') {
      return;
    }
    const tfaKey: string = this.tfaTitle;
    const titles: string[] = [];
    const newsKeys: string[] = [];
    const mostKeys: string[] = [];
    const otdKeys: string[] = [];
    if (tfaKey.length > 0) {
      titles.push(tfaKey);
    }
    for (let i = 0; i < this.newsRows.length; i++) {
      newsKeys.push(this.newsRows[i].title);
      titles.push(this.newsRows[i].title);
    }
    for (let i = 0; i < this.otdRows.length; i++) {
      otdKeys.push(this.otdRows[i].title);
      if (this.otdRows[i].title.length > 0) {
        titles.push(this.otdRows[i].title);
      }
    }
    for (let i = 0; i < this.mostReadRows.length; i++) {
      mostKeys.push(this.mostReadRows[i].title);
      titles.push(this.mostReadRows[i].title);
    }
    if (titles.length === 0) {
      return;
    }
    const loc: WpLocalized[] = await WpApi.localize(this.lang, titles);
    if (loc.length === 0) {
      return;
    }
    const titleMap: Map<string, string> = new Map<string, string>();
    const exMap: Map<string, string> = new Map<string, string>();
    for (let i = 0; i < loc.length; i++) {
      titleMap.set(loc[i].from, loc[i].to);
      if (loc[i].extract.length > 0) {
        exMap.set(loc[i].from, loc[i].extract);
      }
    }
    if (tfaKey.length > 0) {
      const tfaTo: string | undefined = titleMap.get(tfaKey);
      if (tfaTo !== undefined && WpExploreTab.looksLikeTitle(tfaTo)) {
        this.tfaTitle = tfaTo;
      }
      const tfaEx: string | undefined = exMap.get(tfaKey);
      if (tfaEx !== undefined) {
        this.tfaExtract = WpExploreTab.clip(tfaEx, 120);
        // feed 的 description 不随 variant 转换：字形和当前变体对不上时，用已转换的摘要重拟一句
        const trad: boolean = WpExploreTab.looksTraditional(this.tfaDesc);
        if (this.tfaDesc.length > 0 && trad !== (this.variant === 'zh-tw')) {
          this.tfaDesc = WpExploreTab.simpleDesc(tfaEx);
        }
      }
    }
    const newsRows: ExploreRow[] = [];
    for (let i = 0; i < this.newsRows.length; i++) {
      const row: ExploreRow = this.newsRows[i];
      const oldTitle: string = newsKeys[i];
      const nt: string | undefined = titleMap.get(oldTitle);
      if (nt !== undefined && WpExploreTab.looksLikeTitle(nt)) {
        row.title = nt;
      }
      const ne: string | undefined = exMap.get(oldTitle);
      if (ne !== undefined) {
        row.description = WpExploreTab.clip(ne, 60);
      }
      newsRows.push(row);
    }
    this.newsRows = newsRows;
    const otdLocalized: OtdRow[] = [];
    for (let i = 0; i < this.otdRows.length; i++) {
      const row: OtdRow = this.otdRows[i];
      const oldTitle: string = otdKeys[i];
      if (oldTitle.length > 0) {
        const nt: string | undefined = titleMap.get(oldTitle);
        if (nt !== undefined && WpExploreTab.looksLikeTitle(nt)) {
          row.title = wpDecodeText(nt);
        }
      }
      otdLocalized.push(row);
    }
    this.otdRows = otdLocalized;
    const mostRows: ExploreRow[] = [];
    for (let i = 0; i < this.mostReadRows.length; i++) {
      const row: ExploreRow = this.mostReadRows[i];
      const oldTitle: string = mostKeys[i];
      const nt: string | undefined = titleMap.get(oldTitle);
      if (nt !== undefined && WpExploreTab.looksLikeTitle(nt)) {
        row.title = nt;
      }
      const ne: string | undefined = exMap.get(oldTitle);
      if (ne !== undefined) {
        row.description = WpExploreTab.clip(ne, 60);
      }
      mostRows.push(row);
    }
    this.mostReadRows = mostRows;
    // API 侧没有简体映射的条目（个别台湾译名）在这里按字兜底，别让简体界面挂繁体字形
    if (this.variant !== 'zh-tw') {
      this.tfaTitle = WpHz.toSimplified(this.tfaTitle);
      this.tfaDesc = WpHz.toSimplified(this.tfaDesc);
      const normOtd: OtdRow[] = [];
      for (let i = 0; i < this.otdRows.length; i++) {
        const row: OtdRow = this.otdRows[i];
        row.title = WpHz.toSimplified(row.title);
        row.text = WpHz.toSimplified(row.text);
        normOtd.push(row);
      }
      this.otdRows = normOtd;
      const normNews: ExploreRow[] = [];
      for (let i = 0; i < this.newsRows.length; i++) {
        const row: ExploreRow = this.newsRows[i];
        row.title = WpHz.toSimplified(row.title);
        row.description = WpHz.toSimplified(row.description);
        normNews.push(row);
      }
      this.newsRows = normNews;
      const normMost: ExploreRow[] = [];
      for (let i = 0; i < this.mostReadRows.length; i++) {
        const row: ExploreRow = this.mostReadRows[i];
        row.title = WpHz.toSimplified(row.title);
        row.description = WpHz.toSimplified(row.description);
        normMost.push(row);
      }
      this.mostReadRows = normMost;
    }
  }

  private static palette(idx: number): FyPalette {
    const bgs: string[] = ['#7A1F33', '#1F3A5F', '#1E4D3B', '#4B2A5E', '#5A3B1E', '#174A4A'];
    const fgs: string[] = ['#F7D9DF', '#D9E6F7', '#D9F0E4', '#E8DBF2', '#F2E3D0', '#D5EFEF'];
    const texts: string[] = ['#2B1218', '#101B2B', '#0E241B', '#221430', '#2B1B0C', '#0C2525'];
    const p: FyPalette = new FyPalette();
    const i: number = Math.abs(idx) % bgs.length;
    p.bg = bgs[i];
    p.fg = fgs[i];
    p.fgText = texts[i];
    return p;
  }

  private static hashOf(s: string): number {
    let h: number = 0;
    for (let i = 0; i < s.length; i++) {
      h = (h * 31 + s.charCodeAt(i)) | 0;
    }
    return h;
  }

  /** 某一种子里取 up to 4 条推荐（morelike 检索；过滤已见/屏蔽/已读） */
  private async relatedCards(lang: string, seed: string, seen: string[],
    blocked: string[], read: string[]): Promise<ExploreRow[]> {
    const out: ExploreRow[] = [];
    const pages: WpQueryPage[] = await WpApi.related(lang, seed, 8);
    for (let i = 0; i < pages.length && out.length < 4; i++) {
      const page: WpQueryPage = pages[i];
      if (page.title.length === 0 || page.ns === 14 || seen.indexOf(page.title) >= 0 ||
        blocked.indexOf(page.title) >= 0 || read.indexOf(page.title) >= 0) {
        continue;
      }
      const row: ExploreRow = new ExploreRow();
      row.title = page.title;
      row.page = page.title;
      row.description = page.description === undefined ? '' : page.description;
      row.thumb = page.thumbnail === undefined ? '' : page.thumbnail.source;
      row.reason = seed;
      seen.push(page.title);
      out.push(row);
    }
    return out;
  }

  /**
   * 官方 For You 模块流：继续阅读 / 因你而读（按历史种子）/ 基于兴趣 /
   * 随机条目。每个模块整屏一页，模块内横向翻卡，卡片三种版式轮换。
   */
  private async loadForYou(): Promise<void> {
    this.recLoading = true;
    const lang: string = this.lang;
    const blocked: string[] = WpStore.blockedSeeds();
    const read: string[] = WpStore.readSeeds();
    const hidden: string[] = WpStore.forYouHiddenModules();
    const hist: WpHistoryEntry[] = WpStore.getHistory();
    const seen: string[] = [];
    for (let i = 0; i < hist.length; i++) {
      if (hist[i].lang === lang && seen.indexOf(hist[i].title) < 0) {
        seen.push(hist[i].title);
      }
    }
    const modules: ForYouModule[] = [];

    // 1) 继续阅读：最近读过的条目
    const contCards: ExploreRow[] = [];
    for (let i = 0; i < hist.length && contCards.length < 4; i++) {
      const h: WpHistoryEntry = hist[i];
      if (h.lang !== lang || blocked.indexOf(h.title) >= 0) {
        continue;
      }
      const row: ExploreRow = new ExploreRow();
      row.title = h.title;
      row.page = h.title;
      row.description = h.description;
      row.thumb = h.thumb;
      row.reason = '';
      contCards.push(row);
    }
    if (contCards.length > 0) {
      const cont: ForYouModule = new ForYouModule();
      cont.key = 'continue';
      cont.kind = 'continue';
      cont.footer = '继续阅读';
      cont.cards = contCards;
      if (hidden.indexOf(cont.key) < 0) {
        modules.push(cont);
      }
    }

    // 2) 因你而读：最近两篇历史当种子
    const histSeeds: string[] = [];
    for (let i = 0; i < hist.length && histSeeds.length < 2; i++) {
      const h: WpHistoryEntry = hist[i];
      if (h.lang === lang && blocked.indexOf(h.title) < 0 && read.indexOf(h.title) < 0 &&
        histSeeds.indexOf(h.title) < 0) {
        histSeeds.push(h.title);
      }
    }
    for (let i = 0; i < histSeeds.length; i++) {
      const cards: ExploreRow[] = await this.relatedCards(lang, histSeeds[i], seen, blocked, read);
      if (cards.length === 0) {
        continue;
      }
      const mod: ForYouModule = new ForYouModule();
      mod.key = 'because|' + histSeeds[i];
      mod.kind = 'because';
      mod.footer = '因你而读：' + histSeeds[i];
      mod.cards = cards;
      if (hidden.indexOf(mod.key) < 0) {
        modules.push(mod);
      }
    }

    // 3) 基于你的兴趣（选中领域的第一批种子）
    let intSeeds: string[] = [];
    if (lang === 'zh') {
      intSeeds = WpStore.interestSeeds();
    } else {
      intSeeds = ['History', 'Science', 'Art'];
    }
    for (let i = 0; i < intSeeds.length && i < 2; i++) {
      if (blocked.indexOf(intSeeds[i]) >= 0) {
        continue;
      }
      const cards: ExploreRow[] = await this.relatedCards(lang, intSeeds[i], seen, blocked, read);
      if (cards.length === 0) {
        continue;
      }
      const mod: ForYouModule = new ForYouModule();
      mod.key = 'interest|' + intSeeds[i];
      mod.kind = 'interest';
      mod.footer = '基于你的兴趣：' + intSeeds[i];
      mod.cards = cards;
      if (hidden.indexOf(mod.key) < 0) {
        modules.push(mod);
      }
    }

    // 4) 随机条目（补足版面的最后一个模块）
    if (modules.length < 5 && hidden.indexOf('random') < 0) {
      const summary: WpSummary | null = await WpApi.randomSummary(lang);
      if (summary !== null && seen.indexOf(summary.title) < 0) {
        const row: ExploreRow = new ExploreRow();
        row.title = summary.title;
        row.page = summary.title;
        row.description = summary.description === undefined ? '' : summary.description;
        row.thumb = summary.thumbnail === undefined ? '' : summary.thumbnail.source;
        row.extract = summary.extract === undefined ? '' : summary.extract;
        const mod: ForYouModule = new ForYouModule();
        mod.key = 'random';
        mod.kind = 'random';
        mod.footer = '随机条目';
        mod.cards = [row];
        modules.push(mod);
      }
    }

    // 统一取摘要与简繁转换
    const allRows: ExploreRow[] = [];
    const titles: string[] = [];
    for (let m = 0; m < modules.length; m++) {
      for (let c = 0; c < modules[m].cards.length; c++) {
        const r: ExploreRow = modules[m].cards[c];
        if (r.extract.length === 0 && titles.indexOf(r.page) < 0) {
          titles.push(r.page);
        }
        allRows.push(r);
      }
    }
    let loc: WpLocalized[] = [];
    if (titles.length > 0) {
      loc = lang === 'zh' ? await WpApi.localize(lang, titles) : await WpApi.extracts(lang, titles);
    }
    const emap: Map<string, string> = new Map<string, string>();
    const tmap: Map<string, string> = new Map<string, string>();
    for (let i = 0; i < loc.length; i++) {
      if (loc[i].extract.length > 0) {
        emap.set(loc[i].from, loc[i].extract);
      }
      tmap.set(loc[i].from, loc[i].to);
    }
    // 批量请求被限流/失败时不再逐条重试，避免一排卡片触发几十个串行请求把 429 拖成几十秒
    const batchOk: boolean = loc.length > 0;
    for (let i = 0; i < allRows.length; i++) {
      const r: ExploreRow = allRows[i];
      const ex: string | undefined = emap.get(r.page);
      if (ex !== undefined && r.extract.length === 0) {
        r.extract = ex;
      }
      // 历史里的标题可能是变体/重定向，批量结果的 from 对不上，仅在批量成功时单条补一次
      if (r.extract.length === 0 && batchOk) {
        const one: WpLocalized[] = await WpApi.extracts(lang, [r.page]);
        if (one.length > 0 && one[0].extract.length > 0) {
          r.extract = one[0].extract;
        }
      }
      if (lang === 'zh') {
        const to: string | undefined = tmap.get(r.page);
        if (to !== undefined && to !== r.page && WpExploreTab.looksLikeTitle(to)) {
          r.title = to;
        }
        if (r.description.length > 0 && ex !== undefined && ex.length > 0 &&
          WpExploreTab.looksTraditional(r.description) !== (this.variant === 'zh-tw')) {
          r.description = WpExploreTab.clip(ex, 60);
        }
      }
      r.title = r.title.replace(/_/g, ' ');
      r.reason = r.reason.replace(/_/g, ' ');
      if (this.variant !== 'zh-tw' && lang === 'zh') {
        r.title = WpHz.toSimplified(r.title);
        r.description = WpHz.toSimplified(r.description);
        r.extract = WpHz.toSimplified(r.extract);
      } else if (this.variant !== 'zh-tw') {
        r.description = WpHz.toSimplified(r.description);
        r.extract = WpHz.toSimplified(r.extract);
      }
      if (r.description.length === 0 && r.extract.length > 0) {
        // 文字卡的大字导语已经展示正文，副描述留空，避免同一句话出现两遍
      }
    }
    for (let m = 0; m < modules.length; m++) {
      const mod: ForYouModule = modules[m];
      if (mod.kind === 'because' && mod.cards.length > 0) {
        const src: string = mod.cards[0].reason;
        mod.footer = '因你而读：' + src;
      } else if (mod.kind === 'interest' && mod.cards.length > 0) {
        const src: string = mod.cards[0].reason;
        mod.footer = '基于你的兴趣：' + src;
      }
      if (this.variant !== 'zh-tw') {
        mod.footer = WpHz.toSimplified(mod.footer);
      }
      mod.bgIndex = Math.abs(WpExploreTab.hashOf(mod.key + (mod.cards.length > 0 ? mod.cards[0].title : '')));
      mod.page = 0;
    }
    this.forYouModules = modules;
    const pages: number[] = [];
    for (let i = 0; i < modules.length; i++) {
      pages.push(0);
    }
    this.fyPages = pages;
    this.fyModuleIndex = 0;
    this.fyActiveModule = 0;
    this.fyActivePage = 0;
    this.recSeedCount = seen.length;
    this.recLoading = false;
  }

  /** 移除某模块里的一张卡（不感兴趣后）；模块空了就整体移除 */
  private removeForYouCard(modIndex: number, pageIndex: number): void {
    const mods: ForYouModule[] = this.forYouModules.slice(0);
    if (modIndex < 0 || modIndex >= mods.length) {
      return;
    }
    const mod: ForYouModule = mods[modIndex];
    const kept: ExploreRow[] = [];
    for (let i = 0; i < mod.cards.length; i++) {
      if (i !== pageIndex) {
        kept.push(mod.cards[i]);
      }
    }
    mod.cards = kept;
    mod.page = 0;
    if (kept.length === 0) {
      mods.splice(modIndex, 1);
    }
    this.forYouModules = mods;
    const pages: number[] = [];
    for (let i = 0; i < mods.length; i++) {
      pages.push(0);
    }
    this.fyPages = pages;
  }

  private dismissFyCard(modIndex: number, pageIndex: number): void {
    const mod: ForYouModule | null = modIndex >= 0 && modIndex < this.forYouModules.length ?
      this.forYouModules[modIndex] : null;
    if (mod === null || pageIndex < 0 || pageIndex >= mod.cards.length) {
      return;
    }
    const item: ExploreRow = mod.cards[pageIndex];
    WpHaptic.tap();
    WpStore.blockSeed(item.title).then(() => {
      this.removeForYouCard(modIndex, pageIndex);
    });
  }

  private hideFyModule(modIndex: number): void {
    const mod: ForYouModule | null = modIndex >= 0 && modIndex < this.forYouModules.length ?
      this.forYouModules[modIndex] : null;
    if (mod === null) {
      return;
    }
    WpHaptic.tap();
    const key: string = mod.key;
    WpStore.hideForYouModule(key).then(() => {
      const mods: ForYouModule[] = [];
      for (let i = 0; i < this.forYouModules.length; i++) {
        if (this.forYouModules[i].key !== key) {
          mods.push(this.forYouModules[i]);
        }
      }
      this.forYouModules = mods;
      promptAction.showToast({ message: '已隐藏此类推荐，可在「更多 → 兴趣领域」重新调整' });
    });
  }

  private toggleFySave(item: ExploreRow): void {
    WpHaptic.tap();
    if (WpStore.isSaved(this.lang, item.page)) {
      WpStore.removeEntry(this.lang, item.page).then(() => {
        promptAction.showToast({ message: '已从已保存移除' });
      });
    } else {
      WpStore.saveToDefault(this.lang, item.page, item.description, item.thumb).then(() => {
        promptAction.showToast({ message: '已保存到默认列表' });
      });
    }
  }

  private shareFyCard(item: ExploreRow): void {
    WpHaptic.tap();
    const link: string = WpApi.baseUrl(this.lang) + '/wiki/' +
      encodeURIComponent(item.page.replace(/ /g, '_'));
    try {
      const data: systemShare.SharedData = new systemShare.SharedData({
        utd: utd.UniformDataType.PLAIN_TEXT,
        content: item.title + '\n' + link + '\n（来自维基百科）'
      });
      const controller: systemShare.ShareController = new systemShare.ShareController(data);
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      controller.show(ctx, {
        previewMode: systemShare.SharePreviewMode.DETAIL,
        selectionMode: systemShare.SelectionMode.SINGLE
      });
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: '分享暂不可用', duration: 2000 });
    }
  }

  /**
   * page 是页面真名，title 只是展示用字形（简体/繁体）：
   * 中文维基的标题不做变体互换，用简体标题去查会直接 missing，必须拿真名请求。
   */
  private openArticle(title: string, description: string, thumb: string, page: string = ''): void {
    const key: string = page.length > 0 ? page : title;
    if (key.length === 0) {
      return;
    }
    WpNav.openArticle(new WpArticleParam(key, this.lang, description, thumb));
  }

  /** 下拉刷新指示器：小胶囊 + 系统加载圈，和卡片同一套颜色与圆角 */
  @Builder
  pullIndicator() {
    Row({ space: 7 }) {
      LoadingProgress()
        .width(16)
        .height(16)
        .color($r('app.color.wp_brand'))
        .visibility(this.refreshing ? Visibility.Visible : Visibility.Hidden)
      Text(this.refreshing ? '正在更新' : (this.pullT >= 0.95 ? '松开刷新' : '下拉刷新'))
        .fontSize(12)
        .fontColor($r('sys.color.font_secondary'))
    }
    .padding({ left: 13, right: 13, top: 7, bottom: 7 })
    .borderRadius(15)
    .backgroundColor($r('sys.color.comp_background_list_card'))
  }

  private isZhCn(): boolean {
    return this.lang === 'zh' && this.variant !== 'zh-tw';
  }

  /** 语言胶囊文案：中文要标出简/繁，官方也是 ZH-HANS / ZH-HANT 这样写 */
  private langChipLabel(): string {
    if (this.lang === 'zh') {
      return this.variant === 'zh-tw' ? '中文 · 繁體' : '中文 · 简体';
    }
    return WpStore.langName(this.lang);
  }

  /** 语言下拉：就地换语言（官方是胶囊下面弹一层菜单），管理语言再跳整页 */
  @Builder
  langMenu() {
    Menu() {
      MenuItem({ content: (this.isZhCn() ? '✓ ' : '') + '中文（简体）' })
        .onClick(() => {
          WpStore.setLang('zh').then(() => {
            WpStore.setVariant('zh-cn');
          });
        })
      MenuItem({ content: (this.lang === 'en' ? '✓ ' : '') + 'English' })
        .onClick(() => {
          WpStore.setLang('en');
        })
      MenuItem({ content: (this.lang === 'zh' && this.variant === 'zh-tw' ? '✓ ' : '') + '中文（繁體）' })
        .onClick(() => {
          WpStore.setLang('zh').then(() => {
            WpStore.setVariant('zh-tw');
          });
        })
      MenuItem({ content: '管理语言…' })
        .onClick(() => {
          WpNav.openLanguage();
        })
    }
  }

  @Builder
  header() {
    Row() {
      Column({ space: 4 }) {
        Text('维基百科')
          .fontSize(WpFont.s(26))
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .letterSpacing(-0.4)
        Text(WpFormat.todayLabel())
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Row({ space: 6 }) {
        Text(this.langChipLabel())
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.wp_brand'))
        Text('▾')
          .fontSize(10)
          .fontColor($r('app.color.wp_brand'))
      }
      .padding({ left: 12, right: 12, top: 7, bottom: 7 })
      .borderRadius(16)
      .backgroundColor($r('sys.color.comp_background_tertiary'))
      .bindMenu(this.langMenu())
    }
    .width('100%')
    .padding({ top: this.topInset + 10, bottom: 4, left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  /** 搜索框是否启用系统通透玻璃：不支持或强度归零时退回普通底色 */
  private searchGlassOn(): boolean {
    return this.glassStrength > 0;
  }

  /** 首页搜索框：外层挂系统通透玻璃，内层 Search 自身透明，原地就能打字，回车交给父组件切到搜索页出结果 */
  @Builder
  searchEntry() {
    Stack() {
      Search({ value: $$this.quickQuery, placeholder: '搜索维基百科' })
        .width('100%')
        .height(44)
        .backgroundColor(Color.Transparent)
        .placeholderColor($r('sys.color.font_tertiary'))
        .placeholderFont({ size: 14 })
        .textFont({ size: 14 })
        .fontColor($r('sys.color.font_primary'))
        .caretStyle({ color: $r('app.color.wp_brand') })
        .searchButton('搜索')
        .onChange((value: string) => {
          this.quickQuery = value;
        })
        .onSubmit((value: string) => {
          const q: string = value.trim();
          if (q.length === 0) {
            return;
          }
          this.quickQuery = '';
          this.onSubmitSearch(q);
        })
    }
    .width('100%')
    .height(44)
    .margin({ top: 12 })
    .borderRadius(22)
    .backgroundColor(this.searchGlassOn() ? Color.Transparent : $r('sys.color.comp_background_tertiary'))
    .backgroundBlurStyle(this.searchGlassOn() ? BlurStyle.NONE : BlurStyle.COMPONENT_THIN)
    .systemMaterial(this.searchGlassOn() ? wpSearchMaterial(wpSurfaceLevel(this.matHeader, this.material)) : undefined)
    .border({ width: 0.5, color: this.dark ? '#33FFFFFF' : '#18000000' })
  }

  @Builder
  continueCard() {
    Column({ space: 10 }) {
      WpSectionHeader({ title: '继续阅读', subtitle: '来自你的浏览历史' })
      Scroll() {
        Row({ space: 12 }) {
          ForEach(this.continueRows, (item: WpHistoryEntry) => {
            Column({ space: 8 }) {
              if (item.thumb.length > 0) {
                Image(WpApi.imageUrl(item.thumb))
                  .width(96)
                  .height(64)
                  .borderRadius(12)
                  .objectFit(ImageFit.Cover)
                  .backgroundColor($r('sys.color.comp_background_tertiary'))
              } else {
                Column() {
                  Text(item.title.length > 0 ? item.title.substring(0, 1) : 'W')
                    .fontSize(28)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.wp_brand'))
                }
                .width(96)
                .height(64)
                .borderRadius(12)
                .backgroundColor($r('app.color.wp_brand_soft'))
                .justifyContent(FlexAlign.Center)
              }
              Text(item.title)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_primary'))
                .maxLines(2)
                .width(108)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .onClick(() => {
              WpNav.openArticle(new WpArticleParam(item.title, item.lang, item.description, item.thumb));
            })
          }, (item: WpHistoryEntry) => item.lang + item.title + item.viewedAt.toString())
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .clip(true)
      .width('100%')
      .height(96)
      .align(Alignment.TopStart)
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }

  /** 卡片右上悬浮圆钮：系统材质模糊底（API 26），图标走 SymbolGlyph */
  @Builder
  floatBtn(iconName: string, active: boolean, action: () => void) {
    Stack({ alignContent: Alignment.Center }) {
      if (iconName === 'bookmark' && active) {
        SymbolGlyph($r('sys.symbol.bookmark_fill'))
          .fontSize(16)
          .fontColor([$r('app.color.wp_brand')])
      } else {
        WpIcon({
          iconName: iconName,
          iconSize: 16,
          iconColor: active ? $r('app.color.wp_brand') : $r('sys.color.font_primary')
        })
      }
    }
    .width(38)
    .height(38)
    .borderRadius(19)
    .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
    .backgroundColor($r('app.color.wp_tabbar'))
    .onClick(() => {
      action();
    })
  }

  /** 首页所有写操作（收藏、分享、打开）统一走页面真名 */
  private tfaKey(): string {
    return this.tfaPage.length > 0 ? this.tfaPage : this.tfaTitle;
  }

  private toggleTfaSave(): void {
    WpHaptic.tap();
    if (WpStore.isSaved(this.lang, this.tfaKey())) {
      WpStore.removeEntry(this.lang, this.tfaKey()).then(() => {
        this.tfaSaved = false;
        WpWiki.removeEntry('默认列表', this.lang, this.tfaKey());
      });
    } else {
      WpStore.saveToDefault(this.lang, this.tfaKey(), this.tfaDesc, this.tfaThumb).then(() => {
        this.tfaSaved = true;
        WpWiki.pushEntry('默认列表', this.lang, this.tfaKey());
      });
    }
  }

  /** 系统分享面板，失败退回复制链接由系统面板兜底文案承担 */
  private shareTfa(): void {
    WpHaptic.tap();
    const link: string = WpApi.baseUrl(this.lang) + '/wiki/' +
      encodeURIComponent(this.tfaKey().replace(/ /g, '_'));
    try {
      const data: systemShare.SharedData = new systemShare.SharedData({
        utd: utd.UniformDataType.PLAIN_TEXT,
        content: this.tfaTitle + '\n' + link + '\n（来自维基百科）'
      });
      const controller: systemShare.ShareController = new systemShare.ShareController(data);
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      controller.show(ctx, {
        previewMode: systemShare.SharePreviewMode.DETAIL,
        selectionMode: systemShare.SelectionMode.SINGLE
      });
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: '分享暂不可用', duration: 2000 });
    }
  }

  @Builder
  featuredCard() {
    Column() {
      Stack({ alignContent: Alignment.TopEnd }) {
        if (this.tfaThumb.length > 0) {
          Image(WpApi.imageUrl(this.tfaThumb))
            .width('100%')
            .height(190)
            .objectFit(ImageFit.Cover)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
        }
        Row({ space: 8 }) {
          this.floatBtn('bookmark', this.tfaSaved, () => {
            this.toggleTfaSave();
          })
          this.floatBtn('share', false, () => {
            this.shareTfa();
          })
        }
        .padding(12)
      }
      .width('100%')
      Column({ space: 8 }) {
        Text('特色条目')
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.wp_brand'))
          .letterSpacing(0.6)
        Text(this.tfaTitle)
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.tfaDesc.length > 0) {
          Text(this.tfaDesc)
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
        }
        Text(this.tfaExtract)
          .fontSize(14)
          .lineHeight(23)
          .fontColor($r('sys.color.font_secondary'))
          .maxLines(5)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .padding(16)
    }
    .width('100%')
    .clip(true)
    .borderRadius(16)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .onClick(() => {
      this.openArticle(this.tfaTitle, this.tfaDesc, this.tfaThumb, this.tfaPage);
    })
  }

  @Builder
  newsSection() {
    Column() {
      WpSectionHeader({ title: '新闻动态' })
      Column() {
        ForEach(this.newsRows, (item: ExploreRow, index: number) => {
          Column() {
            Text(item.title)
              .fontSize(15)
              .lineHeight(22)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
              .padding({ top: 10, bottom: 10 })
              .width('100%')
            if (index < this.newsRows.length - 1) {
              Divider().color($r('sys.color.comp_divider'))
            }
          }
          .width('100%')
          .onClick(() => {
            this.openArticle(item.title, '', '', item.page);
          })
        }, (item: ExploreRow) => 'news_' + item.title)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(16)
      .backgroundColor($r('sys.color.comp_background_list_card'))
    }
    .width('100%')
  }

  @Builder
  onThisDaySection() {
    Column() {
      WpSectionHeader({ title: '历史上的今天' })
      Column() {
        ForEach(this.otdRows, (item: OtdRow, index: number) => {
          Column() {
            Row({ space: 12 }) {
              Column({ space: 3 }) {
                Text(item.year)
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.wp_brand'))
                if (item.title.length > 0) {
                  Text(item.title)
                    .fontSize(11)
                    .fontColor($r('sys.color.font_tertiary'))
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
              }
              .width(78)
              .alignItems(HorizontalAlign.Start)

              Text(item.text)
                .fontSize(14)
                .lineHeight(22)
                .fontColor($r('sys.color.font_secondary'))
                .maxLines(4)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })
            .alignItems(VerticalAlign.Top)

            if (index < this.otdRows.length - 1) {
              Divider()
                .color($r('sys.color.comp_divider'))
                .margin({ left: 16, right: 16 })
            }
          }
          .width('100%')
          .onClick(() => {
            if (item.title.length > 0) {
              this.openArticle(item.title, '', item.thumb, item.page);
            }
          })
        }, (item: OtdRow, index: number) => 'otd_' + index.toString() + '_' + item.year + '_' + item.title)
      }
      .width('100%')
      .clip(true)
      .borderRadius(16)
      .backgroundColor($r('sys.color.comp_background_list_card'))
    }
    .width('100%')
  }

  @Builder
  pictureSection() {
    Column() {
      WpSectionHeader({ title: '每日图片' })
      Column() {
        Image(WpApi.imageUrl(this.potdThumb))
          .width('100%')
          .height(220)
          .objectFit(ImageFit.Cover)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .geometryTransition('wpPotdImage', { follow: true })
        Column({ space: 6 }) {
          Text(this.potdCaption)
            .fontSize(13)
            .lineHeight(20)
            .fontColor($r('sys.color.font_secondary'))
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text('查看大图')
            .fontSize(12)
            .fontColor($r('app.color.wp_brand'))
        }
        .alignItems(HorizontalAlign.Start)
        .padding(14)
      }
      .width('100%')
      .clip(true)
      .borderRadius(16)
      .backgroundColor($r('sys.color.comp_background_list_card'))
      .onClick(() => {
        if (this.potdThumb.length > 0) {
          WpNav.openImage(new WpImageParam(WpApi.imageUrl(this.potdThumb), this.potdCaption, 'wpPotdImage'));
        }
      })
    }
    .width('100%')
  }

  @Builder
  mostReadSection() {
    Column() {
      WpSectionHeader({ title: '最多阅读', subtitle: '今日浏览量最高的条目' })
      Column() {
        ForEach(this.mostReadRows, (item: ExploreRow, index: number) => {
          Row({ space: 12 }) {
            Text((index + 1).toString())
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('sys.color.font_tertiary'))
              .width(20)
            Column({ space: 3 }) {
              Text(item.title)
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (item.description.length > 0) {
                Text(item.description)
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .padding({ top: 11, bottom: 11 })
          .onClick(() => {
            this.openArticle(item.title, item.description, item.thumb, item.page);
          })
        }, (item: ExploreRow) => 'most_' + item.title)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(16)
      .backgroundColor($r('sys.color.comp_background_list_card'))
    }
    .width('100%')
  }

  @Builder
  randomEntry() {
    Row({ space: 8 }) {
      WpIcon({ iconName: 'shuffle', iconSize: 18, iconColor: $r('app.color.wp_brand') })
      Text('随机条目')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.wp_brand'))
    }
    .width('100%')
    .height(48)
    .justifyContent(FlexAlign.Center)
    .borderRadius(16)
    .backgroundColor($r('app.color.wp_brand_soft'))
    .margin({ top: 22 })
    .onClick(async () => {
      const summary: WpSummary | null = await WpApi.randomSummary(this.lang);
      if (summary !== null) {
        const thumb: string = summary.thumbnail === undefined ? '' : summary.thumbnail.source;
        const desc: string = summary.description === undefined ? '' : summary.description;
        WpNav.openArticle(new WpArticleParam(summary.title, this.lang, desc, thumb));
      }
    })
  }

  @Builder
  skeleton() {
    Column({ space: 14 }) {
      WpSkeletonBlock({ blockHeight: 34, blockRadius: 10 })
      WpSkeletonBlock({ blockHeight: 44, blockRadius: 22 })
      WpSkeletonBlock({ blockHeight: 300 })
      WpSkeletonBlock({ blockHeight: 160 })
      WpSkeletonBlock({ blockHeight: 120 })
    }
    .width('100%')
    .padding({ top: 16 })
  }

  private homeOffset(mode: string): number {
    return mode === 'foryou' ? -this.pageW : 0;
  }

  /** 切换首页两栏：用位移过渡，不再直接替换内容 */
  private setHomeMode(mode: string): void {
    if (this.homeMode === mode) {
      return;
    }
    if (mode === 'foryou' && this.forYouModules.length === 0 && !this.recLoading) {
      this.loadForYou();
    }
    this.homeMode = mode;
    WpScroll.reset();
    WpScroll.headSolid(mode === 'community' && this.scrollAcc > 6);
    const target: number = this.homeOffset(mode);
    this.getUIContext().animateTo({ duration: WpMotion.base, curve: WpMotion.emphasized }, () => {
      this.pageShift = target;
    });
  }

  private homeDragStart(): void {
    this.swipeStartPage = this.fyActivePage;
    // 推荐给你里只有在第一张卡时才能右滑回社群；后面的卡右滑留给卡片 Swiper 翻回上一张
    this.swipeAllowed = this.homeMode === 'community' || this.swipeStartPage === 0;
  }

  /** 跟手位移：社群只能往左拉出推荐给你，推荐给你第一张卡只能往右拉出社群 */
  private homeDragUpdate(dx: number): void {
    if (!this.swipeAllowed) {
      return;
    }
    if (this.homeMode === 'community') {
      this.pageShift = dx < 0 ? Math.max(-this.pageW, dx) : 0;
    } else {
      this.pageShift = dx > 0 ? Math.min(0, -this.pageW + Math.min(this.pageW, dx)) : -this.pageW;
    }
  }

  private homeDragEnd(dx: number): void {
    if (!this.swipeAllowed) {
      return;
    }
    const threshold: number = Math.max(56, this.pageW * 0.22);
    if (this.homeMode === 'community' && dx < -threshold) {
      this.setHomeMode('foryou');
      WpHaptic.tap();
    } else if (this.homeMode === 'foryou' && dx > threshold && this.swipeStartPage === 0) {
      this.setHomeMode('community');
      WpHaptic.tap();
    } else {
      const target: number = this.homeOffset(this.homeMode);
      this.getUIContext().animateTo({ duration: WpMotion.base, curve: WpMotion.emphasized }, () => {
        this.pageShift = target;
      });
    }
  }

  
  @Builder
  modeChip(mode: string, label: string) {
    Column({ space: 6 }) {
      Text(label)
        .fontSize(15)
        .fontWeight(this.homeMode === mode ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.homeMode === mode ? $r('sys.color.font_primary') : $r('sys.color.font_secondary'))
      Row()
        .width(34)
        .height(3)
        .borderRadius(2)
        .backgroundColor($r('app.color.wp_brand'))
        .opacity(this.homeMode === mode ? 1 : 0)
    }
    .alignItems(HorizontalAlign.Center)
    .padding({ top: 8, bottom: 4 })
    .onClick(() => {
      this.setHomeMode(mode);
      WpHaptic.tap();
    })
  }

  /** 语言胶囊放在搜索框下方、页签行右侧，不挤顶部标题栏 */
  @Builder
  langChipInline() {
    Row({ space: 6 }) {
      Text(this.langChipLabel())
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.wp_brand'))
      Text('▾')
        .fontSize(10)
        .fontColor($r('app.color.wp_brand'))
    }
    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
    .borderRadius(16)
    .backgroundColor($r('sys.color.comp_background_tertiary'))
    .onClick(() => {
      WpNav.openLanguage();
    })
  }

  /** 首页两栏：社群（编辑社群维护的内容）/ 推荐给你（按本机阅读历史） */
  @Builder
  modeSwitch() {
    Row() {
      Row({ space: 22 }) {
        this.modeChip('community', '社群')
        this.modeChip('foryou', '推荐给你')
      }
      .alignItems(VerticalAlign.Bottom)

      Blank()
      this.langChipInline()
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .margin({ top: 4, bottom: 4 })
    .padding({ right: 2 })
  }

  /** 文字卡的大字导语：优先正文摘录 */
  private fyLead(item: ExploreRow): string {
    const src: string = item.extract.length > 0 ? item.extract : item.description;
    if (src.length <= 220) {
      return src;
    }
    return src.substring(0, 218) + '…';
  }

  private activeFyPage(mi: number): number {
    return mi === this.fyActiveModule ? this.fyActivePage : 0;
  }

  private slideVariation(item: ExploreRow, pi: number): string {
    if (item.thumb.length === 0 || pi % 3 === 0) {
      return 'text';
    }
    if (pi % 3 === 1) {
      return 'image_desc';
    }
    return 'image_extract';
  }

  @Builder
  fyMenuButton(mod: ForYouModule, mi: number, item: ExploreRow, pi: number, color: ResourceColor) {
    Text('⋮')
      .fontSize(24)
      .fontWeight(FontWeight.Bold)
      .fontColor(color)
      .width(44)
      .height(44)
      .textAlign(TextAlign.Center)
      .accessibilityText('推荐操作')
      .accessibilityLevel('yes')
      .bindMenu([
        {
          value: '分享',
          action: () => {
            this.shareFyCard(item);
          }
        },
        {
          value: WpStore.isSaved(this.lang, item.page) ? '从已保存移除' : '保存到默认列表',
          action: () => {
            this.toggleFySave(item);
          }
        },
        {
          value: '不感兴趣',
          action: () => {
            this.dismissFyCard(mi, pi);
          }
        },
        {
          value: '隐藏此类模块',
          action: () => {
            this.hideFyModule(mi);
          }
        },
        {
          value: '调整兴趣领域',
          action: () => {
            WpNav.openInterests();
          }
        }
      ])
  }

  @Builder
  fyFooterBox(mod: ForYouModule, mi: number) {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        WpIcon({
          iconName: mod.kind === 'interest' ? 'sun' : 'clock',
          iconSize: 13,
          iconColor: '#E6FFFFFF'
        })
        Text(mod.footer)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor('#F2FFFFFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (mod.cards.length > 1) {
        Row({ space: 8 }) {
          ForEach(mod.cards, (c: ExploreRow, idx: number) => {
            Row()
              .width(7)
              .height(7)
              .borderRadius(4)
              .backgroundColor('#FFFFFF')
              .opacity((mi === this.fyActiveModule ? this.fyActivePage : 0) === idx ? 1 : 0.45)
          }, (c: ExploreRow, idx: number) => 'fyd_' + mod.key + '_' + idx.toString())
        }
        .height(12)
        .alignItems(VerticalAlign.Center)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 文字版式（官方 VARIATION_TEXT_ONLY）：深色底 + 浅色内卡 + 大号衬线导语 */
  @Builder
  fyTextSlide(mod: ForYouModule, mi: number, item: ExploreRow, pi: number, pal: FyPalette, active: number) {
    Column({ space: 10 }) {
      Column() {
        // 正文独占可伸缩区域并裁剪，底部标题区固定，长文不会再压到标题上
        Column() {
          Text(this.fyLead(item))
            .fontSize(23)
            .fontFamily('serif')
            .fontWeight(FontWeight.Medium)
            .fontColor(pal.fgText)
            .lineHeight(34)
            .maxLines(8)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .width('100%')
        .layoutWeight(1)
        .clip(true)
        .alignItems(HorizontalAlign.Start)

        Row()
          .width(48)
          .height(1)
          .backgroundColor(pal.fgText)
          .opacity(0.35)
          .margin({ top: 12, bottom: 12 })

        Row({ space: 8 }) {
          Column({ space: 4 }) {
            Text(item.title)
              .fontSize(18)
              .fontFamily('serif')
              .fontWeight(FontWeight.Bold)
              .fontColor(pal.fgText)
              .lineHeight(24)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
            if (item.description.length > 0) {
              Text(item.description)
                .fontSize(13)
                .fontColor(pal.fgText)
                .opacity(0.78)
                .lineHeight(19)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          this.fyMenuButton(mod, mi, item, pi, pal.fgText)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }
      .width('100%')
      .layoutWeight(1)
      .clip(true)
      .padding({ left: 20, right: 14, top: 22, bottom: 16 })
      .borderRadius(16)
      .alignItems(HorizontalAlign.Start)
      .backgroundColor(pal.fg)

      Column() {
        this.fyFooterBox(mod, mi)
      }
      .width('100%')
      .padding({ left: 6, right: 6, bottom: 10 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 6 })
    .alignItems(HorizontalAlign.Start)
    .clip(true)
    .backgroundColor(pal.bg)
    .onClick(() => {
      this.openArticle(item.title, item.description, item.thumb, item.page);
    })
  }

  /** 图片版式：全幅图 + 底部黑渐变；desc 与 extract 两种内容版本 */
  @Builder
  fyImageSlide(mod: ForYouModule, mi: number, item: ExploreRow, pi: number, pal: FyPalette, showExtract: boolean,
    active: number) {
    Stack({ alignContent: Alignment.BottomStart }) {
      Image(WpApi.imageUrl(item.thumb))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
        .backgroundColor('#000000')
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 180,
          colors: [['#00000000', 0.18], ['#66000000', 0.52], ['#E6000000', 0.86], ['#FF000000', 1]]
        })
      Column({ space: 0 }) {
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Text(item.title)
              .fontSize(28)
              .fontFamily('serif')
              .fontWeight(FontWeight.Bold)
              .fontColor(Color.White)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            this.fyMenuButton(mod, mi, item, pi, Color.White)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)

          if (showExtract) {
            if (item.extract.length > 0) {
              Text(item.extract)
                .fontSize(14)
                .fontColor('#F2FFFFFF')
                .lineHeight(21)
                .maxLines(5)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
          } else if (item.description.length > 0) {
            Text(item.description)
              .fontSize(15)
              .fontColor('#F2FFFFFF')
              .lineHeight(22)
              .maxLines(3)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Column() {
          this.fyFooterBox(mod, mi)
        }
        .width('100%')
        .margin({ top: 10 })
      }
      .width('100%')
      .height('100%')
      .padding({ left: 20, right: 10, top: 20, bottom: 8 })
      .justifyContent(FlexAlign.End)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .onClick(() => {
      this.openArticle(item.title, item.description, item.thumb, item.page);
    })
  }

  @Builder
  fySlide(mod: ForYouModule, mi: number, item: ExploreRow, pi: number, active: number) {
    Column() {
      Stack() {
        if (this.slideVariation(item, pi) === 'text') {
          this.fyTextSlide(mod, mi, item, pi, WpExploreTab.palette(mod.bgIndex + pi), active)
        } else {
          this.fyImageSlide(mod, mi, item, pi, WpExploreTab.palette(mod.bgIndex + pi),
            this.slideVariation(item, pi) === 'image_extract', active)
        }
      }
      .width('100%')
      .height('100%')
      .borderRadius(20)
      .clip(true)
      .backgroundColor(WpExploreTab.palette(mod.bgIndex + pi).bg)
      .shadow({ radius: 12, color: '#24000000', offsetY: 4 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 12, right: 12, top: 4, bottom: 4 })
  }

  /** 单个模块：内层横向 Swiper 翻卡，底部页点 */
  @Builder
  fyModule(mod: ForYouModule, mi: number) {
    Swiper() {
      ForEach(mod.cards, (item: ExploreRow, pi: number) => {
        Column() {
          this.fySlide(mod, mi, item, pi, this.activeFyPage(mi))
        }
        .width('100%')
        .height('100%')
      }, (item: ExploreRow, pi: number) => 'fyc_' + mod.key + '_' + item.page + '_' + pi.toString())
    }
    .indicator(false)
    .loop(false)
    .index(mod.page)
    .displayCount(1)
    .itemSpace(0)
    .cachedCount(1)
    .width('100%')
    .height('100%')
    .onChange((index: number) => {
      this.fyActiveModule = mi;
      this.fyActivePage = index;
      if (index >= 0 && index < mod.cards.length) {
        mod.page = index;
      }
      WpHaptic.tap();
    })
  }

  /** 官方 For You 空状态：自定义兴趣 / 查看社群 */
  @Builder
  forYouEmpty() {
    Column({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(76)
          .height(76)
          .borderRadius(38)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
        WpIcon({ iconName: 'sun', iconSize: 30, iconColor: $r('sys.color.font_tertiary') })
      }
      Text('还没有推荐内容')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
      Text('挑几个感兴趣的领域，或者先读几篇条目，这里就会按你的阅读记录推荐。')
        .fontSize(13)
        .lineHeight(20)
        .fontColor($r('sys.color.font_secondary'))
        .textAlign(TextAlign.Center)
      Row({ space: 10 }) {
        Button('自定义兴趣')
          .height(40)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .backgroundColor($r('app.color.wp_brand'))
          .fontColor($r('app.color.wp_on_brand'))
          .onClick(() => {
            WpNav.openInterests();
          })
        Button('查看社群')
          .height(40)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .fontColor($r('sys.color.font_primary'))
          .onClick(() => {
            this.setHomeMode('community');
          })
      }
      .margin({ top: 4 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ left: 32, right: 32 })
  }

  /** 整屏纵向分页的 For You 模块流 */
  @Builder
  forYouFlow() {
    if (this.recLoading) {
      Column({ space: 12 }) {
        LoadingProgress()
          .width(32)
          .height(32)
          .color($r('app.color.wp_brand'))
        Text('正在为你挑选…')
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    } else if (this.forYouModules.length === 0) {
      this.forYouEmpty()
    } else {
      Swiper() {
        ForEach(this.forYouModules, (mod: ForYouModule, mi: number) => {
          Column() {
            this.fyModule(mod, mi)
          }
          .width('100%')
          .height('100%')
        }, (mod: ForYouModule, mi: number) => 'fym_' + mi.toString() + '_' + mod.key + '_' + mod.cards.length.toString())
      }
      .vertical(true)
      .indicator(false)
      .loop(false)
      .displayCount(1)
      .cachedCount(2)
      .width('100%')
      .height('100%')
      .onChange((index: number) => {
        this.fyModuleIndex = index;
        this.fyActiveModule = index;
        const cur: ForYouModule | undefined = index >= 0 && index < this.forYouModules.length ?
          this.forYouModules[index] : undefined;
        this.fyActivePage = cur === undefined ? 0 : cur.page;
      })
    }
  }

  @Builder
  content() {
    Column({ space: 4 }) {
      this.modeSwitch()
      if (this.homeMode === 'community') {
        // 分区顺序/隐藏项由「设置 → 探索页内容」决定，默认仍是官方的排列
        ForEach(this.sections(), (key: string) => {
          if (key === 'featured') {
            Column() {
              WpSectionHeader({ title: '每日精选', subtitle: '由维基百科社群维护' })
              this.featuredCard()
            }
            .width('100%')
          } else if (key === 'news' && this.newsRows.length > 0) {
            this.newsSection()
          } else if (key === 'onthisday' && this.otdRows.length > 0) {
            this.onThisDaySection()
          } else if (key === 'picture' && this.potdThumb.length > 0) {
            this.pictureSection()
          } else if (key === 'mostread' && this.mostReadRows.length > 0) {
            this.mostReadSection()
          }
        }, (key: string) => key + '_' + this.feedRev.toString())
        this.randomEntry()
        Text('内容来自维基百科 · CC BY-SA 4.0')
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
          .textAlign(TextAlign.Center)
          .margin({ top: 18 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ bottom: this.bottomInset + 96 })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        if (this.loading) {
          Column() {
            this.skeleton()
          }
          .layoutWeight(1)
          .padding({ left: 16, right: 16, top: this.topInset + 66 })
        } else if (this.failed) {
          Column({ space: 14 }) {
            Text('◍')
              .fontSize(46)
              .fontColor($r('sys.color.font_tertiary'))
            Text('内容加载失败')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
            Text('请检查网络连接后重试')
              .fontSize(13)
              .fontColor($r('sys.color.font_secondary'))
            Button('重新加载')
              .fontSize(14)
              .height(40)
              .backgroundColor($r('app.color.wp_brand'))
              .fontColor($r('app.color.wp_on_brand'))
              .onClick(() => {
                this.load(true);
              })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          Stack() {
            // 社群页常驻在栈里，切换时滑出而不是销毁重建
            Refresh({ refreshing: $$this.refreshing }) {
              Scroll(this.mainScroller) {
                Column() {
                  // 让位：首屏内容从系统标题栏下方开始，滚动后由标题栏材质盖住
                  Column()
                    .width('100%')
                    .height(this.topInset + 58)
                  this.searchEntry()
                  this.content()
                }
                .width('100%')
                .padding({ left: 16, right: 16 })
              }
              .scrollBar(BarState.Off)
              .edgeEffect(EdgeEffect.Spring)
              .onScroll((xOffset: number, yOffset: number) => {
                // 与其他一级页统一：读真实绝对偏移，失败时才退回增量累计
                this.scrollAcc = WpScroll.readOffset(this.mainScroller, this.scrollAcc + yOffset);
                // 滚起来就把系统标题栏换成实心，否则正文会从栏下穿过叠字
                WpScroll.headSolid(this.scrollAcc > 6);
                WpScroll.observe(this.scrollAcc);
                const t: number = Math.min(1, this.scrollAcc / 84);
                if (Math.abs(t - this.headT) > 0.008) {
                  this.headT = t;
                }
              })
              .width('100%')
              .height('100%')
            }
            .width('100%')
            .height('100%')
            .translate({ x: this.pageShift })
            .zIndex(this.homeMode === 'community' ? 1 : 0)
            .hitTestBehavior(this.homeMode === 'community' ? HitTestMode.Default : HitTestMode.None)
            .gesture(
              PanGesture({ direction: PanDirection.Horizontal, distance: 12, fingers: 1 })
                .onActionStart(() => {
                  this.homeDragStart();
                })
                .onActionUpdate((event: GestureEvent) => {
                  this.homeDragUpdate(event.offsetX);
                })
                .onActionEnd((event: GestureEvent) => {
                  this.homeDragEnd(event.offsetX);
                })
                .onActionCancel(() => {
                  this.homeDragEnd(0);
                })
            )
            .onOffsetChange((value: number) => {
              this.pullT = Math.min(1, value / 72);
            })
            .onRefreshing(() => {
              this.load(false);
            })

            // 官方 For You：整屏纵向分页的模块流，不用外层 Scroll；放在社群页右侧
            Column() {
              Column()
                .width('100%')
                .height(this.topInset + 58)
              Column() {
                this.searchEntry()
                this.modeSwitch()
                Column() {
                  this.forYouFlow()
                }
                .width('100%')
                .layoutWeight(1)
                .padding({ bottom: this.bottomInset + 84 })
              }
              .width('100%')
              .layoutWeight(1)
              .padding({ left: 16, right: 16 })
            }
            .width('100%')
            .height('100%')
            .translate({ x: this.pageShift + this.pageW })
            .zIndex(this.homeMode === 'foryou' ? 1 : 0)
            .hitTestBehavior(this.homeMode === 'foryou' ? HitTestMode.Default : HitTestMode.None)
            .parallelGesture(
              PanGesture({ direction: PanDirection.Horizontal, distance: 12, fingers: 1 })
                .onActionStart(() => {
                  this.homeDragStart();
                })
                .onActionUpdate((event: GestureEvent) => {
                  this.homeDragUpdate(event.offsetX);
                })
                .onActionEnd((event: GestureEvent) => {
                  this.homeDragEnd(event.offsetX);
                })
                .onActionCancel(() => {
                  this.homeDragEnd(0);
                })
            )
          }
          .width('100%')
          .layoutWeight(1)
          .clip(true)
          .onAreaChange((_o: Area, n: Area) => {
            const w: number = Number(n.width);
            if (w > 0 && Math.abs(w - this.pageW) > 0.5) {
              this.pageW = w;
              this.pageShift = this.homeOffset(this.homeMode);
            }
          })
        }
      }
      .width('100%')
      .height('100%')
      // 下拉/刷新指示器浮在标题栏下沿：Refresh 自带的位移没有文案，不给反馈会被当成没刷
      if (!this.loading && !this.failed && (this.refreshing || this.pullT > 0.04)) {
        Column() {
          this.pullIndicator()
        }
        .margin({ top: this.topInset + 56 })
        .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.background_primary'))
  }
}
