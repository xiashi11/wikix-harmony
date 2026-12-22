import { WpNav } from '../common/WpNav';
import { WpFormat } from '../common/WpNav';
import { WpArticleParam, WpSavedList } from '../model/WpModels';
import { WpStore } from '../model/WpStore';
import { WpMotion, WpHaptic } from '../common/WpMotion';
import { WpFont } from '../common/WpFont';
import { WpScroll } from '../common/WpScroll';
import { WpTopBus } from '../common/WpTopBus';
import { wpImmersiveSupported, wpImmersiveStyle, wpImmersiveMaterial, wpSurfaceMaterial, wpSurfaceLevel, wpBarMask, wpComputeLevel } from '../common/WpGlass';
import { uiMaterial, LengthMetrics } from '@kit.ArkUI';
import {
  HdsNavigation,
  HdsNavigationTitleMode,
  HdsTabs,
  HdsTabsController,
  ScrollEffectType as HdsScrollEffectType,
  BlurStrategy,
  hdsMaterial,
  TitleBarStyleOptions,
  DividerShowType
} from '@kit.UIDesignKit';
import { WpIcon } from '../common/WpIcon';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WpExploreTab } from '../view/WpExploreTab';
import { WpSearchTab } from '../view/WpSearchTab';
import { WpSavedTab } from '../view/WpSavedTab';
import { WpHistoryTab } from '../view/WpHistoryTab';
import { WpMoreTab } from '../view/WpMoreTab';
import { WpArticlePage } from '../view/WpArticlePage';
import { WpSettingsPage } from '../view/WpSettingsPage';
import { WpLanguagePage } from '../view/WpLanguagePage';
import { WpAboutPage } from '../view/WpAboutPage';
import { WpImagePage } from '../view/WpImagePage';
import { WpSavedListPage } from '../view/WpSavedListPage';
import { WpNearbyPage } from '../view/WpNearbyPage';
import { WpTabsPage } from '../view/WpTabsPage';
import { WpInsightsPage } from '../view/WpInsightsPage';
import { WpInterestsPage } from '../view/WpInterestsPage';
import { WpMaterialPage } from '../view/WpMaterialPage';
import { WpLoginPage } from '../view/WpLoginPage';
import { WpTalkPage } from '../view/WpTalkPage';
import { WpEditPage } from '../view/WpEditPage';
import { WpWatchlistPage } from '../view/WpWatchlistPage';
import { WpContributionsPage } from '../view/WpContributionsPage';
import { WpNotificationsPage } from '../view/WpNotificationsPage';
import { WpSuggestedPage } from '../view/WpSuggestedPage';
import { WpRevisionsPage } from '../view/WpRevisionsPage';
import { WpDiffPage } from '../view/WpDiffPage';
import { WpRecListPage } from '../view/WpRecListPage';
import { WpRecOnboardingPage } from '../view/WpRecOnboardingPage';
import { WpRecSettingsPage } from '../view/WpRecSettingsPage';
import { WpRecSourcePage } from '../view/WpRecSourcePage';
import { WpRecInterestsPage } from '../view/WpRecInterestsPage';

@Entry
@Component
struct MainPage {
  /** 只用于页签指示器样式，不驱动 Tabs 的 index（index 一变就是硬切、没有过渡） */
  @State activeTab: number = 0;
  /** 底栏液态透镜：锚点索引 / 拖动偏移 / 移动态 / 胶囊尺寸 */
  @State rootW: number = 360;
  @State indIndex: number = 0;
  @State indOffsetX: number = 0;
  @State indMoving: boolean = false;
  @State indW: number = 92;
  @State indH: number = 54;
  private readonly indRestW: number = 92;
  private readonly indRestH: number = 54;
  private indTimer: number = -1;
  private indProgrammatic: boolean = false;
  /** 启动时的页签快照（仅用于 WpNav 绑定初始栈，不再作为 Tabs 的 index 参数，避免重建时被拉回首页签） */
  bootTab: number = 0;
  @State pressedTab: number = -1;
  /** 双击当前页签回顶：上一次点在同一页签的时间与序号 */
  private lastTapTime: number = 0;
  private lastTapIndex: number = -1;
  private searchFocusTimer: number = -1;
  /** 双击派发总线：普通对象，点对点调页面回调，不触发任何重绘 */
  private topBus: WpTopBus = new WpTopBus();
  /** 双击页面上方标题栏回顶：上一次点标题栏的时间 */
  private lastHeadTap: number = 0;
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageLink('wpDeepLink') @Watch('onDeepLink') deepLink: string = '';
  /** 图标长按快捷方式 / 通知跳转用的路由（C4）：search / nearby / saved / notifications */
  @StorageLink('wpRoute') @Watch('onRoute') route: string = '';
  /** 其他页面请求切到某个底部页签（如已保存页引导卡点「开始」去探索页），切完即复位 */
  @StorageLink('wpJumpTab') @Watch('onJumpTab') jumpTab: number = -1;
  @StorageProp('wpOnboarded') onboarded: boolean = true;
  @StorageProp('wpTabHide') @Watch('onTabHideChanged') tabHide: boolean = false;
  /** 内容滚动后标题栏要实心：沉浸材质在模拟器上不采样栏下内容，会跟正文叠字 */
  @StorageProp('wpHeadSolid') headSolid: boolean = false;
  /**
   * 详情页是否压在上面。关掉详情时必须把底栏唤回：底栏可能早先被上滑收起，
   * 回到一级页却仍藏着，就再也点不到别的页签了。
   */
  @StorageProp('wpDetailOpen') @Watch('onDetailOpenChanged') detailOpen: boolean = false;
  @StorageProp('wpDark') dark: boolean = false;
  /** 纯黑（OLED）主题：页面底色压到 #000000，与深色语义色并存的卡片形成浮层感 */
  @StorageProp('wpBlack') blackTheme: boolean = false;
  @State guidePage: number = 0;
  /** 启动动效：品牌块由小放大 + 淡入，随后整层淡出（系统启动图之后接的一段过渡） */
  @State launchOn: boolean = true;
  @State launchT: number = 0;
  @State launchScale: number = 0.9;
  /** 设备是否支持系统沉浸材质（API 26+ 且高/中算力） */
  @State immersiveOn: boolean = false;
  @StorageProp('wpMaterial') materialLevel: string = 'standard';
  /** 页签标题栏的副标题要跟着数量走 */
  @StorageLink('wpSavedRev') savedRev: number = 0;
  @StorageLink('wpHistoryRev') historyRev: number = 0;
  /** 打开中的标签数：浮标数字跟着它变 */
  @StorageLink('wpTabsRev') tabsRev: number = 0;
  /** 探索页右上角的语言胶囊：必须订阅状态，否则切换语言后仍显示旧名字 */
  @StorageProp('wpLang') lang: string = 'zh';
  @StorageProp('wpVariant') variant: string = 'zh-cn';
  /** 分面材质：标题栏与底部页签各自可调，auto 跟随全局档位 */
  @StorageProp('wpMatHeader') matHeader: string = 'auto';
  @StorageProp('wpMatBar') matBar: string = 'auto';
  /** 光感强度变化会让整条底栏与标题栏的材质参数重算，订阅一份强制重建 */
  @StorageProp('wpGlassStrength') glassStrength: number = 70;
  /** 智感握姿：交给系统判定握持手，底栏胶囊左右贴靠 */
  @StorageProp('wpHandOn') handOn: boolean = true;
  /** 底部导航栏样式：glass 液态玻璃透镜气泡 / light 原始悬浮栏跟光 */
  @StorageProp('wpBarStyle') @Watch('onBarStyleChanged') barStyle: string = 'glass';
  private guideSwiper: SwiperController = new SwiperController();
  private navStack: NavPathStack = new NavPathStack();
  /** 每个一级页一条独立栈：标题栏才能是 NavDestination 的系统栏（带沉浸材质） */
  private stackExplore: NavPathStack = new NavPathStack();
  private stackSaved: NavPathStack = new NavPathStack();
  private stackSearch: NavPathStack = new NavPathStack();
  private stackHistory: NavPathStack = new NavPathStack();
  private stackMore: NavPathStack = new NavPathStack();
  /** 一级页主滚动容器交给 HdsNavigation 驱动标题栏液态玻璃 */
  private exploreScroller: Scroller = new Scroller();
  private savedScroller: Scroller = new Scroller();
  private searchScroller: Scroller = new Scroller();
  private historyScroller: Scroller = new Scroller();
  private moreScroller: Scroller = new Scroller();
  private tabsController: HdsTabsController = new HdsTabsController();
  private labels: string[] = ['探索', '保存', '搜索', '活动', '更多'];

