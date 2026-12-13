import { webview } from '@kit.ArkWeb';
import { display } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { WpApi } from '../model/WpApi';
import { WpStore } from '../model/WpStore';
import { WpArticleParam, WpLangLink, WpParsePayload, WpParseSection, WpQueryPage, WpSavedList, WpSummary } from '../model/WpModels';
import { WpFormat, WpImageParam, WpNav } from '../common/WpNav';
import { WpHtmlBuilder } from '../common/WpHtmlBuilder';
import { WpWebBridge } from '../common/WpWebBridge';
import { WpMotion, WpHaptic } from '../common/WpMotion';
import { WpGlassPlate, wpImmersiveStyle, wpImmersiveMaterial } from '../common/WpGlass';
import { uiMaterial } from '@kit.ArkUI';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { WpBlock, WpWikiDoc, WpWikiDocParser } from '../common/WpWikiDoc';
import { WpArticleBody, WpBodyAnchor } from './WpArticleBody';

/** 离线快照：原始正文片段 + 元信息，回放时本地重新排版 */
interface WpOfflineSnap {
  display?: string;
  desc?: string;
  body: string;
}

@Component
export struct WpArticlePage {
  private param: WpArticleParam | null = WpNav.pendingArticle;
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') materialLevel: string = 'standard';
  @StorageProp('wpFontScale') @Watch('onReadingChanged') fontScale: number = 1.0;
  @StorageProp('wpShowImages') @Watch('onReadingChanged') showImages: boolean = true;
  @StorageProp('wpDark') @Watch('onReadingChanged') dark: boolean = false;
  @StorageProp('wpReaderTheme') @Watch('onReadingChanged') readerTheme: string = 'auto';
  @StorageProp('wpVariant') variant: string = 'zh-cn';
  @StorageLink('wpSavedRev') savedRev: number = 0;
  @State loading: boolean = true;
  @State failed: boolean = false;
  @State articleTitle: string = '';
  @State articleDesc: string = '';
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
  /** 屏幕宽度（vp），底部工具条的命中选择靠它换算 */
  private vpW: number = 0;
  @State scrolled: boolean = false;
  /** 顶栏材质随滚动的连续进度 0→1（不是开关，避免"啪"一下跳出来） */
  @State headT: number = 0;
  @State barHide: boolean = false;
  /** 上一帧滚动位置，用来判断滚动方向 */
  private lastY: number = 0;
  @State pressedTool: string = '';

  private toolTabs: TabsController = new TabsController();
  private toolInited: boolean = false;
  @State showRef: boolean = false;
  @State refText: string = '';
  @State showLangs: boolean = false;
  @State showLists: boolean = false;
  @State pickerLists: WpSavedList[] = [];
  @State currentListId: string = '';
  @State langLinks: WpLangLink[] = [];
  /** 条目内查找 */
  @State showFind: boolean = false;
  @State findQuery: string = '';
  @State findHits: number[] = [];
  @State findAnchors: string[] = [];
  @State findPos: number = 0;
  private langCode: string = 'zh';
  private displayTitle: string = '';
  private parsedBody: string = '';
  private loadedOnce: boolean = false;
  private webAttached: boolean = false;
  private controller: webview.WebviewController = new webview.WebviewController();
  private bridge: WpWebBridge = new WpWebBridge();

