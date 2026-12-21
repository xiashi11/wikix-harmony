import { WpApi } from './WpApi';
import { WpAuth } from '../common/WpAuth';
import { WpHttp } from '../common/WpHttp';
import { WpStore } from './WpStore';
import { WpParsePayload, WpParseSection, WpSyncRow } from './WpModels';
import { hilog } from '@kit.PerformanceAnalysisKit';

/** 监视列表项 */
export class WpWatchItem {
  title: string = '';
  /** 该条目是否在本地阅读列表里（仅用于列表页展示，不参与判定） */
  saved: boolean = false;

  constructor(title: string) {
    this.title = title;
  }
}

/** 监视列表拉取结果：空列表和拉取失败要分开，别都显示「空」 */
export class WpWatchResult {
  items: WpWatchItem[] = [];
  error: string = '';
}

/** 编辑前读到的原文、版本号、编辑提示与权限：保存时带 baserevid 才能发现编辑冲突 */
export class WpEditSource {
  text: string = '';
  revid: number = 0;
  error: string = '';
  editNotices: string[] = [];
  canMinor: boolean = false;
  watchDefault: boolean = false;
  editingAllowed: boolean = true;
  blockedReason: string = '';
}

/** 一次编辑提交的附加选项 */
export class WpEditSaveOpts {
  minor: boolean = false;
  watchPage: boolean = false;
  baseRevid: number = 0;
  tags: string = '';
  captchaId: string = '';
  captchaWord: string = '';
}

/** 编辑提交结果：成功 / 错误 / 需要验证码 */
export class WpEditResult {
  success: boolean = false;
  error: string = '';
  captchaType: string = '';
  captchaId: string = '';
  captchaKey: string = '';
  captchaUrl: string = '';
}

interface EditRevSlot { content?: string | null; }
interface EditRevSlots { main?: EditRevSlot | null; }
interface EditRevision { revid?: number | null; slots?: EditRevSlots | null; }
interface EditActionItem { code?: string | null; text?: string | null; }
interface EditPageInfo {
  title?: string | null;
  revid?: number | null;
  revisions?: EditRevision[] | null;
  watched?: boolean | null;
  actions?: Record<string, EditActionItem[]> | null;
  editintro?: Record<string, string> | null;
}
interface EditUserInfo {
  rights?: string[] | null;
  options?: Record<string, boolean | string> | null;
}
interface EditQueryInfo {
  pages?: EditPageInfo[] | null;
  userinfo?: EditUserInfo | null;
}
interface EditApiError {
  code?: string | null;
  info?: string | null;
}

interface EditQueryEnvelope {
  query?: EditQueryInfo | null;
  error?: EditApiError | null;
}
interface EditCaptchaInfo {
  type?: string | null;
  id?: string | null;
  key?: string | null;
  url?: string | null;
  error?: string | null;
}
interface EditBodyInfo {
  result?: string | null;
  code?: string | null;
  info?: string | null;
  warning?: string | null;
  spamblacklist?: string | null;
  captcha?: EditCaptchaInfo | null;
}
interface EditErrorInfo {
  code?: string | null;
  info?: string | null;
  captcha?: EditCaptchaInfo | null;
}
interface EditResultEnvelope {
  edit?: EditBodyInfo | null;
  error?: EditErrorInfo | null;
}

/** 模板搜索项 */
export class WpTemplateItem {
  title: string = '';
  snippet: string = '';
}

/** TemplateData 里的一个参数 */
export class WpTemplateParam {
  name: string = '';
  label: string = '';
  desc: string = '';
  hint: string = '';
  required: boolean = false;
  suggested: boolean = false;
}

/** 一个模板的 TemplateData 摘要 */
export class WpTemplateData {
  title: string = '';
  desc: string = '';
  params: WpTemplateParam[] = [];
}

/** Commons 图片搜索结果 */
export class WpMediaItem {
  title: string = '';
  thumb: string = '';
  url: string = '';
}

interface TemplateSearchItem { title?: string | null; snippet?: string | null; }
interface TemplateSearchQuery { search?: TemplateSearchItem[] | null; }
interface TemplateSearchEnvelope { query?: TemplateSearchQuery | null; }
interface TdParamInfo {
  label?: string | null;
  description?: string | null;
  required?: boolean | null;
  suggested?: boolean | null;
  deprecated?: boolean | null;
  suggestedvalues?: string[] | null;
}
interface TdPageInfo {
  title?: string | null;
  description?: string | null;
  params?: Record<string, TdParamInfo> | null;
}
interface TdEnvelope { pages?: Record<string, TdPageInfo> | null; }
interface MediaImageInfo { thumburl?: string | null; url?: string | null; }
interface MediaPageInfo { title?: string | null; imageinfo?: MediaImageInfo[] | null; }
interface MediaQueryInfo { pages?: MediaPageInfo[] | null; }
interface MediaEnvelope { query?: MediaQueryInfo | null; }

/** 一条账号贡献（action=query&list=usercontribs） */
export class WpContribution {
  title: string = '';
  timestamp: string = '';
  ts: number = 0;
  comment: string = '';
  sizediff: number = 0;
  revid: number = 0;
  parentid: number = 0;
  minor: boolean = false;
  top: boolean = false;
}

/** 贡献列表一页：cont 非空表示还有下一页 */
export class WpContribResult {
  items: WpContribution[] = [];
  cont: string = '';
  error: string = '';
}

interface UcItem {
  title?: string | null;
  timestamp?: string | null;
  comment?: string | null;
  sizediff?: number | null;
  revid?: number | null;
  parentid?: number | null;
  minor?: boolean | null;
  top?: boolean | null;
}

interface UcContinue {
  uccontinue?: string | null;
}

interface UcQuery {
  usercontribs?: UcItem[];
}

interface UcError {
  code?: string;
  info?: string;
}

interface UcEnvelope {
  query?: UcQuery;
  continue?: UcContinue;
  error?: UcError;
}

/** 远端阅读列表 */
export class WpRemoteList {
  id: string = '';
  name: string = '';
}

