import { WpHttp } from '../common/WpHttp';
import { WpHz } from '../common/WpHz';
import { WpStore } from './WpStore';
import {
  WpFeed,
  WpSummary,
  WpQueryEnvelope,
  WpQueryPage,
  WpSearchEnvelope,
  WpSearchHit,
  WpParseEnvelope,
  WpParsePayload,
  WpLocalizePayload,
  WpLocalizePage,
  WpConvertedTitle,
  WpLocalized,
  WpCoord,
  WpRevision,
  WpRevisionEnvelope,
  WpCompareEnvelope
} from './WpModels';

/** Template:Itn 的 parse 回包（只要 wikitext） */
interface WpItnBody {
  wikitext?: string;
}

interface WpItnWrap {
  parse?: WpItnBody;
}

/** 维基百科 API 访问层 */
export class WpApi {
  /** 正文与相关条目的内存缓存：维基会限流(429)，重复打开同一篇不该再打一次请求 */
  private static parseCache: Map<string, string> = new Map<string, string>();
  private static relatedCache: Map<string, WpQueryPage[]> = new Map<string, WpQueryPage[]>();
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

  /** 中文维基「新闻动态」模板原文：featured 流不带 news，只能从 Template:Itn 抓 */
  static async itn(lang: string): Promise<string> {
    const url: string = WpApi.baseUrl(lang) +
      '/w/api.php?action=parse&page=Template%3AItn&prop=wikitext&format=json&formatversion=2';
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return '';
    }
    try {
      const wrap: WpItnWrap = JSON.parse(raw) as WpItnWrap;
      if (wrap.parse === undefined || wrap.parse.wikitext === undefined) {
        return '';
      }
      return wrap.parse.wikitext;
    } catch (err) {
      return '';
    }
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