  /** 语言胶囊文案，直接用本组件的状态，保证简/繁切换后立刻重绘 */
  private chipLabel(): string {
    if (this.lang === 'zh') {
      return this.variant === 'zh-tw' ? '中文 · 繁體' : '中文 · 简体';
    }
    return WpStore.langName(this.lang);
  }

  private barHidden(): boolean {
    return this.tabHide || this.detailOpen;
  }

  /**
   * 底栏显隐统一走系统 TabsController 的平移/透明度接口，
   * 不再改 barHeight 或撤掉 barFloatingStyle，避免材质底板和按钮各自瞬移。
   */
  private syncTabBar(): void {
    const hidden: boolean = this.barHidden();
    try {
      this.getUIContext().animateTo({
        duration: hidden ? WpMotion.base : WpMotion.quick,
        curve: hidden ? WpMotion.soft : WpMotion.spring
      }, () => {
        this.tabsController.setTabBarTranslate({ x: 0, y: hidden ? 96 : 0 });
        this.tabsController.setTabBarOpacity(hidden ? 0 : 1);
      });
    } catch (e) {
      // Tabs 尚未挂载时忽略
    }
  }

  onTabHideChanged(): void {
    this.syncTabBar();
  }

  /** 从后台/外部浏览器回到一级页时，底栏必须回到可见态，不能沿用离开前的收起状态 */
  onPageShow(): void {
    WpScroll.reset();
  }

  /** 详情页关闭后把底栏放回来（底栏可能因为上滑被收起过） */
  onDetailOpenChanged(): void {
    if (!this.detailOpen) {
      AppStorage.setOrCreate('wpTabHide', false);
    }
    this.syncTabBar();
  }

  /** 是否显示液态玻璃透镜气泡：支持沉浸材质且底栏样式选为液态玻璃 */
  private glassBubbleOn(): boolean {
    return this.immersiveOn && this.barStyle === 'glass';
  }

  /** 外观里切换底栏样式：切回液态玻璃时让气泡立刻对齐当前页签 */
  onBarStyleChanged(): void {
    if (this.indTimer >= 0) {
      clearTimeout(this.indTimer);
      this.indTimer = -1;
    }
    this.indMoving = false;
    this.indProgrammatic = false;
    this.indIndex = this.activeTab;
    this.indOffsetX = 0;
    this.indW = this.indRestW;
    this.indH = this.indRestH;
  }

  aboutToAppear(): void {
    hilog.info(0x0000, 'WpTabs', 'MainPage aboutToAppear tab=%{public}d', this.activeTab);
    this.bootTab = this.activeTab;
    WpNav.bind(this.stackOf(this.activeTab));
    AppStorage.setOrCreate('wpTabHide', false);
    AppStorage.setOrCreate('wpDetailOpen', false);
    this.immersiveOn = wpImmersiveSupported();
    // 最近浏览页的 ＋：关掉那一页，切到搜索页签
    WpNav.goSearch = () => {
      const stack: NavPathStack = this.stackOf(this.activeTab);
      if (stack.size() > 0) {
        stack.pop(true);
      }
      this.tabsController.changeIndex(2);
    };
    this.consumeDeepLink(this.deepLink);
    this.onRoute();
    setTimeout(() => {
      this.syncTabBar();
    }, 0);
  }

  /** 二级页的显隐由各 NavDestination 自己的 onShown/onHidden 上报（pop 不走拦截回调，见 watchDepth 的历史问题） */

  /** 按页签取栈：WpNav 的静态入口始终指向当前页签的栈 */
  private stackOf(index: number): NavPathStack {
    if (index === 1) {
      return this.stackSaved;
    }
    if (index === 2) {
      return this.stackSearch;
    }
    if (index === 3) {
      return this.stackHistory;
    }
    if (index === 4) {
      return this.stackMore;
    }
    return this.stackExplore;
  }

