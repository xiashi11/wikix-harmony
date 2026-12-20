/**
 * 维基百科数据模型：与 MediaWiki REST / Action API 返回结构一一对应。
 */

export interface WpThumb {
  source: string;
  width?: number;
  height?: number;
}

export interface WpUrlSet {
  page?: string;
  edit?: string;
  revisions?: string;
}

export interface WpContentUrls {
  desktop?: WpUrlSet;
  mobile?: WpUrlSet;
}

/** /page/summary 与 feed 中通用的条目摘要 */
export interface WpSummary {
  type?: string;
  title: string;
  displaytitle?: string;
  normalizedtitle?: string;
  description?: string;
  extract?: string;
  extract_html?: string;
  thumbnail?: WpThumb;
  originalimage?: WpThumb;
  lang?: string;
  dir?: string;
  timestamp?: string;
  content_urls?: WpContentUrls;
}

export interface WpNewsStory {
  title: string;
  extract?: string;
  thumbnail?: WpThumb;
}

export interface WpNewsItem {
  story?: WpNewsStory;
  links?: WpSummary[];
}

export interface WpOnThisDayItem {
  year?: number;
  text?: string;
  pages?: WpSummary[];
}

/** action=query&converttitles 的标题转换对：从原文到选定变体 */
export interface WpConvertedTitle {
  from: string;
  to: string;
}

/** 本地化请求的页面条目：title 为原文，extract 已按变体转换 */
export interface WpLocalizePage {
  title: string;
  extract?: string;
}

export interface WpLocalizeQuery {
  converted?: WpConvertedTitle[];
  pages?: WpLocalizePage[];
}

export interface WpLocalizePayload {
  query: WpLocalizeQuery;
}

/** 一条已本地化的结果：原文标题 → 变体标题 + 变体摘要 */
export interface WpLocalized {
  from: string;
  to: string;
  extract: string;
}

export interface WpFeedImageDesc {
  text?: string;
  lang?: string;
}

export interface WpFeedImage {
  title: string;
  thumbnail?: WpThumb;
  image?: WpThumb;
  description?: WpFeedImageDesc;
}

export interface WpMostReadArticle {
  title: string;
  displaytitle?: string;
  normalizedtitle?: string;
  description?: string;
  extract?: string;
  views?: number;
  rank?: number;
  thumbnail?: WpThumb;
}

export interface WpMostRead {
  articles?: WpMostReadArticle[];
  date?: string;
}

export interface WpFeed {
  tfa?: WpSummary;
  image?: WpFeedImage;
  news?: WpNewsItem[];
  onthisday?: WpOnThisDayItem[];
  mostread?: WpMostRead;
}

/** action=query 返回的页面条目 */
export interface WpQueryPage {
  pageid?: number;
  ns?: number;
  title: string;
  description?: string;
  thumbnail?: WpThumb;
  extract?: string;
  /** generator=search 返回的排序序号 */
  index?: number;
  /** geosearch 生成器附带：与请求坐标的距离（米） */
  dist?: number;
  /** prop=info 的字节数（建议编辑判据用） */
  length?: number;
  /** title 被换成简体显示字形后，这里保留页面真名（请求内容必须用它） */
  page?: string;
  /** prop=coordinates 返回的条目坐标（地图视图打点用） */
  coordinates?: WpCoord[];
}

export interface WpCoord {
  lat: number;
  lon: number;
  primary?: string;
}

/** prop=revisions 的单条修订（版本历史用） */
export interface WpRevision {
  revid: number;
  parentid?: number;
  user?: string;
  timestamp?: string;
  comment?: string;
  size?: number;
  /** 小编辑：formatversion=2 下是布尔 true，不是小编辑时字段不出现 */
  minor?: boolean;
  anon?: boolean;
  /** 机器人编辑：rvprop=flags 返回 bot=true */
  bot?: boolean;
}

export interface WpRevisionPage {
  pageid?: number;
  title: string;
  revisions?: WpRevision[];
}

export interface WpRevisionPayload {
  pages?: WpRevisionPage[];
}

export interface WpRevisionEnvelope {
  query?: WpRevisionPayload;
  error?: WpApiError;
}

/** action=compare 的返回：body 是一段现成的 diff HTML */
export interface WpCompareBody {
  body?: string;
}

export interface WpCompareEnvelope {
  compare?: WpCompareBody;
  error?: WpApiError;
}