/** 远端列表里的一条（ReadingLists 的 readinglistentries 返回结构） */
export class WpRemoteEntry {
  /** 条目在远端列表里的 id，删除时要用 */
  id: string = '';
  listId: string = '';
  project: string = '';
  title: string = '';
  /** 从 project 解析出的语言前缀，例如 https://zh.wikipedia.org → zh */
  lang(): string {
    const m: RegExpMatchArray | null = this.project.match(/https?:\/\/([a-z\-]+)\./);
    return m !== null && m.length > 1 ? m[1] : 'zh';
  }
}

/** 讨论页里的一个话题（按二级标题切） */
export class WpTalkTopic {
  title: string = '';
  html: string = '';

  constructor(title: string, html: string) {
    this.title = title;
    this.html = html;
  }
}

/**
 * 账号侧的 MediaWiki 写操作：讨论页读取与追加、wikitext 编辑、监视列表、阅读列表同步。
 * 全部走 WpAuth 的会话（cookie + csrf），未登录时调用会直接返回错误文案。
 */
export class WpWiki {
  // ── 讨论页 ────────────────────────────────────────────────
  static talkTitle(title: string): string {
    return 'Talk:' + title;
  }

  /** 讨论页正文（HTML）。条目没有讨论页时 parse 会返回 missing，调用方据此显示"还没有讨论" */
  static async talkDoc(lang: string, title: string): Promise<WpParsePayload | null> {
    return await WpApi.parse(lang, WpWiki.talkTitle(title));
  }

  /** 在讨论页末尾开新话题（section=new，签名用 ~~~~ 由服务端展开） */
  static async addTopic(lang: string, title: string, heading: string, body: string): Promise<string> {
    if (!WpAuth.signedIn()) {
      return '先登录才能发言';
    }
    const token: string = await WpAuth.csrf();
    if (token.length === 0) {
      return '取不到编辑令牌，请重新登录';
    }
    const text: string = '== ' + heading.trim() + ' ==\n' + body.trim() + ' ~~~~';
    const form: string = 'action=edit&format=json&formatversion=2&assert=user' +
      '&title=' + encodeURIComponent(WpWiki.talkTitle(title)) +
      '&section=new&summary=' + encodeURIComponent('回复：' + heading.trim()) +
      '&text=' + encodeURIComponent(text) +
      '&token=' + encodeURIComponent(token);
    const r: WpEditResult = await WpWiki.finishEdit(lang, form);
    return r.success ? '' : (r.error.length > 0 ? r.error : '保存失败');
  }

  /** 回复已有话题：section=<parse 返回的 index> 只在该节末尾追加正文与签名 */
  static async replyTopic(lang: string, title: string, sectionIndex: string, body: string): Promise<string> {
    if (!WpAuth.signedIn()) {
      return '先登录才能发言';
    }
    const idx: string = sectionIndex.trim();
    const text: string = body.trim();
    if (idx.length === 0) {
      return '先选一个要回复的话题';
    }
    if (text.length === 0) {
      return '回复内容不能为空';
    }
    const token: string = await WpAuth.csrf();
    if (token.length === 0) {
      return '取不到编辑令牌，请重新登录';
    }
    const form: string = 'action=edit&format=json&formatversion=2&assert=user' +
      '&title=' + encodeURIComponent(WpWiki.talkTitle(title)) +
      '&section=' + encodeURIComponent(idx) +
      '&appendtext=' + encodeURIComponent('\n' + text + ' ~~~~') +
      '&summary=' + encodeURIComponent('回复讨论（WikiX）') +
      '&token=' + encodeURIComponent(token);
    const r: WpEditResult = await WpWiki.finishEdit(lang, form);
    return r.success ? '' : (r.error.length > 0 ? r.error : '保存失败');
  }

  // ── 编辑历史操作：感谢 / 撤销 / 回退 ───────────────────────────
  private static async actionError(lang: string, raw: string): Promise<string> {
    let code: string = '';
    let info: string = '';
    try {
      const env: Record<string, Object> = JSON.parse(raw) as Record<string, Object>;
      const box: Object | undefined = env['error'];
      if (box !== undefined && box !== null) {
        const err: Record<string, Object> = box as Record<string, Object>;
        code = err['code'] !== undefined ? err['code'] as string : '';
        info = err['info'] !== undefined ? err['info'] as string : '';
      }
    } catch (err) {
      code = '';
      info = '';
    }
    if (code === 'thank-self-thank') {
      return '不能感谢自己的编辑';
    }
    if (code === 'thank-already-thanked') {
      return '已经感谢过这次编辑';
    }
    if (code.indexOf('thank-anon') >= 0) {
      return '匿名用户的编辑不能感谢';
    }
    if (code === 'permissiondenied' || code === 'rollback-permission-denied') {
      return '当前账号没有这个权限（回退需要回退员或管理员权限）';
    }
    if (code === 'alreadyrolled') {
      return '这条编辑已经被回退过了';
    }
    if (code.length > 0) {
      return await WpWiki.explainCode(lang, code, info);
    }
    if (info.length > 0) {
      return WpWiki.plainHtml(info);
    }
    return '';
  }

  /** 感谢一次编辑（action=thank&source=diff） */
  static async thank(lang: string, revid: number): Promise<string> {
    if (!WpAuth.signedIn()) {
      return '先登录才能感谢作者';
    }
    const token: string = await WpAuth.csrf();
    if (token.length === 0) {
      return '取不到编辑令牌，请重新登录';
    }
    const form: string = 'action=thank&format=json&formatversion=2&assert=user' +
      '&revid=' + revid.toString() +
      '&source=diff' +
      '&token=' + encodeURIComponent(token);
    const raw: string = await WpAuth.apiPost(form);
    if (raw.length === 0) {
      return '没有收到服务器响应，请检查网络或代理';
    }
    const err: string = await WpWiki.actionError(lang, raw);
    if (err.length > 0) {
      return err;
    }
    if (raw.indexOf('"result":"Success"') >= 0 || raw.indexOf('"result": "Success"') >= 0) {
      return '';
    }
    return '感谢失败：服务器返回了无法识别的结果';
  }