  private onDeepLink(): void {
    this.consumeDeepLink(this.deepLink);
  }

  /** 处理 EntryAbility 写入的 "lang|title" 深链请求 */
  private consumeDeepLink(raw: string): void {
    if (raw.length === 0) {
      return;
    }
    this.deepLink = '';
    const sep: number = raw.indexOf('|');
    const lang: string = sep > 0 ? raw.substring(0, sep) : 'zh';
    const title: string = sep > 0 ? raw.substring(sep + 1) : raw;
    if (title.length === 0) {
      return;
    }
    WpNav.openArticle(new WpArticleParam(title, lang, '', ''));
  }

  private onJumpTab(): void {
    const idx: number = this.jumpTab;
    if (idx < 0) {
      return;
    }
    this.jumpTab = -1;
    try {
      this.tabsController.changeIndex(idx);
    } catch (e) {
    }
  }

  private onRoute(): void {
    const raw: string = this.route;
    if (raw.length === 0) {
      return;
    }
    this.route = '';
    let tab: number = 0;
    if (raw === 'search') {
      tab = 2;
    } else if (raw === 'saved') {
      tab = 1;
    } else if (raw === 'nearby' || raw === 'notifications' || raw === 'suggested') {
      tab = 4;
    }
    // Tabs 与 NavPathStack 要等首帧挂好才认 changeIndex / push
    setTimeout(() => {
      this.activeTab = tab;
      this.tabsController.changeIndex(tab);
      WpNav.bind(this.stackOf(tab));
      setTimeout(() => {
        if (raw === 'nearby') {
          WpNav.openNearby();
        } else if (raw === 'notifications') {
          WpNav.openNotifications();
        } else if (raw === 'suggested') {
          WpNav.openSuggested();
        }
      }, 260);
    }, 360);
  }

  /** 标题栏双击：五个页签共用一套判定，单击不动作（标题栏上有语言胶囊/标签数等子按钮，子命中不会冒泡到这里） */
  private headDoubleTapped(): void {
    const now: number = Date.now();
    if (this.lastHeadTap > 0 && now - this.lastHeadTap < 400) {
      this.lastHeadTap = 0;
      WpHaptic.tap();
      WpScroll.reset();
      this.topBus.fireBar(this.activeTab);
      return;
    }
    this.lastHeadTap = now;
  }

  /** 页签对应的系统符号 */
  private tabSymbol(index: number): Resource {
    if (index === 1) {
      return $r('sys.symbol.bookmark');
    }
    if (index === 2) {
      return $r('sys.symbol.magnifyingglass');
    }
    if (index === 3) {
      return $r('sys.symbol.clock');
    }
    if (index === 4) {
      return $r('sys.symbol.line_3_horizontal');
    }
    return $r('sys.symbol.house');
  }

