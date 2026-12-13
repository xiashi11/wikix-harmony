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
  /** geosearch 生成器附带：与请求坐标的距离（米） */
  dist?: number;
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

/** 浏览历史（持久化结构） */
export interface WpHistoryEntry {
  title: string;
  lang: string;
  description: string;
  thumb: string;
  viewedAt: number;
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