  /** 撤销一次编辑：undo=该版本，undoafter=它的上一版，由 MediaWiki 生成还原编辑 */
  static async undo(lang: string, title: string, revid: number, parentid: number): Promise<string> {
    if (!WpAuth.signedIn()) {
      return '先登录才能撤销编辑';
    }
    if (parentid <= 0) {
      return '找不到上一版，无法撤销这次编辑';
    }
    const token: string = await WpAuth.csrf();
    if (token.length === 0) {
      return '取不到编辑令牌，请重新登录';
    }
    const form: string = 'action=edit&format=json&formatversion=2&assert=user' +
      '&title=' + encodeURIComponent(title) +
      '&undo=' + revid.toString() +
      '&undoafter=' + parentid.toString() +
      '&summary=' + encodeURIComponent('撤销 #' + revid.toString() + ' 的编辑（WikiX）') +
      '&watchlist=nochange' +
      '&token=' + encodeURIComponent(token);
    const r: WpEditResult = await WpWiki.finishEdit(lang, form);
    return r.success ? '' : (r.error.length > 0 ? r.error : '撤销失败');
  }

  /** 回退某位用户从最新版往前的连续编辑（action=rollback，需要回退权限与 rollback 令牌） */
  static async rollback(lang: string, title: string, user: string): Promise<string> {
    if (!WpAuth.signedIn()) {
      return '先登录才能回退编辑';
    }
    if (user.trim().length === 0) {
      return '这条修订没有作者信息，无法回退';
    }
    const token: string = await WpAuth.rollbackToken();
    if (token.length === 0) {
      return '取不到回退令牌，请重新登录';
    }
    const form: string = 'action=rollback&format=json&formatversion=2&assert=user' +
      '&title=' + encodeURIComponent(title) +
      '&user=' + encodeURIComponent(user) +
      '&summary=' + encodeURIComponent('回退 ' + user + ' 的编辑（WikiX）') +
      '&token=' + encodeURIComponent(token);
    const raw: string = await WpAuth.apiPost(form);
    if (raw.length === 0) {
      return '没有收到服务器响应，请检查网络或代理';
    }
    const err: string = await WpWiki.actionError(lang, raw);
    if (err.length > 0) {
      return err;
    }
    if (raw.indexOf('"rollback"') >= 0) {
      return '';
    }
    return '回退失败：服务器返回了无法识别的结果';
  }

  // ── 编辑 ──────────────────────────────────────────────────
  /** 把 HTML 片段转成可读纯文本（编辑提示、防滥用过滤器说明用） */
  static plainHtml(html: string): string {
    let s: string = html.replace(/<style[\s\S]*?<\/style>/gi, ' ')
      .replace(/<script[\s\S]*?<\/script>/gi, ' ')
      .replace(/<span[^>]*style="[^"]*display\s*:\s*none[^"]*"[^>]*>[\s\S]*?<\/span>/gi, ' ')
      .replace(/<br\s*\/?>/gi, '\n')
      .replace(/<\/(p|div|li|tr|h[1-6])>/gi, '\n')
      .replace(/<[^>]+>/g, ' ')
      .replace(/&nbsp;/gi, ' ')
      .replace(/&#160;/g, ' ')
      .replace(/&lt;/gi, '<')
      .replace(/&gt;/gi, '>')
      .replace(/&quot;/gi, '"')
      .replace(/&#39;/gi, "'")
      .replace(/&middot;/gi, '·')
      .replace(/&amp;/gi, '&');
    s = s.replace(/&#x([0-9a-fA-F]+);/g, (all: string, hex: string): string => {
      return String.fromCharCode(parseInt(hex, 16));
    }).replace(/&#(\d+);/g, (all: string, dec: string): string => {
      return String.fromCharCode(parseInt(dec));
    });
    s = s.replace(/[ \t]+/g, ' ').replace(/\n\s*\n+/g, '\n\n').trim();
    return s;
  }

  /** 读取原文、revid、编辑提示、小编辑权限、默认监视与是否允许编辑（对齐官方编辑预加载） */
  static async editSource(lang: string, title: string): Promise<WpEditSource> {
    const res: WpEditSource = new WpEditSource();
    const signed: boolean = WpAuth.signedIn();
    const params: string = 'action=query&format=json&formatversion=2&prop=revisions%7Cinfo' +
      '&meta=userinfo&uiprop=rights%7Coptions&rvslots=main&rvprop=content%7Cids&rvlimit=1&converttitles=1' +
      '&inprop=watched%7Ceditintro&titles=' + encodeURIComponent(title) +
      (signed ? '&intestactions=edit&intestactionsdetail=full' : '');
    let raw: string = '';
    if (signed) {
      raw = await WpAuth.apiGet(params);
    } else {
      raw = await WpHttp.getText(WpApi.baseUrl(lang) + '/w/api.php?' + params);
    }
    if (raw.length === 0) {
      res.error = '没取到条目原文，请检查网络或代理';
      return res;
    }
    let env: EditQueryEnvelope | null = null;
    try {
      env = JSON.parse(raw) as EditQueryEnvelope;
    } catch (err) {
      res.error = '没取到条目原文，请检查网络或代理';
      return res;
    }
    if (env.error !== undefined && env.error !== null && env.error.code !== undefined && env.error.code !== null) {
      res.error = '读取编辑信息失败：' + (env.error.info ?? env.error.code);
      return res;
    }
    const pages: EditPageInfo[] = env.query?.pages ?? [];
    if (pages.length === 0) {
      res.error = '没取到条目原文，请检查网络或代理';
      return res;
    }
    const page: EditPageInfo = pages[0];
    const revs: EditRevision[] = page.revisions ?? [];
    if (revs.length === 0) {
      res.error = '没取到条目原文，请检查网络或代理';
      return res;
    }
    const rev: EditRevision = revs[0];
    res.text = rev.slots?.main?.content ?? '';
    res.revid = rev.revid ?? page.revid ?? 0;
    // 编辑提示：只要 editnotice-*，忽略 -notext 和匿名警告（WikiX 必须登录）
    const intro: Record<string, string> = page.editintro ?? {};
    const keys: string[] = Object.keys(intro);
    for (const k of keys) {
      if (!k.startsWith('editnotice') || k.endsWith('-notext')) {
        continue;
      }
      const txt: string = WpWiki.plainHtml(intro[k]);
      if (txt.length > 0 && res.editNotices.indexOf(txt) < 0) {
        res.editNotices.push(txt);
      }
    }
    const rights: string[] = env.query?.userinfo?.rights ?? [];
    res.canMinor = signed && (rights.length === 0 || rights.indexOf('minoredit') >= 0);
    const opts: Record<string, boolean | string> = env.query?.userinfo?.options ?? {};
    const watched: boolean = page.watched === true;
    const watchPref: boolean = opts['watchdefault'] === true || opts['watcheditedpagesbydefault'] === true;
    res.watchDefault = signed && (watched || watchPref);
    if (signed) {
      const actions: EditActionItem[] = page.actions?.edit ?? [];
      if (actions.length > 0) {
        res.editingAllowed = false;
        const first: EditActionItem = actions[0];
        const reason: string = WpWiki.plainHtml(first.text ?? '');
        res.blockedReason = reason.length > 0 ? reason : ('当前账号不能编辑此页面（' + (first.code ?? '') + '）');
      }
    }
    return res;
  }

