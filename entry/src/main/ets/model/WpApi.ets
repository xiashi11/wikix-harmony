import { WpHttp } from '../common/WpHttp';
import { WpStore } from './WpStore';
import {
  WpFeed,
  WpSummary,
  WpQueryEnvelope,
  WpQueryPage,
  WpSearchEnvelope,
  WpSearchHit,
  WpParseEnvelope,
  WpParsePayload
} from './WpModels';

/** 维基百科 API 访问层 */
export class WpApi {
  /** 自定义服务端点（企业镜像 / 受限网络下的反向代理），为空时直连官方域名 */
  static overrideBase: string = '';

  static baseUrl(lang: string): string {
    if (WpApi.overrideBase.length > 0) {
      return WpApi.overrideBase + '/' + lang;
    }
    return 'https://' + lang + '.wikipedia.org';
  }

  /** 图片地址改写：启用自定义端点时统一走镜像 */
  static imageUrl(url: string): string {
    if (url.length === 0 || WpApi.overrideBase.length === 0) {
      return url;
    }
    if (url.startsWith(WpApi.overrideBase)) {
      return url;
    }
    if (url.startsWith('https://')) {
      return WpApi.overrideBase + '/img/' + url.substring(8);
    }
    if (url.startsWith('http://')) {
      return WpApi.overrideBase + '/img/' + url.substring(7);
    }
    return url;
  }

  private static enc(text: string): string {
    return encodeURIComponent(text.replace(/ /g, '_'));
  }

  private static summarizeError(raw: string): string {
    return raw.length > 160 ? raw.substring(0, 160) : raw;
  }