  /** 悬浮底栏自定义页签项：底板仍是 HdsTabs 系统沉浸材质，内容由应用层绘制，让上层液态透镜能正常接收触摸 */
  @Builder
  tabItem(index: number, label: string, symbol: Resource) {
    Column({ space: 1 }) {
      SymbolGlyph(symbol)
        .fontSize(23)
        .fontColor([this.activeTab === index ? $r('sys.color.icon_emphasize') : $r('sys.color.icon_primary')])
        .renderingStrategy(SymbolRenderingStrategy.SINGLE)
      Text(label)
        .fontSize(10)
        .fontWeight(this.activeTab === index ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.activeTab === index ? $r('sys.color.font_emphasize') : $r('sys.color.font_primary'))
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .opacity(this.glassBubbleOn() && this.activeTab === index ? 0 : 1)
    .onClick(() => {
      const wasActive: boolean = this.activeTab === index;
      this.onTabBarClick(index);
      if (!wasActive) {
        // 气泡与图标高亮立即响应，不等原生切页动画结束后的 onChange
        this.activeTab = index;
        if (this.glassBubbleOn()) {
          this.moveIndicatorTo(index);
        }
        this.tabsController.changeIndex(index);
      }
    })
  }

  /** 已经停留在某个页签上时的点击动作：搜索单击唤起，其他页双击回顶 */
  private handleActiveTabTap(index: number): void {
    if (index === 2) {
      // 搜索页单击搜索图标：直接弹出搜索框并聚焦；其他页双击搜索时第二次点击也走这里
      WpHaptic.tap();
      if (this.searchFocusTimer >= 0) {
        clearTimeout(this.searchFocusTimer);
      }
      this.searchFocusTimer = setTimeout(() => {
        this.searchFocusTimer = -1;
        if (this.activeTab === 2) {
          this.topBus.fireLate(2);
        }
      }, 160);
      this.lastTapTime = 0;
      this.lastTapIndex = -1;
      return;
    }
    // 已经在这个页签上：只有双击才触发快捷动作，单击不打断阅读
    const now: number = Date.now();
    if (this.lastTapIndex === index && now - this.lastTapTime < 400) {
      WpHaptic.tap();
      WpScroll.reset();
      this.topBus.fireTab(index);
      this.lastTapTime = 0;
      this.lastTapIndex = -1;
    } else {
      this.lastTapTime = now;
      this.lastTapIndex = index;
    }
  }

  /** 原生页签点击：当前页签再点触发快捷动作，其余交给 Tabs 自己切页（onChange 收口） */
  private onTabBarClick(index: number): void {
    if (this.activeTab === index) {
      this.handleActiveTabTap(index);
      return;
    }
    // 从其他页签双击「搜索」：记住第一次点击，切到搜索页后的第二次点击要接续成双击
    if (index === 2) {
      this.lastTapTime = Date.now();
      this.lastTapIndex = 2;
    } else {
      this.lastTapTime = 0;
      this.lastTapIndex = -1;
    }
    WpHaptic.tap();
    // 切页签先复位滚动收放状态，避免上一页的隐藏态带到新页
    WpScroll.reset();
  }

  // ==================== 液态玻璃指示器（系统 HdsTabs 浮岛） ====================

  /** 悬浮底栏内左右留白与槽位宽度（vp） */
  private barWidthVp(): number {
    return Math.max(240, this.rootW - 28);
  }

  private slotWidthVp(): number {
    // HdsTabs 悬浮栏内页签行左右各内缩 22vp，槽位与真实页签中心一致
    return (this.barWidthVp() - this.tabInsetVp * 2) / 5;
  }

  /** 悬浮栏内部页签行左右内缩（实测与 HdsTabs 内部布局一致，vp） */
  private tabInsetVp: number = 22;

  /** 静止态指示器左边缘锚点（与底部页签图标中心严格对齐） */
  private indicatorAnchorX(): number {
    const idx: number = Math.max(0, Math.min(4, this.indIndex));
    const center: number = this.tabInsetVp + (idx + 0.5) * this.slotWidthVp();
    return center - this.indRestW / 2 - this.glassShiftVp;
  }

  /** 嵌套 HdsTabs 玻璃胶囊视觉中心相对外框中心的偏移（vp） */
  private glassShiftVp: number = 2.4;

  /** 透镜胶囊当前中心（bar 局部坐标，随拖动偏移） */
  private bubbleCenterX(): number {
    return this.indicatorAnchorX() + this.indOffsetX + this.indRestW / 2 + this.glassShiftVp;
  }

  /** 切换页签：透镜先鼓成移动态，再弹簧滑到新锚点并回落静止态 */
  private moveIndicatorTo(index: number): void {
    if (this.indIndex === index) {
      return;
    }
    this.indMoving = true;
    this.getUIContext().animateTo({ duration: WpMotion.quick, curve: WpMotion.spring }, () => {
      this.indW = 104;
      this.indH = 64;
    });
    this.getUIContext().animateTo({ duration: 300, curve: WpMotion.spring }, () => {
      this.indIndex = index;
      this.indOffsetX = 0;
    });
    if (this.indTimer >= 0) {
      clearTimeout(this.indTimer);
    }
    this.indTimer = setTimeout(() => {
      this.indTimer = -1;
      this.indMoving = false;
      this.setIndicatorRest();
    }, 330);
  }

  private setIndicatorRest(): void {
    this.getUIContext().animateTo({ duration: WpMotion.quick, curve: WpMotion.spring }, () => {
      this.indW = this.indRestW;
      this.indH = this.indRestH;
    });
  }

  private finishIndicatorDrag(): void {
    const moved: number = Math.round(this.indOffsetX / this.slotWidthVp());
    const next: number = Math.max(0, Math.min(4, this.indIndex + moved));
    this.indMoving = false;
    if (next !== this.indIndex) {
      this.indProgrammatic = true;
      this.indMoving = true;
      this.getUIContext().animateTo({ duration: 300, curve: WpMotion.spring }, () => {
        this.indIndex = next;
        this.indOffsetX = 0;
      });
      if (this.indTimer >= 0) {
        clearTimeout(this.indTimer);
      }
      this.indTimer = setTimeout(() => {
        this.indTimer = -1;
        this.indMoving = false;
        this.indProgrammatic = false;
        this.setIndicatorRest();
        WpHaptic.tap();
        this.tabsController.changeIndex(next);
        this.activeTab = next;
      }, 315);
    } else {
      this.getUIContext().animateTo({ duration: 220, curve: WpMotion.soft }, () => {
        this.indOffsetX = 0;
      });
      if (this.indTimer >= 0) {
        clearTimeout(this.indTimer);
      }
      this.indTimer = setTimeout(() => {
        this.indTimer = -1;
        this.setIndicatorRest();
      }, 230);
    }
  }

  /** 嵌套 HdsTabs 的内部页签留空：玻璃层只负责系统材质，清晰透镜内容由上层统一绘制一份 */
  @Builder
  emptyIndicatorTab() {
    Column() {
    }
    .width('100%')
    .height('100%')
  }

  /** 液态透镜内容：整条页签栏的清晰蓝色副本，随气泡裁剪并做系统球面化，呈现折射/变色效果而不是模糊 */
  @Builder
  indicatorContent() {
    Row() {
      ForEach([0, 1, 2, 3, 4], (i: number) => {
        Column({ space: 1 }) {
          SymbolGlyph(this.tabSymbol(i))
            .fontSize(23)
            .fontColor([$r('sys.color.icon_emphasize')])
            .renderingStrategy(SymbolRenderingStrategy.SINGLE)
          Text(this.labels[i])
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_emphasize'))
        }
        .layoutWeight(1)
        .height(56)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        // 只让真正进入透镜范围的页签出现在副本里，静止时不会在胶囊边缘漏出邻居图标的蓝色残片
        .opacity(Math.abs(this.tabInsetVp + (i + 0.5) * this.slotWidthVp() - this.bubbleCenterX()) <=
          this.indW / 2 ? 1 : 0)
      })
    }
    .width(this.barWidthVp() - this.tabInsetVp * 2)
    .height(56)
    .translate({
      x: this.tabInsetVp - (this.indicatorAnchorX() + this.indOffsetX) - this.indRestW / 2 -
        this.glassShiftVp + (this.barWidthVp() - this.tabInsetVp * 2) / 2
    })
  }

  /** 液态玻璃指示器浮层：系统 HdsTabs 单页签 + 沉浸材质，随拖动形变、松手吸附 */
  @Builder
  liquidIndicatorLayer() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column({ space: 0 }) {
        Stack({ alignContent: Alignment.Center }) {
          Row() {
            HdsTabs() {
              TabContent()
                .tabBar(this.emptyIndicatorTab())
            }
            .barWidth(this.indW)
            .barHeight(this.indH)
            .barOverlap(true)
            .barPosition(BarPosition.End)
            .barFloatingStyle({
              gradientMask: { maskColor: Color.Transparent },
              barBottomMargin: 8,
              systemMaterialEffect: {
                materialType: hdsMaterial.MaterialType.IMMERSIVE,
                materialLevel: hdsMaterial.MaterialLevel.EXQUISITE
              }
            })
            // 纯展示玻璃：连同内部页签节点整体退出触摸测试，避免吞掉外层气泡的点击/拖拽
            .hitTestBehavior(HitTestMode.BLOCK_DESCENDANTS)
          }
          .hitTestBehavior(HitTestMode.None)
          .size({ width: this.indW + 32, height: this.indH + 32 })
          .padding(8)
          .borderRadius(30)
          // 系统球面化透镜层：裁剪与球面化分离，内容清晰、只做轻微弧度形变与强调色染色
          Stack({ alignContent: Alignment.Center }) {
            Stack({ alignContent: Alignment.Center }) {
              this.indicatorContent()
            }
            .width(this.indW + 16)
            .height(this.indH + 16)
            .sphericalEffect(0.65)
            .hitTestBehavior(HitTestMode.None)
          }
          .width(this.indW + 16)
          .height(this.indH + 16)
          .borderRadius(36)
          .clip(true)
          .translate({ x: this.glassShiftVp })
          .animation({ curve: WpMotion.spring })
          .hitTestBehavior(HitTestMode.None)
        }
        .width(this.indRestW)
        .height(80)
        .clip(false)
        .borderRadius(30)
        .hitTestBehavior(HitTestMode.Default)
        .translate({ x: this.indOffsetX })
        .position({ x: this.indicatorAnchorX(), y: -12 })
        .animation({ curve: WpMotion.spring })
        .onClick(() => {
          this.handleActiveTabTap(this.indIndex);
        })
        .gesture(
          PanGesture({ direction: PanDirection.Horizontal })
            .onActionStart(() => {
              this.indMoving = true;
              this.indOffsetX = 0;
              this.getUIContext().animateTo({ duration: WpMotion.quick, curve: WpMotion.spring }, () => {
                this.indW = 104;
                this.indH = 64;
              });
            })
            .onActionUpdate((event: GestureEvent) => {
              if ((this.indIndex === 0 && event.offsetX < 0) || (this.indIndex === 4 && event.offsetX > 0)) {
                this.indOffsetX = event.offsetX * 0.3;
              } else {
                this.indOffsetX = event.offsetX;
              }
            })
            .onActionEnd(() => {
              this.finishIndicatorDrag();
            })
        )
      }
      .width(this.barWidthVp())
      .height(56)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .clip(false)
      .margin({ bottom: this.bottomInset + 10 })
      .translate({ y: this.barHidden() ? 96 : 0 })
      .opacity(this.barHidden() ? 0 : 1)
      .enabled(!this.barHidden())
      .hitTestBehavior(HitTestMode.None)
      .animation({
        duration: this.barHidden() ? WpMotion.base : WpMotion.quick,
        curve: this.barHidden() ? WpMotion.soft : WpMotion.spring
      })
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  guideSlide(glyph: string, title: string, body: string, brand: boolean = false) {
    Column({ space: 16 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(128)
          .height(128)
          .borderRadius(36)
          .backgroundColor($r('app.color.wp_brand_soft'))
        if (brand) {
          Image($r('app.media.wikix_mark'))
            .width(80)
            .height(80)
            .objectFit(ImageFit.Contain)
            .draggable(false)
        } else {
          Text(glyph)
            .fontSize(64)
            .fontColor($r('app.color.wp_brand'))
            .textAlign(TextAlign.Center)
        }
      }
      .width(128)
      .height(128)
      Text(title)
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('sys.color.font_primary'))
        .textAlign(TextAlign.Center)
      Text(body)
        .fontSize(14)
        .lineHeight(23)
        .fontColor($r('sys.color.font_secondary'))
        .textAlign(TextAlign.Center)
        .padding({ left: 24, right: 24 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ bottom: 40 })
  }

  @Builder
  onboarding() {
    Column() {
      Row() {
        Text('WikiX')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_secondary'))
        Blank()
        Text('跳过')
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
          .padding(8)
          .onClick(() => {
            this.finishGuide();
          })
      }
      .width('100%')
      .padding({ left: 24, right: 16, top: this.topInset + 12 })

      Swiper(this.guideSwiper) {
        this.guideSlide('W', '自由的百科全书',
          '与维基百科官方 App 同源的条目内容，原生 ArkUI 构建，深浅色随系统，操作与系统手势一致。', true)
        this.guideSlide('◷', '每天都有新发现',
          '每日精选、历史上的今天、每日图片、最多阅读，一屏掌握今天值得读的条目。')
        this.guideSlide('☆', '保存下来，离线也读',
          '收藏进阅读列表即可离线阅读；阅读主题、字号、图片开关都在条目页随时调整。')
      }
      .index(this.guidePage)
      .loop(false)
      .indicator(false)
      .layoutWeight(1)
      .onChange((index: number) => {
        this.guidePage = index;
      })

      Row({ space: 6 }) {
        ForEach([0, 1, 2], (index: number) => {
          Column()
            .width(this.guidePage === index ? 18 : 6)
            .height(6)
            .borderRadius(3)
            .backgroundColor(this.guidePage === index ? $r('app.color.wp_brand') : $r('sys.color.comp_background_tertiary'))
            .animation({ duration: WpMotion.base, curve: WpMotion.soft })
        }, (index: number) => 'dot_' + index.toString())
      }
      .padding({ bottom: 20 })

      Button(this.guidePage === 2 ? '开始探索' : '下一步')
        .width('86%')
        .height(50)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .backgroundColor($r('app.color.wp_brand'))
        .fontColor($r('app.color.wp_on_brand'))
        .borderRadius(25)
        .margin({ bottom: this.bottomInset + 28 })
        .onClick(() => {
          if (this.guidePage === 2) {
            this.finishGuide();
          } else {
            this.guideSwiper.showNext();
            this.guidePage = this.guidePage + 1;
          }
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageBg())
  }

  private finishGuide(): void {
    this.getUIContext().animateTo({ duration: WpMotion.base, curve: WpMotion.soft }, () => {
      this.onboarded = true;
    });
    WpStore.markOnboarded();
  }

  /** 浮标上的浏览条数：读 wpHistoryRev 让数字随浏览即时变化 */
  private tabCount(): number {
    const rev: number = this.tabsRev;
    return WpStore.tabCount() + rev * 0;
  }

  /** 一级页底色：纯黑主题压到真黑，其余走系统语义色 */
  private pageBg(): ResourceColor {
    if (this.blackTheme) {
      return '#000000';
    }
    return $r('sys.color.background_primary');
  }

  /** 当前设置档位 → HDS 系统材质算力档（只读设备能力，不强行拔高档位） */
  private hdsMaterialLevel(): hdsMaterial.MaterialLevel {
    const level: string = wpComputeLevel();
    if (level === 'EXQUISITE') {
      return hdsMaterial.MaterialLevel.EXQUISITE;
    }
    if (level === 'SMOOTH') {
      return hdsMaterial.MaterialLevel.SMOOTH;
    }
    return hdsMaterial.MaterialLevel.GENTLE;
  }

  /** 当前设备是否支持 HDS 沉浸材质，不支持时退到系统自适应策略 */
  private hdsMaterialType(): hdsMaterial.MaterialType {
    if (this.glassStrength <= 0) {
      return hdsMaterial.MaterialType.NONE;
    }
    try {
      const types: hdsMaterial.MaterialType[] = hdsMaterial.getSystemMaterialTypes();
      if (types.includes(hdsMaterial.MaterialType.IMMERSIVE)) {
        return hdsMaterial.MaterialType.IMMERSIVE;
      }
    } catch (e) {
    }
    return hdsMaterial.MaterialType.ADAPTIVE;
  }

  /**
   * 一级页标题栏统一材质：借用轻启安装器同款 HdsNavigation 方案——
   * 静止时透明，内容滚到状态栏下方时由系统合成沉浸渐变模糊 + 液态玻璃，
   * 不用自绘模糊条，也不再用整块不透明底色压住内容。
   */
  private tabTitleStyle(): TitleBarStyleOptions {
    const on: boolean = this.immersiveOn && this.glassStrength > 0;
    return {
      blurStrategy: BlurStrategy.ENABLE,
      scrollEffectOpts: {
        enableScrollEffect: true,
        enableRefreshOffsetChange: false,
        scrollEffectType: on ? HdsScrollEffectType.IMMERSIVE_GRADIENT_BLUR : HdsScrollEffectType.GRADIENT_BLUR,
        blurEffectiveStartOffset: LengthMetrics.vp(0),
        blurEffectiveEndOffset: LengthMetrics.vp(48)
      },
      originalStyle: { backgroundStyle: { backgroundColor: Color.Transparent } },
      scrollEffectStyle: {
        backgroundStyle: {
          backgroundColor: this.titleScrollBg(),
          blurRadius: 32,
          maskExtraHeight: 16
        }
      },
      systemMaterialEffect: {
        materialType: this.hdsMaterialType(),
        materialLevel: this.hdsMaterialLevel()
      }
    };
  }

  private statusBarTextColor(): string {
    return (this.dark || this.blackTheme) ? '#FFFFFF' : '#000000';
  }

  /** 标题栏滚动后玻璃的下层压色：留一点透明度让内容透成液态水印，同时托住标题文字不叠字 */
  private titleScrollBg(): string {
    if (this.blackTheme) {
      return '#D9000000';
    }
    return this.dark ? '#D9121214' : '#D9F7F7F7';
  }

  /** 一级页系统标题栏：每个 Tab 各挂一条 Navigation，材质由系统沉浸光感合成（STACK 让内容从栏下穿过） */
  
  @Builder
  tabHeaderExplore() {
    Row() {
      Column({ space: 2 }) {
        Text('维基百科')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .letterSpacing(-0.4)
        Text(WpFormat.todayLabel())
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Row({ space: 8 }) {
        // 标签页浮标：官方的方框数字是打开中的标签数，点开进标签面板
        Text(this.tabCount().toString())
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
          .textAlign(TextAlign.Center)
          .width(26)
          .height(24)
          .borderRadius(7)
          .border({ width: 1.5, color: $r('sys.color.font_primary') })
          .onClick(() => {
            WpNav.openTabs();
          })

        // 官方首页右上角铃铛：通知中心入口
        Row() {
          WpIcon({ iconName: 'bell', iconSize: 21, iconColor: $r('sys.color.font_primary') })
        }
        .width(38)
        .height(38)
        .justifyContent(FlexAlign.Center)
        .accessibilityText('通知')
        .accessibilityLevel('yes')
        .onClick(() => {
          WpNav.openNotifications();
        })
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 12 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.headDoubleTapped();
    })
  }

  /** 保存页头部的合计：跟随 wpSavedRev 重算，否则同步/收藏后数字不动 */
  private savedSummary(): string {
    const rev: number = this.savedRev;
    const total: number = rev >= 0 ? WpStore.totalSaved() : 0;
    let lists: number = 0;
    if (rev >= 0) {
      const all: WpSavedList[] = WpStore.getLists();
      for (let i = 0; i < all.length; i++) {
        if (all[i].id !== 'default') {
          lists++;
        }
      }
    }
    return total.toString() + ' 个条目 · ' + lists.toString() + ' 个列表';
  }

  @Builder
  tabHeaderSaved() {
    Row() {
      Column({ space: 1 }) {
        Text('已保存')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .letterSpacing(-0.3)
        Text(this.savedSummary())
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
      }
      .alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Center)
      .layoutWeight(1)

      Row({ space: 4 }) {
        Row() {
          WpIcon({ iconName: 'search', iconSize: 21, iconColor: $r('sys.color.font_primary') })
        }
        .width(38)
        .height(38)
        .justifyContent(FlexAlign.Center)
        .accessibilityText('搜索已保存')
        .accessibilityLevel('yes')
        .onClick(() => {
          const cur: boolean = AppStorage.get<boolean>('wpSavedSearchOpen') === true;
          AppStorage.setOrCreate('wpSavedSearchOpen', !cur);
        })

        Row() {
          WpIcon({ iconName: 'bell', iconSize: 21, iconColor: $r('sys.color.font_primary') })
        }
        .width(38)
        .height(38)
        .justifyContent(FlexAlign.Center)
        .accessibilityText('通知')
        .accessibilityLevel('yes')
        .onClick(() => {
          WpNav.openNotifications();
        })
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 10 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.headDoubleTapped();
    })
  }

  @Builder
  tabHeaderSearch() {
    Column({ space: 1 }) {
      Text('搜索')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('sys.color.font_primary'))
        .letterSpacing(-0.3)
      Text('全文检索 · 中文维基百科')
        .fontSize(11)
        .fontColor($r('sys.color.font_secondary'))
    }
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
    .onClick(() => {
      this.headDoubleTapped();
    })
  }

  @Builder
  tabHeaderHistory() {
    Row() {
      Column({ space: 1 }) {
        Text('活动')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .letterSpacing(-0.3)
        Text(WpStore.getHistory().length.toString() + ' 条浏览记录 · ' + WpStore.totalSaved().toString() + ' 个收藏')
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
      }
      .alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Center)
      .layoutWeight(1)

      Row({ space: 4 }) {
        Row() {
          WpIcon({ iconName: 'bell', iconSize: 21, iconColor: $r('sys.color.font_primary') })
        }
        .width(38)
        .height(38)
        .justifyContent(FlexAlign.Center)
        .accessibilityText('通知')
        .accessibilityLevel('yes')
        .onClick(() => {
          WpNav.openNotifications();
        })

        Row() {
          WpIcon({ iconName: 'dots', iconSize: 21, iconColor: $r('sys.color.font_primary') })
        }
        .width(38)
        .height(38)
        .justifyContent(FlexAlign.Center)
        .accessibilityText('阅读洞察')
        .accessibilityLevel('yes')
        .onClick(() => {
          WpNav.openInsights();
        })
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 10 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.headDoubleTapped();
    })
  }

  @Builder
  tabHeaderMore() {
    Column({ space: 1 }) {
      Text('更多')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('sys.color.font_primary'))
        .letterSpacing(-0.3)
      Text('设置 · 阅读列表 · 关于')
        .fontSize(11)
        .fontColor($r('sys.color.font_secondary'))
    }
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
    .onClick(() => {
      this.headDoubleTapped();
    })
  }

