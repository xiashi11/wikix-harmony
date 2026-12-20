import { webview } from '@kit.ArkWeb';
import { display, curves } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WpApi } from '../model/WpApi';
import { WpHttp } from '../common/WpHttp';
import { WpStore } from '../model/WpStore';
import { WpArticleParam, WpLangLink, WpParsePayload, WpParseSection, WpQueryPage, WpSavedList, WpSummary } from '../model/WpModels';
import { WpFormat, WpImageParam, WpNav } from '../common/WpNav';
import { WpHtmlBuilder } from '../common/WpHtmlBuilder';
import { WpWebBridge } from '../common/WpWebBridge';

import { WpMotion, WpHaptic } from '../common/WpMotion';
import { wpImmersiveStyle, wpImmersiveMaterial, wpBarMask, wpSurfaceLevel } from '../common/WpGlass';
import { uiMaterial } from '@kit.ArkUI';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { WpBlock, WpWikiDoc, WpWikiDocParser, wpDecodeText } from '../common/WpWikiDoc';
import { WpArticleBody, WpBodyAnchor } from './WpArticleBody';
import { WpAuth } from '../common/WpAuth';
import { WpWiki } from '../model/WpWiki';
import { WpScrollMeter } from '../common/WpScroll';

/** 离线快照：原始正文片段 + 元信息，回放时本地重新排版 */
interface WpOfflineSnap {
  display?: string;
  desc?: string;
  body: string;
  /** 章节表一起存下来，离线回放时目录才不是空的 */
  sections?: WpParseSection[];
}

@Component
export struct WpArticlePage {
  private param: WpArticleParam | null = WpNav.pendingArticle;
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') materialLevel: string = 'standard';
  @StorageProp('wpHandOn') handOn: boolean = true;
  @StorageProp('wpGlassStrength') glassStrength: number = 70;
  @StorageProp('wpFontScale') @Watch('onReadingChanged') fontScale: number = 1.0;
  @StorageProp('wpImagesOn') @Watch('onReadingChanged') showImages: boolean = true;
  @StorageProp('wpImageDim') @Watch('onReadingChanged') imageDim: boolean = false;
  @StorageProp('wpDark') @Watch('onReadingChanged') dark: boolean = false;
  @StorageProp('wpReaderTheme') @Watch('onReadingChanged') readerTheme: string = 'auto';
  /** 应用主题是纯黑时，阅读主题「跟随」要落到 black，而不是深灰 dark */
  @StorageProp('wpBlack') @Watch('onReadingChanged') appBlack: boolean = false;
  @StorageProp('wpVariant') variant: string = 'zh-cn';
  @StorageLink('wpSavedRev') savedRev: number = 0;
  @State loading: boolean = true;
  @State failed: boolean = false;
  @State articleTitle: string = '';
  @State articleDesc: string = '';
  /** 条目首图：正文里没有图时用它兜底，别让条目看起来是「纯文字」 */
  @State heroImage: string = '';
  @State saved: boolean = false;
  @State showToc: boolean = false;
  @State curSection: string = '';
  @State showFont: boolean = false;
  @State showMore: boolean = false;
  @State showRelated: boolean = false;
  @State relatedLoading: boolean = false;
  @State relatedList: WpQueryPage[] = [];
  @State tocSections: WpParseSection[] = [];
  @State pageUrl: string = '';
  @State offlineReady: boolean = false;
  @State starPunch: number = 1;
  @State contentOpacity: number = 0;
  /** 正文能否原生渲染（表格/公式等复杂块存在时降级回 Web） */
  @State useNative: boolean = false;
  @State nativeDoc: WpWikiDoc = new WpWikiDoc();
  private bodyAnchor: WpBodyAnchor = new WpBodyAnchor();
  private bodyScroller: Scroller = new Scroller();
  /** 标题栏双击判定的上一次点击时间 */
  private lastHeadTap: number = 0;
  /** 屏幕宽度（vp），底部工具条的命中选择靠它换算 */
  private vpW: number = 0;
  @State scrolled: boolean = false;
  /** 顶栏材质随滚动的连续进度 0→1（不是开关，避免"啪"一下跳出来） */
  @State headT: number = 0;
  @State barHide: boolean = false;
  /** 上一帧滚动位置，用来判断滚动方向 */
  private lastY: number = 0;
  /** 与全局底栏同一套方向计步：累计到阈值才切换，忽略单帧抖动和程序跳转 */
  private barMeter: WpScrollMeter = new WpScrollMeter();
  @State pressedTool: string = '';
  /** 阅读计时：进入本页记起点，离开时结算给阅读洞察（同一条目多次阅读累加） */
  private readStart: number = 0;
  private readChars: number = 0;

  private toolTabs: TabsController = new TabsController();
  private toolInited: boolean = false;
  @State showRef: boolean = false;
  /** 当前条目是否已在监视列表（登录后才有意义） */
  @State watched: boolean = false;
  /** 编辑页保存后回来要重载正文 */
  @StorageProp('wpReloadRev') @Watch('onReloadRev') reloadRev: number = 0;
  @State refText: string = '';
  @State showLangs: boolean = false;
  @State showLists: boolean = false;
  /** 系统半模态：六个底部面板共用一个 sheet，靠 sheetKind 分发内容 */
  @State sheetKind: string = '';
  /** 链接预览（点正文里的站内链接先看摘要，再决定去不去） */
  @State previewTitle: string = '';
  @State previewText: string = '';
  @State previewThumb: string = '';
  @State previewLoading: boolean = false;
  /** 长按选词查维基词典 */
  @State defWord: string = '';
  @State defText: string = '';
  @State defLoading: boolean = false;
  /** 右缘左滑唤目录：记住手势起点，避免正文里随手一划就弹面板 */
  private edgeStart: number = 0;
  /** 目录抽屉：drawerX 是抽屉相对屏右缘的位移（0=完全展开，=宽度时完全收起） */
  @State drawerOn: boolean = false;
  @State drawerX: number = 0;
  private dragBase: number = 0;
  /** 本次手势是否已判定为「拖抽屉」（否则只是正文里的随手横划，不参与） */
  private drawDrag: boolean = false;
  @State @Watch('onSheetOn') sheetOn: boolean = false;
  /** 面板展开进度（0–1）：给边缘流光与顶栏联动用，系统 sheet 自己负责形变 */
  @State sheetProg: number = 0;
  @State pickerLists: WpSavedList[] = [];
  @State pickedIds: string[] = [];
  @State langLinks: WpLangLink[] = [];
  /** 其他语言列表搜索：对齐官方 langlinks_filter_hint */
  @State langQuery: string = '';
  /** 条目内查找 */
  @State showFind: boolean = false;
  @State findQuery: string = '';
  @State findHits: number[] = [];
  @State findAnchors: string[] = [];
  @State findPos: number = 0;
  private langCode: string = 'zh';
  /** 正文只拿到摘要（parse 被限流/超时）：此时不允许存离线，避免存成一句话 */
  private partialBody: boolean = false;
  private displayTitle: string = '';
  private parsedBody: string = '';
  /** 整篇图集（按 HTML 里的出现顺序）：正文图点开后可左右翻，不再只能看一张 */
  private galleryUrls: string[] = [];
  private galleryCaptions: string[] = [];
  private loadedOnce: boolean = false;
  private webAttached: boolean = false;
  private controller: webview.WebviewController = new webview.WebviewController();
  private bridge: WpWebBridge = new WpWebBridge();

  /** 原生正文里的链接：站内跳条目，站外交给浏览器 */
  private onInternalLink(href: string): void {
    if (href.length === 0) {
      return;
    }
    const title: string = this.linkTitleOf(href);
    if (title.length > 0) {
      WpHaptic.tap();
      this.openLinkPreview(title);
    } else if (href.startsWith('http')) {
      this.openExternal(href);
    }
  }