  /** 每日推荐流（特色条目 / 每日图片 / 新闻 / 历史上的今天 / 最多阅读） */
  static async feed(lang: string, date: Date): Promise<WpFeed | null> {
    const month: string = (date.getMonth() + 1).toString().padStart(2, '0');
    const day: string = date.getDate().toString().padStart(2, '0');
    const url: string = WpApi.baseUrl(lang) + '/api/rest_v1/feed/featured/' +
      date.getFullYear().toString() + '/' + month + '/' + day;
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return null;
    }
    try {
      return JSON.parse(raw) as WpFeed;
    } catch (err) {
      return null;
    }
  }

  /** 随机条目摘要 */
  static async randomSummary(lang: string): Promise<WpSummary | null> {
    const url: string = WpApi.baseUrl(lang) + '/api/rest_v1/page/random/summary';
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return null;
    }
    try {
      return JSON.parse(raw) as WpSummary;
    } catch (err) {
      return null;
    }
  }

  /** 单条目摘要 */
  static async summary(lang: string, title: string): Promise<WpSummary | null> {
    const url: string = WpApi.baseUrl(lang) + '/api/rest_v1/page/summary/' + WpApi.enc(title);
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return null;
    }
    try {
      return JSON.parse(raw) as WpSummary;
    } catch (err) {
      return null;
    }
  }

  /** 全文搜索（带缩略图与一句话描述） */
  static async search(lang: string, query: string, limit: number): Promise<WpQueryPage[]> {
    if (query.trim().length === 0) {
      return [];
    }
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=query&format=json&formatversion=2' +
      '&generator=search&gsrsearch=' + encodeURIComponent(query) + '&gsrlimit=' + limit.toString() +
      '&prop=pageimages|description&piprop=thumbnail&pithumbsize=240&pilimit=' + limit.toString();
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return [];
    }
    try {
      const env: WpQueryEnvelope = JSON.parse(raw) as WpQueryEnvelope;
      const pages: WpQueryPage[] | undefined = env.query?.pages;
      return pages === undefined ? [] : pages;
    } catch (err) {
      return [];
    }
  }

  /** 搜索关键字联想 */
  static async suggest(lang: string, query: string): Promise<WpQueryPage[]> {
    if (query.trim().length === 0) {
      return [];
    }
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=query&format=json&formatversion=2' +
      '&generator=prefixsearch&gpssearch=' + encodeURIComponent(query) + '&gpslimit=8' +
      '&prop=pageimages|description&piprop=thumbnail&pithumbsize=120&pilimit=8';
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return [];
    }
    try {
      const env: WpQueryEnvelope = JSON.parse(raw) as WpQueryEnvelope;
      const pages: WpQueryPage[] | undefined = env.query?.pages;
      return pages === undefined ? [] : pages;
    } catch (err) {
      return [];
    }
  }

  /** 搜索命中（用于“共 N 条”计数与纯文本片段） */
  static async searchHits(lang: string, query: string, limit: number, offset: number): Promise<WpSearchHit[]> {
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=query&format=json&formatversion=2' +
      '&list=search&srsearch=' + encodeURIComponent(query) + '&srlimit=' + limit.toString() +
      '&sroffset=' + offset.toString() + '&srprop=snippet';
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return [];
    }
    try {
      const env: WpSearchEnvelope = JSON.parse(raw) as WpSearchEnvelope;
      const hits: WpSearchHit[] | undefined = env.query?.search;
      return hits === undefined ? [] : hits;
    } catch (err) {
      return [];
    }
  }

  /** 中文简繁变体：跟随用户选择，避免正文与界面简繁混排 */
  private static variant(lang: string): string {
    if (lang === 'zh') {
      if (WpStore.variant === 'zh-tw') {
        return '&variant=zh-tw';
      }
      return '&variant=zh-cn';
    }
    return '';
  }

  /** 条目正文与目录 */
  static async parse(lang: string, title: string): Promise<WpParsePayload | null> {
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=parse&format=json&formatversion=2' +
      '&page=' + encodeURIComponent(title) + '&prop=text|sections|displaytitle|langlinks' +
      '&redirects=1&disableeditsection=1&disablelimitreport=1&disabletoc=1' + WpApi.variant(lang);
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return null;
    }
    try {
      const env: WpParseEnvelope = JSON.parse(raw) as WpParseEnvelope;
      return env.parse === undefined ? null : env.parse;
    } catch (err) {
      return null;
    }
  }

  /** 相关条目：REST related 已废弃(403)，改用全文检索按相似度取邻接条目 */
  static async related(lang: string, title: string, limit: number): Promise<WpQueryPage[]> {
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=query&format=json&formatversion=2' +
      '&generator=search&gsrsearch=' + encodeURIComponent('morelike:' + title) +
      '&gsrlimit=' + (limit + 1).toString() + '&gsrnamespace=0' +
      '&prop=pageimages|description&piprop=thumbnail&pithumbsize=200&pilimit=' + (limit + 1).toString();
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return [];
    }
    try {
      const env: WpQueryEnvelope = JSON.parse(raw) as WpQueryEnvelope;
      const pages: WpQueryPage[] | undefined = env.query?.pages;
      if (pages === undefined) {
        return [];
      }
      const out: WpQueryPage[] = [];
      for (let i = 0; i < pages.length; i++) {
        if (pages[i].title !== title) {
          out.push(pages[i]);
        }
      }
      return out;
    } catch (err) {
      return [];
    }
  }

  /** 清除 HTML 标签，得到纯文本片段 */
  static stripHtml(html: string): string {
    return html.replace(/<[^>]*>/g, '').replace(/\s+/g, ' ').trim();
  }

  /**
   * 附近条目：list=geosearch 按经纬度找周边条目，返回距离（米）。
   * 同时取缩略图与一句话描述，列表观感与搜索/相关条目一致。
   */
  static async nearby(lang: string, lat: number, lon: number, radius: number, limit: number): Promise<WpGeoItem[]> {
    const coord: string = lat.toFixed(5) + '%7C' + lon.toFixed(5);
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=query&format=json&formatversion=2' +
      '&generator=geosearch&ggscoord=' + coord + '&ggsradius=' + radius.toString() +
      '&ggslimit=' + limit.toString() + '&ggsnamespace=0' +
      '&prop=pageimages|description|coordinates&piprop=thumbnail&pithumbsize=240&pilimit=' + limit.toString();
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return [];
    }
    try {
      const env: WpQueryEnvelope = JSON.parse(raw) as WpQueryEnvelope;
      const pages: WpQueryPage[] | undefined = env.query?.pages;
      if (pages === undefined) {
        return [];
      }
      const out: WpGeoItem[] = [];
      for (let i = 0; i < pages.length; i++) {
        const p: WpQueryPage = pages[i];
        out.push(new WpGeoItem(p.title, p.thumbnail === undefined ? '' : p.thumbnail.source,
          p.description === undefined ? '' : p.description, p.dist === undefined ? 0 : p.dist));
      }
      out.sort((a: WpGeoItem, b: WpGeoItem): number => a.dist - b.dist);
      return out;
    } catch (err) {
      return [];
    }
  }
}

/** 附近条目：距离单位为米，由 geosearch 直接给出 */
export class WpGeoItem {
  title: string = '';
  thumb: string = '';
  desc: string = '';
  dist: number = 0;

  constructor(title: string, thumb: string, desc: string, dist: number) {
    this.title = title;
    this.thumb = thumb;
    this.desc = desc;
    this.dist = dist;
  }
}