  @Builder
  pageMap(name: string) {    if (name === 'article') {
      WpArticlePage()
    } else if (name === 'settings') {
      WpSettingsPage()
    } else if (name === 'language') {
      WpLanguagePage()
    } else if (name === 'about') {
      WpAboutPage()
    } else if (name === 'image') {
      WpImagePage()
    } else if (name === 'savedList') {
      WpSavedListPage()
    } else if (name === 'nearby') {
      WpNearbyPage()
    } else if (name === 'tabs') {
      WpTabsPage()
    } else if (name === 'material') {
      WpMaterialPage()
    } else if (name === 'login') {
      WpLoginPage()
    } else if (name === 'talk') {
      WpTalkPage()
    } else if (name === 'edit') {
      WpEditPage()
    } else if (name === 'watchlist') {
      WpWatchlistPage()
    } else if (name === 'contributions') {
      WpContributionsPage()
    } else if (name === 'insights') {
      WpInsightsPage()
    } else if (name === 'interests') {
      WpInterestsPage()
    } else if (name === 'notifications') {
      WpNotificationsPage()
    } else if (name === 'suggested') {
      WpSuggestedPage()
    } else if (name === 'revisions') {
      WpRevisionsPage()
    } else if (name === 'diff') {
      WpDiffPage()
    } else if (name === 'recList') {
      WpRecListPage()
    } else if (name === 'recOnboarding') {
      WpRecOnboardingPage()
    } else if (name === 'recSettings') {
      WpRecSettingsPage()
    } else if (name === 'recSource') {
      WpRecSourcePage()
    } else if (name === 'recInterests') {
      WpRecInterestsPage()
    }
  }