  /** 正文 href → 条目名；外链返回空串。长按链接的「新标签/复制」共用这一套口径 */
  private linkTitleOf(href: string): string {
    let h: string = href;
    const hash: number = h.indexOf('#');
    if (hash >= 0) {
      h = h.substring(0, hash);
    }
    if (h.startsWith('./') || h.startsWith('/wiki/') || h.startsWith('wiki/')) {
      const idx: number = h.indexOf('/wiki/');
      const article: string = idx >= 0 ? h.substring(idx + 6) : h.replace(/^\.\//, '');
      try {
        return decodeURIComponent(article).replace(/_/g, ' ');
      } catch (err) {
        return article.replace(/_/g, ' ');
      }
    }
    return '';
  }

  /** 长按链接 → 直接丢进新标签页，当前条目不动 */
  private openLinkInNewTab(href: string): void {
    const title: string = this.linkTitleOf(href);
    if (title.length === 0) {
      if (href.startsWith('http')) {
        this.openExternal(href);
      }
      return;
    }
    // 菜单收起后再干活：在文本选择菜单回调里同步写标签文件 + 弹 toast 会把主线程顶住（实测 6s 无响应）
    setTimeout(() => {
      WpHaptic.tap();
      WpStore.openTab(this.langCode, title, '', '');
      this.getUIContext().getPromptAction().showToast({ message: '已在新标签页打开「' + title + '」' });
    }, 120);
  }

  /** 长按链接 → 复制该链接的完整 URL */
  private copyLinkOf(href: string): void {
    const title: string = this.linkTitleOf(href);
    const link: string = title.length > 0
      ? WpApi.baseUrl(this.langCode) + '/wiki/' + encodeURIComponent(title.replace(/ /g, '_'))
      : href;
    setTimeout(() => {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, link);
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        this.getUIContext().getPromptAction().showToast({ message: '链接已复制' });
      });
    }, 120);
  }

  /** 点站内链接：先弹条目预览（缩略图 + 首段），面板里再决定打开还是丢进标签页 */
  private openLinkPreview(title: string): void {
    this.previewTitle = title;
    this.previewText = '';
    this.previewThumb = '';
    this.previewLoading = true;
    this.openSheet('link');
    this.loadPreview(title);
  }

  private async loadPreview(title: string): Promise<void> {
    const s: WpSummary | null = await WpApi.summary(this.langCode, title);
    if (this.previewTitle !== title) {
      return;
    }
    this.previewLoading = false;
    if (s === null) {
      this.previewText = '预览加载失败，可直接打开条目';
      return;
    }
    const ex: string | undefined = s.extract;
    const de: string | undefined = s.description;
    this.previewText = ex !== undefined && ex.length > 0 ? ex : (de !== undefined ? de : '');
    const th: string | undefined = s.thumbnail?.source;
    this.previewThumb = th !== undefined ? th : '';
  }

  /** 长按选词后点「维基词典」：查 zh.wiktionary 的释义 */
  private openDefine(word: string): void {
    this.defWord = word;
    this.defText = '';
    this.defLoading = true;
    this.openSheet('def');
    this.loadDefine(word);
  }

  private async loadDefine(word: string): Promise<void> {
    const text: string | null = await WpApi.define('zh', word);
    if (this.defWord !== word) {
      return;
    }
    this.defLoading = false;
    if (text === null) {
      this.defText = '维基词典里没有这个写法，可换用简体或在词典站内搜一搜。';
      return;
    }
    this.defText = text.length > 0 ? text : '该词条暂无释义。';
  }

  aboutToAppear(): void {
  try {
      this.vpW = px2vp(display.getDefaultDisplaySync().width);
    } catch (err) {
      this.vpW = 0;
    }
    // 目录抽屉常驻渲染（只用位移控制），初值必须先推到屏外
    this.drawerX = this.drawerWidth();
    const param: WpArticleParam | null = this.param;
    if (param !== null) {
      this.langCode = param.lang;
      this.articleTitle = param.title;
      this.articleDesc = param.description;
      this.displayTitle = param.title;
      this.saved = WpStore.isSaved(param.lang, param.title);
      this.offlineReady = WpStore.offlinePathOf(param.lang, param.title).length > 0;
      // 应用接续（C5）要用：当前正在读哪一条
      AppStorage.setOrCreate('wpCurrentArticle', param.lang + '|' + param.title);
      this.loadContent();
    } else {
      this.failed = true;
      this.loading = false;
    }
    this.bridge.onArticle = (title: string) => {
      WpNav.openArticle(new WpArticleParam(title, this.langCode, '', ''));
    };
    this.bridge.onExternal = (url: string) => {
      this.openExternal(url);
    };
    this.bridge.onImage = (url: string) => {
      // 走统一入口：Web 正文里点图也能拿到整篇图集，左右翻
      this.onImageTap(url, this.articleTitle);
    };
    this.bridge.onRef = (anchorId: string, text: string) => {
      if (text.length > 0) {
        this.refText = text;
        this.showRef = true;
      }
    };
    this.bridge.onScroll = (y: number) => {
      this.applyScrollY(y);
    };
    WpAuth.load();
    if (WpAuth.signedIn() && this.articleTitle.length > 0) {
      WpWiki.isWatched(this.langCode, this.articleTitle).then((v: boolean) => {
        this.watched = v;
      });
    }
  }

  aboutToDisappear(): void {
    // 兜底：直接切页签/杀进程时 onHidden 不一定来
    this.settleReading();
  }

  /** 条目里的全部配图：查看页可以左右翻 */
  private articleImages(): string[] {
    if (this.galleryUrls.length > 0) {
      return this.galleryUrls;
    }
    const out: string[] = [];
    const blocks: WpBlock[] = this.nativeDoc.blocks;
    for (const b of blocks) {
      if (b.kind === 'figure' && b.src.length > 0) {
        out.push(WpApi.imageUrl(b.src));
      }
    }
    return out;
  }

  private articleCaptions(): string[] {
    if (this.galleryUrls.length > 0) {
      return this.galleryCaptions;
    }
    const out: string[] = [];
    const blocks: WpBlock[] = this.nativeDoc.blocks;
    for (const b of blocks) {
      if (b.kind === 'figure' && b.src.length > 0) {
        out.push(b.caption.length > 0 ? b.caption : this.articleTitle);
      }
    }
    return out;
  }

  /**
   * 从正文 HTML 里按顺序抽出全部配图，作为图片浏览的图集。
   * 移动版只有首图用 <figure>，其余是 <div class="thumb"> 老结构，
   * 只按 figure 收会永远只有一张，所以这里直接扫 <img> 并按文件名去重。
   * 注意：图片域名是 thumb.wikimedia.org（不是 upload.wikimedia.org），
   * 且 URL 带 ?utm_source=… 查询串，不能按 upload 域名或整串去重。
   */
  private static collectGallery(html: string): string[] {
    const out: string[] = [];
    const seen: Set<string> = new Set<string>();
    const bad: string[] = ['OOjs', 'Commons-logo', 'Wiktionary', 'Wikibooks', 'Wikisource', 'Wikinews',
      'Wikiquote', 'Wikivoyage', 'Wikipedia-logo', 'Wiki_letter', 'Edit-clear', 'Symbol_', 'Question_book',
      'Ambox', 'Padlock', 'Disambig', 'Nuvola', 'Crystal', 'Folder', 'P_vip', 'Semi-protection', 'Logo',
      'Wikidata', 'OOjs_UI', 'Logo_of'];
    const re: RegExp = /<img[^>]*src\s*=\s*"([^"]+)"/gi;
    let m: RegExpExecArray | null = re.exec(html);
    while (m !== null) {
      let src: string = m[1];
      const host: boolean = src.indexOf('thumb.wikimedia.org') >= 0 || src.indexOf('upload.wikimedia.org') >= 0;
      if (host && src.indexOf('/wikipedia/') >= 0 && !/\.svg(\?|$)/i.test(src)) {
        if (src.startsWith('//')) {
          src = 'https:' + src;
        }
        let name: string = src.substring(src.lastIndexOf('/') + 1);
        name = name.replace(/^\d+px-/, '');
        const q: number = name.indexOf('?');
        if (q >= 0) {
          name = name.substring(0, q);
        }
        const px: RegExpMatchArray | null = src.match(/\/(\d+)px-/);
        const small: boolean = px !== null && parseInt(px[1]) < 80;
        let icon: boolean = false;
        for (const b of bad) {
          if (name.indexOf(b) >= 0) {
            icon = true;
            break;
          }
        }
        if (!small && !icon && name.length > 0 && !seen.has(name)) {
          seen.add(name);
          out.push(src);
        }
      }
      m = re.exec(html);
    }
    return out;
  }

  /** 图注：优先用 <img alt>（移动版图注都写在 alt 里），数量不足时用条目标题补 */
  private static collectCaptions(html: string, count: number, fallback: string): string[] {
    const out: string[] = [];
    const seen: Set<string> = new Set<string>();
    const bad: string[] = ['OOjs', 'Commons-logo', 'Wiktionary', 'Wikibooks', 'Wikisource', 'Wikinews',
      'Wikiquote', 'Wikivoyage', 'Wikipedia-logo', 'Wiki_letter', 'Edit-clear', 'Symbol_', 'Question_book',
      'Ambox', 'Padlock', 'Disambig', 'Nuvola', 'Crystal', 'Folder', 'P_vip', 'Semi-protection', 'Logo',
      'Wikidata', 'OOjs_UI', 'Logo_of'];
    const re: RegExp = /<img[^>]*>/gi;
    let m: RegExpExecArray | null = re.exec(html);
    while (m !== null) {
      const tag: string = m[0];
      const srcM: RegExpMatchArray | null = tag.match(/src\s*=\s*"([^"]+)"/i);
      if (srcM !== null) {
        const src: string = srcM[1];
        const host: boolean = src.indexOf('thumb.wikimedia.org') >= 0 || src.indexOf('upload.wikimedia.org') >= 0;
        if (host && src.indexOf('/wikipedia/') >= 0 && !/\.svg(\?|$)/i.test(src)) {
          let name: string = src.substring(src.lastIndexOf('/') + 1);
          name = name.replace(/^\d+px-/, '');
          const q: number = name.indexOf('?');
          if (q >= 0) {
            name = name.substring(0, q);
          }
          const px: RegExpMatchArray | null = src.match(/\/(\d+)px-/);
          const small: boolean = px !== null && parseInt(px[1]) < 80;
          let icon: boolean = false;
          for (const b of bad) {
            if (name.indexOf(b) >= 0) {
              icon = true;
              break;
            }
          }
          if (!small && !icon && name.length > 0 && !seen.has(name)) {
            seen.add(name);
            const altM: RegExpMatchArray | null = tag.match(/alt\s*=\s*"([^"]*)"/i);
            const alt: string = altM === null ? '' : WpApi.display(wpDecodeText(altM[1]));
            out.push(alt.length > 0 ? alt : fallback);
          }
        }
      }
      m = re.exec(html);
    }
    const fixed: string[] = [];
    for (let i = 0; i < count; i++) {
      fixed.push(i < out.length ? out[i] : fallback);
    }
    return fixed;
  }

  private onImageTap(url: string, caption: string): void {
    const list: string[] = this.articleImages();
    const target: string = WpApi.imageUrl(url);
    let at: number = list.indexOf(target);
    if (at < 0) {
      at = 0;
    }
    WpNav.openImage(new WpImageParam(target, caption, '', list, at, this.articleCaptions()));
  }

  /** 滚动联动：顶栏材质连续过渡 + 底栏上滑收起 */
  private applyScrollY(y: number): void {
    // 记到标签里：切回同一标签（标签面板切走再切回）时接着上次的位置看
    const p: WpArticleParam | null = this.param;
    if (p !== null && p.title.length > 0) {
      WpStore.setTabScroll(p.lang, p.title, y);
    }
    // 顶栏：0–120 内连续过渡（材质淡入 + 标题由淡到实 + 副标题浮出），不再是阈值开关
    const t: number = Math.min(1, Math.max(0, y / 120));
    if (Math.abs(t - this.headT) > 0.008) {
      this.headT = t;
    }
    const next: boolean = y > 12;
    this.scrolled = next;
    // 底栏跟随滚动方向：向下累计收起、向上很快回来；单帧微小抖动不切换
    const dy: number = y - this.lastY;
    this.lastY = y;
    if (!this.showToc && !this.showFont) {
      const hideBar: boolean = this.barMeter.next(this.barHide, y, dy);
      if (hideBar !== this.barHide) {
        this.getUIContext().animateTo({
          duration: hideBar ? WpMotion.base : WpMotion.quick,
          curve: hideBar ? WpMotion.soft : WpMotion.spring
        }, () => {
          this.barHide = hideBar;
        });
      }
    }
  }

  /** 原生正文首帧后回到标签上次的滚动位置（新开的标签是 0，不做任何事） */
  private restoreScroll(): void {
    const p: WpArticleParam | null = this.param;
    if (p === null) {
      return;
    }
    const y: number = WpStore.tabScrollOf(p.lang, p.title);
    if (y <= 40) {
      return;
    }
    setTimeout(() => {
      this.bodyScroller.scrollTo({ xOffset: 0, yOffset: y, animation: false });
    }, 500);
  }

  private onReadingChanged(): void {
    if (this.parsedBody.length > 0) {
      this.renderHtml();
    }
  }

  // ---------- 阅读主题 ----------

  private resolvedTheme(): string {
    const t: string = this.readerTheme;
    if (t === 'sepia' || t === 'black' || t === 'light' || t === 'dark') {
      return t;
    }
    // 「跟随」：深色走 #101418 深灰，纯黑走 #000 真黑，两者在 OLED 上肉眼可辨
    if (this.appBlack) {
      return 'black';
    }
    return this.dark ? 'dark' : 'light';
  }

  private themeDark(): boolean {
    const t: string = this.resolvedTheme();
    return t === 'dark' || t === 'black';
  }

  private bgColor(): string {
    const t: string = this.resolvedTheme();
    if (t === 'sepia') {
      return '#F8F1E0';
    }
    if (t === 'black') {
      return '#000000';
    }
    if (t === 'dark') {
      return '#101418';
    }
    return '#FFFFFF';
  }

  private surfaceColor(): string {
    const t: string = this.resolvedTheme();
    if (t === 'sepia') {
      return '#F2E8D5';
    }
    if (t === 'black') {
      return '#0C0C0C';
    }
    if (t === 'dark') {
      return '#161B22';
    }
    return '#F7F8FA';
  }

  private barColor(): string {
    const t: string = this.resolvedTheme();
    if (t === 'sepia') {
      return 'rgba(248,241,224,0.82)';
    }
    if (t === 'black') {
      return 'rgba(0,0,0,0.80)';
    }
    if (t === 'dark') {
      return 'rgba(20,25,31,0.78)';
    }
    return 'rgba(255,255,255,0.80)';
  }

  private textColor(): string {
    const t: string = this.resolvedTheme();
    if (t === 'sepia') {
      return '#24211B';
    }
    if (t === 'black') {
      return '#E8E8E8';
    }
    if (t === 'dark') {
      return '#EAECF0';
    }
    return '#202122';
  }

  private subTextColor(): string {
    const t: string = this.resolvedTheme();
    if (t === 'sepia') {
      return '#5C5546';
    }
    if (t === 'black') {
      return '#B4B4B4';
    }
    if (t === 'dark') {
      return '#A2A9B1';
    }
    return '#54595D';
  }

  private faintTextColor(): string {
    const t: string = this.resolvedTheme();
    if (t === 'sepia') {
      return '#8A806C';
    }
    if (t === 'black') {
      return '#8A8A8A';
    }
    if (t === 'dark') {
      return '#8B949E';
    }
    return '#72777D';
  }

  private hairlineColor(): string {
    return this.themeDark() ? '#1FFFFFFF' : '#14000000';
  }

  /** 目录高亮色：跟随阅读主题的链接蓝 */
  private linkTextColor(): string {
    return this.themeDark() ? '#8AB4F8' : '#3866D6';
  }

  /** 目录里当前所在的那一节 */
  private isCurrentSection(sec: WpParseSection): boolean {
    if (this.curSection.length === 0) {
      return false;
    }
    const key: string = sec.anchor === undefined ? sec.line : sec.anchor;
    return key === this.curSection;
  }

  private findOfflineHtml(lang: string, title: string): string {
    const byIndex: string = WpStore.offlinePathOf(lang, title);
    if (byIndex.length > 0) {
      return WpStore.readHtml(byIndex);
    }
    const lists = WpStore.getLists();
    for (let i = 0; i < lists.length; i++) {
      const entries = lists[i].entries;
      for (let j = 0; j < entries.length; j++) {
        if (entries[j].lang === lang && entries[j].title === title && entries[j].offlinePath.length > 0) {
          const html: string = WpStore.readHtml(entries[j].offlinePath);
          if (html.length > 0) {
            return html;
          }
        }
      }
    }
    return '';
  }

  /** 离线快照存的是原始正文片段：本地重新走一遍原生解析，视觉与在线逐像素一致 */
  private applySavedSnapshot(lang: string, title: string, savedRaw: string): boolean {
    if (savedRaw.length === 0 || !savedRaw.startsWith('{"')) {
      return false;
    }
    try {
      const snap = JSON.parse(savedRaw) as WpOfflineSnap;
      this.displayTitle = snap.display === undefined || snap.display.length === 0 ? title : snap.display;
      this.articleDesc = snap.desc === undefined ? this.articleDesc : snap.desc;
      this.parsedBody = snap.body;
      this.offlineReady = true;
      this.tocSections = snap.sections === undefined ? [] : snap.sections;
      this.renderHtml();
      this.loading = false;
      WpStore.addHistory(lang, title, this.articleDesc, '');
      return true;
    } catch (err) {
      return false;
    }
  }

  private showLegacyOffline(lang: string, title: string, offline: string): boolean {
    if (offline.length === 0) {
      return false;
    }
    this.offlineReady = true;
    this.loading = false;
    // 离线正文是自包含的 HTML：强制走 Web 容器，避免沿用上一篇的原生块把内容顶空
    this.useNative = false;
    this.nativeDoc = new WpWikiDoc();
    this.putHtml(offline);
    WpStore.addHistory(lang, title, this.articleDesc, '');
    return true;
  }

  private async loadContent(): Promise<void> {
    const lang: string = this.langCode;
    const title: string = this.articleTitle;
    this.webAttached = false;
    this.partialBody = false;
    const savedPath: string = WpStore.offlinePathOf(lang, title);
    const savedRaw: string = savedPath.length > 0 ? WpStore.readHtml(savedPath) : '';
    // 官方「优先使用离线内容」：开启时先看本地，关闭时先联网取最新
    if (WpStore.preferOffline) {
      if (this.applySavedSnapshot(lang, title, savedRaw)) {
        return;
      }
      if (this.showLegacyOffline(lang, title, this.findOfflineHtml(lang, title))) {
        return;
      }
    }
    let parsed: WpParsePayload | null = await WpApi.parse(lang, title);
    // 正文接口偶发超时（尤其挂着代理时），静默退回摘要会让人以为条目就这么短，先自己补两次
    for (let retry: number = 0; parsed === null && retry < 2; retry++) {
      await new Promise<void>((resolve: () => void) => {
        setTimeout(() => {
          resolve();
        }, 900 * (retry + 1));
      });
      parsed = await WpApi.parse(lang, title);
    }
    if (parsed === null) {
      // 联网失败仍自动回退到已保存的离线版本，不让离线条目白存
      if (!WpStore.preferOffline) {
        if (this.applySavedSnapshot(lang, title, savedRaw)) {
          return;
        }
        if (this.showLegacyOffline(lang, title, this.findOfflineHtml(lang, title))) {
          return;
        }
      }
      const summary: WpSummary | null = await WpApi.summary(lang, title);
      if (summary === null) {
        this.loading = false;
        this.failed = true;
        return;
      }
      const rawDisplay: string = summary.displaytitle === undefined ? summary.title : summary.displaytitle;
      const extract: string = summary.extract === undefined ? '' : summary.extract;
      // displaytitle 是 HTML（<span lang="zh-Hans-CN">…），不清洗会原样显示成一串标签
      const plainDisplay: string = WpArticlePage.plainText(rawDisplay);
      this.displayTitle = (plainDisplay.length > 0 && plainDisplay.indexOf('<') < 0) ? plainDisplay : title;
      this.heroImage = WpArticlePage.heroOf(summary);
      this.articleDesc = summary.description === undefined ? this.articleDesc : summary.description;
      this.parsedBody = '<p>' + extract + '</p>' +
        '<p>（正文这次没能完整加载，只拿到了摘要。点右上「⋯」里的「重新加载」再试一次。）</p>';
      this.partialBody = true;
      this.tocSections = [];
      this.renderHtml();
      this.loading = false;
      WpStore.addHistory(lang, title, this.articleDesc,
        summary.thumbnail === undefined ? '' : summary.thumbnail.source);
      return;
    }
    const rawTitle: string = parsed.displaytitle === undefined ? parsed.title : parsed.displaytitle;
    const cleanTitle: string = WpArticlePage.plainText(rawTitle);
    // 清洗后还带尖括号说明没剥干净，直接退回条目原名，绝不把标签画到屏幕上
    this.displayTitle = (cleanTitle.length > 0 && cleanTitle.indexOf('<') < 0) ? cleanTitle : title;
    // 首图单独取一次 summary：parse 的正文里不一定带 lead image
    const sum: WpSummary | null = await WpApi.summary(lang, title);
    this.heroImage = WpArticlePage.heroOf(sum);
    if (sum !== null && sum.description !== undefined && sum.description.length > 0) {
      this.articleDesc = sum.description;
    }
    this.parsedBody = parsed.text === undefined ? '' : parsed.text;
    this.tocSections = parsed.sections === undefined ? [] : parsed.sections;
    this.langLinks = parsed.langlinks === undefined ? [] : parsed.langlinks;
    this.renderHtml();
    this.loading = false;
    WpStore.addHistory(lang, title, this.articleDesc, '');
  }

  /** displaytitle 这类字段是 HTML 片段，取纯文本用。注意它常常是「转义过的 HTML」，
   *  所以先解一次实体再剥标签，最后再解一次，否则 &lt;span&gt; 会被当成普通文字留下 */
  private static plainText(raw: string): string {
    if (raw.length === 0) {
      return '';
    }
    const unescape = (s: string): string => s
      .replace(/&lt;/g, '<')
      .replace(/&gt;/g, '>')
      .replace(/&quot;/g, '"')
      .replace(/&#0?39;/g, '\'')
      .replace(/&apos;/g, '\'')
      .replace(/&nbsp;/g, ' ')
      .replace(/&amp;/g, '&');
    let s: string = unescape(raw);
    s = s.replace(/<[^>]*>/g, '');
    s = unescape(s);
    return s.replace(/\s+/g, ' ').trim();
  }

  /** 取条目首图地址：用 thumbnail 原地址（搜索列表验证过能出图），不猜 800px 的地址 */
  private static heroOf(sum: WpSummary | null): string {
    if (sum === null) {
      return '';
    }
    if (sum.thumbnail !== undefined && sum.thumbnail.source.length > 0) {
      return sum.thumbnail.source;
    }
    if (sum.originalimage !== undefined && sum.originalimage.source.length > 0) {
      return sum.originalimage.source;
    }
    return '';
  }

  /** 正文第一张图就是这张首图的话，别再顶一张重复的 */
  private static sameFile(a: string, b: string): boolean {
    const nameOf = (u: string): string => {
      const i: number = u.lastIndexOf('/');
      let n: string = i >= 0 ? u.substring(i + 1) : u;
      n = n.replace(/^\d+px-/, '');
      const q: number = n.indexOf('?');
      return q >= 0 ? n.substring(0, q) : n;
    };
    return nameOf(a).length > 0 && nameOf(a) === nameOf(b);
  }

  private static shouldShowHero(doc: WpWikiDoc, hero: string): boolean {
    for (let i = 0; i < doc.blocks.length; i++) {
      const b: WpBlock = doc.blocks[i];
      if (b.kind === 'figure' && b.src.length > 0) {
        return !WpArticlePage.sameFile(b.src, hero);
      }
    }
    return true;
  }

  /** 正文字数：去掉 HTML 标签与空白后的字符数，阅读洞察按它统计阅读量 */
  private countChars(html: string): number {
    if (html.length === 0) {
      return 0;
    }
    const plain: string = html.replace(/<[^>]*>/g, ' ').replace(/\s+/g, '');
    return plain.length;
  }

  /** 离开本页时结算阅读时长（不足 3 秒不算，别把误触算成阅读） */
  private settleReading(): void {
    if (this.readStart === 0 || this.articleTitle.length === 0) {
      return;
    }
    const secs: number = Math.round((Date.now() - this.readStart) / 1000);
    this.readStart = 0;
    if (secs < 3) {
      return;
    }
    WpStore.addReadTime(this.langCode, this.articleTitle, secs, this.readChars);
  }

  /** 顶栏与摘要的显示字形：简体界面下把繁体正文里的真名字形转成简体，请求仍用真名 */
  private uiTitle(): string {
    return WpApi.display(this.articleTitle);
  }

  private uiDesc(): string {
    return WpApi.display(this.articleDesc);
  }

  private renderHtml(): void {
    // 兜底再洗一次标题：无论走哪条加载路径，都不让 <span class="mw-page-title-main"> 出现在页面上
    const cleaned: string = WpArticlePage.plainText(this.displayTitle);
    if (cleaned.length > 0 && cleaned !== this.displayTitle) {
      this.displayTitle = cleaned;
    }
    // 正文字数只算一次，供阅读洞察统计
    this.readChars = this.countChars(this.parsedBody);
    // 整篇图集：正文图点开后能左右翻（顺序与正文一致）
    const urls: string[] = WpArticlePage.collectGallery(this.parsedBody);
    this.galleryUrls = urls;
    this.galleryCaptions = urls.length > 0
      ? WpArticlePage.collectCaptions(this.parsedBody, urls.length, this.uiTitle())
      : [];
    const imgCount: number = (this.parsedBody.match(/<img/gi) || []).length;
    hilog.info(0x0000, 'WpTabs', 'gallery html=%{public}d imgs=%{public}d pass=%{public}d',
      this.parsedBody.length, imgCount, urls.length);
    // 先试原生渲染：表格/公式等原生画不了的块才整篇降级回 Web
    const doc: WpWikiDoc = WpWikiDocParser.parse(this.parsedBody);
    // 正文里一张图都没有时，用条目首图兜底，否则整条读起来像纯文本
    if (this.showImages && this.heroImage.length > 0 && WpArticlePage.shouldShowHero(doc, this.heroImage)) {
      const hero: WpBlock = new WpBlock('figure');
      hero.src = this.heroImage;
      doc.blocks.unshift(hero);
    }
    const blocks: number = doc.blocks.length;

    // 块数超过上限就整篇走 Web：Scroll + ForEach 是一次性建树，几千个块会明显卡住主线程。
    // 800 是实测安全的经验值（郑州市/维基百科这类超长条目都在 500 上下）。
    if (!doc.needWeb && blocks >= 2 && blocks <= 800) {
      this.nativeDoc = doc;
      this.useNative = true;
      this.loading = false;
      this.restoreScroll();
      return;
    }
    this.useNative = false;
    let body: string = this.parsedBody;
    if (this.showImages && this.heroImage.length > 0 && body.indexOf('<figure') < 0 && body.indexOf('<img') < 0) {
      body = '<figure><img src="' + this.heroImage + '" /></figure>' + body;
    }
    const html: string = WpHtmlBuilder.article(this.langCode, this.displayTitle, this.uiDesc(),
      body, this.resolvedTheme(), Math.round(17 * this.fontScale), this.showImages, this.imageDim);
    this.putHtml(html);
  }

  private putHtml(html: string): void {
    const dir: string = WpStore.cacheDir();
    const path: string = WpStore.writeHtml(dir, 'article_view.html', html);
    if (path.length === 0) {
      this.failed = true;
      this.loading = false;
      return;
    }
    const url: string = 'file://' + path;
    this.pageUrl = url;
    this.contentOpacity = 0;
    if (this.webAttached) {
      try {
        this.controller.loadUrl(url);
      } catch (err) {
        // Web 已随重载卸载，等 onControllerAttached 重新挂载后再载入
        this.webAttached = false;
      }
    }
  }

  private openExternal(url: string): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      ctx.startAbility({ action: 'ohos.want.action.viewData', uri: url });
    } catch (err) {
    }
  }

  private copyLink(): void {
    const link: string = WpApi.baseUrl(this.langCode) + '/wiki/' +
      encodeURIComponent(this.articleTitle.replace(/ /g, '_'));
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, link);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      this.getUIContext().getPromptAction().showToast({ message: '链接已复制' });
    });
  }

  /** 系统分享面板（Share Kit），失败退回复制链接 */
  private shareViaSystem(): void {
    const link: string = WpApi.baseUrl(this.langCode) + '/wiki/' +
      encodeURIComponent(this.articleTitle.replace(/ /g, '_'));
    const text: string = this.articleTitle + '\n' + link + '\n（来自维基百科）';
    try {
      const data: systemShare.SharedData = new systemShare.SharedData({
        utd: utd.UniformDataType.PLAIN_TEXT,
        content: text
      });
      const controller: systemShare.ShareController = new systemShare.ShareController(data);
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      controller.show(ctx, {
        previewMode: systemShare.SharePreviewMode.DETAIL,
        selectionMode: systemShare.SelectionMode.SINGLE
      });
    } catch (err) {
      this.copyLink();
    }
  }

  private openRelated(): void {
    this.openSheet('related');
    if (this.relatedList.length > 0 || this.relatedLoading) {
      return;
    }
    this.relatedLoading = true;
    WpApi.related(this.langCode, this.articleTitle, 12).then((pages: WpQueryPage[]) => {
      this.relatedList = pages;
      this.relatedLoading = false;
    }).catch(() => {
      this.relatedLoading = false;
    });
  }

  /** 简繁切换：重新按变体拉取同一标题的正文 */
  private switchVariant(): void {
    const next: string = WpStore.variant === 'zh-tw' ? 'zh-cn' : 'zh-tw';
    this.showMore = false;
    this.getUIContext().getPromptAction().showToast({
      message: next === 'zh-tw' ? '已切换为繁體中文' : '已切换为简体中文'
    });
    WpStore.setVariant(next).then(() => {
      this.loading = true;
      this.failed = false;
      this.parsedBody = '';
      this.langLinks = [];
      this.loadContent();
    });
  }

  private saveOffline(): void {
    if (this.partialBody) {
      // 只拿到摘要时存离线，等于把「一句话」当成整篇存起来，离线读到的比在线更少
      this.getUIContext().getPromptAction().showToast({
        message: '正文还没加载完整（可能被限流），稍等或点「重新加载」后再存'
      });
      return;
    }
    if (this.parsedBody.length === 0) {
      // 当前内容就是从离线文件回放的，再写一次会把好文件写成空页
      this.getUIContext().getPromptAction().showToast({ message: '当前已是离线内容，无需重复保存' });
      return;
    }
    const snapText: string = JSON.stringify({
      display: this.displayTitle,
      desc: this.articleDesc,
      body: this.parsedBody,
      sections: this.tocSections
    } as WpOfflineSnap);
    const name: string = WpStore.safeFileName(this.langCode, this.articleTitle);
    const path: string = WpStore.writeHtml(WpStore.offlineDir(), name, snapText);
    if (path.length > 0) {
      WpStore.markOffline(this.langCode, this.articleTitle, path);
      this.offlineReady = true;
      this.getUIContext().getPromptAction().showToast({ message: '已保存离线版本（' + Math.max(1, Math.round(snapText.length / 1024)) + ' KB）' });
    }
  }

  /**
   * 回到正文顶部：双击标题栏触发。
   * 原生排版走 bodyScroller，网页排版只能交给 Web 自己滚。
   */
  private scrollTop(): void {
    if (this.useNative) {
      try {
        this.bodyScroller.scrollEdge(Edge.Top);
      } catch (err) {
      }
    } else {
      try {
        // smooth 在部分内核里被忽略，直接改 scrollTop 最稳
        this.controller.runJavaScript(
          '(function(){try{window.scrollTo(0,0);document.documentElement.scrollTop=0;' +
            'document.body.scrollTop=0;}catch(e){}})();');
      } catch (err) {
      }
    }
  }

  /** 正文图点开全屏：Web 正文的 img 没有事件，这里注入一次点击绑定 */
  private bindImageClick(): void {
    if (this.useNative) {
      return;
    }
    try {
      this.controller.runJavaScript(
        '(function(){if(window.__wpImgBound){return;}window.__wpImgBound=1;' +
          'document.addEventListener("click",function(ev){' +
          'var t=ev.target;' +
          'if(!t||!t.tagName||t.tagName.toLowerCase()!=="img"){return;}' +
          'var src=t.getAttribute("src")||"";' +
          'if(!src){return;}' +
          'if(src.indexOf("data:")===0){return;}' +
          'ev.preventDefault();ev.stopPropagation();' +
          'var fig=t.closest("figure");var cap="";' +
          'if(fig){var c=fig.querySelector("figcaption");if(c){cap=(c.innerText||c.textContent||"").trim();}}' +
          'try{window.wpBridge.openImage(src,cap);}catch(e){}' +
          '},true);})();');
    } catch (err) {
    }
  }

  private punchStar(): void {
    WpHaptic.tap();
    this.getUIContext().animateTo({ duration: 120, curve: Curve.Friction }, () => {
      this.starPunch = 1.34;
    });
    setTimeout(() => {
      this.getUIContext().animateTo({ duration: WpMotion.base, curve: WpMotion.spring }, () => {
        this.starPunch = 1;
      });
    }, 120);
  }

  private toggleSave(): void {
    this.punchStar();
    if (this.saved) {
      const ids: string[] = WpStore.listIdsOf(this.langCode, this.articleTitle);
      const names: string[] = [];
      for (let i = 0; i < ids.length; i++) {
        const l: WpSavedList | null = WpStore.getList(ids[i]);
        if (l !== null) {
          names.push(l.name);
        }
      }
      WpStore.removeEntry(this.langCode, this.articleTitle).then(() => {
        this.saved = false;
        this.savedRev = this.savedRev + 1;
        this.getUIContext().getPromptAction().showToast({ message: '已从阅读列表移除' });
        if (WpAuth.signedIn()) {
          for (let i = 0; i < names.length; i++) {
            WpWiki.removeEntry(names[i], this.langCode, this.articleTitle);
          }
        }
      });
    } else {
      this.openListPicker();
    }
  }

  @Builder
  barMenus() {
    Row({ space: 2 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.saved) {
          SymbolGlyph($r('sys.symbol.bookmark_fill'))
            .fontSize(21)
            .fontColor([$r('app.color.wp_brand')])
        } else {
          SymbolGlyph($r('sys.symbol.bookmark'))
            .fontSize(21)
            .fontColor([this.subTextColor()])
        }
      }
      .width(40)
      .height(40)
      .accessibilityText(this.saved ? '取消收藏' : '收藏条目')
      .accessibilityLevel('yes')
      .onClick(() => {
        this.toggleSave();
      })

      Stack({ alignContent: Alignment.Center }) {
        WpIcon({ iconName: 'dots', iconSize: 21, iconColor: this.subTextColor() })
      }
      .width(38)
      .height(40)
      .accessibilityText('更多操作')
      .accessibilityLevel('yes')
      .onClick(() => {
        WpHaptic.tap();
        this.showMore = true;
      })
    }
    .height(40)
  }

  @Builder
  topBar() {
    Stack() {
      Row() {
        Stack({ alignContent: Alignment.Center }) {
          WpIcon({ iconName: 'chevronLeft', iconSize: 22, iconColor: this.textColor() })
        }
        .width(42)
        .height(42)
        .accessibilityText('返回')
        .accessibilityLevel('yes')
        .onClick(() => {
          WpNav.back();
        })
        Column({ space: 1 }) {
          Text(this.uiTitle())
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(WpStore.langLabel(this.langCode) + ' · 维基百科')
            .fontSize(10)
            .fontColor(this.faintTextColor())
            .opacity(this.headT)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .opacity(0.72 + 0.28 * this.headT)
        .accessibilityText('双击回到顶部')
        .accessibilityLevel('yes')

        Stack({ alignContent: Alignment.Center }) {
          if (this.saved) {
            SymbolGlyph($r('sys.symbol.bookmark_fill'))
              .fontSize(21)
              .fontColor([$r('app.color.wp_brand')])
          } else {
            SymbolGlyph($r('sys.symbol.bookmark'))
              .fontSize(21)
              .fontColor([this.subTextColor()])
          }
        }
        .width(40)
        .height(40)
        .scale({ x: this.starPunch, y: this.starPunch })
        .accessibilityText(this.saved ? '取消收藏' : '收藏条目')
        .accessibilityLevel('yes')
        .onClick(() => {
          this.toggleSave();
        })
        Stack({ alignContent: Alignment.Center }) {
          WpIcon({ iconName: 'dots', iconSize: 21, iconColor: this.subTextColor() })
        }
        .width(38)
        .height(40)
        .accessibilityText('更多操作')
        .accessibilityLevel('yes')
        .onClick(() => {
          WpHaptic.tap();
          this.showMore = true;
        })
        .bindMenu(this.moreMenu, {
          placement: Placement.BottomRight,
          enableArrow: true,
          onDisappear: () => {
            this.showMore = false;
          }
        })
      }
      .width('100%')
      .height('100%')
      .padding({ top: this.topInset, left: 6, right: 6 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(56 + this.topInset)
    // 标题条上双击回顶：返回键/书签/更多自己的点击优先，其余空白与标题都算
    .gesture(
      TapGesture({ count: 2 })
        .onAction(() => {
          WpHaptic.tap();
          this.scrollTop();
        })
    )
  }

  @Builder
  moreMenu() {
    Column() {
      this.menuItem('讨论页', () => {
        WpNav.openTalk(this.langCode, this.articleTitle);
      })
      this.menuItem('编辑本页', () => {
        WpNav.openEdit(this.langCode, this.articleTitle);
      })
      this.menuItem('查看历史', () => {
        WpNav.openRevisions(this.langCode, this.articleTitle);
      })
      this.menuItem(this.watched ? '取消监视' : '监视此条目', () => {
        this.toggleWatch();
      })
      this.menuItem(this.offlineReady ? '移除离线版本' : '保存离线版本', () => {
        if (this.offlineReady) {
          WpStore.removeOffline(this.langCode, this.articleTitle).then(() => {
            this.offlineReady = false;
            this.getUIContext().getPromptAction().showToast({ message: '已移除离线版本' });
          });
        } else {
          this.saveOffline();
        }
      })
      this.menuItem('相关条目', () => {
        this.openRelated();
      })
      this.menuItem('保存到列表…', () => {
        this.openListPicker();
      })
      if (this.langCode === 'zh') {
        this.menuItem(WpStore.variant === 'zh-tw' ? '改用简体中文' : '改用繁體中文', () => {
          this.switchVariant();
        })
      }
      if (this.langLinks.length > 0) {
        this.menuItem('其他语言（' + this.langLinks.length.toString() + '）', () => {
          this.langQuery = '';
          this.openSheet('langs');
        })
      }
      this.menuItem('系统分享', () => {
        this.shareViaSystem();
      })
      this.menuItem('复制链接（分享）', () => {
        this.copyLink();
      })
      this.menuItem('在浏览器中打开', () => {
        this.openExternal(WpApi.baseUrl(this.langCode) + '/wiki/' +
          encodeURIComponent(this.articleTitle.replace(/ /g, '_')));
      })
      this.menuItem('重新加载', () => {
        this.parsedBody = '';
        this.loading = true;
        this.loadContent();
      })
    }
    .width(210)
    .padding({ top: 2, bottom: 2 })
  }

  @Builder
  menuItem(label: string, onTap: () => void) {
    Text(label)
      .fontSize(14)
      .fontColor(this.textColor())
      .width('100%')
      .height(42)
      .padding({ left: 16, right: 16 })
      .textAlign(TextAlign.Start)
      .onClick(() => {
        this.showMore = false;
        onTap();
      })
  }

  @Builder
  toolItem(icon: string, label: string, active: boolean, idx: number) {
    Column({ space: 3 }) {
      // 收藏位要真的换图标（实心/描边），不能只换颜色：WpIcon 传名不会随状态刷新
      if (icon === 'bookmark' && active) {
        SymbolGlyph($r('sys.symbol.bookmark_fill'))
          .fontSize(21)
          .fontColor([$r('app.color.wp_brand')])
      } else if (icon === 'bookmark') {
        SymbolGlyph($r('sys.symbol.bookmark'))
          .fontSize(21)
          .fontColor([this.subTextColor()])
      } else {
        WpIcon({
          iconName: icon,
          iconSize: 21,
          iconColor: active ? $r('app.color.wp_brand') : this.subTextColor()
        })
      }
      Text(label)
        .fontSize(10)
        .fontColor(active ? $r('app.color.wp_brand') : this.faintTextColor())
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      // 悬浮页签的命中区不可靠，这里直接按项派发
      this.onTool(idx);
    })
  }

  onTool(index: number) {
    if (index === 0) {
      this.openSheet('toc');
    } else if (index === 1) {
      this.openSheet('font');
    } else if (index === 2) {
      WpNav.openLanguage();
    } else if (index === 3) {
      if (!this.useNative) {
        this.getUIContext().getPromptAction().showToast({ message: '该条目使用网页排版，暂不支持条目内查找' });
        return;
      }
      this.showFind = !this.showFind;
      if (!this.showFind) {
        this.closeFind();
      }
      this.barMeter.reset();
      this.barHide = false;
    } else if (index === 4) {
      this.toggleSave();
    }
  }

  @Builder
  emptyTabBar() {
    Column()
  }

  /**
   * 底栏浮岛：Tabs 只用来拿系统的悬浮材质和等分宽度，tabBar 内容全空；
   * 真正显示的五个工具项叠在它上面，这样收藏状态一变就能立刻换成实心书签
   * （Tabs 的 tabBar 是构建时快照，不随状态刷新）。
   */
  @Builder
  bottomBar() {
    Stack({ alignContent: Alignment.Bottom }) {
      Tabs({ barPosition: BarPosition.End, index: 0, controller: this.toolTabs }) {
        TabContent() {
          Column()
        }
        .tabBar(this.emptyTabBar())

        TabContent() {
          Column()
        }
        .tabBar(this.emptyTabBar())

        TabContent() {
          Column()
        }
        .tabBar(this.emptyTabBar())

        TabContent() {
          Column()
        }
        .tabBar(this.emptyTabBar())

        TabContent() {
          Column()
        }
        .tabBar(this.emptyTabBar())
      }
      .barHeight(54)
      .barOverlap(true)
      .barBackgroundColor(Color.Transparent)
      .scrollable(false)
      .animationDuration(WpMotion.quick)
      .barFloatingStyle({
        barSideMargin: 24,
        barBottomMargin: this.bottomInset + 12,
        maskColor: wpBarMask(wpSurfaceLevel('auto', this.materialLevel), this.dark),
        maskHeight: 40,
        systemMaterial: wpImmersiveMaterial(this.materialLevel),
        adaptToHandedness: this.handOn
      })
      .hitTestBehavior(HitTestMode.None)
      .width('100%')
      .height(54 + this.bottomInset + 12)

      Row() {
        this.toolItem('list', '目录', false, 0)
        this.toolItem('text', '字号', false, 1)
        this.toolItem('character', '语言', false, 2)
        this.toolItem('search', '查找', this.showFind, 3)
        this.toolItem('bookmark', this.saved ? '已保存' : '保存', this.saved, 4)
      }
      .width('100%')
      .height(54)
      .padding({ left: 24, right: 24 })
      .margin({ bottom: this.bottomInset + 12 })
    }
    .width('100%')
    .height(54 + this.bottomInset + 12)
  }

  @Builder
  relatedSheet() {
    Column() {
      Row() {
        Text('相关条目')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.textColor())
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 20, right: 16, top: 14, bottom: 4 })
      .alignItems(VerticalAlign.Center)

      if (this.relatedLoading) {
        Column({ space: 10 }) {
          LoadingProgress()
            .width(28)
            .height(28)
            .color($r('app.color.wp_brand'))
          Text('正在查找相关条目…')
            .fontSize(12)
            .fontColor(this.faintTextColor())
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.relatedList.length === 0) {
        Text('暂无相关条目')
          .fontSize(13)
          .fontColor(this.faintTextColor())
          .width('100%')
          .padding({ left: 20, top: 24 })
          .layoutWeight(1)
      } else {
        List({ space: 0 }) {
          ForEach(this.relatedList, (item: WpQueryPage) => {
            ListItem() {
              Column({ space: 3 }) {
                Text(WpApi.display(item.title))
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.textColor())
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if (item.description !== undefined && item.description.length > 0) {
                  Text(WpApi.display(item.description))
                    .fontSize(12)
                    .fontColor(this.subTextColor())
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
              }
              .alignItems(HorizontalAlign.Start)
              .width('100%')
              .padding({ left: 20, right: 20, top: 11, bottom: 11 })
            }
            .onClick(() => {
              this.closeSheet();
              const desc: string = item.description === undefined ? '' : item.description;
              const thumb: string = item.thumbnail === undefined ? '' : item.thumbnail.source;
              WpNav.openArticle(new WpArticleParam(item.title, this.langCode, desc, thumb));
            })
          }, (item: WpQueryPage) => item.title)
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 1, color: $r('sys.color.comp_divider'), startMargin: 20, endMargin: 20 })
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Start)
  }

  /** 打开阅读列表选择面板（可多选） */
  private openListPicker(): void {
    this.pickerLists = WpStore.getLists();
    this.pickedIds = WpStore.listIdsOf(this.langCode, this.articleTitle);
    this.openSheet('lists');
  }

  private async toggleInList(listId: string): Promise<void> {
    const param: WpArticleParam | null = this.param;
    const thumb: string = param === null ? '' : param.thumb;
    const list: WpSavedList | null = WpStore.getList(listId);
    if (list === null) {
      return;
    }
    const inList: boolean = WpStore.isInList(listId, this.langCode, this.articleTitle);
    if (inList) {
      await WpStore.removeFromList(listId, this.langCode, this.articleTitle);
      if (WpAuth.signedIn()) {
        WpWiki.removeEntry(list.name, this.langCode, this.articleTitle);
      }
    } else {
      await WpStore.saveToList(listId, this.langCode, this.articleTitle, this.articleDesc, thumb);
      if (WpAuth.signedIn()) {
        WpWiki.pushEntry(list.name, this.langCode, this.articleTitle);
      }
    }
    this.saved = WpStore.isSaved(this.langCode, this.articleTitle);
    this.savedRev = this.savedRev + 1;
    this.pickerLists = WpStore.getLists();
    this.pickedIds = WpStore.listIdsOf(this.langCode, this.articleTitle);
    this.getUIContext().getPromptAction().showToast({
      message: inList ? ('已从「' + list.name + '」移除') : ('已保存到「' + list.name + '」')
    });
  }

  @Builder
  listSheet() {
    Column() {
      Row() {
        Text('保存到列表')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.textColor())
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 20, right: 56, top: 14, bottom: 4 })
      .alignItems(VerticalAlign.Center)

      Text('可同时加入多个列表；关闭面板不会改动保存状态')
        .fontSize(11)
        .fontColor(this.faintTextColor())
        .width('100%')
        .padding({ left: 20, right: 56, bottom: 6 })

      List() {
        ForEach(this.pickerLists, (item: WpSavedList) => {
          ListItem() {
            Row({ space: 10 }) {
              Column({ space: 2 }) {
                Text(item.name)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.textColor())
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(item.entries.length.toString() + ' 个条目')
                  .fontSize(12)
                  .fontColor(this.subTextColor())
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Stack({ alignContent: Alignment.Center }) {
                if (this.pickedIds.indexOf(item.id) >= 0) {
                  Column()
                    .width(22)
                    .height(22)
                    .borderRadius(11)
                    .backgroundColor($r('app.color.wp_brand'))
                  Text('✓')
                    .fontSize(13)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.wp_on_brand'))
                } else {
                  Column()
                    .width(22)
                    .height(22)
                    .borderRadius(11)
                    .border({ width: 1.5, color: $r('sys.color.comp_divider') })
                }
              }
              .width(24)
              .height(24)
            }
            .width('100%')
            .padding({ left: 20, right: 20, top: 12, bottom: 12 })
          }
          .onClick(() => {
            this.toggleInList(item.id);
          })
        }, (item: WpSavedList) => 'pl_' + item.id + '_' +
          (this.pickedIds.indexOf(item.id) >= 0 ? '1' : '0') + '_' + item.entries.length.toString())
      }
      .width('100%')
      .layoutWeight(1)
      .divider({ strokeWidth: 1, color: this.hairlineColor(), startMargin: 20, endMargin: 20 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Start)
  }

  /** 其他语言按语言名、本地名称或条目译名过滤 */
  private visibleLangLinks(): WpLangLink[] {
    const q: string = this.langQuery.trim().toLowerCase();
    if (q.length === 0) {
      return this.langLinks;
    }
    const out: WpLangLink[] = [];
    for (let i = 0; i < this.langLinks.length; i++) {
      const link: WpLangLink = this.langLinks[i];
      const hay: string = ((link.autonym === undefined ? '' : link.autonym) + ' ' +
        link.title + ' ' + link.lang).toLowerCase();
      if (hay.indexOf(q) >= 0) {
        out.push(link);
      }
    }
    return out;
  }

  @Builder
  langSheet() {
    Column() {
      Row() {
        Text('其他语言')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.textColor())
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 20, right: 56, top: 14, bottom: 4 })
      .alignItems(VerticalAlign.Center)

      Text('同一主题在不同语言中的版本 · ' + this.langLinks.length.toString())
        .fontSize(11)
        .fontColor(this.faintTextColor())
        .width('100%')
        .padding({ left: 20, right: 56, bottom: 6 })

      Search({ value: this.langQuery, placeholder: '搜索语言' })
        .width('100%')
        .height(38)
        .margin({ bottom: 6 })
        .backgroundColor(this.dark ? $r('sys.color.comp_background_tertiary') : $r('sys.color.comp_background_tertiary'))
        .borderRadius(19)
        .textFont({ size: 13 })
        .fontColor(this.textColor())
        .placeholderColor(this.faintTextColor())
        .onChange((value: string) => {
          this.langQuery = value;
        })

      if (this.visibleLangLinks().length === 0) {
        Column({ space: 8 }) {
          Text('没有找到匹配的语言')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
          Text('换个关键词试试')
            .fontSize(12)
            .fontColor(this.subTextColor())
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ bottom: 40 })
      }

      List() {
        ForEach(this.visibleLangLinks(), (link: WpLangLink) => {
          ListItem() {
            Row({ space: 10 }) {
              Column({ space: 2 }) {
                Text(link.autonym === undefined ? link.lang : link.autonym)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.textColor())
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(link.title)
                  .fontSize(12)
                  .fontColor(this.subTextColor())
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Text(link.lang)
                .fontSize(11)
                .fontColor(this.faintTextColor())
            }
            .width('100%')
            .padding({ left: 20, right: 20, top: 11, bottom: 11 })
          }
          .onClick(() => {
            this.closeSheet();
            WpNav.openArticle(new WpArticleParam(link.title, link.lang, '', ''));
          })
        }, (link: WpLangLink) => 'll_' + link.lang)
      }
      .width('100%')
      .layoutWeight(1)
      .divider({ strokeWidth: 1, color: this.hairlineColor(), startMargin: 20, endMargin: 20 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Start)
  }

  @Builder
  refCard() {
    Column({ space: 8 }) {
      Row() {
        Text('参考文献')
          .fontSize(11)
          .fontColor(this.faintTextColor())
          .layoutWeight(1)
        WpIcon({ iconName: 'close', iconSize: 13, iconColor: this.faintTextColor() })
          .padding(6)
          .onClick(() => {
            this.showRef = false;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.refText)
        .fontSize(13)
        .lineHeight(20)
        .fontColor(this.textColor())
        .maxLines(6)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .width('100%')
    .padding({ left: 16, right: 12, top: 12, bottom: 14 })
    .backgroundColor(this.dark ? '#CC1A2028' : '#CCF7F9FC')
    .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
    .borderRadius(18)
    .border({ width: 1, color: this.hairlineColor() })
    .shadow({ radius: 18, color: $r('app.color.wp_shadow'), offsetY: 4 })
    .onClick(() => {
    })
  }

  /** 编辑页保存成功后回来，正文要重新拉一次 */
  private onReloadRev(): void {
    if (this.parsedBody.length === 0 && this.articleTitle.length === 0) {
      return;
    }
    this.loading = true;
    this.failed = false;
    this.parsedBody = '';
    this.loadContent();
  }

  /** 监视 / 取消监视：未登录先引导登录，失败把原因原样提示 */
  private async toggleWatch(): Promise<void> {
    if (!WpAuth.signedIn()) {
      this.getUIContext().getPromptAction().showToast({ message: '先登录才能监视条目' });
      WpNav.openLogin();
      return;
    }
    const next: boolean = !this.watched;
    const err: string = await WpWiki.setWatch(this.langCode, this.articleTitle, next);
    if (err.length > 0) {
      this.getUIContext().getPromptAction().showToast({ message: err });
      return;
    }
    this.watched = next;
    WpHaptic.tap();
    this.getUIContext().getPromptAction().showToast({
      message: next ? '已加入监视列表' : '已取消监视'
    });
  }

  /** 点正文脚注上标：优先用解析时摘下来的脚注原文，查不到就退回记号本身 */
  private onRefTap(href: string, label: string): void {
    let id: string = href.indexOf('#') >= 0 ? href.substring(href.lastIndexOf('#') + 1) : href;
    if (id.length === 0 || this.nativeDoc.refs[id] === undefined) {
      const mapped: string | undefined = this.nativeDoc.refIndex[label.replace(/\s+/g, '').trim()];
      if (mapped !== undefined) {
        id = mapped;
      }
    }
    const note: string = this.nativeDoc.refs[id] !== undefined ? this.nativeDoc.refs[id] : '';
    this.refText = note.length > 0 ? note : ('脚注 ' + label.trim());
    this.showRef = true;
    WpHaptic.tap();
  }

  /** 系统 sheet 开合回调：负责把四个业务开关复位，避免用自绘遮罩 */
  private onSheetOn(): void {
    const going: boolean = this.sheetOn;
    this.getUIContext().animateTo({ duration: WpMotion.base, curve: WpMotion.soft }, () => {
      this.sheetProg = going ? 1 : 0;
    });
    if (!going) {
      this.showToc = false;
      this.showFont = false;
      this.showRelated = false;
      this.showLists = false;
      this.showLangs = false;
    }
  }

  private openSheet(kind: string): void {
    // 目录不再是半模态：改成从右侧跟手滑入的抽屉（原版 Android 的目录操作逻辑）
    if (kind === 'toc') {
      this.openDrawer();
      return;
    }
    this.sheetKind = kind;
    this.showToc = kind === 'toc';
    this.showFont = kind === 'font';
    this.showRelated = kind === 'related';
    this.showLists = kind === 'lists';
    this.showLangs = kind === 'langs';
    this.sheetOn = true;
  }

  private closeSheet(): void {
    this.sheetOn = false;
  }

  // ── 目录抽屉（跟手）────────────────────────────────────────────
  /** 抽屉宽度：原版 Android 目录抽屉约占屏宽 86%，左侧留一条正文做层次 */
  private drawerWidth(): number {
    return this.vpW > 0 ? this.vpW * 0.86 : 340;
  }

  private drawerClosed(): boolean {
    return this.drawerX > this.drawerWidth() - 2;
  }

  private openDrawer(): void {
    this.showToc = true;
    this.getUIContext().animateTo({ curve: curves.springMotion(0.34, 0.86) }, () => {
      this.drawerX = 0;
    });
  }

  /** 松手吸附：位移过半或速度足够就开，否则回弹收起 */
  private snapDrawer(vx: number): void {
    const w0: number = this.drawerWidth();
    const open: boolean = this.drawerX < w0 * 0.5 || (vx < -600 && this.drawerX < w0 * 0.8);
    if (open) {
      this.openDrawer();
      return;
    }
    this.showToc = false;
    this.getUIContext().animateTo({ curve: curves.springMotion(0.32, 0.9) }, () => {
      this.drawerX = w0;
    });
  }

  private dismissDrawer(): void {
    this.showToc = false;
    this.getUIContext().animateTo({ curve: curves.springMotion(0.32, 0.9) }, () => {
      this.drawerX = this.drawerWidth();
    });
  }

  /** 各面板高度不同，系统 sheet 支持百分比长度 */
  private sheetHeight(): string {
    if (this.sheetKind === 'toc' || this.sheetKind === 'related') {
      return '58%';
    }
    if (this.sheetKind === 'lists') {
      return '56%';
    }
    if (this.sheetKind === 'langs') {
      return '62%';
    }
    if (this.sheetKind === 'link') {
      return '46%';
    }
    if (this.sheetKind === 'def') {
      return '42%';
    }
    return '38%';
  }

  /** 单一半模态：目录 / 字号 / 相关条目 / 阅读列表 / 语言 / 链接预览 / 词典 全部走系统面板 */
  @Builder
  articleSheet() {
    Column() {
      if (this.sheetKind === 'font') {
        this.fontSheet()
      } else if (this.sheetKind === 'related') {
        this.relatedSheet()
      } else if (this.sheetKind === 'lists') {
        this.listSheet()
      } else if (this.sheetKind === 'link') {
        this.linkSheet()
      } else if (this.sheetKind === 'def') {
        this.defSheet()
      } else {
        this.langSheet()
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 链接预览面板：与官方 App 一致——先给一眼摘要，再决定是否进条目 */
  @Builder
  linkSheet() {
    Column({ space: 12 }) {
      Row() {
        Text('条目预览')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.textColor())
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 20, right: 56, top: 10 })
      .alignItems(VerticalAlign.Center)

      Row({ space: 12 }) {
        if (this.previewThumb.length > 0) {
          Image(this.previewThumb)
            .width(64)
            .height(64)
            .borderRadius(12)
            .objectFit(ImageFit.Cover)
            .draggable(false)
        }
        Column({ space: 4 }) {
          Text(this.previewTitle)
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text(this.previewText.length > 0 ? this.previewText : (this.previewLoading ? '正在加载…' : ''))
            .fontSize(13.5)
            .lineHeight(20)
            .fontColor(this.faintTextColor())
            .maxLines(4)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8 })

      Row({ space: 10 }) {
        Button('打开条目')
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .backgroundColor($r('app.color.wp_brand'))
          .fontColor($r('app.color.wp_on_brand'))
          .borderRadius(22)
          .onClick(() => {
            const t: string = this.previewTitle;
            this.closeSheet();
            WpHaptic.tap();
            WpNav.openArticle(new WpArticleParam(t, this.langCode, this.previewText.substring(0, 80),
              this.previewThumb));
          })
        Button('新标签页')
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .backgroundColor($r('sys.color.comp_background_secondary'))
          .fontColor(this.textColor())
          .borderRadius(22)
          .onClick(() => {
            const t: string = this.previewTitle;
            this.closeSheet();
            WpHaptic.tap();
            WpStore.openTab(this.langCode, t, this.previewText.substring(0, 80), this.previewThumb);
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 6, bottom: 18 })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 维基词典释义面板：长按选词后从正文的文本选择菜单进来 */
  @Builder
  defSheet() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(this.defWord)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.textColor())
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .padding({ left: 20, right: 56, top: 12 })
      .alignItems(VerticalAlign.Center)

      if (this.defLoading) {
        Row({ space: 8 }) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color(this.faintTextColor())
          Text('正在查词…')
            .fontSize(13)
            .fontColor(this.faintTextColor())
        }
        .padding({ left: 20, right: 20 })
      } else {
        Scroll() {
          Text(this.defText)
            .fontSize(14.5)
            .lineHeight(23)
            .fontColor(this.textColor())
            .width('100%')
        }
        .scrollBar(BarState.Off)
        .height(150)
        .padding({ left: 20, right: 20 })
      }

      Row() {
        Button('在维基词典中打开')
          .width('100%')
          .height(44)
          .fontSize(15)
          .backgroundColor($r('sys.color.comp_background_secondary'))
          .fontColor(this.textColor())
          .borderRadius(22)
          .onClick(() => {
            this.openExternal('https://zh.wiktionary.org/wiki/' + encodeURIComponent(this.defWord));
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 16 })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 目录抽屉内容：结构与原版一致——顶部条目标题 + 章节列表，二级章节右缩进 */
  @Builder
  tocDrawer() {
    Column() {
      Row({ space: 8 }) {
        Column({ space: 3 }) {
          Text('目录')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.textColor())
          Text(this.displayTitle)
            .fontSize(11.5)
            .fontColor(this.faintTextColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Stack({ alignContent: Alignment.Center }) {
          WpIcon({ iconName: 'close', iconSize: 17, iconColor: $r('sys.color.font_secondary') })
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .onClick(() => {
          WpHaptic.tap();
          this.dismissDrawer();
        })
      }
      .width('100%')
      .padding({ left: 20, right: 14, top: 56 + this.topInset + 14, bottom: 10 })
      .alignItems(VerticalAlign.Center)

      Divider()
        .color($r('sys.color.comp_divider'))

      if (this.tocSections.length === 0) {
        Text('该条目没有可跳转的章节')
          .fontSize(13)
          .fontColor(this.faintTextColor())
          .padding(20)
      } else {
        List() {
          ForEach(this.tocSections, (sec: WpParseSection) => {
            ListItem() {
              Row({ space: 8 }) {
                Text(sec.line)
                  .fontSize(sec.toclevel > 1 ? 14 : 15)
                  .fontWeight(this.isCurrentSection(sec) ? FontWeight.Medium
                    : (sec.toclevel > 1 ? FontWeight.Normal : FontWeight.Medium))
                  .fontColor(this.isCurrentSection(sec) ? this.linkTextColor() : this.textColor())
                  .layoutWeight(1)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .onClick(() => {
                    this.dismissDrawer();
                    this.scrollToAnchor(sec.anchor === undefined ? sec.line : sec.anchor);
                  })
                // 章节编辑：只把这一节的 wikitext 交给编辑器，保存时折回全文
                Text('编辑')
                  .fontSize(12)
                  .fontColor(this.faintTextColor())
                  .padding({ left: 10, right: 4, top: 6, bottom: 6 })
                  .onClick(() => {
                    WpHaptic.tap();
                    const heading: string = sec.line;
                    this.dismissDrawer();
                    WpNav.openEdit(this.langCode, this.articleTitle, '', heading);
                  })
              }
              .width('100%')
              .padding({ left: 20 + (sec.toclevel - 1) * 16, right: 16, top: 10, bottom: 10 })
              .border({
                width: { left: 2 },
                color: this.isCurrentSection(sec) ? this.linkTextColor() : Color.Transparent
              })
            }
          }, (sec: WpParseSection) => 'tocd_' + sec.index)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .clip(true)
      }
      Column().height(this.bottomInset + 8)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  fontSheet() {
    Column({ space: 18 }) {
      Row() {
        Text('文字大小')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.textColor())
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 14 }) {
        Text('A')
          .fontSize(13)
          .fontColor(this.faintTextColor())
          .width(36)
          .height(36)
          .textAlign(TextAlign.Center)
          .borderRadius(18)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .onClick(() => {
            WpStore.setFontScale(Math.max(0.85, Math.round((this.fontScale - 0.1) * 100) / 100));
          })
        Slider({ value: this.fontScale, min: 0.85, max: 1.5, step: 0.05, style: SliderStyle.OutSet })
          .layoutWeight(1)
          .trackColor($r('sys.color.comp_background_tertiary'))
          .selectedColor($r('app.color.wp_brand'))
          .blockColor($r('app.color.wp_brand'))
          .onChange((value: number) => {
            WpStore.setFontScale(Math.round(value * 100) / 100);
          })
        Text('A')
          .fontSize(20)
          .fontColor(this.faintTextColor())
          .width(36)
          .height(36)
          .textAlign(TextAlign.Center)
          .borderRadius(18)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .onClick(() => {
            WpStore.setFontScale(Math.min(1.5, Math.round((this.fontScale + 0.1) * 100) / 100));
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text('当前字号 ' + Math.round(this.fontScale * 100).toString() + '%')
        .fontSize(12)
        .fontColor(this.faintTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)
      Column().height(this.bottomInset + 8)
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 20 })
  }

  /** 一个块的纯文本，用来判断查找是否命中 */
  private blockPlain(b: WpBlock): string {
    let s: string = '';
    if (b.kind === 'ul' || b.kind === 'ol') {
      for (const item of b.items) {
        for (const sg of item) {
          s = s + sg.text + ' ';
        }
      }
      return s;
    }
    if (b.kind === 'figure') {
      return b.caption;
    }
    if (b.kind === 'infobox' || b.kind === 'table') {
      for (const row of b.rows) {
        for (const c of row) {
          s = s + c.text + ' ';
        }
      }
      return s;
    }
    for (const sg of b.segs) {
      s = s + sg.text;
    }
    return s;
  }

  private runFind(q: string): void {
    this.findQuery = q;
    this.findHits = [];
    this.findAnchors = [];
    this.findPos = 0;
    const needle: string = q.trim().toLowerCase();
    if (needle.length === 0 || !this.useNative) {
      return;
    }
    const blocks: WpBlock[] = this.nativeDoc.blocks;
    let cur: string = '';
    for (let i: number = 0; i < blocks.length; i++) {
      const b: WpBlock = blocks[i];
      if (b.kind === 'h2' && b.anchorId.length > 0) {
        cur = b.anchorId;
      }
      if (this.blockPlain(b).toLowerCase().indexOf(needle) >= 0) {
        this.findHits.push(i);
        this.findAnchors.push(cur);
      }
    }
    if (this.findHits.length > 0) {
      this.findJump(0);
    }
  }

  /** 跳到第 delta 个命中块（循环）：定位到该块所在章节 */
  private findJump(delta: number): void {
    if (!this.useNative || this.findHits.length === 0) {
      return;
    }
    if (delta !== 0) {
      this.findPos = (this.findPos + delta + this.findHits.length) % this.findHits.length;
    }
    const anchor: string = this.findAnchors[this.findPos];
    if (anchor.length > 0) {
      this.scrollToAnchor(anchor);
    } else {
      this.bodyScroller.scrollTo({
        xOffset: 0,
        yOffset: 0,
        animation: { duration: 320, curve: Curve.EaseOut }
      });
    }
    this.barMeter.reset();
    this.barHide = false;
  }

  private closeFind(): void {
    this.showFind = false;
    this.findQuery = '';
    this.findHits = [];
    this.findPos = 0;
  }

  @Builder
  findBar() {
    Row({ space: 8 }) {
      WpIcon({ iconName: 'search', iconSize: 15, iconColor: this.faintTextColor() })
      TextInput({ text: this.findQuery, placeholder: '在条目中查找' })
        .fontSize(14)
        .fontColor(this.textColor())
        .placeholderColor(this.faintTextColor())
        .height(38)
        .padding(0)
        .layoutWeight(1)
        .backgroundColor(Color.Transparent)
        .caretColor($r('app.color.wp_brand'))
        .onChange((v: string) => {
          this.runFind(v);
        })
      Text(this.findQuery.length === 0 ? '' :
        (this.findHits.length === 0 ? '无结果' :
          (this.findPos + 1).toString() + '/' + this.findHits.length.toString()))
        .fontSize(12)
        .fontColor(this.faintTextColor())
      if (this.findHits.length > 0) {
        Text('↑')
          .fontSize(16)
          .fontColor(this.subTextColor())
          .width(26)
          .height(34)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.findJump(-1);
          })
        Text('↓')
          .fontSize(16)
          .fontColor(this.subTextColor())
          .width(26)
          .height(34)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.findJump(1);
          })
      }
      Text('✕')
        .fontSize(13)
        .fontColor(this.faintTextColor())
        .width(28)
        .height(34)
        .textAlign(TextAlign.Center)
        .accessibilityText('关闭查找')
        .onClick(() => {
          this.closeFind();
        })
    }
    .width('100%')
    .height(50)
    .padding({ left: 14, right: 6 })
    .margin({ top: this.topInset + 56, bottom: 2 })
    .borderRadius(14)
    .backgroundColor(this.surfaceColor())
    .border({ width: 1, color: this.hairlineColor() })
  }

  private scrollToAnchor(anchor: string): void {
    if (this.useNative) {
      // 原生正文：按目录锚点对应的二级标题实测位置滚动（留出标题栏高度）
      const target: number = this.bodyAnchor.byAnchor[anchor] ?? -1;
      if (target >= 0) {
        this.bodyScroller.scrollTo({
          xOffset: 0,
          yOffset: Math.max(0, target - (this.showFind ? 112 : 56) - this.topInset + 8),
          animation: { duration: 380, curve: Curve.EaseOut }
        });
        // 跳转后正文早已滚过文章头，工具条会处于收起态；这里强制拉回来，
        // 否则用户刚跳完就找不到目录/字号入口，也看不到目录里的高亮项
        this.barMeter.reset();
        this.barHide = false;
      }
      return;
    }
    const safe: string = JSON.stringify(anchor);
    this.controller.runJavaScript('(function(){var el=document.getElementById(' + safe +
      ');if(el){el.scrollIntoView({behavior:"smooth",block:"start"});}})()');
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Bottom }) {
        Column() {
          if (this.showFind) {
            Column() {
              this.findBar()
            }
            .width('100%')
            .padding({ left: 16, right: 16 })
          }
          if (this.loading) {
            Column({ space: 14 }) {
              LoadingProgress()
                .width(38)
                .height(38)
                .color($r('app.color.wp_brand'))
              Text('正在载入条目…')
                .fontSize(13)
                .fontColor(this.faintTextColor())
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          } else if (this.failed) {
            Column({ space: 14 }) {
              Text('◍')
                .fontSize(44)
                .fontColor(this.faintTextColor())
              Text('条目加载失败')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.textColor())
              Text(WpHttp.lastStatus === 429 ?
              '维基接口刚才限流了（请求过于频繁），等十几秒再点「重新加载」' :
              '请检查网络连接，或确认该条目在当前语言版本中存在')
                .fontSize(13)
                .fontColor(this.faintTextColor())
                .textAlign(TextAlign.Center)
                .padding({ left: 32, right: 32 })
              Button('重新加载')
                .fontSize(14)
                .height(40)
                .backgroundColor($r('app.color.wp_brand'))
                .fontColor($r('app.color.wp_on_brand'))
                .onClick(() => {
                  this.loading = true;
                  this.failed = false;
                  this.loadContent();
                })
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          } else if (this.useNative) {
            // 正文原生渲染：内容就是 ArkUI 节点，标题栏材质/模糊才有东西可采样
            WpArticleBody({
              doc: this.nativeDoc,
              anchor: this.bodyAnchor,
              scroller: this.bodyScroller,
              title: this.displayTitle,
              desc: this.uiDesc(),
              findQuery: this.findQuery,
              // 查找栏已在正文上方占位，正文不再重复留出顶部空间
              headerPad: this.showFind ? 0 : 56,
              onLink: (href: string) => {
                  this.onInternalLink(href);
                },
                onImage: (url: string, caption: string) => {
                  this.onImageTap(url, caption);
                },
              onRef: (href: string, label: string) => {
                this.onRefTap(href, label);
              },
              onDefine: (word: string) => {
                this.openDefine(word);
              },
              onNewTab: (href: string) => {
                this.openLinkInNewTab(href);
              },
              onCopyLink: (href: string) => {
                this.copyLinkOf(href);
              },
              onScrollY: (y: number) => {
                this.applyScrollY(y);
              },
              onSection: (anchorId: string) => {
                this.curSection = anchorId;

              },
              onHeadVisible: (visible: boolean) => {
                // 只在回到文章头部时把工具条唤回；往下滚动是否收起交给方向计步，
                // 避免「标题离开视口」和「向下滚」两套条件互相打架、回滚一点却唤不回工具条
                if (!visible || !this.barHide || this.showToc || this.showFont) {
                  return;
                }
                this.barMeter.reset();
                this.getUIContext().animateTo({ duration: WpMotion.quick, curve: WpMotion.spring }, () => {
                  this.barHide = false;
                });
              }
            })
              .layoutWeight(1)
              .width('100%')
          } else {
            // 异步渲染：Web 是独立 surface 图层。实测系统材质、标题栏背景模糊都采样不到它的像素（见路线图第十六批）
            Web({ src: '', controller: this.controller })
              .layoutWeight(1)
              .width('100%')
              .javaScriptAccess(true)
              .fileAccess(true)
              .domStorageAccess(true)
              .imageAccess(true)
              .verticalScrollBarAccess(false)
              .horizontalScrollBarAccess(false)
              .darkMode(WebDarkMode.Off)
              .forceDarkAccess(false)
              .zoomAccess(false)
              .opacity(this.contentOpacity)
              .javaScriptProxy({
                object: this.bridge,
                name: 'wpBridge',
                methodList: ['openArticle', 'openExternal', 'openImage', 'openRef', 'notifyScroll'],
                controller: this.controller
              })
              .onControllerAttached(() => {
                this.webAttached = true;
                if (this.pageUrl.length > 0) {
                  this.controller.loadUrl(this.pageUrl);
                }
              })
              .onPageEnd(() => {
                this.loadedOnce = true;
                this.bindImageClick();
                this.getUIContext().animateTo({ duration: WpMotion.base, curve: Curve.Friction }, () => {
                  this.contentOpacity = 1;
                });
              })
              .onErrorReceive((event: OnErrorReceiveEvent) => {
                // 只有主文档失败才算条目加载失败；图片/样式等子资源 404 不应整页报错
                if (this.loadedOnce || event === null || event === undefined) {
                  return;
                }
                if (event.request.isMainFrame()) {
                  this.failed = true;
                  this.loading = false;
                }
              })
          }
        }
        .width('100%')
        .height('100%')
        // 原生正文自己留让位（正文要能从标题栏底下穿过，材质才有内容可采样）；Web 正文仍由外层让位
        .padding({ top: this.useNative ? 0 : 56 + this.topInset })

        // 参考文献浮动卡：点正文里的上标弹出，四周都离开屏幕边缘
        if (this.showRef) {
          Stack() {
            Column() {
              this.refCard()
            }
            .width('100%')
            .padding({ left: 16, right: 16 })
          }
          .width('100%')
          .height('100%')
          .padding({ bottom: this.bottomInset + 110 })
          .alignContent(Alignment.Bottom)
          .hitTestBehavior(HitTestMode.Transparent)
        }

        Column() {
          // 两个分支只差收藏状态：切换分支才能让底栏五颗图标整体重建，
          // 否则 @Builder 内的 tabBar 内容不会跟着 saved 更新
          if (this.saved) {
            this.bottomBar()
          } else {
            this.bottomBar()
          }
        }
        .width('100%')
        .padding({ bottom: 0 })
        .visibility(this.loading || this.failed ? Visibility.Hidden : Visibility.Visible)
        .translate({ y: this.barHide ? WpMotion.drop : 0 })
        .opacity(this.barHide || this.showToc ? 0 : 1)

        // 目录抽屉：遮罩 + 面板同步跟手，面板用系统模糊材质（不画玻璃条）
        if (this.drawerX < this.drawerWidth() - 0.5) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor('#000000')
            .opacity(0.38 * (1 - this.drawerX / this.drawerWidth()))
            .onClick(() => {
              WpHaptic.tap();
              this.dismissDrawer();
            })
        }
        if (this.drawerX < this.drawerWidth() - 0.5) {
          Column() {
            this.tocDrawer()
          }
          .width(this.drawerWidth())
          .height('100%')
          .translate({ x: this.drawerX })
          .backgroundBlurStyle(BlurStyle.COMPONENT_THICK, {
            colorMode: ThemeColorMode.SYSTEM,
            adaptiveColor: AdaptiveColor.AVERAGE
          })
          .backgroundColor(this.dark ? '#B8000000' : '#B8FFFFFF')
          .borderRadius({ topLeft: 26, bottomLeft: 26 })
          .clip(true)
          .shadow({ radius: 28, color: '#40000000', offsetX: -8, offsetY: 0 })
          // 抽屉内部右滑也能推回去
          .parallelGesture(
            PanGesture({ direction: PanDirection.Right, distance: 6 })
              .onActionStart(() => {
                this.dragBase = this.drawerX;
              })
              .onActionUpdate((e: GestureEvent) => {
                const w0: number = this.drawerWidth();
                this.drawerX = Math.min(w0, Math.max(0, this.dragBase + e.offsetX));
              })
              .onActionEnd((e: GestureEvent) => {
                if (this.drawerX >= this.drawerWidth() - 1) {
                  return;
                }
                this.snapDrawer(e.velocityX);
              })
          )
        }

      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.bgColor())
    }
    .onShown(() => {
      AppStorage.setOrCreate('wpDetailOpen', true);
      if (this.readStart === 0) {
        this.readStart = Date.now();
      }
    })
    // 目录抽屉：右半屏起手左划，逐帧跟手；已展开时任意位置都能继续拖
    .parallelGesture(
      PanGesture({ direction: PanDirection.Left, distance: 6 })
        .onActionStart((e: GestureEvent) => {
          this.edgeStart = e.fingerList.length > 0 ? e.fingerList[0].localX : 0;
          this.dragBase = this.drawerClosed() ? this.drawerWidth() : this.drawerX;
          this.drawDrag = this.vpW > 0 && (!this.drawerClosed() || this.edgeStart > this.vpW * 0.48);
        })
        .onActionUpdate((e: GestureEvent) => {
          if (!this.drawDrag) {
            return;
          }
          const w0: number = this.drawerWidth();
          this.drawerX = Math.min(w0, Math.max(0, this.dragBase + e.offsetX));
          if (!this.showToc) {
            this.showToc = true;
          }
        })
        .onActionEnd((e: GestureEvent) => {
          const was: boolean = this.drawDrag;
          this.drawDrag = false;
          if (!was || this.drawerX >= this.drawerWidth() - 1) {
            return;
          }
          WpHaptic.tap();
          this.snapDrawer(e.velocityX);
        })
        .onActionCancel(() => {
          this.drawDrag = false;
        })
    )
    .onHidden(() => {
      AppStorage.setOrCreate('wpDetailOpen', false);
      this.settleReading();
    })
    // 五个底部面板统一交给系统半模态：圆角、拖拽条、关闭键、形变与遮罩全部原生
    .bindSheet(this.sheetOn, this.articleSheet, {
      height: this.sheetHeight(),
      dragBar: true,
      showClose: true,
      backgroundColor: this.surfaceColor(),
      blurStyle: BlurStyle.COMPONENT_THICK,
      preferType: SheetType.BOTTOM,
      onDisappear: () => {
        this.closeSheet();
      }
    })
    .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
    .title(this.topBar(), {
      barStyle: BarStyle.STACK,
      // 系统自带的「标题栏滚动模糊」：正文已经是原生节点，滚动时从栏下穿过会被真实模糊
      scrollEffectOptions: {
        scrollEffectType: ScrollEffectType.GRADUAL_BLUR
      },
      // 与底栏/工具条同一套沉浸材质：材质档位（轻薄/标准/厚重）全局一个口径
      systemMaterial: wpImmersiveMaterial(this.materialLevel)
    })
    .hideBackButton(true)
    .backgroundColor(this.bgColor())
  }
}
