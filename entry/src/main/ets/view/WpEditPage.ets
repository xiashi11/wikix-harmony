import { http } from '@kit.NetworkKit';
import { WpArticleBody, WpBodyAnchor } from './WpArticleBody';
import { WpWikiDoc, WpWikiDocParser } from '../common/WpWikiDoc';
import { WpNav, WpPageParam } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpAuth } from '../common/WpAuth';
import { WpWiki, WpEditSource, WpEditResult, WpEditSaveOpts,
  WpTemplateItem, WpTemplateData, WpTemplateParam, WpMediaItem } from '../model/WpWiki';
import { WpApi } from '../model/WpApi';
import { WpHttp, WpResponse } from '../common/WpHttp';
import { WpHaptic } from '../common/WpMotion';
import { WpHz } from '../common/WpHz';
import { WpStore } from '../model/WpStore';
import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { webview } from '@kit.ArkWeb';

/** WebView 里的 hCaptcha 回调桥 */
class HCaptchaBridge {
  private cb: (msg: string) => void = (msg: string) => {};

  setCallback(cb: (msg: string) => void): void {
    this.cb = cb;
  }

  postMessage(msg: string): void {
    this.cb(msg);
  }
}

interface HCaptchaBridgeMsg {
  type?: string;
  token?: string;
  message?: string;
}

/**
 * 可视化编辑的一个块：标题 / 段落 / 列表 / 模板表格。
 * 列表与段落存原始 wikitext 行（内联标记原位保留），标题只存纯标题文字。
 */
class WpVisBlock {
  kind: string;
  level: number;
  raw: string;

  constructor(kind: string, raw: string, level: number = 0) {
    this.kind = kind;
    this.raw = raw;
    this.level = level;
  }
}

/**
 * 编辑页（A2）：wikitext 原文 + 摘要 + 预览 + 保存。
 * 两种模式：可视化（按块读改，所见即所得 + 内联工具条）与源码（整篇 wikitext）。
 */
@Component
export struct WpEditPage {
  private param: WpPageParam | null = WpNav.pendingEdit;
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @State loading: boolean = true;
  @State text: string = '';
  @State summary: string = '';
  /** 底部摘要/保存面板是否收起，避免源码编辑时占屏 */
  @State panelCollapsed: boolean = false;
  @State busy: boolean = false;
  @State msg: string = '';
  @State previewOn: boolean = false;
  @State sheetShow: boolean = false;
  @State sheetMode: string = '';
  @State previewDoc: WpWikiDoc = new WpWikiDoc();
  @State signedIn: boolean = false;
  @State minor: boolean = false;
  @State watchPage: boolean = false;
  @State canMinor: boolean = false;
  /** 编辑提示（MediaWiki editnotice） */
  @State editNotices: string[] = [];
  @State editingAllowed: boolean = true;
  @State blockedReason: string = '';
  /** 图片验证码 / hCaptcha 挑战 */
  @State captchaOn: boolean = false;
  @State captchaType: string = '';
  @State captchaId: string = '';
  @State captchaKey: string = '';
  @State captchaImage: string = '';
  @State captchaWord: string = '';
  @State captchaError: string = '';
  /** hCaptcha（Web 组件）状态 */
  @State hcaptchaLoading: boolean = false;
  @State hcaptchaMsg: string = '';
  @State hcaptchaReady: boolean = false;
  private hcBridge: HCaptchaBridge = new HCaptchaBridge();
  private hcController: webview.WebviewController = new webview.WebviewController();
  private hcLoaded: boolean = false;
  /** 最近用过的编辑摘要（本机保存） */
  @State summaryHistory: string[] = [];
  /** 插入模板 / 图片面板 */
  @State insertTab: string = 'template';
  @State tplQuery: string = '';
  @State tplResults: WpTemplateItem[] = [];
  @State tplSearching: boolean = false;
  @State tplPicked: string = '';
  @State tplLoading: boolean = false;
  @State tplData: WpTemplateData = new WpTemplateData();
  @State tplValues: string[] = [];
  @State tplError: string = '';
  @State mediaQuery: string = '';
  @State mediaResults: WpMediaItem[] = [];
  @State mediaSearching: boolean = false;
  @State mediaPicked: string = '';
  @State mediaThumb: string = '';
  @State mediaCaption: string = '';
  @State mediaAlt: string = '';
  @State mediaPos: string = 'right';
  @State mediaType: string = 'thumb';
  @State mediaWidth: string = '';
  @State mediaHeight: string = '';
  @State mediaError: string = '';
  @State findOpen: boolean = false;
  @State findQuery: string = '';
  @State findReplace: string = '';
  @State findMsg: string = '';
  @StorageProp('wpEditorMono') editorMono: boolean = false;
  /** 进入编辑时读到的版本号，保存时作为 baserevid 检测冲突 */
  private baseRevid: number = 0;
  /** 光标/选区位置，工具条按它插入标记 */
  @State selStart: number = 0;
  @State selEnd: number = 0;
  /** 建议编辑带过来的任务说明，只做提示，不参与提交 */
  @State hint: string = '';
  /** 章节编辑：标题非空时只改这一节，保存时折回全文 */
  @State section: string = '';
  /** 可视化编辑开关（默认可视化；需要整篇改模板时切源码） */
  @State visual: boolean = true;
  /** 可视化块序列 */
  @State blocks: WpVisBlock[] = [];
  /** 正在就地编辑的块下标（-1 表示没有） */
  @State editIndex: number = -1;
  /** 正在编辑的块内容 */
  @State editRaw: string = '';
  /** 可视化：内链输入条 */
  @State linkOpen: boolean = false;
  @State linkTarget: string = '';
  /** 进入编辑前的原始块内容，用于判断文字是否真被改过 */
  private editOrig: string = '';
  /** 块内选区（工具条按它包裹标记） */
  @State blockSelStart: number = 0;
  @State blockSelEnd: number = 0;
  /** 当前选中的字数，界面上要露出来，否则用户不知道 B 会改哪儿 */
  @State selLen: number = 0;
  private lang: string = 'zh';
  private title: string = '';
  /** 整篇 wikitext（章节编辑时是原文，text 只是其中一节） */
  private fullText: string = '';
  private anchor: WpBodyAnchor = new WpBodyAnchor();
  private scroller: Scroller = new Scroller();
  private editor: TextAreaController = new TextAreaController();

  aboutToAppear(): void {
    WpAuth.load();
    this.signedIn = WpAuth.signedIn();
    this.hcBridge.setCallback((msg: string) => {
      this.onHCaptchaBridge(msg);
    });
    try {
      const raw: string = WpStore.readRaw('editSummaries', '');
      if (raw.length > 0) {
        const arr: string[] = JSON.parse(raw) as string[];
        const out: string[] = [];
        for (const one of arr) {
          if (one.length > 0 && out.indexOf(one) < 0) {
            out.push(one);
          }
        }
        this.summaryHistory = out.slice(0, 8);
      }
    } catch (err) {
      this.summaryHistory = [];
    }
    const p: WpPageParam | null = this.param;
    if (p !== null) {
      this.lang = p.lang;
      this.title = p.title;
      this.hint = p.hint;
      this.section = p.section;
      this.load();
    } else {
      this.loading = false;
    }
  }

  private async load(): Promise<void> {
    this.loading = true;
    const src: WpEditSource = await WpWiki.editSource(this.lang, this.title);
    const full: string = src.text;
    this.baseRevid = src.revid;
    this.editNotices = src.editNotices;
    this.canMinor = this.signedIn && src.canMinor;
    this.watchPage = src.watchDefault;
    this.editingAllowed = src.editingAllowed;
    this.blockedReason = src.blockedReason;
    if (src.error.length > 0) {
      this.msg = src.error;
    }
    this.fullText = full;
    if (this.section.length > 0) {
      this.text = WpEditPage.sectionBody(full, this.section);
      if (this.text.length === 0) {
        // 目录里的章节名来自渲染后的 HTML（简体），原文小节标题可能是繁体：
        // 归一化后仍对不上就说明这节没有独立小节，退回整篇编辑，别让人对着空白框保存
        this.section = '';
        this.text = full;
        this.summary = '';
        this.msg = '这一节在原文里没有独立小节，已切回整篇编辑';
      } else if (this.summary.length === 0) {
        this.summary = '/* ' + this.section + ' */ ';
      }
    } else {
      this.text = full;
      // 从「建议编辑」任务卡进来的，摘要先填上，别让人对着空摘要提交
      if (this.hint.length > 0 && this.summary.length === 0) {
        this.summary = '按建议编辑任务修改';
      }
    }
    this.loading = false;
    if (full.length === 0 && this.msg.length === 0) {
      this.msg = '没取到条目原文，请检查网络或代理';
    }
    if (this.editNotices.length > 0) {
      // 对齐官方：编辑提示默认自动弹出，也可从页面内再次打开
      setTimeout(() => {
        this.openSheet('notices');
      }, 450);
    }
    this.buildBlocks(this.text);
  }

  /** 记住最近摘要，下次编辑可直接点选 */
  private rememberSummary(text: string): void {
    const t: string = text.trim();
    if (t.length === 0) {
      return;
    }
    const next: string[] = [t];
    for (const one of this.summaryHistory) {
      if (one !== t && next.length < 8) {
        next.push(one);
      }
    }
    this.summaryHistory = next;
    WpStore.writeRaw('editSummaries', JSON.stringify(next));
  }

  /** 点摘要快捷词时保留章节前缀 */
  private applySummaryChip(text: string): void {
    let prefix: string = '';
    const end: number = this.summary.indexOf('*/ ');
    if (this.summary.startsWith('/*') && end >= 0) {
      prefix = this.summary.substring(0, end + 3);
    }
    this.summary = prefix + text;
  }

  private setPanelCollapsed(collapsed: boolean): void {
    if (this.panelCollapsed === collapsed) {
      return;
    }
    this.getUIContext().animateTo({ duration: 240, curve: Curve.EaseOut }, () => {
      this.panelCollapsed = collapsed;
    });
    WpHaptic.tap();
  }

  /** 图片验证码地址（优先用服务端给的 url，没有就按 FancyCaptcha 规则拼） */
  private captchaImageUrl(id: string, url: string): string {
    if (url.startsWith('http')) {
      return url;
    }
    if (url.startsWith('/')) {
      return WpAuth.base() + url;
    }
    return WpAuth.base() + '/w/index.php?title=Special:Captcha/image&wpCaptchaId=' + encodeURIComponent(id);
  }