  /**
   * 维基词典释义：wiktionary 没有开 RESTBase（summary 端点全 404），
   * 改走 MediaWiki 的 prop=extracts，拿纯文本后剥掉章节标题，只留前几条释义。
   */
  static async define(lang: string, word: string): Promise<string | null> {
    const w: string = word.trim();
    if (w.length === 0) {
      return null;
    }
    const host: string = WpApi.overrideBase.length > 0
      ? WpApi.overrideBase + '/wiktionary-' + lang
      : 'https://' + lang + '.wiktionary.org';
    const url: string = host + '/w/api.php?action=query&format=json&formatversion=2&redirects=1' +
      '&prop=extracts&explaintext=1&variant=zh-cn&titles=' + encodeURIComponent(w);
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return null;
    }
    try {
      const env: WpQueryEnvelope = JSON.parse(raw) as WpQueryEnvelope;
      const pages: WpQueryPage[] | undefined = env.query?.pages;
      if (pages === undefined || pages.length === 0) {
        return null;
      }
      const ex: string | undefined = pages[0].extract;
      if (ex === undefined || ex.length === 0) {
        return null;
      }
      return WpApi.cleanDefinition(ex);
    } catch (err) {
      return null;
    }
  }

  /** extracts 里混着「漢語」「發音」「名詞」这类小标题：优先取词性小节下的释义行 */
  private static cleanDefinition(raw: string): string {
    const lines: string[] = raw.split('\n');
    let started: boolean = false;
    const keep: string[] = [];
    for (const line of lines) {
      const t: string = line.trim();
      if (t.length === 0) {
        continue;
      }
      if (t.startsWith('=')) {
        // 词性小节（名詞/動詞/專有名詞…）之后才是释义正文
        if (/名詞|名词|釋義|释义|動詞|动词|形容詞|形容词|副詞|副词|專有名詞|专有名词|量詞|量词|助詞|助词|感嘆詞|感叹词/.test(t)) {
          started = true;
        }
        continue;
      }
      if (!started) {
        continue;
      }
      if (t === '發音' || t === '发音' || t === '詞源' || t === '词源' || t === '近義詞' || t === '反義詞' ||
        t === '參考' || t === '参考') {
        continue;
      }
      keep.push(t);
      if (keep.length >= 3) {
        break;
      }
    }
    if (keep.length > 0) {
      return keep.join('；');
    }
    // 没有词性小节的词条（多字词/专名）退回：取前三条非标题行
    const fallback: string[] = [];
    for (const line of lines) {
      const t: string = line.trim();
      if (t.length === 0 || t.startsWith('=')) {
        continue;
      }
      fallback.push(t);
      if (fallback.length >= 3) {
        break;
      }
    }
    return fallback.join('；');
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

  private static variantCode(): string {
    return WpStore.variant === 'zh-tw' ? 'zh-tw' : 'zh-cn';
  }

  /**
   * 界面字形：按用户选择的变体把标题转成本地字形（只换字，不改页面名）。
   * 中文维基标题不做变体互换，请求一律用真名，屏幕上一律用这个结果。
   */
  static display(title: string): string {
    if (title.length === 0 || WpApi.variantCode() !== 'zh-cn') {
      return title;
    }
    return WpHz.toSimplified(title);
  }

  /**
   * 中文简繁本地化：REST feed 不认 Accept-Language，标题与摘要都保持页面原始字形。
   * 这里一次 action=query 请求拿两样东西——converttitles 的标题映射、extracts 的变体摘要，
   * 首页标题与摘要据此统一成用户选的简体或繁體。非中文语言直接返回空数组。
   */
  static async localize(lang: string, titles: string[]): Promise<WpLocalized[]> {
    const out: WpLocalized[] = [];
    if (lang !== 'zh' || titles.length === 0) {
      return out;
    }
    const keys: string[] = titles.slice(0, 40);
    const joined: string = keys.map((t: string) => WpApi.enc(t)).join('|');
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=query&format=json&formatversion=2' +
      '&titles=' + joined + '&converttitles=1&redirects=1' +
      '&prop=extracts&exintro=1&explaintext=1&exchars=700&variant=' + WpApi.variantCode();
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return out;
    }
    try {
      const payload: WpLocalizePayload = JSON.parse(raw) as WpLocalizePayload;
      const pages: WpLocalizePage[] | undefined = payload.query.pages;
      if (pages === undefined) {
        return out;
      }
      const conv: WpConvertedTitle[] | undefined = payload.query.converted;
      for (let i = 0; i < pages.length; i++) {
        const page: WpLocalizePage = pages[i];
        const extract: string = page.extract === undefined ? '' : page.extract;
        let to: string = page.title;
        if (conv !== undefined) {
          for (let c = 0; c < conv.length; c++) {
            if (conv[c].from === page.title) {
              to = conv[c].to;
              break;
            }
          }
        }
        // 批量请求下 converted 常为空。注意：绝不能拿摘要首句反推标题——
        // 摘要首句往往是释义（如「红毛城古迹区（台罗：…）」），推出来的不是页面名，
        // 用它去请求内容会直接 missing。这里只做字形转换，页面真名保持 page.title 不变。
        if (to === page.title && extract.length > 0) {
          to = WpApi.display(page.title);
        }
        const item: WpLocalized = {
          from: page.title,
          to: to,
          extract: extract
        };
        out.push(item);
      }
    } catch (err) {
      return out;
    }
    return out;
  }

  /**
   * 单标题转换：多标题批量请求时 converted 恒为空，拿不到可靠标题，
   * 推荐列表条数少（≤5），逐条问一次反而更准。
   */
  static async convertTitle(lang: string, title: string): Promise<string> {
    if (lang !== 'zh' || title.length === 0) {
      return title;
    }
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=query&format=json&formatversion=2' +
      '&titles=' + WpApi.enc(title) + '&converttitles=1&redirects=1&variant=' + WpApi.variantCode();
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return title;
    }
    try {
      const payload: WpLocalizePayload = JSON.parse(raw) as WpLocalizePayload;
      const pages: WpLocalizePage[] | undefined = payload.query.pages;
      const realTitle: string = (pages !== undefined && pages.length > 0) ? pages[0].title : title;
      const conv: WpConvertedTitle[] | undefined = payload.query.converted;
      if (conv !== undefined) {
        for (let c = 0; c < conv.length; c++) {
          if (conv[c].from === title || conv[c].from === realTitle) {
            return conv[c].to;
          }
        }
      }
      if (realTitle.length > 0) {
        return realTitle;
      }
    } catch (err) {
      return title;
    }
    return title;
  }

  /** 条目正文与目录 */
  static async parse(lang: string, title: string): Promise<WpParsePayload | null> {
    const key: string = lang + '|' + title;
    const hit: string | undefined = WpApi.parseCache.get(key);
    if (hit !== undefined) {
      try {
        const cached: WpParseEnvelope = JSON.parse(hit) as WpParseEnvelope;
        if (cached.parse !== undefined) {
          return cached.parse;
        }
      } catch (err) {
        WpApi.parseCache.delete(key);
      }
    }
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=parse&format=json&formatversion=2' +
      '&page=' + encodeURIComponent(title) + '&prop=text|sections|displaytitle|langlinks' +
      '&redirects=1&disableeditsection=1&disablelimitreport=1&disabletoc=1' + WpApi.variant(lang);
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return null;
    }
    try {
      const env: WpParseEnvelope = JSON.parse(raw) as WpParseEnvelope;
      if (env.parse === undefined) {
        return null;
      }
      // 正文很占内存：只留最近 8 篇，够覆盖「返回再进」这种连续阅读
      if (WpApi.parseCache.size >= 8) {
        const oldest: string | undefined = WpApi.parseCache.keys().next().value;
        if (oldest !== undefined) {
          WpApi.parseCache.delete(oldest);
        }
      }
      WpApi.parseCache.set(key, raw);
      return env.parse;
    } catch (err) {
      return null;
    }
  }

  /** 相关条目：REST related 已废弃(403)，改用全文检索按相似度取邻接条目 */
  static async related(lang: string, title: string, limit: number, offset: number = 0): Promise<WpQueryPage[]> {
    const cacheKey: string = lang + '|' + title + '|' + limit.toString() + '|' + offset.toString();
    const cached: WpQueryPage[] | undefined = WpApi.relatedCache.get(cacheKey);
    if (cached !== undefined) {
      return cached;
    }
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=query&format=json&formatversion=2' +
      '&generator=search&gsrsearch=' + encodeURIComponent('morelike:' + title) +
      '&gsrlimit=' + Math.max(1, Math.min(50, limit)).toString() + '&gsrnamespace=0' +
      (offset > 0 ? '&gsroffset=' + offset.toString() : '') +
      '&prop=pageimages|description&piprop=thumbnail&pithumbsize=200&pilimit=' + Math.max(1, Math.min(50, limit)).toString();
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
      const sorted: WpQueryPage[] = pages.slice(0);
      sorted.sort((a: WpQueryPage, b: WpQueryPage): number => (a.index ?? 0) - (b.index ?? 0));
      const out: WpQueryPage[] = [];
      for (let i = 0; i < sorted.length; i++) {
        if (sorted[i].title !== title) {
          out.push(sorted[i]);
        }
      }
      if (WpApi.relatedCache.size >= 24) {
        const oldest: string | undefined = WpApi.relatedCache.keys().next().value;
        if (oldest !== undefined) {
          WpApi.relatedCache.delete(oldest);
        }
      }
      WpApi.relatedCache.set(cacheKey, out);
      return out;
    } catch (err) {
      return [];
    }
  }

  /** 修订历史：取最近 limit 条，新的在前（官方 iOS 的 Article History 同一份数据） */
  static async revisions(lang: string, title: string, limit: number): Promise<WpRevision[]> {
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=query&format=json&formatversion=2' +
      '&titles=' + encodeURIComponent(title) + '&redirects=1' +
      '&prop=revisions&rvprop=ids|timestamp|user|comment|size|flags' +
      '&rvlimit=' + limit.toString() + '&rvdir=older';
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return [];
    }
    try {
      const env: WpRevisionEnvelope = JSON.parse(raw) as WpRevisionEnvelope;
      const pages = env.query?.pages;
      if (pages === undefined || pages.length === 0) {
        return [];
      }
      return pages[0].revisions ?? [];
    } catch (err) {
      return [];
    }
  }

  /** 按 revid 取单条修订（差异页需要作者与父版本做感谢/撤销/回退） */
  static async revision(lang: string, revid: number): Promise<WpRevision | null> {
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=query&format=json&formatversion=2' +
      '&prop=revisions&revids=' + revid.toString() +
      '&rvprop=ids|timestamp|user|comment|size|flags';
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return null;
    }
    try {
      const env: WpRevisionEnvelope = JSON.parse(raw) as WpRevisionEnvelope;
      const pages = env.query?.pages;
      if (pages === undefined || pages.length === 0) {
        return null;
      }
      const revs: WpRevision[] = pages[0].revisions ?? [];
      return revs.length > 0 ? revs[0] : null;
    } catch (err) {
      return null;
    }
  }

  /** 两版对比：服务端直接给 diff 片段，行内带 <ins>/<del>，前端只包一层样式 */
  static async compare(lang: string, fromRev: number, toRev: number): Promise<string> {
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=compare&format=json&formatversion=2' +
      '&difftype=inline' +
      '&fromrev=' + fromRev.toString() + '&torev=' + toRev.toString();
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return '';
    }
    try {
      const env: WpCompareEnvelope = JSON.parse(raw) as WpCompareEnvelope;
      return env.compare?.body ?? '';
    } catch (err) {
      return '';
    }
  }

  /** 清除 HTML 标签，得到纯文本片段 */
  static stripHtml(html: string): string {
    return html.replace(/<[^>]*>/g, '').replace(/\s+/g, ' ').trim();
  }

  /**
   * 建议编辑（A2）：官方那套 Suggested Edits 是服务端下发的结构化任务，
   * 这里用「随机抽一批条目 + 本地判据」生成同类轻量任务：太短 → 扩写，没图 → 补图，摘要缺 → 补首段。
   */
  static async suggestedTasks(lang: string, limit: number): Promise<WpSuggestItem[]> {
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=query&format=json&formatversion=2' +
      '&generator=random&grnnamespace=0&grnlimit=' + limit.toString() +
      '&prop=info|pageimages|extracts&inprop=url&exintro=1&explaintext=1&exchars=320&exlimit=max' +
      '&piprop=thumbnail&pithumbsize=240&pilimit=' + limit.toString();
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
      const out: WpSuggestItem[] = [];
      for (let i = 0; i < pages.length; i++) {
        const p: WpQueryPage = pages[i];
        const bytes: number = p.length === undefined ? 0 : p.length;
        const imgs: number = p.thumbnail === undefined ? 0 : 1;
        const extract: string = p.extract === undefined ? '' : p.extract.trim();
        let kind: string = '';
        let hint: string = '';
        if (bytes > 0 && bytes < 2500) {
          kind = 'expand';
          hint = '正文只有 ' + bytes.toString() + ' 字节，找一两份来源补上背景与影响';
        } else if (imgs === 0) {
          kind = 'image';
          hint = '还没有配图，可以加一张自由版权的图并写清说明';
        } else if (extract.length < 80) {
          kind = 'lead';
          hint = '开场没有交代清楚，用一句话说明「是什么、为什么重要」';
        } else {
          kind = 'link';
          hint = '看看正文里有没有该链到别的条目的关键词';
        }
        out.push(new WpSuggestItem(p.title, kind, hint, bytes, extract,
          p.thumbnail === undefined ? '' : p.thumbnail.source));
      }
      return out;
    } catch (err) {
      return [];
    }
  }

  /**
   * 附近条目：list=geosearch 按经纬度找周边条目，返回距离（米）。
   * 同时取缩略图与一句话描述，列表观感与搜索/相关条目一致。
   */
  /** 两点间大圆距离（米），用于 geosearch 没给 dist 时补齐 */
  static distanceMeters(lat1: number, lon1: number, lat2: number, lon2: number): number {
    const rad: number = Math.PI / 180;
    const dLat: number = (lat2 - lat1) * rad;
    const dLon: number = (lon2 - lon1) * rad;
    const h: number = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
      Math.cos(lat1 * rad) * Math.cos(lat2 * rad) * Math.sin(dLon / 2) * Math.sin(dLon / 2);
    return 2 * 6371000 * Math.asin(Math.sqrt(h));
  }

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
        let itemLat: number = 0;
        let itemLon: number = 0;
        const coords: WpCoord[] | undefined = p.coordinates;
        if (coords !== undefined && coords.length > 0) {
          itemLat = coords[0].lat;
          itemLon = coords[0].lon;
        }
        // geosearch 的 dist 在部分站点不返回，退回用坐标自己算
        let dist: number = p.dist === undefined ? 0 : p.dist;
        if (dist === 0 && itemLat !== 0 && itemLon !== 0) {
          dist = WpApi.distanceMeters(itemLat, itemLon, lat, lon);
        }
        out.push(new WpGeoItem(p.title, p.thumbnail === undefined ? '' : p.thumbnail.source,
          p.description === undefined ? '' : p.description, dist, itemLat, itemLon));
      }
      out.sort((a: WpGeoItem, b: WpGeoItem): number => a.dist - b.dist);
      return out;
    } catch (err) {
      return [];
    }
  }

  /** 任意语言的条目首段摘要（推荐卡大字导语用） */
  static async extracts(lang: string, titles: string[]): Promise<WpLocalized[]> {
    const out: WpLocalized[] = [];
    if (titles.length === 0) {
      return out;
    }
    const keys: string[] = titles.slice(0, 20);
    const joined: string = keys.map((t: string) => WpApi.enc(t)).join('|');
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=query&format=json&formatversion=2' +
      '&titles=' + joined + '&redirects=1&prop=extracts&exintro=1&explaintext=1&exchars=700';
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return out;
    }
    try {
      const payload: WpLocalizePayload = JSON.parse(raw) as WpLocalizePayload;
      const pages: WpLocalizePage[] | undefined = payload.query.pages;
      if (pages === undefined) {
        return out;
      }
      for (let i = 0; i < pages.length; i++) {
        const page: WpLocalizePage = pages[i];
        out.push({ from: page.title, to: page.title, extract: page.extract === undefined ? '' : page.extract });
      }
    } catch (err) {
      return out;
    }
    return out;
  }

  /** 批量取条目的 wikitext 字节数（已保存列表行显示大小用） */
  static async pageLengths(lang: string, titles: string[]): Promise<Map<string, number>> {
    const map: Map<string, number> = new Map<string, number>();
    if (titles.length === 0) {
      return map;
    }
    // 每次最多 20 个标题
    for (let start = 0; start < titles.length; start += 20) {
      const chunk: string[] = titles.slice(start, start + 20);
      const joined: string = chunk.map((t: string) => WpApi.enc(t)).join('|');
      const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=query&format=json&formatversion=2' +
        '&titles=' + joined + '&prop=info';
      const raw: string = await WpHttp.getText(url);
      if (raw.length === 0) {
        continue;
      }
      try {
        const env: WpQueryEnvelope = JSON.parse(raw) as WpQueryEnvelope;
        const pages: WpQueryPage[] | undefined = env.query?.pages;
        if (pages === undefined) {
          continue;
        }
        for (let i = 0; i < pages.length; i++) {
          const p: WpQueryPage = pages[i];
          if (p.title !== undefined && p.length !== undefined) {
            map.set(p.title, p.length);
          }
        }
      } catch (err) {
      }
    }
    return map;
  }

  /** 条目所属的第一个非隐藏分类（去命名空间前缀）；活动页「本月热门分类」用 */
  static async firstCategory(lang: string, title: string): Promise<string> {
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=query&format=json&formatversion=2' +
      '&prop=categories&clshow=!hidden&cllimit=8&titles=' + encodeURIComponent(title);
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return '';
    }
    try {
      const re: RegExp = new RegExp('"title"\\s*:\\s*"(?:Category|分类|分類):([^"]+)"');
      const m: RegExpMatchArray | null = raw.match(re);
      return m !== null && m.length > 1 ? m[1] : '';
    } catch (err) {
      return '';
    }
  }
}