  /** 原生正文里的链接：站内跳条目，站外交给浏览器 */
  private onInternalLink(href: string): void {
    if (href.length === 0) {
      return;
    }
    let h: string = href;
    const hash: number = h.indexOf('#');
    if (hash >= 0) {
      h = h.substring(0, hash);
    }
    if (h.startsWith('./') || h.startsWith('/wiki/') || h.startsWith('wiki/')) {
      const idx: number = h.indexOf('/wiki/');
      const article: string = idx >= 0 ? h.substring(idx + 6) : h.replace(/^\.\//, '');
      const title: string = decodeURIComponent(article).replace(/_/g, ' ');
      if (title.length > 0) {
        WpHaptic.tap();
        WpNav.openArticle(new WpArticleParam(title, this.langCode, '', ''));
      }
    } else if (h.startsWith('http')) {
      this.openExternal(h);
    }
  }

  aboutToAppear(): void {
  try {
      this.vpW = px2vp(display.getDefaultDisplaySync().width);
    } catch (err) {
      this.vpW = 0;
    }
    const param: WpArticleParam | null = this.param;
    if (param !== null) {
      this.langCode = param.lang;
      this.articleTitle = param.title;
      this.articleDesc = param.description;
      this.displayTitle = param.title;
      this.saved = WpStore.isSaved(param.lang, param.title);
      this.offlineReady = WpStore.offlinePathOf(param.lang, param.title).length > 0;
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
      WpNav.openImage(new WpImageParam(url, this.articleTitle));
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
  }

  /** 条目里的全部配图：查看页可以左右翻 */
  private articleImages(): string[] {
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
    const out: string[] = [];
    const blocks: WpBlock[] = this.nativeDoc.blocks;
    for (const b of blocks) {
      if (b.kind === 'figure' && b.src.length > 0) {
        out.push(b.caption.length > 0 ? b.caption : this.articleTitle);
      }
    }
    return out;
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
    // 顶栏：0–120 内连续过渡（材质淡入 + 标题由淡到实 + 副标题浮出），不再是阈值开关
    const t: number = Math.min(1, Math.max(0, y / 120));
    if (Math.abs(t - this.headT) > 0.008) {
      this.headT = t;
    }
    const next: boolean = y > 12;
    this.scrolled = next;
    // 底栏跟随滚动方向：向下收起、向上立刻回来（比阈值更贴手）
    const dy: number = y - this.lastY;
    this.lastY = y;
    if (dy > 4 || dy < -26) {
      const hideBar: boolean = dy > 0 && y > 260;
      if (hideBar !== this.barHide) {
        this.getUIContext().animateTo({ duration: WpMotion.base, curve: WpMotion.spring }, () => {
          this.barHide = hideBar;
        });
      }
    }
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

  private async loadContent(): Promise<void> {
    const lang: string = this.langCode;
    const title: string = this.articleTitle;
    this.webAttached = false;
    const savedPath: string = WpStore.offlinePathOf(lang, title);
    const savedRaw: string = savedPath.length > 0 ? WpStore.readHtml(savedPath) : '';
    if (savedRaw.length > 0 && savedRaw.startsWith('{"')) {
      // 离线快照存的是原始正文片段：本地重新走一遍原生解析，视觉与在线逐像素一致
      try {
        const snap = JSON.parse(savedRaw) as WpOfflineSnap;
        this.displayTitle = snap.display === undefined || snap.display.length === 0 ? title : snap.display;
        this.articleDesc = snap.desc === undefined ? this.articleDesc : snap.desc;
        this.parsedBody = snap.body;
        this.offlineReady = true;
        this.tocSections = [];
        this.renderHtml();
        this.loading = false;
        WpStore.addHistory(lang, title, this.articleDesc, '');
        return;
      } catch (err) {
        // 快照损坏就往下走老路径
      }
    }
    const offline: string = this.findOfflineHtml(lang, title);
    if (offline.length > 0) {
      this.offlineReady = true;
      this.loading = false;
      // 离线正文是自包含的 HTML：强制走 Web 容器，避免沿用上一篇的原生块把内容顶空
      this.useNative = false;
      this.nativeDoc = new WpWikiDoc();
      this.putHtml(offline);
      WpStore.addHistory(lang, title, this.articleDesc, '');
      return;
    }
    const parsed: WpParsePayload | null = await WpApi.parse(lang, title);
    if (parsed === null) {
      const summary: WpSummary | null = await WpApi.summary(lang, title);
      if (summary === null) {
        this.loading = false;
        this.failed = true;
        return;
      }
      const display: string = summary.displaytitle === undefined ? summary.title : summary.displaytitle;
      const extract: string = summary.extract === undefined ? '' : summary.extract;
      this.displayTitle = display;
      this.articleDesc = summary.description === undefined ? this.articleDesc : summary.description;
      this.parsedBody = '<p>' + extract + '</p>';
      this.tocSections = [];
      this.renderHtml();
      this.loading = false;
      WpStore.addHistory(lang, title, this.articleDesc,
        summary.thumbnail === undefined ? '' : summary.thumbnail.source);
      return;
    }
    const rawTitle: string = parsed.displaytitle === undefined ? parsed.title : parsed.displaytitle;
    this.displayTitle = rawTitle.replace(/<[^>]*>/g, '').trim();
    this.parsedBody = parsed.text === undefined ? '' : parsed.text;
    this.tocSections = parsed.sections === undefined ? [] : parsed.sections;
    this.langLinks = parsed.langlinks === undefined ? [] : parsed.langlinks;
    this.renderHtml();
    this.loading = false;
    WpStore.addHistory(lang, title, this.articleDesc, '');
  }

  private renderHtml(): void {
    // 先试原生渲染：表格/公式等原生画不了的块才整篇降级回 Web
    const doc: WpWikiDoc = WpWikiDocParser.parse(this.parsedBody);
    const blocks: number = doc.blocks.length;

    // 块数超过上限就整篇走 Web：Scroll + ForEach 是一次性建树，几千个块会明显卡住主线程。
    // 800 是实测安全的经验值（郑州市/维基百科这类超长条目都在 500 上下）。
    if (!doc.needWeb && blocks >= 2 && blocks <= 800) {
      this.nativeDoc = doc;
      this.useNative = true;
      this.loading = false;
      return;
    }
    this.useNative = false;
    const html: string = WpHtmlBuilder.article(this.langCode, this.displayTitle, this.articleDesc,
      this.parsedBody, this.resolvedTheme(), Math.round(17 * this.fontScale), this.showImages);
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
    this.showRelated = true;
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
    if (this.parsedBody.length === 0) {
      // 当前内容就是从离线文件回放的，再写一次会把好文件写成空页
      this.getUIContext().getPromptAction().showToast({ message: '当前已是离线内容，无需重复保存' });
      return;
    }
    const snapText: string = JSON.stringify({
      display: this.displayTitle,
      desc: this.articleDesc,
      body: this.parsedBody
    } as WpOfflineSnap);
    const name: string = WpStore.safeFileName(this.langCode, this.articleTitle);
    const path: string = WpStore.writeHtml(WpStore.offlineDir(), name, snapText);
    if (path.length > 0) {
      WpStore.markOffline(this.langCode, this.articleTitle, path);
      this.offlineReady = true;
      this.getUIContext().getPromptAction().showToast({ message: '已保存离线版本（' + Math.max(1, Math.round(snapText.length / 1024)) + ' KB）' });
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
      WpStore.removeEntry(this.langCode, this.articleTitle).then(() => {
        this.saved = false;
        this.getUIContext().getPromptAction().showToast({ message: '已从阅读列表移除' });
      });
    } else {
      const thumb: string = this.param === null ? '' : this.param.thumb;
      WpStore.saveToDefault(this.langCode, this.articleTitle, this.articleDesc, thumb).then(() => {
        this.saved = true;
        this.getUIContext().getPromptAction().showToast({ message: '已保存到默认列表' });
      });
    }
  }

  @Builder
  barMenus() {
    Row({ space: 2 }) {
      Stack({ alignContent: Alignment.Center }) {
        WpIcon({
          iconName: this.saved ? 'bookmark' : 'bookmarkLine',
          iconSize: 21,
          iconColor: this.saved ? $r('app.color.wp_brand') : this.subTextColor()
        })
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
          Text(this.articleTitle)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(WpStore.langName(this.langCode) + ' · 维基百科')
            .fontSize(10)
            .fontColor(this.faintTextColor())
            .opacity(this.headT)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .opacity(0.72 + 0.28 * this.headT)

        Stack({ alignContent: Alignment.Center }) {
          WpIcon({
            iconName: this.saved ? 'bookmark' : 'bookmarkLine',
            iconSize: 21,
            iconColor: this.saved ? $r('app.color.wp_brand') : this.subTextColor()
          })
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
      }
      .width('100%')
      .height('100%')
      .padding({ top: this.topInset, left: 6, right: 6 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(56 + this.topInset)
  }

  @Builder
  moreMenu() {
    Column() {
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
          this.showLangs = true;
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
    .width(190)
    .padding({ top: 6, bottom: 6 })
    .borderRadius(14)
    .backgroundColor(this.surfaceColor())
    .border({ width: 1, color: this.hairlineColor() })
    .shadow({ radius: 20, color: $r('app.color.wp_shadow'), offsetY: 6 })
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
      WpIcon({
        iconName: icon,
        iconSize: 21,
        iconColor: active ? $r('app.color.wp_brand') : this.subTextColor()
      })
      Text(label)
        .fontSize(10)
        .fontColor(active ? $r('app.color.wp_brand') : this.faintTextColor())
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      // 悬浮页签的命中区不可靠，这里直接按项派发
      this.onTool(idx);
    })
  }

  onTool(index: number) {
    if (index === 0) {
      this.showToc = true;
    } else if (index === 1) {
      this.showFont = true;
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
      this.barHide = false;
    } else if (index === 4) {
      this.toggleSave();
    }
  }

  @Builder
  bottomBar() {
    Tabs({ barPosition: BarPosition.End, index: 0, controller: this.toolTabs }) {
      TabContent() {
        Column()
      }
      .tabBar(this.toolItem('list', '目录', false, 0))

      TabContent() {
        Column()
      }
      .tabBar(this.toolItem('text', '字号', false, 1))

      TabContent() {
        Column()
      }
      .tabBar(this.toolItem('character', '语言', false, 2))

      TabContent() {
        Column()
      }
      .tabBar(this.toolItem('search', '查找', this.showFind, 3))

      TabContent() {
        Column()
      }
      .tabBar(this.toolItem('bookmark', this.saved ? '已保存' : '保存', this.saved, 4))
    }
    .barHeight(54)
    .barOverlap(true)
    .barBackgroundColor(Color.Transparent)
    .scrollable(false)
    .animationDuration(WpMotion.quick)
    .barFloatingStyle({
      barSideMargin: 24,
      barBottomMargin: this.bottomInset + 12,
      maskColor: this.dark ? '#66000000' : '#5CF1F3F5',
      maskHeight: 40,
      systemMaterial: wpImmersiveMaterial(this.materialLevel)
    })
    .onChange((index: number) => {
      // index 0 是复位态，不当作点击
      if (index === 0) {
        return;
      }
      this.getUIContext().animateTo({ duration: WpMotion.instant, curve: Curve.Friction }, () => {
        this.toolTabs.changeIndex(0);
      });
      this.onTool(index);
    })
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
        Text('✕')
          .fontSize(14)
          .fontColor(this.faintTextColor())
          .padding(8)
          .onClick(() => {
            this.showRelated = false;
          })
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
                Text(item.title)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.textColor())
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if (item.description !== undefined && item.description.length > 0) {
                  Text(item.description)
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
              this.showRelated = false;
              const desc: string = item.description === undefined ? '' : item.description;
              const thumb: string = item.thumbnail === undefined ? '' : item.thumbnail.source;
              WpNav.openArticle(new WpArticleParam(item.title, this.langCode, desc, thumb));
            })
          }, (item: WpQueryPage) => item.title)
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 1, color: $r('app.color.wp_divider'), startMargin: 20, endMargin: 20 })
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Start)
  }

  /** 保存到指定阅读列表 */
  private openListPicker(): void {
    this.pickerLists = WpStore.getLists();
    this.currentListId = WpStore.listIdOf(this.langCode, this.articleTitle);
    this.showLists = true;
  }

  private async moveToList(listId: string): Promise<void> {
    const param: WpArticleParam | null = this.param;
    const thumb: string = param === null ? '' : param.thumb;
    await WpStore.saveToList(listId, this.langCode, this.articleTitle, this.articleDesc, thumb);
    this.saved = true;
    this.savedRev = this.savedRev + 1;
    this.showLists = false;
    this.getUIContext().getPromptAction().showToast({ message: '已保存到所选列表' });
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
        Text('✕')
          .fontSize(14)
          .fontColor(this.faintTextColor())
          .padding(8)
          .onClick(() => {
            this.showLists = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 16, top: 14, bottom: 4 })
      .alignItems(VerticalAlign.Center)

      Text('同一篇条目只会保留在一个列表中，移动后原列表自动移除')
        .fontSize(11)
        .fontColor(this.faintTextColor())
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 6 })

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

              if (item.id === this.currentListId) {
                Text('✓')
                  .fontSize(15)
                  .fontColor($r('app.color.wp_brand'))
              }
            }
            .width('100%')
            .padding({ left: 20, right: 20, top: 12, bottom: 12 })
          }
          .onClick(() => {
            this.moveToList(item.id);
          })
        }, (item: WpSavedList) => 'pl_' + item.id)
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
  langSheet() {
    Column() {
      Row() {
        Text('其他语言')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.textColor())
          .layoutWeight(1)
        Text('✕')
          .fontSize(14)
          .fontColor(this.faintTextColor())
          .padding(8)
          .onClick(() => {
            this.showLangs = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 16, top: 14, bottom: 4 })
      .alignItems(VerticalAlign.Center)

      Text('同一主题在不同语言中的版本')
        .fontSize(11)
        .fontColor(this.faintTextColor())
        .width('100%')
        .padding({ left: 20, bottom: 6 })

      List() {
        ForEach(this.langLinks, (link: WpLangLink) => {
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
            this.showLangs = false;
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
        Text('✕')
          .fontSize(13)
          .fontColor(this.faintTextColor())
          .padding(4)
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
    .backgroundColor(this.surfaceColor())
    .borderRadius(18)
    .border({ width: 1, color: this.hairlineColor() })
    .shadow({ radius: 18, color: $r('app.color.wp_shadow'), offsetY: 4 })
    .onClick(() => {
    })
  }

  @Builder
  tocSheet() {
    Column() {
      Row() {
        Text('目录')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.textColor())
          .layoutWeight(1)
        Text('✕')
          .fontSize(14)
          .fontColor(this.faintTextColor())
          .padding(8)
          .onClick(() => {
            this.showToc = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 16, top: 14, bottom: 6 })
      .alignItems(VerticalAlign.Center)

      if (this.tocSections.length === 0) {
        Text('该条目没有可跳转的章节')
          .fontSize(13)
          .fontColor(this.faintTextColor())
          .padding(20)
      } else {
        List() {
          ForEach(this.tocSections, (sec: WpParseSection) => {
            ListItem() {
              Text(sec.line)
                .fontSize(sec.toclevel > 1 ? 14 : 15)
                .fontWeight(this.isCurrentSection(sec) ? FontWeight.Medium
                  : (sec.toclevel > 1 ? FontWeight.Normal : FontWeight.Medium))
                .fontColor(this.isCurrentSection(sec) ? this.linkTextColor() : this.textColor())
                .width('100%')
                .padding({ left: 20 + (sec.toclevel - 1) * 16, right: 20, top: 11, bottom: 11 })
                .border({
                  width: { left: 2 },
                  color: this.isCurrentSection(sec) ? this.linkTextColor() : Color.Transparent
                })
                .onClick(() => {
                  this.showToc = false;
                  this.scrollToAnchor(sec.anchor === undefined ? sec.line : sec.anchor);
                })
            }
          }, (sec: WpParseSection) => 'toc_' + sec.index)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .clip(true)
      }
      Column().height(this.bottomInset)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.surfaceColor())
    .borderRadius({ topLeft: 20, topRight: 20 })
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
        Text('✕')
          .fontSize(14)
          .fontColor(this.faintTextColor())
          .padding(8)
          .onClick(() => {
            this.showFont = false;
          })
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
          .backgroundColor($r('app.color.wp_chip_bg'))
          .onClick(() => {
            WpStore.setFontScale(Math.max(0.85, Math.round((this.fontScale - 0.1) * 100) / 100));
          })
        Slider({ value: this.fontScale, min: 0.85, max: 1.5, step: 0.05, style: SliderStyle.OutSet })
          .layoutWeight(1)
          .trackColor($r('app.color.wp_chip_bg'))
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
          .backgroundColor($r('app.color.wp_chip_bg'))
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
    .backgroundColor(this.surfaceColor())
    .borderRadius({ topLeft: 20, topRight: 20 })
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
    .margin({ left: 16, right: 16, top: this.topInset + 56, bottom: 2 })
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
            this.findBar()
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
              Text('请检查网络连接，或确认该条目在当前语言版本中存在')
                .fontSize(13)
                .fontColor(this.faintTextColor())
                .textAlign(TextAlign.Center)
                .padding({ left: 32, right: 32 })
              Button('重新加载')
                .fontSize(14)
                .height(40)
                .backgroundColor($r('app.color.wp_brand'))
                .fontColor(Color.White)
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
              desc: this.articleDesc,
              findQuery: this.findQuery,
              headerPad: this.showFind ? 112 : 56,
              onLink: (href: string) => {
                  this.onInternalLink(href);
                },
                onImage: (url: string, caption: string) => {
                  this.onImageTap(url, caption);
                },
              onScrollY: (y: number) => {
                this.applyScrollY(y);
              },
              onSection: (anchorId: string) => {
                this.curSection = anchorId;

              },
              onHeadVisible: (visible: boolean) => {
                const hide: boolean = !visible;
                if (hide !== this.barHide && !this.showToc && !this.showFont) {
                  this.getUIContext().animateTo({ duration: WpMotion.base, curve: WpMotion.spring }, () => {
                    this.barHide = hide;
                  });
                }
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

        Column() {
          this.bottomBar()
        }
        .width('100%')
        .padding({ bottom: 0 })
        .onClick((e: ClickEvent) => {
          // 悬浮页签自身的点击不可靠，这里按横向四等分直接派发
          if (this.vpW > 0) {
            const idx: number = Math.min(3, Math.max(0, Math.floor(e.x / (this.vpW / 4))));
            this.onTool(idx);
          }
        })
        .visibility(this.loading || this.failed ? Visibility.Hidden : Visibility.Visible)
        .translate({ y: this.barHide ? WpMotion.drop : 0 })
        .opacity(this.barHide ? 0 : 1)

        if (this.showToc || this.showFont) {
          Column() {
            if (this.showToc) {
              Column() {
                this.tocSheet()
              }
              .width('100%')
              .height('58%')
              .backgroundColor(this.surfaceColor())
              .borderRadius({ topLeft: 22, topRight: 22 })
              .padding({ bottom: this.bottomInset + 8 })
              .onClick(() => {
              })
              .transition(TransitionEffect.move(TransitionEdge.BOTTOM)
                .animation({ duration: WpMotion.slow, curve: WpMotion.soft }))
            } else {
              Column() {
                this.fontSheet()
              }
              .width('100%')
              .height(268)
              .backgroundColor(this.surfaceColor())
              .borderRadius({ topLeft: 22, topRight: 22 })
              .padding({ bottom: this.bottomInset + 8 })
              .onClick(() => {
              })
              .transition(TransitionEffect.move(TransitionEdge.BOTTOM)
                .animation({ duration: WpMotion.slow, curve: WpMotion.soft }))
            }
          }
          .width('100%')
          .height('100%')
          .backgroundColor('#66000000')
          .justifyContent(FlexAlign.End)
          .transition(TransitionEffect.OPACITY.animation({ duration: WpMotion.quick }))
          .onClick(() => {
            this.showToc = false;
            this.showFont = false;
          })
        }

        if (this.showRelated) {
          Column() {
            Column() {
              this.relatedSheet()
            }
            .width('100%')
            .height('58%')
            .backgroundColor(this.surfaceColor())
            .borderRadius({ topLeft: 22, topRight: 22 })
            .padding({ bottom: this.bottomInset + 8 })
            .onClick(() => {
            })
            .transition(TransitionEffect.move(TransitionEdge.BOTTOM)
              .animation({ duration: WpMotion.slow, curve: WpMotion.soft }))
          }
          .width('100%')
          .height('100%')
          .backgroundColor('#66000000')
          .justifyContent(FlexAlign.End)
          .transition(TransitionEffect.OPACITY.animation({ duration: WpMotion.quick }))
          .onClick(() => {
            this.showRelated = false;
          })
        }

        if (this.showRef) {
          Column() {
            this.refCard()
          }
          .width('100%')
          .padding({ left: 16, right: 16, bottom: this.bottomInset + 76 })
          .transition(TransitionEffect.move(TransitionEdge.BOTTOM)
            .combine(TransitionEffect.OPACITY)
            .animation({ duration: WpMotion.base, curve: WpMotion.soft }))
        }

        if (this.showLists) {
          Column() {
            Column() {
              this.listSheet()
            }
            .width('100%')
            .height('56%')
            .backgroundColor(this.surfaceColor())
            .borderRadius({ topLeft: 22, topRight: 22 })
            .padding({ bottom: this.bottomInset + 8 })
            .onClick(() => {
            })
            .transition(TransitionEffect.move(TransitionEdge.BOTTOM)
              .animation({ duration: WpMotion.slow, curve: WpMotion.soft }))
          }
          .width('100%')
          .height('100%')
          .backgroundColor('#66000000')
          .justifyContent(FlexAlign.End)
          .transition(TransitionEffect.OPACITY.animation({ duration: WpMotion.quick }))
          .onClick(() => {
            this.showLists = false;
          })
        }

        if (this.showLangs) {
          Column() {
            Column() {
              this.langSheet()
            }
            .width('100%')
            .height('62%')
            .backgroundColor(this.surfaceColor())
            .borderRadius({ topLeft: 22, topRight: 22 })
            .padding({ bottom: this.bottomInset + 8 })
            .onClick(() => {
            })
            .transition(TransitionEffect.move(TransitionEdge.BOTTOM)
              .animation({ duration: WpMotion.slow, curve: WpMotion.soft }))
          }
          .width('100%')
          .height('100%')
          .backgroundColor('#66000000')
          .justifyContent(FlexAlign.End)
          .transition(TransitionEffect.OPACITY.animation({ duration: WpMotion.quick }))
          .onClick(() => {
            this.showLangs = false;
          })
        }

        if (this.showMore) {
          Column() {
            Column() {
              this.moreMenu()
            }
            .width(190)
            .margin({ top: this.topInset + 52, right: 12 })
            .onClick(() => {
            })
            .transition(TransitionEffect.asymmetric(
              TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.92, y: 0.92 }))
                .animation({ duration: WpMotion.base, curve: WpMotion.soft }),
              TransitionEffect.OPACITY.animation({ duration: WpMotion.quick })))
          }
          .width('100%')
          .height('100%')
          .backgroundColor('#33000000')
          .alignItems(HorizontalAlign.End)
          .justifyContent(FlexAlign.Start)
          .transition(TransitionEffect.OPACITY.animation({ duration: WpMotion.quick }))
          .onClick(() => {
            this.showMore = false;
          })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.bgColor())
    }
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