  private async loadCaptchaImage(id: string, url: string): Promise<void> {
    this.captchaError = '';
    this.captchaImage = '';
    const buf: ArrayBuffer | null = await WpAuth.fetchBytes(this.captchaImageUrl(id, url));
    if (buf === null) {
      this.captchaError = '验证码图片加载失败，点图片重试';
      return;
    }
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const path: string = ctx.cacheDir + '/wikix_captcha_' + Date.now().toString() + '.png';
      const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE);
      fileIo.writeSync(file.fd, buf);
      fileIo.closeSync(file);
      this.captchaImage = 'file://' + path;
    } catch (err) {
      this.captchaError = '验证码图片保存失败，点图片重试';
    }
  }

  private async prepareCaptcha(res: WpEditResult): Promise<void> {
    this.captchaOn = true;
    this.captchaType = res.captchaType;
    this.captchaKey = res.captchaKey;
    this.captchaId = res.captchaId;
    this.captchaWord = '';
    this.captchaError = res.error;
    this.hcaptchaReady = false;
    this.hcaptchaLoading = false;
    this.hcaptchaMsg = '';
    if (this.captchaType === 'hcaptcha') {
      this.msg = '请完成人机验证';
      setTimeout(() => {
        if (this.captchaOn && this.captchaType === 'hcaptcha' && !this.hcaptchaReady) {
          this.openHCaptcha();
        }
      }, 350);
      return;
    }
    if (this.captchaId.length === 0) {
      this.captchaId = await WpWiki.newCaptchaId();
    }
    if (this.captchaId.length > 0) {
      await this.loadCaptchaImage(this.captchaId, res.captchaUrl);
    } else {
      this.captchaError = '取不到验证码，请稍后重试';
    }
  }

  // ── hCaptcha：官方使用 hCaptcha 组件；这里用 ArkWeb 加载 Wikimedia 的 hCaptcha 页面，
  //    通过 JS 桥拿 token，再作为 captchaword 提交（与官方 captchaid=null, captchaword=token 一致）──

  private hcSiteKey(): string {
    return this.captchaKey.length > 0 ? this.captchaKey : 'e11698d6-51ca-4980-875c-72309c6678cc';
  }

  private buildHCaptchaHtml(): string {
    const key: string = this.hcSiteKey();
    return '<!DOCTYPE html><html><head><meta charset="utf-8">' +
      '<meta name="viewport" content="width=device-width, initial-scale=1">' +
      '<style>html,body{margin:0;padding:0;height:100%;background:transparent;' +
      'display:flex;align-items:center;justify-content:center;}#cap{width:100%;display:flex;justify-content:center;}</style>' +
      '<script src="https://assets-hcaptcha.wikimedia.org/1/api.js?render=explicit&onload=wxReady" async defer></script>' +
      '<script>' +
      'var wxTried=false;' +
      'function wxRender(){if(wxTried||!window.hcaptcha){return;}wxTried=true;try{' +
      'hcaptcha.render("cap",{sitekey:"' + key + '",' +
      'callback:function(t){try{window.wxBridge.postMessage(JSON.stringify({type:"token",token:t}));}catch(e){}},' +
      '"error-callback":function(e){try{window.wxBridge.postMessage(JSON.stringify({type:"error",message:String(e)}));}catch(err){}return true;},' +
      '"expired-callback":function(){try{window.wxBridge.postMessage(JSON.stringify({type:"expired"}));}catch(e){}}});' +
      '}catch(e){try{window.wxBridge.postMessage(JSON.stringify({type:"error",message:String(e)}));}catch(err){}}}' +
      'function wxReady(){wxRender();}' +
      'var wxTimer=setInterval(function(){if(window.hcaptcha){wxRender();clearInterval(wxTimer);}},300);' +
      'setTimeout(function(){if(!wxTried){try{window.wxBridge.postMessage(JSON.stringify({type:"error",message:"加载超时"}));}catch(e){}}},20000);' +
      '</script></head><body><div id="cap"></div></body></html>';
  }

  private openHCaptcha(): void {
    this.hcaptchaLoading = true;
    this.hcaptchaMsg = '';
    this.hcaptchaReady = false;
    this.hcLoaded = false;
    this.openSheet('hcaptcha');
  }

  /** Web 组件的 controller 就绪后注入桥并加载 hCaptcha 页 */
  private loadHCaptcha(): void {
    if (this.hcLoaded) {
      return;
    }
    this.hcLoaded = true;
    try {
      try {
        this.hcController.deleteJavaScriptRegister('wxBridge');
      } catch (err) {
      }
      this.hcController.registerJavaScriptProxy(this.hcBridge, 'wxBridge', ['postMessage']);
      this.hcController.refresh();
      this.hcController.loadData(this.buildHCaptchaHtml(), 'text/html', 'UTF-8', 'https://meta.wikimedia.org/');
    } catch (err) {
      this.hcaptchaLoading = false;
      this.hcaptchaMsg = '人机验证加载失败，请重试';
    }
  }

  private onHCaptchaBridge(msg: string): void {
    try {
      const m: HCaptchaBridgeMsg = JSON.parse(msg) as HCaptchaBridgeMsg;
      const type: string = m.type ?? '';
      if (type === 'token') {
        const token: string = m.token ?? '';
        if (token.length > 0) {
          this.captchaWord = token;
          this.hcaptchaReady = true;
          this.hcaptchaLoading = false;
          this.hcaptchaMsg = '验证通过';
          this.msg = '人机验证已通过，可点保存提交';
          WpHaptic.tap();
          this.sheetShow = false;
        }
      } else if (type === 'error') {
        this.hcaptchaLoading = false;
        this.hcaptchaMsg = '验证失败：' + (m.message ?? '请重试');
      } else if (type === 'expired') {
        this.hcaptchaReady = false;
        this.captchaWord = '';
        this.hcaptchaLoading = false;
        this.hcaptchaMsg = '验证已过期，请重新验证';
      }
    } catch (err) {
    }
  }

  // ── 可视化编辑：wikitext ⇄ 块 ──────────────────────────────

  /** 从当前 text 重建块序列 */
  private buildBlocks(src: string): void {
    this.blocks = WpEditPage.parseBlocks(src);
    this.editIndex = -1;
    this.editRaw = '';
  }

  private static parseBlocks(src: string): WpVisBlock[] {
    const out: WpVisBlock[] = [];
    const lines: string[] = src.split('\n');
    let buf: string[] = [];
    let kind: string = 'p';
    const flush = () => {
      if (buf.length > 0) {
        out.push(new WpVisBlock(kind, buf.join('\n')));
        buf = [];
      }
      kind = 'p';
    };
    for (let i = 0; i < lines.length; i++) {
      const line: string = lines[i];
      const trimmed: string = line.trim();
      const level: number = WpEditPage.headingLevel(trimmed);
      if (level >= 2) {
        flush();
        out.push(new WpVisBlock('h', WpEditPage.headingText(trimmed), level));
        continue;
      }
      // 模板 / 表格 / 注释 / 图集：整段吞进来，交给源码模式，别把中间的行当正文
      const multi: boolean = trimmed.startsWith('{{') || trimmed.startsWith('{|')
        || trimmed.startsWith('<!--') || trimmed.startsWith('<gallery');
      if (multi) {
        flush();
        let close: string = '';
        let braceBalance: boolean = false;
        if (trimmed.startsWith('<gallery')) {
          close = '</gallery>';
        } else if (trimmed.startsWith('<!--')) {
          close = '-->';
        } else if (trimmed.startsWith('{|')) {
          close = '|}';
        } else {
          braceBalance = true;
        }
        const chunk: string[] = [line];
        const openAt: number = i;
        if (braceBalance) {
          let depth: number = WpEditPage.occur(line, '{{') - WpEditPage.occur(line, '}}');
          let k: number = i + 1;
          while (depth > 0 && k < lines.length && k - openAt < 200) {
            chunk.push(lines[k]);
            depth += WpEditPage.occur(lines[k], '{{') - WpEditPage.occur(lines[k], '}}');
            i = k;
            k++;
          }
        } else {
          let k: number = i + 1;
          while (chunk.join('\n').indexOf(close) < 0 && k < lines.length && k - openAt < 400) {
            chunk.push(lines[k]);
            i = k;
            k++;
          }
        }
        out.push(new WpVisBlock('tpl', chunk.join('\n')));
        continue;
      }
      // 独占一行的文件/分类链接：可视化里不该混进正文，交给源码
      if (/^\[\[(?:File|Image|Category|文件|图像|檔案|分类|分類):/i.test(trimmed)) {
        flush();
        // 图片说明经常跨很多行，只有方括号配平了才算这段结束；
        // 只吞第一行会把说明的尾巴当正文，编辑时出现「缺 [[ 却多出 ]]」的错乱
        const chunk: string[] = [line];
        const openAt: number = i;
        let depth: number = WpEditPage.occur(line, '[[') - WpEditPage.occur(line, ']]');
        let k: number = i + 1;
        while (depth > 0 && k < lines.length && k - openAt < 60) {
          chunk.push(lines[k]);
          depth += WpEditPage.occur(lines[k], '[[') - WpEditPage.occur(lines[k], ']]');
          i = k;
          k++;
        }
        out.push(new WpVisBlock('tpl', chunk.join('\n')));
        continue;
      }
      if (trimmed.length === 0) {
        flush();
        continue;
      }
      const bullet: boolean = trimmed.startsWith('*') || trimmed.startsWith('#')
        || trimmed.startsWith(';') || trimmed.startsWith(':');
      const want: string = bullet ? (trimmed.startsWith('#') ? 'ol' : 'ul') : 'p';
      if (kind !== want) {
        flush();
        kind = want;
      }
      buf.push(line);
    }
    flush();
    return out;
  }

  /** 只读块的标签：按原文给准确的名字，别一律叫「模板」 */
  private static tplLabel(raw: string): string {
    const t: string = raw.trim();
    if (t.startsWith('<gallery')) {
      return '图集 · 需切到源码改';
    }
    if (t.startsWith('{|')) {
      return '表格 · 需切到源码改';
    }
    if (/^\[\[(?:File|Image|Category|文件|图像|檔案|分类|分類):/i.test(t)) {
      return '图片 / 分类 · 需切到源码改';
    }
    if (t.startsWith('<!--')) {
      return '注释 · 需切到源码改';
    }
    return '模板 · 需切到源码改';
  }

  /** 统计子串出现次数（模板花括号配平用） */
  private static occur(s: string, sub: string): number {
    let n: number = 0;
    let from: number = 0;
    while (true) {
      const at: number = s.indexOf(sub, from);
      if (at < 0) {
        break;
      }
      n++;
      from = at + sub.length;
    }
    return n;
  }

  /** 块的可读文本：去掉内联标记，用来做「所见即所得」的展示 */
  private static plainOf(raw: string): string {
    let s: string = raw;
    s = s.replace(/<gallery[\s\S]*?<\/gallery>/gi, '[图集]');
    s = s.replace(/<ref[^>]*>[\s\S]*?<\/ref>/gi, '');
    s = s.replace(/<[^>]+>/g, '');
    // 文件/分类：整条吃掉，别把文件名和图注漏到正文里
    s = s.replace(/\[\[(?:File|Image|Category|文件|图像|檔案|分类|分類)[\s\S]*?\]\]/gi, '');
    s = s.replace(/\[\[[^\[\]]*\.(?:jpg|jpeg|png|gif|svg|webp|tif|tiff)[^\[\]]*\]\]/gi, '');
    s = s.replace(/\[\[[^\]|]*\|([^\]]+)\]\]/g, '$1');
    s = s.replace(/\[\[([^\]]+)\]\]/g, '$1');
    // 行内模板：外语链接 {{le|原文|显示}} 只留显示文字
    s = s.replace(/\{\{le\|[^|{}]*\|([^{}]+)\}\}/gi, '$1');
    // 其它行内模板（{{lang|nl|安東尼堡}}、{{nowrap|…}} 之类）取最后一个不带 = 的参数当显示文字，
    // 整条删掉会在正文里留下空括号
    s = s.replace(/\{\{([^{}]*)\}\}/g, (all: string, inner: string): string => {
      const parts: string[] = inner.split('|');
      for (let i = parts.length - 1; i >= 1; i--) {
        const p: string = parts[i].trim();
        if (p.length > 0 && p.indexOf('=') < 0) {
          return p;
        }
      }
      return '';
    });
    s = s.replace(/\[https?:\/\/[^\s\]]+\s*([^\]]*)\]/g, '$1');
    s = s.replace(/'''/g, '');
    s = s.replace(/''/g, '');
    s = s.replace(/&nbsp;/g, ' ');
    s = s.replace(/^[*#;:]+/gm, '');
    return s.trim();
  }

  /** 列表块每行前面挂的符号（保留原文的层级星号） */
  private static listPrefix(lines: string[], idx: number): string {
    const line: string = lines[idx];
    const m: RegExpMatchArray | null = line.match(/^([*#;:]+)\s*/);
    const marks: string = m === null ? '*' : m[1];
    const depth: number = Math.max(0, marks.length - 1);
    return '　'.repeat(depth) + (marks.startsWith('#') ? (idx + 1).toString() + '. ' : '• ');
  }

  /** 把块拼回 wikitext（保存与预览都用它） */
  private rebuildText(): string {
    const parts: string[] = [];
    for (const b of this.blocks) {
      if (b.kind === 'h') {
        const eq: string = '='.repeat(Math.min(6, Math.max(2, b.level)));
        parts.push(eq + ' ' + b.raw.trim() + ' ' + eq);
      } else if (b.kind === 'tpl') {
        parts.push(b.raw);
      } else {
        parts.push(b.raw);
      }
    }
    return parts.join('\n\n');
  }

  /** 数组内容变了要换引用，@State 才会重画 */
  private bump(): void {
    this.blocks = this.blocks.slice();
  }

  private openBlock(i: number): void {
    this.editIndex = i;
    // 可视化编辑只把可读文字交给输入框，不把 [[ ]] ''' ''' 甩到人脸上
    this.editOrig = this.blocks[i].raw;
    this.editRaw = WpEditPage.plainOf(this.blocks[i].raw);
    this.blockSelStart = 0;
    this.blockSelEnd = 0;
    this.selLen = 0;
  }

  private commitEdit(): void {
    if (this.editIndex < 0 || this.editIndex >= this.blocks.length) {
      this.editIndex = -1;
      return;
    }
    const b: WpVisBlock = this.blocks[this.editIndex];
    const plainOrig: string = WpEditPage.plainOf(this.blocks[this.editIndex].raw);
    if (this.editRaw.trim() === plainOrig.trim()) {
      // 文字没动：保留原来的链接加粗等标记，别白白洗成纯文本（标题块只留纯文字，等号由 rebuildText 拼）
      b.raw = b.kind === 'h' ? plainOrig.trim() : this.editOrig;
    } else if (b.kind === 'h') {
      // h 块的 raw 只存纯标题，等号由 rebuildText 统一拼
      b.raw = this.editRaw.replace(/\s+/g, ' ').trim();
    } else if (b.kind === 'ul' || b.kind === 'ol') {
      const rows: string[] = this.editRaw.split('\n');
      const out: string[] = [];
      for (let i = 0; i < rows.length; i++) {
        const r: string = rows[i].trim();
        if (r.length === 0) {
          continue;
        }
        out.push('* ' + r);
      }
      b.raw = out.join('\n');
    } else {
      b.raw = this.editRaw;
    }
    this.editIndex = -1;
    this.editRaw = '';
    this.editOrig = '';
    this.bump();
    this.text = this.rebuildText();
    WpHaptic.tap();
  }

  private moveBlock(i: number, delta: number): void {
    const j: number = i + delta;
    if (i < 0 || j < 0 || j >= this.blocks.length) {
      return;
    }
    const arr: WpVisBlock[] = this.blocks.slice();
    const tmp: WpVisBlock = arr[i];
    arr[i] = arr[j];
    arr[j] = tmp;
    this.blocks = arr;
    this.text = this.rebuildText();
    WpHaptic.tap();
  }

  private removeBlock(i: number): void {
    if (i < 0 || i >= this.blocks.length) {
      return;
    }
    const arr: WpVisBlock[] = this.blocks.slice();
    arr.splice(i, 1);
    this.blocks = arr;
    this.editIndex = -1;
    this.text = this.rebuildText();
    WpHaptic.tap();
  }

  private insertParagraph(i: number): void {
    const arr: WpVisBlock[] = this.blocks.slice();
    arr.splice(i + 1, 0, new WpVisBlock('p', '在这里写正文'));
    this.blocks = arr;
    this.text = this.rebuildText();
    this.openBlock(i + 1);
  }

  /** 工具条：把选中文字包上标记（块编辑态下用） */
  private blockWrap(before: string, after: string, placeholder: string): void {
    const s: number = Math.min(this.blockSelStart, this.blockSelEnd);
    const e: number = Math.max(this.blockSelStart, this.blockSelEnd);
    const cur: string = this.editRaw;
    const inner: string = s !== e ? cur.substring(s, e) : placeholder;
    this.editRaw = cur.substring(0, s) + before + inner + after + cur.substring(e);
    WpHaptic.tap();
  }

  /**
   * 块内加粗 / 斜体：选中了一段就只包选中的字（这才是可视化编辑的常规用法），
   * 没选区才退回整段。包完把光标留在标记之后，连续点不会叠加错位。
   */
  private inlineMark(before: string, after: string): void {
    const s: number = Math.min(this.blockSelStart, this.blockSelEnd);
    const e: number = Math.max(this.blockSelStart, this.blockSelEnd);
    if (e > s) {
      const inner: string = this.editRaw.substring(s, e);
      this.editRaw = this.editRaw.substring(0, s) + before + inner + after + this.editRaw.substring(e);
      this.blockSelStart = s + before.length + inner.length + after.length;
      this.blockSelEnd = this.blockSelStart;
      this.msg = '已给选中的 ' + inner.length.toString() + ' 个字加格式';
      WpHaptic.tap();
      return;
    }
    this.visualInline(before, after);
  }

  /** 标题级别：把当前块改成 / 改成别的标题级别 */
  private setHeading(level: number): void {
    const i: number = this.editIndex;
    if (i < 0 || i >= this.blocks.length) {
      return;
    }
    const b: WpVisBlock = this.blocks[i];
    b.kind = 'h';
    b.level = level;
    b.raw = WpEditPage.plainOf(b.raw).trim();
    this.bump();
    this.text = this.rebuildText();
    WpHaptic.tap();
  }

  /** 行首等号数量（== 标题 ==），非标题返回 0 */
  private static headingLevel(line: string): number {
    let n: number = 0;
    while (n < line.length && line.charAt(n) === '=') {
      n++;
    }
    if (n < 2 || n > 6) {
      return 0;
    }
    const rest: string = line.substring(n).trim();
    return rest.endsWith('==') ? n : 0;
  }

  private static headingText(line: string): string {
    let n: number = 0;
    while (n < line.length && line.charAt(n) === '=') {
      n++;
    }
    let s: string = line.substring(n).trim();
    while (s.endsWith('=')) {
      s = s.substring(0, s.length - 1).trim();
    }
    return s;
  }

  /** 取某一节的正文（不含标题行） */
  private static sectionBody(full: string, heading: string): string {
    const lines: string[] = full.split('\n');
    const start: number = WpEditPage.sectionStart(lines, heading);
    if (start < 0) {
      return '';
    }
    const end: number = WpEditPage.sectionEnd(lines, start);
    return lines.slice(start + 1, end).join('\n');
  }

  /** 章节名比对：目录给的可能是简体字形、原文是繁体，也有空格/全角差异 */
  private static sameHeading(a: string, b: string): boolean {
    const x: string = WpHz.toSimplified(a).replace(/\s+/g, '');
    const y: string = WpHz.toSimplified(b).replace(/\s+/g, '');
    return x.length > 0 && x === y;
  }

  private static sectionStart(lines: string[], heading: string): number {
    for (let i = 0; i < lines.length; i++) {
      const level: number = WpEditPage.headingLevel(lines[i]);
      if (level >= 2 && WpEditPage.sameHeading(WpEditPage.headingText(lines[i]), heading)) {
        return i;
      }
    }
    return -1;
  }

  private static sectionEnd(lines: string[], startLine: number): number {
    const level: number = WpEditPage.headingLevel(lines[startLine]);
    for (let j = startLine + 1; j < lines.length; j++) {
      const l: number = WpEditPage.headingLevel(lines[j]);
      if (l >= 2 && l <= level) {
        return j;
      }
    }
    return lines.length;
  }

  /** 当前编辑中的正文：可视化模式以块序列为准，源码模式直接用文本框 */
  private currentBody(): string {
    if (!this.visual) {
      return this.text;
    }
    // 还有块没点「完成」的，先把它落回块里，别丢改动
    if (this.editIndex >= 0 && this.editIndex < this.blocks.length) {
      this.blocks[this.editIndex].raw = this.editRaw;
      this.editIndex = -1;
    }
    this.text = this.rebuildText();
    return this.text;
  }

  /** 把改好的一节折回整篇 */
  private spliceSection(): string {
    const lines: string[] = this.fullText.split('\n');
    const start: number = WpEditPage.sectionStart(lines, this.section);
    if (start < 0) {
      return this.text;
    }
    const end: number = WpEditPage.sectionEnd(lines, start);
    const head: string[] = lines.slice(0, start + 1);
    const tail: string[] = lines.slice(end);
    return head.concat(this.text.split('\n')).concat(tail).join('\n');
  }

  /** 预览：把 wikitext 交给 MediaWiki 渲染成 HTML，再走同一套原生排版 */
  private async preview(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.msg = '正在生成预览…';
    const url: string = WpApi.baseUrl(this.lang) + '/w/api.php';
    const src: string = this.section.length > 0 ? this.spliceSection() : this.currentBody();
    const body: string = 'action=parse&format=json&formatversion=2&prop=text&title=' +
      encodeURIComponent(this.title) + '&text=' + encodeURIComponent(src) +
      '&disableeditsection=1&disablelimitreport=1';
    const resp: WpResponse = await WpHttp.call(http.RequestMethod.POST, url,
      { 'Content-Type': 'application/x-www-form-urlencoded' }, body);
    this.busy = false;
    if (resp.body.length === 0) {
      this.msg = '预览失败：没有收到服务器响应';
      return;
    }
    const m: RegExpMatchArray | null = resp.body.match(/"text"\s*:\s*"((?:[^"\\]|\\.)*)"/);
    if (m === null || m.length < 2) {
      this.msg = '预览失败：返回内容里没有正文（可能触发了语法错误）';
      return;
    }
    let html: string = '';
    try {
      html = JSON.parse('"' + m[1] + '"') as string;
    } catch (err) {
      html = m[1];
    }
    this.previewDoc = WpWikiDocParser.parse(html);
    this.msg = '';
    this.openSheet('preview');
  }

  private async refreshCaptcha(): Promise<void> {
    if (this.captchaType === 'hcaptcha') {
      this.captchaWord = '';
      this.hcaptchaReady = false;
      this.openHCaptcha();
      return;
    }
    this.captchaId = await WpWiki.newCaptchaId();
    this.captchaWord = '';
    if (this.captchaId.length > 0) {
      await this.loadCaptchaImage(this.captchaId, '');
    } else {
      this.captchaError = '取不到验证码，请稍后重试';
    }
  }

  private async save(): Promise<void> {
    if (this.busy) {
      return;
    }
    if (!this.signedIn) {
      this.msg = '先登录才能保存';
      return;
    }
    if (!this.editingAllowed) {
      this.msg = this.blockedReason.length > 0 ? this.blockedReason : '当前账号不能编辑此页面';
      return;
    }
    if (this.summary.trim().length === 0) {
      this.msg = '请先填写编辑摘要';
      return;
    }
    if (this.captchaOn && this.captchaWord.trim().length === 0) {
      this.captchaError = this.captchaType === 'hcaptcha' ? '请先完成人机验证' : '请输入验证码';
      if (this.captchaType === 'hcaptcha') {
        this.hcaptchaMsg = this.captchaError;
      }
      return;
    }
    this.busy = true;
    this.msg = '正在保存…';
    const finalText: string = this.section.length > 0 ? this.spliceSection() : this.currentBody();
    const opts: WpEditSaveOpts = new WpEditSaveOpts();
    opts.minor = this.minor && this.canMinor;
    opts.watchPage = this.watchPage;
    opts.baseRevid = this.baseRevid;
    opts.tags = this.section.length > 0 ? 'app-section-source' : 'app-full-source';
    opts.captchaId = this.captchaOn && this.captchaType !== 'hcaptcha' ? this.captchaId : '';
    opts.captchaWord = this.captchaOn ? this.captchaWord.trim() : '';
    const res: WpEditResult = await WpWiki.save(this.lang, this.title, finalText, this.summary, opts);
    this.busy = false;
    if (res.success) {
      this.captchaOn = false;
      this.captchaWord = '';
      this.hcaptchaReady = false;
      this.rememberSummary(this.summary);
      WpHaptic.tap();
      AppStorage.setOrCreate('wpReloadRev', Date.now());
      this.getUIContext().getPromptAction().showToast({ message: '已保存到维基百科' });
      WpNav.back();
      return;
    }
    if (res.captchaType.length > 0) {
      await this.prepareCaptcha(res);
      return;
    }
    if (res.error.length > 0) {
      this.msg = res.error;
      if (this.captchaOn) {
        this.captchaError = res.error;
        if (res.error.indexOf('验证码') >= 0) {
          await this.refreshCaptcha();
        }
      }
      return;
    }
    this.msg = '保存失败，请稍后重试';
  }

  @Builder
  header() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Column({ space: 2 }) {
        Text('编辑')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
          .letterSpacing(-0.3)
        Text(this.section.length > 0 ?
            WpApi.display(this.title) + ' · ' + WpApi.display(this.section) : WpApi.display(this.title))
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text(this.busy ? '保存中' : '保存')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.busy ? $r('sys.color.font_tertiary') : $r('app.color.wp_brand'))
        .padding({ left: 10, right: 4 })
        .onClick(() => {
          this.save();
        })
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  previewSheet() {
    Column() {
      Row() {
        Text('预览')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 20, right: 56, top: 10, bottom: 6 })

      WpArticleBody({
        doc: this.previewDoc,
        anchor: this.anchor,
        scroller: this.scroller,
        title: '',
        desc: '',
        headerPad: 8
      })
        .layoutWeight(1)
        .width('100%')
    }
    .width('100%')
    .height('100%')
  }

  /** 段落开头独占整行的模板/注释（如 {{Expand|time=…}}）不算正文：改格式时要原样保留 */
  private splitHead(raw: string): string[] {
    const lines: string[] = raw.split('\n');
    let i: number = 0;
    const head: string[] = [];
    while (i < lines.length) {
      const t: string = lines[i].trim();
      if (t.length === 0 || (t.startsWith('{{') && t.endsWith('}}')) ||
        (t.startsWith('<!--') && t.endsWith('-->'))) {
        head.push(lines[i]);
        i++;
        continue;
      }
      break;
    }
    return [head.join('\n'), lines.slice(i).join('\n')];
  }

  /** 可视化：整段加行内标记（再点一次取消）。正文里已有链接/加粗时不硬套，避免覆盖 */
  private visualInline(before: string, after: string): void {
    if (this.editIndex < 0 || this.editIndex >= this.blocks.length) {
      return;
    }
    const b: WpVisBlock = this.blocks[this.editIndex];
    const sp: string[] = this.splitHead(b.raw);
    const head: string = sp[0];
    const body: string = sp[1].trim();
    const name: string = before === "\'\'\'" ? '加粗' : before === '<mark>' ? '高亮' : '斜体';
    if (body.length === 0) {
      this.msg = '这段只有模板，没有可' + name + '的正文';
      this.blocks = this.blocks.slice();
      return;
    }
    const glued: string = (head.length > 0 ? head + '\n' : '');
    // 再点一次取消
    if (body.length > before.length + after.length && body.startsWith(before) && body.endsWith(after)) {
      const bare: string = body.substring(before.length, body.length - after.length);
      b.raw = glued + bare;
      this.editOrig = b.raw;
      this.editRaw = bare;
      this.msg = '';
      this.blocks = this.blocks.slice();
      this.bump();
      WpHaptic.tap();
      return;
    }
    if (body.indexOf('[[') >= 0 || body.indexOf("'''") >= 0 || body.indexOf("''") >= 0) {
      this.msg = '整段里已经有链接或加粗标记：删掉原标记再来，或选中几个字只改这几个字';
      this.getUIContext().getPromptAction().showToast({ message: this.msg });
      this.blocks = this.blocks.slice();
      return;
    }
    b.raw = glued + before + body + after;
    this.editOrig = b.raw;
    this.editRaw = body;
    this.msg = '';
    this.blocks = this.blocks.slice();
    this.bump();
    WpHaptic.tap();
  }

  /** 可视化：把整段文字做成指向某条目的内链 */
  private applyLinkVisual(): void {
    const target: string = this.linkTarget.trim();
    if (target.length === 0 || this.editIndex < 0 || this.editIndex >= this.blocks.length) {
      this.linkOpen = false;
      return;
    }
    const b: WpVisBlock = this.blocks[this.editIndex];
    // 块内有选区：只把选中的那几个字做成内链，这是可视化编辑里最常见的做法
    const s: number = Math.min(this.blockSelStart, this.blockSelEnd);
    const e: number = Math.max(this.blockSelStart, this.blockSelEnd);
    if (e > s && this.editRaw.length >= e) {
      const inner: string = this.editRaw.substring(s, e);
      this.editRaw = this.editRaw.substring(0, s) + '[[' + target + '|' + inner + ']]' + this.editRaw.substring(e);
      this.msg = '已把选中的「' + inner + '」链到「' + target + '」';
      this.blockSelStart = 0;
      this.blockSelEnd = 0;
      this.selLen = 0;
      this.linkOpen = false;
      this.linkTarget = '';
      WpHaptic.tap();
      return;
    }
    const sp: string[] = this.splitHead(b.raw);
    const head: string = sp[0];
    const body: string = sp[1].trim();
    if (body.length === 0) {
      this.msg = '这段只有模板，没有可加链接的正文';
      this.linkOpen = false;
      this.blocks = this.blocks.slice();
      return;
    }
    if (body.indexOf('[[|') >= 0 && body.startsWith('[[') && body.endsWith(']]')) {
      this.msg = '这段已经是内链了';
      this.linkOpen = false;
      this.blocks = this.blocks.slice();
      return;
    }
    b.raw = (head.length > 0 ? head + '\n' : '') + '[[' + target + '|' + body + ']]';
    this.editOrig = b.raw;
    this.editRaw = body;
    this.msg = '';
    this.blocks = this.blocks.slice();
    this.bump();
    this.linkOpen = false;
    this.linkTarget = '';
    WpHaptic.tap();
  }

  /** 工具条插入：有选区就包住选中文字，没选区就插入模板并把光标放中间 */
  private wrap(before: string, after: string, placeholder: string): void {
    const s: number = Math.min(this.selStart, this.selEnd);
    const e: number = Math.max(this.selStart, this.selEnd);
    const text: string = this.text;
    const inner: string = s !== e ? text.substring(s, e) : placeholder;
    const next: string = text.substring(0, s) + before + inner + after + text.substring(e);
    this.text = next;
    this.selStart = s + before.length;
    this.selEnd = s + before.length + inner.length;
    this.editor.caretPosition(this.selEnd);
    WpHaptic.tap();
  }

  /** 行首符号（标题、列表、签名）不需要成对 */
  private prefix(sign: string): void {
    const text: string = this.text;
    // 落到当前行行首
    let at: number = Math.min(this.selStart, text.length);
    while (at > 0 && text.charAt(at - 1) !== '\n') {
      at--;
    }
    const next: string = text.substring(0, at) + sign + text.substring(at);
    this.text = next;
    this.selStart = at + sign.length;
    this.selEnd = this.selStart;
    this.editor.caretPosition(this.selEnd);
    WpHaptic.tap();
  }

  @Builder
  toolChip(cmd: string) {
    Text(cmd === 'bold' ? '粗体' : cmd === 'italic' ? '斜体' : cmd === 'highlight' ? '高亮' : cmd === 'link' ? '内链' :
      cmd === 'ext' ? '外链' : cmd === 'ref' ? '引用' : cmd === 'h2' ? '二级标题' :
      cmd === 'list' ? '列表' : cmd === 'find' ? '查找' : cmd === 'template' ? '模板' : cmd === 'media' ? '图片' : '签名')
      .fontSize(13)
      .fontColor($r('sys.color.font_primary'))
      .height(32)
      .padding({ left: 12, right: 12 })
      .borderRadius(10)
      .backgroundColor($r('sys.color.comp_background_tertiary'))
      .textAlign(TextAlign.Center)
      .onClick(() => {
        this.applyTool(cmd);
      })
  }

  private applyTool(cmd: string): void {
    if (cmd === 'find') {
      if (this.visual) {
        // 查找在源码编辑器里进行：先落回整篇源码
        this.text = this.currentBody();
        this.editIndex = -1;
        this.visual = false;
      }
      this.findOpen = true;
      this.findMsg = '';
      return;
    }
    if (cmd === 'template') {
      this.openInsert('template');
      return;
    }
    if (cmd === 'media') {
      this.openInsert('media');
      return;
    }
    // 可视化模式：工具条作用于正在编辑的这一块，不用管全文与光标位置
    if (this.visual) {
      if (this.editIndex < 0) {
        this.msg = '先点一段正文或小标题，再用工具条改它';
        return;
      }
      this.msg = '';
      if (cmd === 'bold') {
        this.visualInline("\'\'\'", "\'\'\'");
        return;
      }
      if (cmd === 'italic') {
        this.visualInline("\'\'", "\'\'");
        return;
      }
      if (cmd === 'highlight') {
        this.inlineMark('<mark>', '</mark>');
        return;
      }
      if (cmd === 'link') {
        this.linkOpen = true;
        this.linkTarget = '';
        return;
      }
      if (cmd === 'ext') {
        this.blockWrap('[', ']', 'https://example.com 标题');
        return;
      }
      if (cmd === 'ref') {
        this.blockWrap('<ref>', '</ref>', '来源');
        return;
      }
      if (cmd === 'h2') {
        this.setHeading(2);
      } else if (cmd === 'list') {
        const rows: string[] = this.editRaw.split('\n');
        const out: string[] = [];
        for (let r = 0; r < rows.length; r++) {
          const t: string = rows[r].trim();
          if (t.length > 0) {
            out.push('* ' + t);
          }
        }
        this.editRaw = out.join('\n');
      } else if (cmd === 'sign') {
        this.editRaw = this.editRaw + '~~~~';
      }
      return;
    }
    if (cmd === 'bold') {
      this.wrap('\'\'\'', '\'\'\'', '粗体文字');
    } else if (cmd === 'italic') {
      this.wrap('\'\'', '\'\'', '斜体文字');
    } else if (cmd === 'highlight') {
      this.wrap('<mark>', '</mark>', '高亮文本');
    } else if (cmd === 'link') {
      this.wrap('[[', ']]', '条目名');
    } else if (cmd === 'ext') {
      this.wrap('[', ']', 'https://example.com 标题');
    } else if (cmd === 'ref') {
      this.wrap('<ref>', '</ref>', '来源');
    } else if (cmd === 'h2') {
      this.prefix('== ');
    } else if (cmd === 'list') {
      this.prefix('* ');
    } else if (cmd === 'sign') {
      this.wrap('~~~~', '', '');
    }
  }

  @Builder
  toolBar() {
    Scroll() {
      Row({ space: 6 }) {
        this.toolChip('bold')
        this.toolChip('italic')
        this.toolChip('highlight')
        this.toolChip('link')
        this.toolChip('ext')
        this.toolChip('ref')
        this.toolChip('find')
        this.toolChip('h2')
        this.toolChip('list')
        this.toolChip('template')
        this.toolChip('media')
        this.toolChip('sign')
      }
      .padding({ top: 2, bottom: 8 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .align(Alignment.Start)
  }

  @Builder
  modeSwitch() {
    Row() {
      Text('可视化')
        .fontSize(13)
        .fontWeight(this.visual ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.visual ? $r('app.color.wp_on_brand') : $r('sys.color.font_secondary'))
        .height(30)
        .padding({ left: 14, right: 14 })
        .borderRadius(15)
        .backgroundColor(this.visual ? $r('app.color.wp_brand') : Color.Transparent)
        .textAlign(TextAlign.Center)
        .onClick(() => {
          if (!this.visual) {
            this.visual = true;
            this.buildBlocks(this.text);
          }
        })
      Text('源码')
        .fontSize(13)
        .fontWeight(!this.visual ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(!this.visual ? $r('app.color.wp_on_brand') : $r('sys.color.font_secondary'))
        .height(30)
        .padding({ left: 14, right: 14 })
        .borderRadius(15)
        .backgroundColor(!this.visual ? $r('app.color.wp_brand') : Color.Transparent)
        .textAlign(TextAlign.Center)
        .onClick(() => {
          if (this.visual) {
            // 切源码：先把块拼回整篇，避免丢改动
            this.text = this.currentBody();
            this.editIndex = -1;
            this.visual = false;
          }
        })
    }
    .padding(3)
    .borderRadius(18)
    .backgroundColor($r('sys.color.comp_background_tertiary'))
    .margin({ bottom: 8 })
  }

  /** 单块的展示文字（列表块按行拆开，标题块只显示文字） */
  @Builder
  blockView(b: WpVisBlock, i: number) {
    Column({ space: 4 }) {
      if (b.kind === 'h') {
        Row({ space: 8 }) {
          Text('H' + b.level.toString())
            .fontSize(10)
            .fontColor($r('app.color.wp_brand'))
            .padding({ left: 6, right: 6, top: 1, bottom: 1 })
            .borderRadius(6)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
          Text(WpEditPage.plainOf(b.raw))
            .fontSize(b.level === 2 ? 21 : b.level === 3 ? 18 : 16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary'))
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      } else if (b.kind === 'tpl') {
        Text(WpEditPage.tplLabel(b.raw))
          .fontSize(11)
          .fontColor($r('sys.color.font_tertiary'))
        Text(WpEditPage.plainOf(b.raw).replace(/\s+/g, ' ').substring(0, 60))
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      } else if (b.kind === 'ul' || b.kind === 'ol') {
        ForEach(b.raw.split('\n'), (line: string, li: number) => {
          Row({ space: 6 }) {
            Text(b.kind === 'ol' ? (li + 1).toString() + '.' : '•')
              .fontSize(13)
              .fontColor($r('sys.color.font_secondary'))
            Text(WpEditPage.plainOf(line))
              .fontSize(15)
              .lineHeight(24)
              .fontColor($r('sys.color.font_primary'))
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        }, (line: string, li: number) => 'li_' + i.toString() + '_' + li.toString() + '_' + line.length.toString())
      } else {
        Text(WpEditPage.plainOf(b.raw))
          .fontSize(15)
          .lineHeight(25)
          .fontColor($r('sys.color.font_primary'))
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .borderRadius(12)
    .backgroundColor(this.editIndex === i ? $r('sys.color.comp_background_secondary') : Color.Transparent)
  }

  /** 可视化列表：每块点一下就地改，右侧是块操作 */
  @Builder
  visualList() {
    List({ space: 2 }) {
      ForEach(this.blocks, (b: WpVisBlock, i: number) => {
        ListItem() {
          Column({ space: 6 }) {
            if (this.editIndex === i) {
              if (this.msg.length > 0) {
                Text(this.msg)
                  .fontSize(12)
                  .lineHeight(17)
                  .fontColor($r('app.color.wp_brand'))
                  .width('100%')
              }
              if (WpEditPage.plainOf(b.raw).trim() !== b.raw.trim()) {
                Text('这段原文带链接/加粗：选中几个字点 B / I / 高亮 只改这几个字；整段改文字会变纯文本，要保留原有格式点「切源码」')
                  .fontSize(11)
                  .lineHeight(16)
                  .fontColor($r('sys.color.font_secondary'))
                  .width('100%')
              }
              if (this.selLen > 0) {
                Text('已选中 ' + this.selLen.toString() + ' 个字：点 B / I / 高亮 / 链接 只改这一段选中文字')
                  .fontSize(11)
                  .lineHeight(16)
                  .fontColor($r('app.color.wp_brand'))
                  .width('100%')
              }
              Scroll() {
                Row({ space: 6 }) {
                  this.miniChip('B', () => {
                    this.inlineMark("\'\'\'", "\'\'\'");
                  })
                  this.miniChip('I', () => {
                    this.inlineMark("\'\'", "\'\'");
                  })
                  this.miniChip('高亮', () => {
                    this.inlineMark('<mark>', '</mark>');
                  })
                  this.miniChip('链接', () => {
                    this.linkOpen = !this.linkOpen;
                    this.linkTarget = '';
                  })
                  this.miniChip('H2', () => {
                    this.setHeading(2);
                  })
                  this.miniChip('H3', () => {
                    this.setHeading(3);
                  })
                  this.miniChip('正文', () => {
                    const cur: WpVisBlock = this.blocks[i];
                    cur.kind = 'p';
                    cur.level = 0;
                    this.bump();
                  })
                  this.miniChip('列表', () => {
                    const cur: WpVisBlock = this.blocks[i];
                    cur.kind = 'ul';
                    cur.level = 0;
                    this.bump();
                  })
                  this.miniChip('切源码', () => {
                    this.commitEdit();
                    this.visual = false;
                    this.text = this.currentBody();
                    this.editIndex = -1;
                  })
                }
                .padding({ right: 10 })
              }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .width('100%')
              .align(Alignment.Start)

              if (this.linkOpen) {
                Row({ space: 8 }) {
                  TextInput({ placeholder: '链接到哪个条目', text: this.linkTarget })
                    .layoutWeight(1)
                    .height(34)
                    .fontSize(13)
                    .onChange((v: string) => {
                      this.linkTarget = v;
                    })
                  Text(this.selLen > 0 ? '链到选中文字' : '整段加链接')
                    .fontSize(12)
                    .fontColor(Color.White)
                    .height(34)
                    .padding({ left: 12, right: 12 })
                    .borderRadius(8)
                    .backgroundColor($r('app.color.wp_brand'))
                    .textAlign(TextAlign.Center)
                    .onClick(() => {
                      this.applyLinkVisual();
                    })
                }
                .width('100%')
              }

              TextArea({ placeholder: b.kind === 'h' ? '小标题' : '正文', text: $$this.editRaw })
                .width('100%')
                .constraintSize({ minHeight: 96 })
                .fontSize(14)
                .fontColor($r('sys.color.font_primary'))
                .backgroundColor($r('sys.color.comp_background_list_card'))
                .borderRadius(10)
                .padding(10)
                .onChange((v: string) => {
                  this.editRaw = v;
                })
                .onTextSelectionChange((s: number, e: number) => {
                  // 点工具条时输入框会先失焦并回传 0,0，这里不让它覆盖掉刚刚选中的范围
                  if (e > s) {
                    this.blockSelStart = s;
                    this.blockSelEnd = e;
                    this.selLen = e - s;
                  } else if (e === s) {
                    this.selLen = 0;
                  }
                })

              Scroll() {
                Row({ space: 6 }) {
                  this.miniChip('完成', () => {
                    this.commitEdit();
                  })
                  this.miniChip('上移', () => {
                    this.moveBlock(i, -1);
                  })
                  this.miniChip('下移', () => {
                    this.moveBlock(i, 1);
                  })
                  this.miniChip('删除', () => {
                    this.removeBlock(i);
                  })
                  this.miniChip('插入段落', () => {
                    this.insertParagraph(i);
                  })
                }
                .padding({ right: 10 })
              }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .width('100%')
              .align(Alignment.Start)
            } else {
              this.blockView(b, i)
            }
          }
          .width('100%')
          .onClick(() => {
            if (this.editIndex !== i) {
              this.openBlock(i);
            }
          })
        }
      }, (b: WpVisBlock, i: number) => 'blk_' + i.toString() + '_' + b.kind + '_' + b.raw.length.toString() +
        (this.editIndex === i ? (this.linkOpen ? '_l1' : '_l0') : ''))
    }
    .layoutWeight(1)
    .width('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .backgroundColor($r('sys.color.comp_background_tertiary'))
    .borderRadius(14)
    .padding(6)
  }

  @Builder
  miniChip(label: string, act: () => void) {
    Text(label)
      .fontSize(12)
      .fontColor($r('sys.color.font_primary'))
      .height(30)
      .padding({ left: 10, right: 10 })
      .borderRadius(9)
      .backgroundColor($r('sys.color.comp_background_tertiary'))
      .textAlign(TextAlign.Center)
      .onClick(act)
  }

  private openSheet(mode: string): void {
    this.sheetMode = mode;
    this.sheetShow = true;
    this.previewOn = mode === 'preview';
  }

  /** 打开插入模板 / 图片面板 */
  private openInsert(tab: string): void {
    this.insertTab = tab;
    this.tplError = '';
    this.mediaError = '';
    if (tab === 'template') {
      this.tplQuery = '';
      this.tplResults = [];
      this.tplPicked = '';
      this.tplData = new WpTemplateData();
      this.tplValues = [];
    } else {
      this.mediaQuery = '';
      this.mediaResults = [];
      this.backMedia();
    }
    this.openSheet('insert');
  }

  private trimNs(title: string, prefixRe: RegExp): string {
    return title.replace(prefixRe, '').trim();
  }

  private templateName(): string {
    const raw: string = this.tplData.title.length > 0 ? this.tplData.title : this.tplPicked;
    return raw.replace(/^(Template|模板)\s*:\s*/i, '').trim();
  }

  private async runTplSearch(): Promise<void> {
    if (this.tplSearching) {
      return;
    }
    const q: string = this.tplQuery.trim();
    if (q.length === 0) {
      this.tplError = '请输入模板名或关键词';
      return;
    }
    this.tplSearching = true;
    this.tplError = '';
    this.tplResults = await WpWiki.searchTemplates(this.lang, q);
    this.tplSearching = false;
    if (this.tplResults.length === 0) {
      this.tplError = '没有找到匹配的模板';
    }
  }

  private async pickTemplate(item: WpTemplateItem): Promise<void> {
    if (this.tplLoading) {
      return;
    }
    this.tplPicked = item.title;
    this.tplLoading = true;
    this.tplError = '';
    const td: WpTemplateData = await WpWiki.templateData(this.lang, item.title);
    const vals: string[] = [];
    for (let i = 0; i < td.params.length; i++) {
      vals.push('');
    }
    this.tplData = td;
    this.tplValues = vals;
    this.tplLoading = false;
    if (td.params.length === 0) {
      this.tplError = '此模板没有参数说明，将直接插入 {{' + this.templateName() + '}}';
    }
  }

  private backTpl(): void {
    this.tplPicked = '';
    this.tplData = new WpTemplateData();
    this.tplValues = [];
    this.tplError = '';
  }

  private buildTemplateSnippet(): string {
    const name: string = this.templateName();
    let out: string = '{{' + name;
    const params: WpTemplateParam[] = this.tplData.params;
    for (let i = 0; i < params.length; i++) {
      if (i >= this.tplValues.length) {
        break;
      }
      const v: string = this.tplValues[i].replace(/\n/g, ' ').trim();
      if (v.length === 0) {
        continue;
      }
      const key: string = params[i].name;
      if (/^\d+$/.test(key)) {
        out += '|' + v;
      } else {
        out += '|' + key + '=' + v;
      }
    }
    out += '}}';
    return out;
  }

  private async runMediaSearch(): Promise<void> {
    if (this.mediaSearching) {
      return;
    }
    const q: string = this.mediaQuery.trim();
    if (q.length === 0) {
      this.mediaError = '请输入图片关键词';
      return;
    }
    this.mediaSearching = true;
    this.mediaError = '';
    this.mediaResults = await WpWiki.searchMedia(q);
    this.mediaSearching = false;
    if (this.mediaResults.length === 0) {
      this.mediaError = 'Commons 上没有找到匹配的图片';
    }
  }

  private pickMedia(item: WpMediaItem): void {
    this.mediaPicked = item.title;
    this.mediaThumb = item.thumb;
    this.mediaCaption = '';
    this.mediaAlt = '';
    this.mediaPos = 'right';
    this.mediaType = 'thumb';
    this.mediaWidth = '';
    this.mediaHeight = '';
    this.mediaError = '';
  }

  private backMedia(): void {
    this.mediaPicked = '';
    this.mediaThumb = '';
    this.mediaCaption = '';
    this.mediaAlt = '';
    this.mediaPos = 'right';
    this.mediaType = 'thumb';
    this.mediaWidth = '';
    this.mediaHeight = '';
    this.mediaError = '';
  }

  private mediaFileName(): string {
    return this.mediaPicked.replace(/^(File|文件|Image|图像)\s*:\s*/i, '').trim();
  }

  private cleanField(s: string): string {
    return s.replace(/\|/g, '&#124;').replace(/\n/g, ' ').trim();
  }

  private buildMediaSnippet(): string {
    const parts: string[] = [];
    parts.push('File:' + this.mediaFileName());
    if (this.mediaType === 'frameless') {
      parts.push('frameless');
    } else if (this.mediaType === 'frame') {
      parts.push('frame');
    } else if (this.mediaType === 'thumb') {
      parts.push('thumb');
    }
    if (this.mediaPos !== 'none') {
      parts.push(this.mediaPos);
    }
    const w: string = this.mediaWidth.trim();
    const h: string = this.mediaHeight.trim();
    const wOk: boolean = /^\d+$/.test(w) && parseInt(w) > 0;
    const hOk: boolean = /^\d+$/.test(h) && parseInt(h) > 0;
    if (this.mediaType !== 'frame' && this.mediaType !== 'basic') {
      if (wOk && hOk) {
        parts.push(w + 'x' + h + 'px');
      } else if (wOk) {
        parts.push(w + 'px');
      } else if (hOk) {
        parts.push('x' + h + 'px');
      }
    }
    const alt: string = this.cleanField(this.mediaAlt);
    if (alt.length > 0) {
      parts.push('alt=' + alt);
    }
    const cap: string = this.cleanField(this.mediaCaption);
    if (cap.length > 0) {
      parts.push(cap);
    }
    return '[[' + parts.join('|') + ']]';
  }

  /** 把模板/图片 wikitext 插到当前编辑位置（源码光标处；可视化当前块或末尾新段） */
  private insertSnippet(snippet: string): void {
    if (this.visual) {
      if (this.editIndex >= 0 && this.editIndex < this.blocks.length) {
        const cur: string = this.editRaw;
        const sep: string = cur.length > 0 && !cur.endsWith('\n') ? '\n' : '';
        this.editRaw = cur + sep + snippet;
        this.msg = '已插入到当前段落';
      } else {
        const arr: WpVisBlock[] = this.blocks.slice();
        arr.push(new WpVisBlock('p', snippet));
        this.blocks = arr;
        this.editIndex = -1;
        this.editRaw = '';
        this.text = this.rebuildText();
        this.msg = '已插入到正文末尾';
      }
    } else {
      const t: string = this.text;
      const at: number = Math.max(0, Math.min(this.selStart, t.length));
      const before: string = t.substring(0, at);
      const after: string = t.substring(at);
      const pre: string = before.length > 0 && !before.endsWith('\n') ? '\n' : '';
      const post: string = after.length > 0 && !after.startsWith('\n') ? '\n' : '';
      const ins: string = pre + snippet + post;
      this.text = before + ins + after;
      const caret: number = before.length + ins.length;
      this.selStart = caret;
      this.selEnd = caret;
      this.editor.caretPosition(caret);
      this.msg = '已插入到光标处';
    }
    this.bump();
    WpHaptic.tap();
    this.getUIContext().getPromptAction().showToast({ message: this.msg });
  }

  private insertTemplateDone(): void {
    const snippet: string = this.buildTemplateSnippet();
    this.insertSnippet(snippet);
    this.sheetShow = false;
  }

  private insertMediaDone(): void {
    if (this.mediaPicked.length === 0) {
      return;
    }
    const snippet: string = this.buildMediaSnippet();
    this.insertSnippet(snippet);
    this.sheetShow = false;
  }

  /** 源码查找：从当前选区往后找，找不到回到开头 */
  private findNext(): void {
    const q: string = this.findQuery;
    if (q.length === 0) {
      this.findMsg = '先输入要查找的内容';
      return;
    }
    const t: string = this.text;
    let from: number = Math.max(0, Math.min(this.selEnd, t.length));
    let idx: number = t.indexOf(q, from);
    if (idx < 0 && from > 0) {
      idx = t.indexOf(q, 0);
    }
    if (idx < 0) {
      this.findMsg = '未找到「' + q + '」';
      return;
    }
    this.editor.setTextSelection(idx, idx + q.length);
    this.selStart = idx;
    this.selEnd = idx + q.length;
    this.findMsg = '已定位到第 ' + (idx + 1).toString() + ' 个字符';
    WpHaptic.tap();
  }

  private findPrev(): void {
    const q: string = this.findQuery;
    if (q.length === 0) {
      this.findMsg = '先输入要查找的内容';
      return;
    }
    const t: string = this.text;
    const upto: number = Math.max(0, Math.min(this.selStart - 1, t.length));
    let idx: number = upto > 0 ? t.lastIndexOf(q, upto) : -1;
    if (idx < 0) {
      idx = t.lastIndexOf(q);
    }
    if (idx < 0) {
      this.findMsg = '未找到「' + q + '」';
      return;
    }
    this.editor.setTextSelection(idx, idx + q.length);
    this.selStart = idx;
    this.selEnd = idx + q.length;
    this.findMsg = '已定位到第 ' + (idx + 1).toString() + ' 个字符';
    WpHaptic.tap();
  }

  private replaceCurrent(): void {
    const q: string = this.findQuery;
    if (q.length === 0) {
      this.findMsg = '先输入要查找的内容';
      return;
    }
    const t: string = this.text;
    const s: number = Math.min(this.selStart, this.selEnd);
    const e: number = Math.max(this.selStart, this.selEnd);
    if (e > s && t.substring(s, e) === q) {
      const rep: string = this.findReplace;
      this.text = t.substring(0, s) + rep + t.substring(e);
      const caret: number = s + rep.length;
      this.selStart = caret;
      this.selEnd = caret;
      this.editor.caretPosition(caret);
      this.findMsg = '已替换 1 处';
      WpHaptic.tap();
      return;
    }
    // 当前没选中匹配项：先定位到下一处
    this.findNext();
    this.findMsg = this.findMsg.startsWith('未找到') || this.findMsg.startsWith('先输入') ? this.findMsg : '已选中下一处，再点「替换」确认';
  }

  private replaceAll(): void {
    const q: string = this.findQuery;
    if (q.length === 0) {
      this.findMsg = '先输入要查找的内容';
      return;
    }
    const parts: string[] = this.text.split(q);
    const count: number = parts.length - 1;
    if (count <= 0) {
      this.findMsg = '未找到「' + q + '」';
      return;
    }
    this.text = parts.join(this.findReplace);
    this.selStart = 0;
    this.selEnd = 0;
    this.editor.caretPosition(0);
    this.findMsg = '已替换 ' + count.toString() + ' 处';
    WpHaptic.tap();
  }

  @Builder
  findBar() {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        TextInput({ placeholder: '查找内容', text: this.findQuery })
          .layoutWeight(1)
          .height(34)
          .fontSize(13)
          .borderRadius(10)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .onChange((v: string) => {
            this.findQuery = v;
            this.findMsg = '';
          })
          .onSubmit(() => {
            this.findNext();
          })
        TextInput({ placeholder: '替换为（可选）', text: this.findReplace })
          .layoutWeight(1)
          .height(34)
          .fontSize(13)
          .borderRadius(10)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .onChange((v: string) => {
            this.findReplace = v;
          })
      }
      .width('100%')

      Row({ space: 6 }) {
        this.miniChip('上一个', () => {
          this.findPrev();
        })
        this.miniChip('下一个', () => {
          this.findNext();
        })
        this.miniChip('替换', () => {
          this.replaceCurrent();
        })
        this.miniChip('全部替换', () => {
          this.replaceAll();
        })
        this.miniChip('关闭', () => {
          this.findOpen = false;
          this.findMsg = '';
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.findMsg.length > 0) {
        Text(this.findMsg)
          .fontSize(11)
          .lineHeight(16)
          .fontColor($r('app.color.wp_brand'))
          .width('100%')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%')
    .padding(8)
    .borderRadius(12)
    .backgroundColor($r('sys.color.comp_background_tertiary'))
    .margin({ bottom: 6 })
  }

  @Builder
  summaryChip(label: string) {
    Text(label)
      .fontSize(12)
      .fontColor($r('sys.color.font_primary'))
      .height(28)
      .padding({ left: 10, right: 10 })
      .borderRadius(9)
      .backgroundColor($r('sys.color.comp_background_tertiary'))
      .maxLines(1)
      .onClick(() => {
        this.applySummaryChip(label);
      })
  }

  @Builder
  noticesSheet() {
    Column({ space: 12 }) {
      Row() {
        Text('编辑提示')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 20, right: 56, top: 10, bottom: 2 })

      Scroll() {
        Column({ space: 12 }) {
          ForEach(this.editNotices, (txt: string, idx: number) => {
            Column({ space: 4 }) {
              if (this.editNotices.length > 1) {
                Text('提示 ' + (idx + 1).toString())
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.wp_brand'))
              }
              Text(txt)
                .fontSize(13)
                .lineHeight(20)
                .fontColor($r('sys.color.font_primary'))
                .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }, (txt: string, idx: number) => 'notice_' + idx.toString())
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 12 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)

      Button('我知道了')
        .width('100%')
        .height(44)
        .fontSize(15)
        .fontColor($r('app.color.wp_on_brand'))
        .backgroundColor($r('app.color.wp_brand'))
        .borderRadius(22)
        .margin({ left: 20, right: 20, bottom: 18 })
        .onClick(() => {
          this.sheetShow = false;
        })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 0, right: 0 })
  }

  @Builder
  captchaCard() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text('完成验证')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
          .layoutWeight(1)
        if (this.captchaType !== 'hcaptcha') {
          Text('换一张')
            .fontSize(12)
            .fontColor($r('app.color.wp_brand'))
            .onClick(() => {
              this.refreshCaptcha();
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.captchaType === 'hcaptcha') {
        Column({ space: 8 }) {
          if (this.hcaptchaReady || this.captchaWord.length > 0) {
            Text('人机验证已完成，点「保存修改」提交。')
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('app.color.wp_brand'))
              .width('100%')
          } else {
            Text('站点要求 hCaptcha 人机验证，完成后才能保存。')
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('sys.color.font_secondary'))
              .width('100%')
          }
          Button(this.hcaptchaReady || this.captchaWord.length > 0 ? '重新验证' : '进行人机验证')
            .height(36)
            .fontSize(13)
            .fontColor($r('app.color.wp_on_brand'))
            .backgroundColor($r('app.color.wp_brand'))
            .borderRadius(10)
            .onClick(() => {
              this.refreshCaptcha();
            })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      } else {
        if (this.captchaImage.length > 0) {
          Image(this.captchaImage)
            .width(220)
            .height(70)
            .objectFit(ImageFit.Contain)
            .borderRadius(8)
            .onClick(() => {
              this.refreshCaptcha();
            })
        } else {
          Row({ space: 8 }) {
            LoadingProgress()
              .width(18)
              .height(18)
              .color($r('app.color.wp_brand'))
            Text('正在加载验证码…')
              .fontSize(12)
              .fontColor($r('sys.color.font_secondary'))
          }
          .height(70)
        }
        TextInput({ placeholder: '输入图片中的验证码', text: this.captchaWord })
          .height(40)
          .fontSize(14)
          .borderRadius(10)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .onChange((v: string) => {
            this.captchaWord = v;
            if (this.captchaError.length > 0) {
              this.captchaError = '';
            }
          })
      }

      if (this.captchaError.length > 0) {
        Text(this.captchaError)
          .fontSize(12)
          .lineHeight(18)
          .fontColor('#D93025')
          .width('100%')
      }
    }
    .width('100%')
    .padding(12)
    .borderRadius(12)
    .backgroundColor($r('sys.color.comp_background_tertiary'))
    .margin({ top: 8 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  insertTabChip(key: string, label: string) {
    Text(label)
      .fontSize(13)
      .fontWeight(this.insertTab === key ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.insertTab === key ? $r('app.color.wp_on_brand') : $r('sys.color.font_secondary'))
      .height(32)
      .padding({ left: 16, right: 16 })
      .borderRadius(16)
      .backgroundColor(this.insertTab === key ? $r('app.color.wp_brand') : $r('sys.color.comp_background_tertiary'))
      .textAlign(TextAlign.Center)
      .onClick(() => {
        this.insertTab = key;
        this.tplError = '';
        this.mediaError = '';
      })
  }

  @Builder
  mediaOption(label: string, group: string, value: string) {
    Text(label)
      .fontSize(12)
      .fontWeight((group === 'pos' ? this.mediaPos : this.mediaType) === value ? FontWeight.Medium : FontWeight.Normal)
      .fontColor((group === 'pos' ? this.mediaPos : this.mediaType) === value ? $r('app.color.wp_on_brand') : $r('sys.color.font_primary'))
      .height(30)
      .padding({ left: 12, right: 12 })
      .borderRadius(15)
      .backgroundColor((group === 'pos' ? this.mediaPos : this.mediaType) === value ? $r('app.color.wp_brand') : $r('sys.color.comp_background_tertiary'))
      .textAlign(TextAlign.Center)
      .onClick(() => {
        if (group === 'pos') {
          this.mediaPos = value;
        } else {
          this.mediaType = value;
        }
      })
  }

  @Builder
  tplSearchPanel() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        TextInput({ placeholder: '搜索模板，例如 Infobox 人物、引用', text: this.tplQuery })
          .layoutWeight(1)
          .height(40)
          .fontSize(14)
          .borderRadius(12)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .onChange((v: string) => {
            this.tplQuery = v;
            if (this.tplError.length > 0) {
              this.tplError = '';
            }
          })
          .onSubmit(() => {
            this.runTplSearch();
          })
        Button(this.tplSearching ? '搜索中' : '搜索')
          .height(40)
          .fontSize(13)
          .fontColor($r('app.color.wp_on_brand'))
          .backgroundColor($r('app.color.wp_brand'))
          .borderRadius(12)
          .enabled(!this.tplSearching)
          .onClick(() => {
            this.runTplSearch();
          })
      }
      .width('100%')

      if (this.tplError.length > 0) {
        Text(this.tplError)
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
      }
      if (this.tplSearching) {
        Row({ space: 8 }) {
          LoadingProgress().width(18).height(18).color($r('app.color.wp_brand'))
          Text('正在搜索模板…').fontSize(12).fontColor($r('sys.color.font_secondary'))
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: 18 })
      } else if (this.tplResults.length > 0) {
        List({ space: 8 }) {
          ForEach(this.tplResults, (item: WpTemplateItem, idx: number) => {
            ListItem() {
              Column({ space: 3 }) {
                Text(this.trimNs(item.title, /^(Template|模板)\s*:\s*/i))
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.wp_brand'))
                  .width('100%')
                if (item.snippet.length > 0) {
                  Text(item.snippet)
                    .fontSize(12)
                    .lineHeight(18)
                    .fontColor($r('sys.color.font_secondary'))
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                }
              }
              .width('100%')
              .padding(12)
              .borderRadius(12)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .alignItems(HorizontalAlign.Start)
              .onClick(() => {
                this.pickTemplate(item);
              })
            }
          }, (item: WpTemplateItem, idx: number) => 'tpl_' + idx.toString() + '_' + item.title)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
      } else {
        Text('搜索中文维基的模板命名空间，选中后按参数填写，自动生成 {{模板名|参数=值}}。')
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
      }
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 20, right: 20, bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  tplFormPanel() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text('‹ 返回搜索')
          .fontSize(13)
          .fontColor($r('app.color.wp_brand'))
          .onClick(() => {
            this.backTpl();
          })
        Text(this.templateName())
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.tplLoading) {
        Row({ space: 8 }) {
          LoadingProgress().width(18).height(18).color($r('app.color.wp_brand'))
          Text('正在读取模板参数…').fontSize(12).fontColor($r('sys.color.font_secondary'))
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        if (this.tplData.desc.length > 0) {
          Text(this.tplData.desc)
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('sys.color.font_secondary'))
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        if (this.tplError.length > 0) {
          Text(this.tplError)
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
        }
        if (this.tplData.params.length > 0) {
          Scroll() {
            Column({ space: 10 }) {
              ForEach(this.tplData.params, (p: WpTemplateParam, idx: number) => {
                Column({ space: 4 }) {
                  Row({ space: 6 }) {
                    Text(p.label.length > 0 ? p.label : p.name)
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('sys.color.font_primary'))
                    if (p.required) {
                      Text('必填')
                        .fontSize(10)
                        .fontColor('#D93025')
                        .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                        .borderRadius(6)
                        .backgroundColor($r('sys.color.comp_background_tertiary'))
                    } else if (p.suggested) {
                      Text('推荐')
                        .fontSize(10)
                        .fontColor($r('app.color.wp_brand'))
                        .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                        .borderRadius(6)
                        .backgroundColor($r('sys.color.comp_background_tertiary'))
                    }
                    Text(p.name)
                      .fontSize(11)
                      .fontColor($r('sys.color.font_tertiary'))
                      .layoutWeight(1)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)

                  if (p.desc.length > 0) {
                    Text(p.desc)
                      .fontSize(11)
                      .lineHeight(16)
                      .fontColor($r('sys.color.font_secondary'))
                      .width('100%')
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  TextInput({
                    placeholder: p.hint.length > 0 ? '例如 ' + p.hint : '留空则不传入',
                    text: idx < this.tplValues.length ? this.tplValues[idx] : ''
                  })
                    .height(38)
                    .fontSize(13)
                    .borderRadius(10)
                    .backgroundColor($r('sys.color.comp_background_tertiary'))
                    .onChange((v: string) => {
                      const arr: string[] = this.tplValues.slice();
                      while (arr.length <= idx) {
                        arr.push('');
                      }
                      arr[idx] = v;
                      this.tplValues = arr;
                    })
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
              }, (p: WpTemplateParam, idx: number) => 'tp_' + idx.toString() + '_' + p.name)
            }
            .width('100%')
            .padding({ bottom: 8 })
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
        } else {
          Column().layoutWeight(1).width('100%')
        }

        Text('将插入：' + this.buildTemplateSnippet())
          .fontSize(11)
          .lineHeight(16)
          .fontColor($r('sys.color.font_tertiary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Button('插入模板')
          .width('100%')
          .height(44)
          .fontSize(15)
          .fontColor($r('app.color.wp_on_brand'))
          .backgroundColor($r('app.color.wp_brand'))
          .borderRadius(22)
          .onClick(() => {
            this.insertTemplateDone();
          })
      }
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 20, right: 20, bottom: 16 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  mediaSearchPanel() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        TextInput({ placeholder: '搜索 Wikimedia Commons 图片', text: this.mediaQuery })
          .layoutWeight(1)
          .height(40)
          .fontSize(14)
          .borderRadius(12)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .onChange((v: string) => {
            this.mediaQuery = v;
            if (this.mediaError.length > 0) {
              this.mediaError = '';
            }
          })
          .onSubmit(() => {
            this.runMediaSearch();
          })
        Button(this.mediaSearching ? '搜索中' : '搜索')
          .height(40)
          .fontSize(13)
          .fontColor($r('app.color.wp_on_brand'))
          .backgroundColor($r('app.color.wp_brand'))
          .borderRadius(12)
          .enabled(!this.mediaSearching)
          .onClick(() => {
            this.runMediaSearch();
          })
      }
      .width('100%')

      if (this.mediaError.length > 0) {
        Text(this.mediaError)
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
      }
      if (this.mediaSearching) {
        Row({ space: 8 }) {
          LoadingProgress().width(18).height(18).color($r('app.color.wp_brand'))
          Text('正在搜索图片…').fontSize(12).fontColor($r('sys.color.font_secondary'))
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: 18 })
      } else if (this.mediaResults.length > 0) {
        List({ space: 8 }) {
          ForEach(this.mediaResults, (item: WpMediaItem, idx: number) => {
            ListItem() {
              Row({ space: 10 }) {
                if (item.thumb.length > 0) {
                  Image(item.thumb)
                    .width(56)
                    .height(56)
                    .objectFit(ImageFit.Cover)
                    .borderRadius(8)
                    .backgroundColor($r('sys.color.comp_background_tertiary'))
                }
                Text(this.trimNs(item.title, /^(File|文件|Image)\s*:\s*/i))
                  .fontSize(13)
                  .lineHeight(18)
                  .fontColor($r('sys.color.font_primary'))
                  .layoutWeight(1)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .width('100%')
              .padding(10)
              .borderRadius(12)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.pickMedia(item);
              })
            }
          }, (item: WpMediaItem, idx: number) => 'med_' + idx.toString() + '_' + item.title)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
      } else {
        Text('搜索 Wikimedia Commons 的自由版权图片，选中后填写说明，自动生成 [[File:…]]。')
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
      }
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 20, right: 20, bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  mediaFormPanel() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text('‹ 返回搜索')
          .fontSize(13)
          .fontColor($r('app.color.wp_brand'))
          .onClick(() => {
            this.backMedia();
          })
        Text(this.mediaFileName())
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column({ space: 10 }) {
          if (this.mediaThumb.length > 0) {
            Image(this.mediaThumb)
              .width(150)
              .height(110)
              .objectFit(ImageFit.Contain)
              .borderRadius(10)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
          }
          Text('说明文字（caption）')
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
          TextInput({ placeholder: '显示在图片下方的说明', text: this.mediaCaption })
            .height(38)
            .fontSize(13)
            .borderRadius(10)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .onChange((v: string) => {
              this.mediaCaption = v;
            })
          Text('替代文本（alt，读屏用）')
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
          TextInput({ placeholder: '可选', text: this.mediaAlt })
            .height(38)
            .fontSize(13)
            .borderRadius(10)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .onChange((v: string) => {
              this.mediaAlt = v;
            })

          Text('位置')
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
          Row({ space: 8 }) {
            this.mediaOption('右侧', 'pos', 'right')
            this.mediaOption('左侧', 'pos', 'left')
            this.mediaOption('居中', 'pos', 'center')
            this.mediaOption('无', 'pos', 'none')
          }
          .width('100%')

          Text('类型')
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
          Row({ space: 8 }) {
            this.mediaOption('缩略图', 'type', 'thumb')
            this.mediaOption('无框', 'type', 'frameless')
            this.mediaOption('边框', 'type', 'frame')
            this.mediaOption('原始', 'type', 'basic')
          }
          .width('100%')

          Row({ space: 10 }) {
            Column({ space: 4 }) {
              Text('宽（像素）')
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
              TextInput({ placeholder: '默认', text: this.mediaWidth })
                .height(38)
                .fontSize(13)
                .type(InputType.Number)
                .borderRadius(10)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .onChange((v: string) => {
                  this.mediaWidth = v;
                })
            }
            .layoutWeight(1)
            Column({ space: 4 }) {
              Text('高（像素）')
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
              TextInput({ placeholder: '可选', text: this.mediaHeight })
                .height(38)
                .fontSize(13)
                .type(InputType.Number)
                .borderRadius(10)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .onChange((v: string) => {
                  this.mediaHeight = v;
                })
            }
            .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Bottom)

          Text('将插入：' + this.buildMediaSnippet())
            .fontSize(11)
            .lineHeight(16)
            .fontColor($r('sys.color.font_tertiary'))
            .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ bottom: 8 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)

      Button('插入图片')
        .width('100%')
        .height(44)
        .fontSize(15)
        .fontColor($r('app.color.wp_on_brand'))
        .backgroundColor($r('app.color.wp_brand'))
        .borderRadius(22)
        .onClick(() => {
          this.insertMediaDone();
        })
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 20, right: 20, bottom: 16 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  insertSheet() {
    Column({ space: 10 }) {
      Row() {
        Text('插入')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .layoutWeight(1)
        Row({ space: 6 }) {
          this.insertTabChip('template', '模板')
          this.insertTabChip('media', '图片')
        }
      }
      .width('100%')
      .padding({ left: 20, right: 56, top: 10, bottom: 2 })
      .alignItems(VerticalAlign.Center)

      if (this.insertTab === 'template') {
        if (this.tplPicked.length > 0) {
          this.tplFormPanel()
        } else {
          this.tplSearchPanel()
        }
      } else {
        if (this.mediaPicked.length > 0) {
          this.mediaFormPanel()
        } else {
          this.mediaSearchPanel()
        }
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  hCaptchaSheet() {
    Column({ space: 8 }) {
      Row() {
        Text('人机验证')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 20, right: 56, top: 10, bottom: 2 })

      Text('完成下方 hCaptcha 验证后会自动返回编辑页并填入验证结果。')
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('sys.color.font_secondary'))
        .width('100%')
        .padding({ left: 20, right: 20 })

      if (this.hcaptchaLoading) {
        Row({ space: 8 }) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color($r('app.color.wp_brand'))
          Text('正在加载人机验证…')
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
        }
        .width('100%')
        .padding({ left: 20, right: 20 })
      }
      if (this.hcaptchaMsg.length > 0) {
        Text(this.hcaptchaMsg)
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
          .padding({ left: 20, right: 20 })
      }

      Web({ src: 'about:blank', controller: this.hcController })
        .width('100%')
        .layoutWeight(1)
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .backgroundColor(Color.Transparent)
        .onControllerAttached(() => {
          this.loadHCaptcha();
        })
        .onPageEnd(() => {
          this.hcaptchaLoading = false;
          if (this.hcaptchaMsg.length === 0) {
            this.hcaptchaMsg = '请完成上方人机验证';
          }
        })

      Button('取消')
        .width('100%')
        .height(44)
        .fontSize(15)
        .fontColor($r('sys.color.font_primary'))
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .borderRadius(22)
        .margin({ left: 20, right: 20, bottom: 16 })
        .onClick(() => {
          this.sheetShow = false;
        })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  sheetHost() {
    if (this.sheetMode === 'preview') {
      this.previewSheet()
    } else if (this.sheetMode === 'notices') {
      this.noticesSheet()
    } else if (this.sheetMode === 'insert') {
      this.insertSheet()
    } else if (this.sheetMode === 'hcaptcha') {
      this.hCaptchaSheet()
    }
  }

  build() {
    NavDestination() {
      Column() {
        Column().width('100%').height(56 + this.topInset)

        if (this.loading) {
          Column({ space: 10 }) {
            LoadingProgress()
              .width(30)
              .height(30)
              .color($r('app.color.wp_brand'))
            Text('正在读取 wikitext…')
              .fontSize(12)
              .fontColor($r('sys.color.font_secondary'))
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          if (this.hint.length > 0) {
            Column({ space: 4 }) {
              Row({ space: 8 }) {
                WpIcon({ iconName: 'info', iconSize: 15, iconColor: $r('app.color.wp_brand') })
                Text('建议编辑任务')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.wp_brand'))
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Text(this.hint)
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('sys.color.font_primary'))
                .width('100%')

              Text('改完点右上「保存」，改动会提交到维基；不想要就点左上返回。')
                .fontSize(11)
                .lineHeight(16)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 9, bottom: 9 })
            .borderRadius(12)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .alignItems(HorizontalAlign.Start)
            .margin({ bottom: 8 })
          }
          if (!this.editingAllowed) {
            Column({ space: 4 }) {
              Text('当前不能编辑')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor('#D93025')
              Text(this.blockedReason.length > 0 ? this.blockedReason : '当前账号没有编辑此页面的权限。')
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('sys.color.font_primary'))
                .maxLines(4)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 9, bottom: 9 })
            .borderRadius(12)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .alignItems(HorizontalAlign.Start)
            .margin({ bottom: 8 })
          }
          if (this.editNotices.length > 0) {
            Row({ space: 8 }) {
              WpIcon({ iconName: 'info', iconSize: 15, iconColor: $r('app.color.wp_brand') })
              Text('编辑提示（' + this.editNotices.length.toString() + '）')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.wp_brand'))
                .layoutWeight(1)
              Text('查看')
                .fontSize(12)
                .fontColor($r('app.color.wp_brand'))
            }
            .width('100%')
            .height(34)
            .padding({ left: 12, right: 12 })
            .borderRadius(10)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .margin({ bottom: 8 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.openSheet('notices');
            })
          }
          this.modeSwitch()
          this.toolBar()

          if (this.visual) {
            this.visualList()
          } else {
            if (this.findOpen) {
              this.findBar()
            }
            TextArea({ placeholder: this.editingAllowed ? '这里是条目的 wikitext 原文' : '当前账号不能编辑此页面', text: $$this.text, controller: this.editor })
              .layoutWeight(1)
              .width('100%')
              .fontSize(13)
              .fontFamily(this.editorMono ? 'monospace' : 'HarmonyOS Sans')
              .fontColor($r('sys.color.font_primary'))
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .borderRadius(14)
              .padding(12)
              .enabled(this.editingAllowed)
              .onChange((v: string) => {
                this.text = v;
              })
              .onTextSelectionChange((start: number, end: number) => {
                this.selStart = start;
                this.selEnd = end;
              })
          }

          Column() {
            Row({ space: 4 }) {
              Column()
                .width(32)
                .height(4)
                .borderRadius(2)
                .backgroundColor($r('sys.color.font_tertiary'))
                .opacity(0.55)
              WpIcon({
                iconName: this.panelCollapsed ? 'chevronUp' : 'chevronDown',
                iconSize: 12,
                iconColor: $r('sys.color.font_tertiary')
              })
            }
            .width('100%')
            .height(28)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.setPanelCollapsed(!this.panelCollapsed);
            })

            if (!this.panelCollapsed) {
              TextInput({ placeholder: '编辑摘要（必填）', text: this.summary })
                .height(42)
            .fontSize(14)
            .borderRadius(12)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .margin({ top: 10 })
            .onChange((v: string) => {
              this.summary = v;
            })

          Scroll() {
            Row({ space: 6 }) {
              this.summaryChip('修正错别字')
              this.summaryChip('修正语法')
              this.summaryChip('添加链接')
              ForEach(this.summaryHistory, (s: string, idx: number) => {
                this.summaryChip(s)
              }, (s: string, idx: number) => 'sum_' + idx.toString() + '_' + s.length.toString())
            }
            .padding({ top: 6, bottom: 2 })
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
          .align(Alignment.Start)

          Row({ space: 10 }) {
            Checkbox()
              .select(this.minor)
              .selectedColor($r('app.color.wp_brand'))
              .hitTestBehavior(HitTestMode.None)
            Text('标记为小编辑')
              .fontSize(13)
              .fontColor($r('sys.color.font_primary'))
              .layoutWeight(1)
          }
          .width('100%')
          .height(34)
          .opacity(this.signedIn && this.canMinor ? 1 : 0.45)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            if (this.signedIn && this.canMinor) {
              this.minor = !this.minor;
            }
          })

          Row({ space: 10 }) {
            Checkbox()
              .select(this.watchPage)
              .selectedColor($r('app.color.wp_brand'))
              .hitTestBehavior(HitTestMode.None)
            Text('保存后监视此页面')
              .fontSize(13)
              .fontColor($r('sys.color.font_primary'))
              .layoutWeight(1)
          }
          .width('100%')
          .height(34)
          .opacity(this.signedIn ? 1 : 0.45)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            if (this.signedIn) {
              this.watchPage = !this.watchPage;
            }
          })

          if (this.captchaOn) {
            this.captchaCard()
          }

          Text('保存即表示你同意以 CC BY-SA 4.0 发布本次修改，内容应为原创或来自可兼容的来源。')
            .fontSize(11)
            .lineHeight(16)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
            .margin({ top: 2 })

          if (this.msg.length > 0) {
            Text(this.msg)
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('sys.color.font_secondary'))
              .width('100%')
              .margin({ top: 8 })
          }

          Row({ space: 10 }) {
            Button('预览')
              .layoutWeight(1)
              .height(44)
              .fontSize(15)
              .fontColor($r('sys.color.font_primary'))
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .borderRadius(22)
              .onClick(() => {
                this.preview();
              })
            Button(this.busy ? '保存中…' : (this.captchaOn ? '提交验证码并保存' : '保存修改'))
              .layoutWeight(1)
              .height(44)
              .fontSize(15)
              .fontColor($r('app.color.wp_on_brand'))
              .backgroundColor($r('app.color.wp_brand'))
              .borderRadius(22)
              .enabled(!this.busy && this.editingAllowed)
              .onClick(() => {
                this.save();
              })
          }
          .width('100%')
          .margin({ top: 12, bottom: 12 })
            }
          }
          .width('100%')
          .padding({ bottom: this.panelCollapsed ? this.bottomInset + 6 : this.bottomInset + 2 })
          .gesture(
            PanGesture({ direction: PanDirection.Vertical, distance: 12 })
              .onActionEnd((event: GestureEvent) => {
                if (event.offsetY > 16) {
                  this.setPanelCollapsed(true);
                } else if (event.offsetY < -16) {
                  this.setPanelCollapsed(false);
                }
              })
          )
        }
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16 })
    }
    .title(this.header(), {
      barStyle: BarStyle.STACK,
      scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR },
      systemMaterial: wpImmersiveMaterial(this.material)
    })
    .hideBackButton(true)
    .bindSheet(this.sheetShow, this.sheetHost(), {
      height: this.sheetMode === 'notices' ? '72%' : '82%',
      dragBar: true,
      showClose: true,
      preferType: SheetType.BOTTOM,
      onDisappear: () => {
        this.sheetShow = false;
        this.previewOn = false;
        this.sheetMode = '';
      }
    })
    .onShown(() => {
      AppStorage.setOrCreate('wpDetailOpen', true);
    })
    .onHidden(() => {
      AppStorage.setOrCreate('wpDetailOpen', false);
    })
    .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
    .backgroundColor($r('sys.color.background_primary'))
  }
}