  /** wikitext 原文（含"条目不存在"的情况；读操作不需要登录，直接走条目所在语言站点） */
  static async wikitext(lang: string, title: string): Promise<string> {
    return (await WpWiki.editSource(lang, title)).text;
  }

  /** 保存编辑：带 baserevid 检测冲突、matags/tags、验证码等，返回结构化结果 */
  static async save(lang: string, title: string, text: string, summary: string,
    opts: WpEditSaveOpts = new WpEditSaveOpts()): Promise<WpEditResult> {
    const out: WpEditResult = new WpEditResult();
    if (!WpAuth.signedIn()) {
      out.error = '先登录才能保存';
      return out;
    }
    const token: string = await WpAuth.csrf();
    if (token.length === 0) {
      out.error = '取不到编辑令牌，请重新登录';
      return out;
    }
    const form: string = 'action=edit&format=json&formatversion=2&assert=user' +
      '&title=' + encodeURIComponent(title) +
      '&text=' + encodeURIComponent(text) +
      '&summary=' + encodeURIComponent(summary.length > 0 ? summary : '通过 WikiX 编辑') +
      (opts.minor ? '&minor=1' : '') +
      '&watchlist=' + (opts.watchPage ? 'watch' : 'unwatch') +
      (opts.baseRevid > 0 ? '&baserevid=' + opts.baseRevid.toString() : '') +
      (opts.tags.length > 0 ? '&tags=' + encodeURIComponent(opts.tags) : '') +
      (opts.captchaId.length > 0 ? '&captchaid=' + encodeURIComponent(opts.captchaId) : '') +
      (opts.captchaWord.length > 0 ? '&captchaword=' + encodeURIComponent(opts.captchaWord) : '') +
      '&token=' + encodeURIComponent(token);
    return await WpWiki.finishEdit(lang, form);
  }