/** 建议编辑任务卡 */
export class WpSuggestItem {
  title: string = '';
  /** expand / image / lead / link */
  kind: string = '';
  hint: string = '';
  bytes: number = 0;
  extract: string = '';
  thumb: string = '';

  constructor(title: string, kind: string, hint: string, bytes: number, extract: string, thumb: string) {
    this.title = title;
    this.kind = kind;
    this.hint = hint;
    this.bytes = bytes;
    this.extract = extract;
    this.thumb = thumb;
  }

  kindLabel(): string {
    if (this.kind === 'expand') {
      return '扩写';
    }
    if (this.kind === 'image') {
      return '补图';
    }
    if (this.kind === 'lead') {
      return '补首段';
    }
    return '加链接';
  }
}

/** 附近条目：距离单位为米，由 geosearch 直接给出 */
export class WpGeoItem {
  title: string = '';
  thumb: string = '';
  desc: string = '';
  dist: number = 0;
  /** 条目坐标；没有坐标的条目在列表里仍可见，但不参与地图打点 */
  lat: number = 0;
  lon: number = 0;

  constructor(title: string, thumb: string, desc: string, dist: number, lat: number = 0, lon: number = 0) {
    this.title = title;
    this.thumb = thumb;
    this.desc = desc;
    this.dist = dist;
    this.lat = lat;
    this.lon = lon;
  }
}