  build() {
    Stack() {
      Navigation(this.navStack) {
      Stack({ alignContent: Alignment.Bottom }) {
        HdsTabs({ barPosition: BarPosition.End, controller: this.tabsController, index: this.activeTab }) {
          TabContent() {
            HdsNavigation(this.stackExplore) {
              WpExploreTab({
                topBus: this.topBus,
                mainScroller: this.exploreScroller,
                onOpenSearch: () => {
                  this.tabsController.changeIndex(2);
                },
                onSubmitSearch: (q: string) => {
                  AppStorage.setOrCreate('wpSearchSeed', q);
                  this.tabsController.changeIndex(2);
                }
              })
            }
            .titleBar({
              style: this.tabTitleStyle(),
              avoidLayoutSafeArea: true,
              content: {
                stackBuilder: () => this.tabHeaderExplore(),
                divider: { showType: DividerShowType.OFF }
              }
            })
            .titleMode(HdsNavigationTitleMode.MINI)
            .hideBackButton(true)
            .mode(NavigationMode.Stack)
            .navDestination(this.pageMap)
            .bindToScrollable([this.exploreScroller])
            .systemBarStyle({ statusBarContentColor: this.statusBarTextColor() },
              { statusBarContentColor: this.statusBarTextColor() })
            .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
            .width('100%')
            .height('100%')
          }
          .tabBar(this.tabItem(0, '探索', $r('sys.symbol.house')))

          TabContent() {
            HdsNavigation(this.stackSaved) {
              WpSavedTab({ topBus: this.topBus, listsScroll: this.savedScroller })
            }
            .titleBar({
              style: this.tabTitleStyle(),
              avoidLayoutSafeArea: true,
              content: {
                stackBuilder: () => this.tabHeaderSaved(),
                divider: { showType: DividerShowType.OFF }
              }
            })
            .titleMode(HdsNavigationTitleMode.MINI)
            .hideBackButton(true)
            .mode(NavigationMode.Stack)
            .navDestination(this.pageMap)
            .bindToScrollable([this.savedScroller])
            .systemBarStyle({ statusBarContentColor: this.statusBarTextColor() },
              { statusBarContentColor: this.statusBarTextColor() })
            .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
            .width('100%')
            .height('100%')
          }
          .tabBar(this.tabItem(1, '保存', $r('sys.symbol.bookmark')))

          TabContent() {
            HdsNavigation(this.stackSearch) {
              WpSearchTab({ topBus: this.topBus, resultsScroll: this.searchScroller })
            }
            .titleBar({
              style: this.tabTitleStyle(),
              avoidLayoutSafeArea: true,
              content: {
                stackBuilder: () => this.tabHeaderSearch(),
                divider: { showType: DividerShowType.OFF }
              }
            })
            .titleMode(HdsNavigationTitleMode.MINI)
            .hideBackButton(true)
            .mode(NavigationMode.Stack)
            .navDestination(this.pageMap)
            .bindToScrollable([this.searchScroller])
            .systemBarStyle({ statusBarContentColor: this.statusBarTextColor() },
              { statusBarContentColor: this.statusBarTextColor() })
            .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
            .width('100%')
            .height('100%')
          }
          .tabBar(this.tabItem(2, '搜索', $r('sys.symbol.magnifyingglass')))

          TabContent() {
            HdsNavigation(this.stackHistory) {
              WpHistoryTab({ topBus: this.topBus, mainScroller: this.historyScroller })
            }
            .titleBar({
              style: this.tabTitleStyle(),
              avoidLayoutSafeArea: true,
              content: {
                stackBuilder: () => this.tabHeaderHistory(),
                divider: { showType: DividerShowType.OFF }
              }
            })
            .titleMode(HdsNavigationTitleMode.MINI)
            .hideBackButton(true)
            .mode(NavigationMode.Stack)
            .navDestination(this.pageMap)
            .bindToScrollable([this.historyScroller])
            .systemBarStyle({ statusBarContentColor: this.statusBarTextColor() },
              { statusBarContentColor: this.statusBarTextColor() })
            .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
            .width('100%')
            .height('100%')
          }
          .tabBar(this.tabItem(3, '活动', $r('sys.symbol.clock')))

          TabContent() {
            HdsNavigation(this.stackMore) {
              WpMoreTab({ topBus: this.topBus, mainScroller: this.moreScroller })
            }
            .titleBar({
              style: this.tabTitleStyle(),
              avoidLayoutSafeArea: true,
              content: {
                stackBuilder: () => this.tabHeaderMore(),
                divider: { showType: DividerShowType.OFF }
              }
            })
            .titleMode(HdsNavigationTitleMode.MINI)
            .hideBackButton(true)
            .mode(NavigationMode.Stack)
            .navDestination(this.pageMap)
            .bindToScrollable([this.moreScroller])
            .systemBarStyle({ statusBarContentColor: this.statusBarTextColor() },
              { statusBarContentColor: this.statusBarTextColor() })
            .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
            .width('100%')
            .height('100%')
          }
          .tabBar(this.tabItem(4, '更多', $r('sys.symbol.line_3_horizontal')))
        }
        .barHeight(56)
        .barOverlap(true)
        .barBackgroundColor(Color.Transparent)
        .scrollable(false)
        .animationDuration(WpMotion.base)
        // 系统悬浮页签：胶囊底板由沉浸材质系统合成（折射 + 边缘高光 + 点光源），
        // mask 是底栏下方随内容滚动的渐隐遮罩，系统自带上沿渐变，不用再手绘沉降层。
        .barFloatingStyle({
          barSideMargin: 14,
          barBottomMargin: this.bottomInset + 10,
          gradientMask: {
            maskColor: wpBarMask(wpSurfaceLevel(this.matBar, this.materialLevel), this.dark),
            maskHeight: 56
          },
          systemMaterialEffect: {
            materialType: this.hdsMaterialType(),
            materialLevel: this.hdsMaterialLevel()
          },
          adaptToHandedness: this.handOn
        })
        .animation({ duration: WpMotion.base, curve: WpMotion.soft })
        .width('100%')
        .height('100%')
        .onAppear(() => {
          this.syncTabBar();
        })
        .onChange((index: number) => {
          hilog.info(0x0000, 'WpTabs', 'Tabs onChange index=%{public}d', index);
          this.activeTab = index;
          if (!this.glassBubbleOn()) {
            this.indIndex = index;
            this.indOffsetX = 0;
          } else if (!this.indProgrammatic && this.indIndex !== index) {
            this.moveIndicatorTo(index);
          }
          WpNav.bind(this.stackOf(index));
          WpScroll.reset();
          WpScroll.clearHead();
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.pageBg())
      .onAreaChange((_oldValue: Area, newValue: Area) => {
        const w: number = Number(newValue.width);
        if (w > 0 && Math.abs(w - this.rootW) > 0.5) {
          this.rootW = w;
        }
      })
    }
    .mode(NavigationMode.Stack)
    .hideTitleBar(true)
    .hideToolBar(true)
    .navDestination(this.pageMap)
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageBg())

      // 液态指示器挂在根 Stack 最上层，位于导航容器之外
      if (this.glassBubbleOn()) {
        this.liquidIndicatorLayer()
      }

      // 光效只在系统材质里：底栏胶囊的光随指动由 systemMaterial(lightEffect) 自己合成，
      // 页面根不再挂全屏光晕/粒子层，也不挂 PanGesture——避免抢掉导航栏与列表的点击。
      if (!this.onboarded) {
        Column() {
          this.onboarding()
        }
        .width('100%')
        .height('100%')
        .transition(TransitionEffect.OPACITY.animation({ duration: WpMotion.slow }))
      }

      if (this.launchOn) {
        Stack({ alignContent: Alignment.Center }) {
          Column({ space: 16 }) {
            Stack({ alignContent: Alignment.Center }) {
              Column()
                .width(96)
                .height(96)
                .borderRadius(30)
                .backgroundColor($r('app.color.wp_brand_soft'))
              Image($r('app.media.wikix_mark'))
                .width(58)
                .height(58)
                .objectFit(ImageFit.Contain)
                .draggable(false)
            }
            .width(96)
            .height(96)
            .scale({ x: this.launchScale, y: this.launchScale })

            Text('WikiX')
              .fontSize(14)
              .fontColor($r('sys.color.font_tertiary'))
          }
          .opacity(this.launchT)
        }
        .width('100%')
        .height('100%')
        .backgroundColor(this.pageBg())
        .onAppear(() => {
          this.getUIContext().animateTo({ duration: WpMotion.slow, curve: WpMotion.spring }, () => {
            this.launchT = 1;
            this.launchScale = 1;
          });
          setTimeout(() => {
            this.getUIContext().animateTo({ duration: 300, curve: Curve.Friction }, () => {
              this.launchOn = false;
            });
          }, 520);
        })
        .transition(TransitionEffect.OPACITY.animation({ duration: 280 }))
      }
    }
    .width('100%')
    .height('100%')
  }
}