  // ── 编辑辅助：模板搜索/TemplateData、Commons 媒体搜索 ─────────
  /** 在 Template 命名空间全文搜索模板 */
  static async searchTemplates(lang: string, query: string): Promise<WpTemplateItem[]> {
    const out: WpTemplateItem[] = [];
    const q: string = query.trim();
    if (q.length === 0) {
      return out;
    }
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=query&format=json&formatversion=2' +
      '&list=search&srnamespace=10&srlimit=12&srsearch=' + encodeURIComponent(q);
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return out;
    }
    try {
      const env: TemplateSearchEnvelope = JSON.parse(raw) as TemplateSearchEnvelope;
      const list: TemplateSearchItem[] = env.query?.search ?? [];
      for (const one of list) {
        const item: WpTemplateItem = new WpTemplateItem();
        item.title = one.title ?? '';
        item.snippet = WpWiki.plainHtml(one.snippet ?? '');
        if (item.title.length > 0) {
          out.push(item);
        }
      }
    } catch (err) {
      return out;
    }
    return out;
  }

  /** 读取模板参数说明（TemplateData），按必填 → 推荐 → 其他排序 */
  static async templateData(lang: string, title: string): Promise<WpTemplateData> {
    const res: WpTemplateData = new WpTemplateData();
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=templatedata&format=json&formatversion=2' +
      '&titles=' + encodeURIComponent(title) + '&lang=' + encodeURIComponent(lang);
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return res;
    }
    try {
      const env: TdEnvelope = JSON.parse(raw) as TdEnvelope;
      const pages: Record<string, TdPageInfo> = env.pages ?? {};
      const ids: string[] = Object.keys(pages);
      if (ids.length === 0) {
        return res;
      }
      const page: TdPageInfo = pages[ids[0]];
      res.title = page.title ?? title;
      res.desc = WpWiki.plainHtml(page.description ?? '');
      const params: Record<string, TdParamInfo> = page.params ?? {};
      const names: string[] = Object.keys(params);
      const required: WpTemplateParam[] = [];
      const suggested: WpTemplateParam[] = [];
      const optional: WpTemplateParam[] = [];
      for (const name of names) {
        const one: TdParamInfo = params[name];
        if (one.deprecated === true) {
          continue;
        }
        const p: WpTemplateParam = new WpTemplateParam();
        p.name = name;
        p.label = one.label ?? name;
        p.desc = WpWiki.plainHtml(one.description ?? '');
        const sv: string[] = one.suggestedvalues ?? [];
        p.hint = sv.length > 0 ? sv[0] : '';
        p.required = one.required === true;
        p.suggested = one.suggested === true;
        if (p.required) {
          required.push(p);
        } else if (p.suggested) {
          suggested.push(p);
        } else {
          optional.push(p);
        }
      }
      // 参数太多的模板取前 20 个（必填/推荐优先），避免表单过长导致卡顿
      res.params = required.concat(suggested).concat(optional).slice(0, 20);
    } catch (err) {
      return res;
    }
    return res;
  }

  /** 在 Wikimedia Commons 搜索位图，返回缩略图与原始地址 */
  static async searchMedia(query: string): Promise<WpMediaItem[]> {
    const out: WpMediaItem[] = [];
    const q: string = query.trim();
    if (q.length === 0) {
      return out;
    }
    const url: string = 'https://commons.wikimedia.org/w/api.php?action=query&format=json&formatversion=2' +
      '&generator=search&gsrnamespace=6&gsrsearch=' + encodeURIComponent(q + ' filetype:bitmap') +
      '&gsrlimit=12&prop=imageinfo&iiprop=url%7Cmime&iiurlwidth=240';
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return out;
    }
    try {
      const env: MediaEnvelope = JSON.parse(raw) as MediaEnvelope;
      const pages: MediaPageInfo[] = env.query?.pages ?? [];
      for (const page of pages) {
        const info: MediaImageInfo[] = page.imageinfo ?? [];
        if (info.length === 0) {
          continue;
        }
        const item: WpMediaItem = new WpMediaItem();
        item.title = page.title ?? '';
        item.thumb = WpApi.imageUrl(info[0].thumburl ?? info[0].url ?? '');
        item.url = WpApi.imageUrl(info[0].url ?? '');
        if (item.title.length > 0) {
          out.push(item);
        }
      }
    } catch (err) {
      return out;
    }
    return out;
  }

  /** 取一张新的图片验证码 id（FancyCaptcha） */
  static async newCaptchaId(): Promise<string> {
    const raw: string = await WpAuth.apiGet('action=fancycaptchareload&format=json&formatversion=2');
    const m: RegExpMatchArray | null = raw.match(/"index"\s*:\s*"([^"]+)"/);
    if (m !== null && m.length > 1) {
      return m[1];
    }
    return '';
  }

  /** 读取 MediaWiki: 系统消息并清洗成纯文本（防滥用过滤器返回的提示） */
  private static async parseSystemMessage(lang: string, key: string): Promise<string> {
    const page: string = 'MediaWiki:' + key;
    const url: string = WpApi.baseUrl(lang) + '/w/api.php?action=parse&format=json&formatversion=2' +
      '&prop=text&disableeditsection=1&disablelimitreport=1&page=' + encodeURIComponent(page);
    const raw: string = await WpHttp.getText(url);
    if (raw.length === 0) {
      return '';
    }
    const m: RegExpMatchArray | null = raw.match(/"text"\s*:\s*"((?:[^"\\]|\\.)*)"/);
    if (m === null || m.length < 2) {
      return '';
    }
    try {
      return WpWiki.plainHtml(JSON.parse('"' + m[1] + '"') as string);
    } catch (err) {
      return WpWiki.plainHtml(m[1]);
    }
  }

  private static async finishEdit(lang: string, form: string): Promise<WpEditResult> {
    const out: WpEditResult = new WpEditResult();
    const raw: string = await WpAuth.apiPost(form);
    if (raw.length === 0) {
      out.error = '没有收到服务器响应，请检查网络或代理';
      return out;
    }
    let env: EditResultEnvelope | null = null;
    try {
      env = JSON.parse(raw) as EditResultEnvelope;
    } catch (err) {
      out.error = '保存失败：服务器返回内容无法解析';
      return out;
    }
    const edit: EditBodyInfo | null | undefined = env.edit;
    const err: EditErrorInfo | null | undefined = env.error;
    const cap: EditCaptchaInfo | null | undefined = edit?.captcha ?? err?.captcha ?? null;
    // 成功
    if (edit?.result === 'Success') {
      out.success = true;
      return out;
    }
    // 验证码挑战（图片或 hCaptcha）
    if (cap !== undefined && cap !== null) {
      out.captchaType = cap.type ?? '';
      out.captchaId = cap.id ?? '';
      out.captchaKey = cap.key ?? '';
      out.captchaUrl = cap.url ?? '';
      if (out.captchaType.length === 0 && out.captchaId.length === 0 && out.captchaKey.length > 0) {
        out.captchaType = 'hcaptcha';
      }
      out.error = cap.error ?? '';
      return out;
    }
    const code: string = err?.code ?? edit?.code ?? '';
    const info: string = err?.info ?? edit?.info ?? edit?.warning ?? edit?.spamblacklist ?? '';
    if (code.length > 0) {
      out.error = await WpWiki.explainCode(lang, code, info);
      return out;
    }
    if (info.length > 0) {
      out.error = WpWiki.plainHtml(info);
      return out;
    }
    // 不可识别的响应绝不能当成功
    out.error = '保存失败：服务器返回了无法识别的结果';
    return out;
  }

  private static async explainCode(lang: string, code: string, info: string): Promise<string> {
    if (code === 'protectedpage') {
      return '这个页面被保护了，当前账号不能编辑';
    }
    if (code === 'badtoken' || code === 'notloggedin') {
      return '登录状态失效了，请重新登录';
    }
    if (code === 'blocked') {
      return '该账号被封禁，不能编辑';
    }
    if (code === 'editconflict') {
      return '编辑冲突：这个条目在你编辑期间已被其他人修改。请先复制你的改动，返回重新进入编辑后再合并保存';
    }
    if (code.startsWith('abusefilter-')) {
      let key: string = '';
      const angle: RegExpMatchArray | null = info.match(/⧼([^⧽]+)⧽/);
      if (angle !== null && angle.length > 1) {
        key = angle[1];
      } else if (info.length > 0 && info.length < 100 && info.indexOf('abusefilter-') >= 0) {
        key = info.replace(/[[\]⧼⧽]/g, '').trim();
      }
      if (key.length > 0) {
        const parsed: string = await WpWiki.parseSystemMessage(lang, key);
        if (parsed.length > 0) {
          return parsed;
        }
      }
      return info.length > 0 ? WpWiki.plainHtml(info) : '内容触发了站点的防滥用过滤器';
    }
    if (code === 'badcaptcha' || code === 'captchafailed') {
      return info.length > 0 ? WpWiki.plainHtml(info) : '验证码不正确，请重新输入';
    }
    if (info.length > 0) {
      return WpWiki.plainHtml(info);
    }
    return '保存失败：' + code;
  }

  // ── 监视列表 ──────────────────────────────────────────────
  static async watchlist(lang: string, limit: number): Promise<WpWatchResult> {
    const res: WpWatchResult = new WpWatchResult();
    if (!WpAuth.signedIn()) {
      res.error = '先登录才能查看监视列表';
      return res;
    }
    const raw: string = await WpAuth.apiGet('action=query&format=json&formatversion=2&list=watchlistraw' +
      '&wrlimit=' + limit.toString() + '&wrnamespace=0%7C1');
    if (raw.length === 0) {
      res.error = '没有收到服务器响应，检查一下网络后再刷新';
      return res;
    }
    const err: RegExpMatchArray | null = raw.match(/"code"\s*:\s*"([^"]+)"/);
    if (err !== null && err.length > 1) {
      res.error = '读取监视列表失败：' + err[1];
      hilog.warn(0x0101, 'WpWatch', 'watchlistraw error %{public}s', raw.substring(0, Math.min(200, raw.length)));
      return res;
    }
    const re: RegExp = new RegExp('"title"\\s*:\\s*"([^"]+)"', 'g');
    let m: RegExpExecArray | null = re.exec(raw);
    while (m !== null) {
      res.items.push(new WpWatchItem(m[1]));
      m = re.exec(raw);
    }
    return res;
  }

  /** 该条目当前是否在监视列表里（需要登录；拿不到就按未监视处理） */
  static async isWatched(lang: string, title: string): Promise<boolean> {
    if (!WpAuth.signedIn()) {
      return false;
    }
    const raw: string = await WpAuth.apiGet('action=query&format=json&formatversion=2' +
      '&prop=info&inprop=watched&titles=' + encodeURIComponent(title));
    // 注意：inprop=watched 对没监视的页面也会回 "watched":false，不能只看键在不在
    return new RegExp('"watched"\\s*:\\s*true').test(raw);
  }

  /** 加入 / 移除监视：成功返回空串 */
  static async setWatch(lang: string, title: string, on: boolean): Promise<string> {
    if (!WpAuth.signedIn()) {
      return '先登录才能监视条目';
    }
    const token: string = await WpAuth.csrf();
    if (token.length === 0) {
      return '取不到编辑令牌，请重新登录';
    }
    const form: string = 'action=watch&format=json&formatversion=2&assert=user' +
      '&titles=' + encodeURIComponent(title) +
      (on ? '' : '&unwatch=1') +
      '&token=' + encodeURIComponent(token);
    const raw: string = await WpAuth.apiPost(form);
    if (raw.length === 0) {
      return '没有收到服务器响应';
    }
    const err: RegExpMatchArray | null = raw.match(/"code"\s*:\s*"([^"]+)"/);
    if (err !== null && err.length > 1) {
      return await WpWiki.explainCode(lang, err[1], raw);
    }
    return '';
  }

  // ── 我的贡献（usercontribs，只读）───────────────────────────
  /** 当前账号在本站的编辑记录，按时间倒序；cont 传上一页返回的续查串 */
  static async contributions(limit: number, cont: string): Promise<WpContribResult> {
    const res: WpContribResult = new WpContribResult();
    if (!WpAuth.signedIn()) {
      res.error = '先登录才能查看贡献记录';
      return res;
    }
    const user: string = WpAuth.user.length > 0 ? WpAuth.user : WpAuth.account;
    if (user.length === 0) {
      res.error = '读不到当前账号，请退出后重新登录';
      return res;
    }
    let params: string = 'action=query&format=json&formatversion=2&list=usercontribs' +
      '&ucuser=' + encodeURIComponent(user) +
      '&uclimit=' + limit.toString() +
      '&ucprop=title%7Ctimestamp%7Ccomment%7Csize%7Csizediff%7Cids%7Cflags';
    if (cont.length > 0) {
      params += '&uccontinue=' + encodeURIComponent(cont);
    }
    const raw: string = await WpAuth.apiGet(params);
    if (raw.length === 0) {
      res.error = '没有收到服务器响应，检查一下网络后再刷新';
      return res;
    }
    try {
      const env: UcEnvelope = JSON.parse(raw) as UcEnvelope;
      if (env.error !== undefined && env.error !== null) {
        const code: string = env.error.code !== undefined ? env.error.code : 'unknown';
        res.error = '读取贡献记录失败：' + code;
        return res;
      }
      const next: string | null | undefined = env.continue !== undefined && env.continue !== null
        ? env.continue.uccontinue : undefined;
      if (typeof next === 'string' && next.length > 0) {
        res.cont = next;
      }
      const list: UcItem[] | undefined = env.query?.usercontribs;
      if (list === undefined) {
        return res;
      }
      for (let i = 0; i < list.length; i++) {
        const one: UcItem | undefined = list[i];
        if (one === undefined) {
          continue;
        }
        const c: WpContribution = new WpContribution();
        c.title = typeof one.title === 'string' ? one.title : '';
        c.timestamp = typeof one.timestamp === 'string' ? one.timestamp : '';
        const parsed: number = Date.parse(c.timestamp);
        c.ts = Number.isNaN(parsed) ? 0 : parsed;
        c.comment = typeof one.comment === 'string' ? one.comment : '';
        c.sizediff = typeof one.sizediff === 'number' ? one.sizediff : 0;
        c.revid = typeof one.revid === 'number' ? one.revid : 0;
        c.parentid = typeof one.parentid === 'number' ? one.parentid : 0;
        c.minor = one.minor === true;
        c.top = one.top === true;
        res.items.push(c);
      }
    } catch (err) {
      res.error = '贡献记录解析失败，请稍后重试';
    }
    return res;
  }

  // ── 阅读列表同步（ReadingLists 扩展）────────────────────────
  // 接口分工（2026-12 实测 paraminfo）：
  //   读列表  action=query&meta=readinglists
  //   读条目  action=query&list=readinglistentries
  //   写      action=readinglists&command=setup|create|createentry|deleteentry（必须 POST + csrf）
  // 之前用 command=list 读、command=add 写，两个命令都不存在，所以永远是「没同步」。

  /** 远端有哪些列表 */
  static async remoteLists(): Promise<WpRemoteList[]> {
    const out: WpRemoteList[] = [];
    if (!WpAuth.signedIn()) {
      return out;
    }
    const raw: string = await WpAuth.apiGet('action=query&meta=readinglists&format=json&formatversion=2');
    if (raw.length === 0) {
      return out;
    }
    try {
      const env: Record<string, Object> = JSON.parse(raw) as Record<string, Object>;
      const q: Object = env['query'];
      if (q === undefined) {
        return out;
      }
      const qq: Record<string, Object> = q as Record<string, Object>;
      const lists: Object = qq['readinglists'];
      if (lists === undefined) {
        return out;
      }
      const arr: Object[] = lists as Object[];
      for (const one of arr) {
        const item: Record<string, Object> = one as Record<string, Object>;
        const it: WpRemoteList = new WpRemoteList();
        it.id = (item['id'] !== undefined ? item['id'] : 0).toString();
        it.name = item['name'] !== undefined ? item['name'] as string : '';
        // 账号里的默认列表在 API 里叫 default，本地叫「默认列表」，名字对齐才不会被并成两个列表
        if (it.name === 'default') {
          it.name = '默认列表';
        }
        out.push(it);
      }
    } catch (err) {
      return out;
    }
    return out;
  }

  /** 远端所有列表里的条目（每项带 listId + project + title） */
  static async remoteEntries(): Promise<WpRemoteEntry[]> {
    const out: WpRemoteEntry[] = [];
    if (!WpAuth.signedIn()) {
      return out;
    }
    // readinglistentries 一页最多回 10 条，必须顺着 rlecontinue 翻完，否则账号里有 39 条也只拉回 10 条
    let cont: string = '';
    for (let page = 0; page < 60; page++) {
      let params: string = 'action=query&list=readinglistentries&rllimit=max&format=json&formatversion=2';
      if (cont.length > 0) {
        params = params + '&rlecontinue=' + encodeURIComponent(cont);
      }
      const raw: string = await WpAuth.apiGet(params);
      if (raw.length === 0) {
        hilog.warn(0x0101, 'WpWiki', 'rle page=%{public}d empty body', page);
        break;
      }
      let next: string = '';
      let batch: number = 0;
      try {
        const env: Record<string, Object> = JSON.parse(raw) as Record<string, Object>;
        const q: Object = env['query'];
        if (q !== undefined) {
          const qq: Record<string, Object> = q as Record<string, Object>;
          const rows: Object = qq['readinglistentries'];
          if (rows !== undefined) {
            const arr: Object[] = rows as Object[];
            batch = arr.length;
            for (const one of arr) {
              const item: Record<string, Object> = one as Record<string, Object>;
              const e: WpRemoteEntry = new WpRemoteEntry();
              e.id = (item['id'] !== undefined ? item['id'] : 0).toString();
              e.listId = (item['listId'] !== undefined ? item['listId'] : 0).toString();
              e.project = item['project'] !== undefined ? item['project'] as string : '';
              e.title = item['title'] !== undefined ? item['title'] as string : '';
              if (e.title.length > 0) {
                out.push(e);
              }
            }
          }
        }
        const contBox: Object = env['continue'];
        if (contBox !== undefined) {
          const cc: Record<string, Object> = contBox as Record<string, Object>;
          const rle: Object = cc['rlecontinue'];
          if (rle !== undefined) {
            next = rle as string;
          }
        }
      } catch (err) {
        hilog.warn(0x0101, 'WpWiki', 'rle parse failed page=%{public}d', page);
        break;
      }
      hilog.info(0x0101, 'WpWiki', 'rle page=%{public}d batch=%{public}d total=%{public}d next=%{public}s',
        page, batch, out.length, next.length > 0 ? 'y' : 'n');
      if (next.length === 0) {
        break;
      }
      cont = next;
    }
    return out;
  }

  /** 第一次用阅读列表要先 setup，否则 create 会报 notsetup（已 setup 时返回里带 error，忽略即可） */
  private static async setupLists(token: string): Promise<void> {
    await WpAuth.apiPost('action=readinglists&format=json&formatversion=2' +
      '&command=setup&token=' + encodeURIComponent(token));
  }

  /** 建一个远端列表，返回新 id（失败返回空串） */
  private static async createList(token: string, name: string): Promise<string> {
    const raw: string = await WpAuth.apiPost('action=readinglists&format=json&formatversion=2' +
      '&command=create&listname=' + encodeURIComponent(name) +
      '&description=' + encodeURIComponent('来自 WikiX') +
      '&privacy=private&token=' + encodeURIComponent(token));
    if (raw.length === 0) {
      return '';
    }
    const m: RegExpMatchArray | null = raw.match(/"id"\s*:\s*(\d+)/);
    if (m === null || m.length < 2) {
      return '';
    }
    return m[1];
  }

  /** 往远端列表加一条：1 = 新增，2 = 原本就有，0 = 失败 */
  private static async addEntry(token: string, listId: string, project: string, title: string): Promise<number> {
    // 参数名必须是 list（写 listid 会被判为未识别参数，条目全落进默认列表）
    const raw: string = await WpAuth.apiPost('action=readinglists&format=json&formatversion=2' +
      '&command=createentry&list=' + listId +
      '&project=' + encodeURIComponent(project) +
      '&title=' + encodeURIComponent(title) +
      '&token=' + encodeURIComponent(token));
    if (raw.length === 0) {
      return 0;
    }
    if (raw.indexOf('"error"') >= 0) {
      // 已存在的条目服务端也会回 error，文案里带 already 的算成功
      return raw.indexOf('already') >= 0 ? 2 : 0;
    }
    if (raw.indexOf('"result":"Success"') < 0) {
      return 0;
    }
    return raw.indexOf('"duplicate":true') >= 0 ? 2 : 1;
  }

  /** 把本地阅读列表推到账号：setup → 复用/新建同名列表 → 逐条 createentry。返回上传条目数，-1 表示失败 */
  static async pushLists(): Promise<number> {
    if (!WpAuth.signedIn()) {
      return -1;
    }
    const token: string = await WpAuth.csrf();
    if (token.length === 0) {
      return -1;
    }
    await WpWiki.setupLists(token);
    const remote: WpRemoteList[] = await WpWiki.remoteLists();
    let pushed: number = 0;
    const lists = WpStore.getLists();
    for (const list of lists) {
      // 空列表不往远端建，避免账号里堆一堆没内容的同名空列表
      if (list.entries.length === 0) {
        continue;
      }
      let listId: string = '';
      for (const one of remote) {
        if (one.name === list.name) {
          listId = one.id;
          break;
        }
      }
      if (listId.length === 0) {
        listId = await WpWiki.createList(token, list.name);
      }
      if (listId.length === 0) {
        continue;
      }
      for (const item of list.entries) {
        const state: number = await WpWiki.addEntry(token, listId,
          'https://' + item.lang + '.wikipedia.org', item.title);
        if (state === 1) {
          pushed = pushed + 1;
        }
      }
    }
    return pushed;
  }

  /** 从账号拉回列表：把远端条目并进同名本地列表（去重），返回新增条目数，-1 表示失败 */
  static async pullLists(): Promise<number> {
    if (!WpAuth.signedIn()) {
      return -1;
    }
    WpStore.foldListAliases();
    const remote: WpRemoteList[] = await WpWiki.remoteLists();
    const entries: WpRemoteEntry[] = await WpWiki.remoteEntries();
    hilog.info(0x0101, 'WpWiki', 'pull lists=%{public}d entries=%{public}d',
      remote.length, entries.length);
    if (entries.length === 0) {
      return 0;
    }
    let added: number = 0;
    for (const one of remote) {
      const rows: WpRemoteEntry[] = [];
      for (const e of entries) {
        if (e.listId === one.id) {
          rows.push(e);
        }
      }
      if (rows.length === 0) {
        continue;
      }
      const syncRows: WpSyncRow[] = [];
      for (const e of rows) {
        syncRows.push(new WpSyncRow(e.title, e.lang()));
      }
      added = added + WpStore.mergeIntoSyncList(one.name, syncRows);
    }
    return added;
  }

  /** 收藏单条后立刻推到账号同名列表（失败静默，等用户下次整表同步） */
  static async pushEntry(listName: string, lang: string, title: string): Promise<void> {
    if (!WpAuth.signedIn() || title.length === 0) {
      return;
    }
    const token: string = await WpAuth.csrf();
    if (token.length === 0) {
      return;
    }
    await WpWiki.setupLists(token);
    const remote: WpRemoteList[] = await WpWiki.remoteLists();
    let listId: string = '';
    for (const one of remote) {
      if (one.name === listName) {
        listId = one.id;
        break;
      }
    }
    if (listId.length === 0) {
      listId = await WpWiki.createList(token, listName);
    }
    if (listId.length === 0) {
      return;
    }
    await WpWiki.addEntry(token, listId, 'https://' + lang + '.wikipedia.org', title);
  }

  /**
   * 账号上的同名列表改名（command=update，需 list=远端 id）。
   * 远端没有同名列表、未登录或服务端报错都返回 false，调用方按「仅本地生效」提示。
   */
  static async renameRemoteList(oldName: string, newName: string): Promise<boolean> {
    if (!WpAuth.signedIn() || oldName.length === 0 || newName.length === 0) {
      return false;
    }
    const token: string = await WpAuth.csrf();
    if (token.length === 0) {
      return false;
    }
    const remote: WpRemoteList[] = await WpWiki.remoteLists();
    let listId: string = '';
    for (const one of remote) {
      if (one.name === oldName) {
        listId = one.id;
        break;
      }
    }
    if (listId.length === 0) {
      return false;
    }
    const raw: string = await WpAuth.apiPost('action=readinglists&format=json&formatversion=2' +
      '&command=update&list=' + listId +
      '&listname=' + encodeURIComponent(newName) +
      '&description=' + encodeURIComponent('来自 WikiX') +
      '&privacy=private&token=' + encodeURIComponent(token));
    if (raw.length === 0) {
      return false;
    }
    return raw.indexOf('"error"') < 0;
  }

  /** 删除账号上的同名列表（command=delete；列表内条目由服务端一并删掉） */
  static async deleteRemoteList(name: string): Promise<boolean> {
    if (!WpAuth.signedIn() || name.length === 0) {
      return false;
    }
    const token: string = await WpAuth.csrf();
    if (token.length === 0) {
      return false;
    }
    const remote: WpRemoteList[] = await WpWiki.remoteLists();
    let listId: string = '';
    for (const one of remote) {
      if (one.name === name) {
        listId = one.id;
        break;
      }
    }
    if (listId.length === 0) {
      return false;
    }
    const raw: string = await WpAuth.apiPost('action=readinglists&format=json&formatversion=2' +
      '&command=delete&list=' + listId +
      '&token=' + encodeURIComponent(token));
    if (raw.length === 0) {
      return false;
    }
    return raw.indexOf('"error"') < 0;
  }

  /** 取消收藏后把那条从账号同名列表删掉（失败静默） */
  static async removeEntry(listName: string, lang: string, title: string): Promise<void> {
    if (!WpAuth.signedIn()) {
      return;
    }
    const token: string = await WpAuth.csrf();
    if (token.length === 0) {
      return;
    }
    const remote: WpRemoteList[] = await WpWiki.remoteLists();
    let listId: string = '';
    for (const one of remote) {
      if (one.name === listName) {
        listId = one.id;
        break;
      }
    }
    if (listId.length === 0) {
      return;
    }
    const entries: WpRemoteEntry[] = await WpWiki.remoteEntries();
    let entryId: string = '';
    for (const e of entries) {
      if (e.listId === listId && e.title === title && e.lang() === lang) {
        entryId = e.id;
        break;
      }
    }
    if (entryId.length === 0) {
      return;
    }
    await WpAuth.apiPost('action=readinglists&format=json&formatversion=2' +
      '&command=deleteentry&entryid=' + entryId +
      '&token=' + encodeURIComponent(token));
  }
}