export interface WpQueryPayload {
  pages?: WpQueryPage[];
}

export interface WpQueryEnvelope {
  query?: WpQueryPayload;
  error?: WpApiError;
}

export interface WpSearchHit {
  pageid?: number;
  title: string;
  snippet?: string;
  size?: number;
  wordcount?: number;
  timestamp?: string;
}

export interface WpSearchInfo {
  totalhits?: number;
  suggestion?: string;
}

export interface WpSearchPayload {
  search?: WpSearchHit[];
  searchinfo?: WpSearchInfo;
}

export interface WpSearchEnvelope {
  query?: WpSearchPayload;
  error?: WpApiError;
}

export interface WpParseSection {
  toclevel: number;
  level?: string;
  line: string;
  number?: string;
  index: string;
  anchor?: string;
  byteoffset?: number;
}

export interface WpParsePayload {
  title: string;
  pageid?: number;
  text?: string;
  sections?: WpParseSection[];
  displaytitle?: string;
  langlinks?: WpLangLink[];
}

export interface WpLangLink {
  lang: string;
  langname?: string;
  autonym?: string;
  title: string;
}

export interface WpParseEnvelope {
  parse?: WpParsePayload;
  error?: WpApiError;
}

export interface WpApiError {
  code?: string;
  info?: string;
}

/** 应用内跳转参数 */
export class WpArticleParam {
  title: string;
  lang: string;
  description: string;
  thumb: string;

  constructor(title: string, lang: string, description: string, thumb: string) {
    this.title = title;
    this.lang = lang;
    this.description = description;
    this.thumb = thumb;
  }
}

/** 已保存条目（持久化结构） */
export interface WpSavedEntry {
  title: string;
  lang: string;
  description: string;
  thumb: string;
  savedAt: number;
  offlinePath: string;
}

/** 阅读列表（持久化结构） */
export interface WpSavedList {
  id: string;
  name: string;
  createdAt: number;
  entries: WpSavedEntry[];
}

/** 推荐阅读列表（Discover）的持久化状态：条目与生成时间、是否有新内容、过期池 */
export interface WpRecState {
  items: WpSavedEntry[];
  generatedAt: number;
  isNew: boolean;
  expired?: WpSavedEntry[];
}

/** 官方 Discover 按来源条目持久化的搜索偏移量 */
export interface WpRecOffset {
  title: string;
  offset: number;
}

/** 阅读列表字节数缓存项 */
export interface WpPageSize {
  k: string;
  v: number;
}

/** 账号同步回来的一条：只要标题和语言，其余字段入库时补空 */
export class WpSyncRow {
  title: string = '';
  lang: string = 'zh';

  constructor(title: string, lang: string) {
    this.title = title;
    this.lang = lang;
  }
}

/** 浏览历史（持久化结构） */
export interface WpHistoryEntry {
  title: string;
  lang: string;
  description: string;
  thumb: string;
  viewedAt: number;
  /** 正文纯文字字符数（旧数据没有，按 0 处理） */
  chars?: number;
  /** 累计停留秒数（旧数据没有，按 0 处理） */
  seconds?: number;
}

/** 兴趣领域：首启勾选后用作「推荐给你」的种子 */
export interface WpInterest {
  id: string;
  label: string;
  /** 该领域的经典条目（简体标题），推荐取 related 时当种子 */
  seeds: string[];
}

/** 一次阅读事件（阅读洞察的数据源；历史页用的是去重后的 WpHistoryEntry） */
export interface WpReadLogEntry {
  title: string;
  lang: string;
  ts: number;
  seconds: number;
  chars: number;
}

/** 浏览器式标签页（打开中的条目，可关闭，重启后保留） */
export interface WpTabEntry {
  title: string;
  lang: string;
  description: string;
  thumb: string;
  openedAt: number;
  /** 上次离开时的正文滚动位置，切回标签时接着看 */
  scrollTop?: number;
}

/** 语言定义 */
export class WpLanguage {
  code: string;
  autonym: string;
  name: string;

  constructor(code: string, autonym: string, name: string) {
    this.code = code;
    this.autonym = autonym;
    this.name = name;
  }
}

/** 搜索结果列表项（UI 用统一结构） */
export class WpListRow {
  title: string = '';
  description: string = '';
  thumb: string = '';
  subtitle: string = '';
}
