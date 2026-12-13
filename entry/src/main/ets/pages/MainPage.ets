import { WpNav } from '../common/WpNav';
import { WpFormat } from '../common/WpNav';
import { WpArticleParam } from '../model/WpModels';
import { WpStore } from '../model/WpStore';
import { WpMotion, WpHaptic } from '../common/WpMotion';
import { WpFont } from '../common/WpFont';
import { WpScroll } from '../common/WpScroll';
import { WpGlassPlate, wpImmersiveSupported, wpImmersiveStyle, wpImmersiveMaterial, wpBarMask } from '../common/WpGlass';
import { uiMaterial } from '@kit.ArkUI';
import { WpIcon } from '../common/WpIcon';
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

@Entry
@Component
struct MainPage {
  @State activeTab: number = 0;
  @State pressedTab: number = -1;
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageLink('wpDeepLink') @Watch('onDeepLink') deepLink: string = '';
  @StorageProp('wpOnboarded') onboarded: boolean = true;
  @StorageProp('wpTabHide') tabHide: boolean = false;
  @StorageProp('wpDetailOpen') detailOpen: boolean = false;
  @StorageProp('wpDark') dark: boolean = false;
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
  /** 探索页右上角的语言胶囊：必须订阅状态，否则切换语言后仍显示旧名字 */
  @StorageProp('wpLang') lang: string = 'zh';
  private guideSwiper: SwiperController = new SwiperController();
  private navStack: NavPathStack = new NavPathStack();
  /** 每个一级页一条独立栈：标题栏才能是 NavDestination 的系统栏（带沉浸材质） */
  private stackExplore: NavPathStack = new NavPathStack();
  private stackSaved: NavPathStack = new NavPathStack();
  private stackSearch: NavPathStack = new NavPathStack();
  private stackHistory: NavPathStack = new NavPathStack();
  private stackMore: NavPathStack = new NavPathStack();
  private tabsController: TabsController = new TabsController();
  private labels: string[] = ['探索', '保存', '搜索', '历史', '更多'];

  aboutToAppear(): void {
    WpNav.bind(this.stackOf(this.activeTab));
    AppStorage.setOrCreate('wpTabHide', false);
    AppStorage.setOrCreate('wpDetailOpen', false);
    this.watchDepth(this.stackExplore);
    this.watchDepth(this.stackSaved);
    this.watchDepth(this.stackSearch);
    this.watchDepth(this.stackHistory);
    this.watchDepth(this.stackMore);
    this.immersiveOn = wpImmersiveSupported();
    this.consumeDeepLink(this.deepLink);
  }

  /** 有二级页压在栈上时把页签栏收起，避免盖在详情页底部 */
  private watchDepth(stack: NavPathStack): void {
    stack.setInterception({
      didShow: (from: NavDestinationContext | NavBar, to: NavDestinationContext | NavBar,
        operation: NavigationOperation, isAnimated: boolean) => {
        AppStorage.setOrCreate('wpDetailOpen', stack.size() > 0);
      }
    });
  }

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

  /** 页签单项：图标 + 标签，配色与按压反馈沿用项目令牌（底板材质由系统悬浮页签提供） */
  @Builder
  tabItem(index: number, label: string, icon: string) {
    Column({ space: 5 }) {
      // 选中胶囊：系统底板之上再叠一枚品牌色药丸，保持项目原有的“液态指示器”观感
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(46)
          .height(26)
          .borderRadius(13)
          .backgroundColor($r('app.color.wp_brand_soft'))
          .opacity(this.activeTab === index ? 1 : 0)
          .scale({ x: this.activeTab === index ? 1 : 0.72, y: this.activeTab === index ? 1 : 0.72 })
          .animation({ duration: WpMotion.base, curve: WpMotion.spring })
        WpIcon({
          iconName: icon,
          iconSize: 23,
          iconColor: this.activeTab === index ? $r('app.color.wp_brand') : $r('app.color.wp_text_secondary')
        })
      }
      .height(28)

      Text(label)
        .fontSize(WpFont.s(10.5))
        .fontWeight(this.activeTab === index ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.activeTab === index ? $r('app.color.wp_brand') : $r('app.color.wp_text_tertiary'))
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      if (this.activeTab !== index) {
        WpHaptic.tap();
      }
      this.getUIContext().animateTo({ duration: WpMotion.base, curve: WpMotion.spring }, () => {
        this.activeTab = index;
      });
      this.tabsController.changeIndex(index);
      WpNav.bind(this.stackOf(index));
    })
    .accessibilityText(label + (this.activeTab === index ? '，当前页面' : ''))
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
        .fontColor($r('app.color.wp_text'))
        .textAlign(TextAlign.Center)
      Text(body)
        .fontSize(14)
        .lineHeight(23)
        .fontColor($r('app.color.wp_text_secondary'))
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
          .fontColor($r('app.color.wp_text_tertiary'))
        Blank()
        Text('跳过')
          .fontSize(13)
          .fontColor($r('app.color.wp_text_tertiary'))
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
            .backgroundColor(this.guidePage === index ? $r('app.color.wp_brand') : $r('app.color.wp_chip_bg'))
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
        .fontColor(Color.White)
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
    .backgroundColor($r('app.color.wp_bg'))
  }

  private finishGuide(): void {
    this.getUIContext().animateTo({ duration: WpMotion.base, curve: WpMotion.soft }, () => {
      this.onboarded = true;
    });
    WpStore.markOnboarded();
  }

  /** 一级页系统标题栏：每个 Tab 各挂一条 Navigation，材质由系统沉浸光感合成（STACK 让内容从栏下穿过） */
  @Builder
  tabHeaderExplore() {
    Row() {
      Column({ space: 2 }) {
        Text('维基百科')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.wp_text'))
          .letterSpacing(-0.4)
        Text(WpFormat.todayLabel())
          .fontSize(11)
          .fontColor($r('app.color.wp_text_tertiary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Row({ space: 6 }) {
        Text(WpStore.langName(this.lang))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.wp_brand'))
        Text('▾')
          .fontSize(10)
          .fontColor($r('app.color.wp_brand'))
      }
      .padding({ left: 12, right: 12, top: 7, bottom: 7 })
      .borderRadius(16)
      .backgroundColor($r('app.color.wp_chip_bg'))
      .onClick(() => {
        WpNav.openLanguage();
      })
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  tabHeaderSaved() {
    Column({ space: 1 }) {
      Text('已保存')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.wp_text'))
        .letterSpacing(-0.3)
      Text(WpStore.totalSaved().toString() + ' 个条目 · ' + WpStore.getLists().length.toString() + ' 个列表')
        .fontSize(11)
        .fontColor($r('app.color.wp_text_tertiary'))
    }
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
  }

  @Builder
  tabHeaderSearch() {
    Column({ space: 1 }) {
      Text('搜索')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.wp_text'))
        .letterSpacing(-0.3)
      Text('全文检索 · 中文维基百科')
        .fontSize(11)
        .fontColor($r('app.color.wp_text_tertiary'))
    }
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
  }

  @Builder
  tabHeaderHistory() {
    Column({ space: 1 }) {
      Text('历史')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.wp_text'))
        .letterSpacing(-0.3)
      Text(WpStore.getHistory().length.toString() + ' 条浏览记录')
        .fontSize(11)
        .fontColor($r('app.color.wp_text_tertiary'))
    }
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
  }

  @Builder
  tabHeaderMore() {
    Column({ space: 1 }) {
      Text('更多')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.wp_text'))
        .letterSpacing(-0.3)
      Text('设置 · 阅读列表 · 关于')
        .fontSize(11)
        .fontColor($r('app.color.wp_text_tertiary'))
    }
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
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
    }
  }

  build() {
    Stack() {
      Navigation(this.navStack) {
      Stack({ alignContent: Alignment.Bottom }) {
        Tabs({ barPosition: BarPosition.End, index: this.activeTab, controller: this.tabsController }) {
          TabContent() {
            Navigation(this.stackExplore) {
              NavDestination() {
                WpExploreTab()
              }
              .title(this.tabHeaderExplore(), {
                barStyle: BarStyle.STACK,
                scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR },
      systemMaterial: wpImmersiveMaterial(this.materialLevel)
              })
              .hideBackButton(true)
              .backgroundColor($r('app.color.wp_bg'))
            }
            .hideTitleBar(true)
            .hideToolBar(true)
            .mode(NavigationMode.Stack)
            .navDestination(this.pageMap)
            .width('100%')
            .height('100%')
          }
          .tabBar(this.tabItem(0, '探索', 'home'))

          TabContent() {
            Navigation(this.stackSaved) {
              NavDestination() {
                WpSavedTab()
              }
              .title(this.tabHeaderSaved(), {
                barStyle: BarStyle.STACK,
                scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR },
      systemMaterial: wpImmersiveMaterial(this.materialLevel)
              })
              .hideBackButton(true)
              .backgroundColor($r('app.color.wp_bg'))
            }
            .hideTitleBar(true)
            .hideToolBar(true)
            .mode(NavigationMode.Stack)
            .navDestination(this.pageMap)
            .width('100%')
            .height('100%')
          }
          .tabBar(this.tabItem(1, '保存', 'bookmark'))

          TabContent() {
            Navigation(this.stackSearch) {
              NavDestination() {
                WpSearchTab()
              }
              .title(this.tabHeaderSearch(), {
                barStyle: BarStyle.STACK,
                scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR },
      systemMaterial: wpImmersiveMaterial(this.materialLevel)
              })
              .hideBackButton(true)
              .backgroundColor($r('app.color.wp_bg'))
            }
            .hideTitleBar(true)
            .hideToolBar(true)
            .mode(NavigationMode.Stack)
            .navDestination(this.pageMap)
            .width('100%')
            .height('100%')
          }
          .tabBar(this.tabItem(2, '搜索', 'search'))

          TabContent() {
            Navigation(this.stackHistory) {
              NavDestination() {
                WpHistoryTab()
              }
              .title(this.tabHeaderHistory(), {
                barStyle: BarStyle.STACK,
                scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR },
      systemMaterial: wpImmersiveMaterial(this.materialLevel)
              })
              .hideBackButton(true)
              .backgroundColor($r('app.color.wp_bg'))
            }
            .hideTitleBar(true)
            .hideToolBar(true)
            .mode(NavigationMode.Stack)
            .navDestination(this.pageMap)
            .width('100%')
            .height('100%')
          }
          .tabBar(this.tabItem(3, '历史', 'clock'))

          TabContent() {
            Navigation(this.stackMore) {
              NavDestination() {
                WpMoreTab()
              }
              .title(this.tabHeaderMore(), {
                barStyle: BarStyle.STACK,
                scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR },
      systemMaterial: wpImmersiveMaterial(this.materialLevel)
              })
              .hideBackButton(true)
              .backgroundColor($r('app.color.wp_bg'))
            }
            .hideTitleBar(true)
            .hideToolBar(true)
            .mode(NavigationMode.Stack)
            .navDestination(this.pageMap)
            .width('100%')
            .height('100%')
          }
          .tabBar(this.tabItem(4, '更多', 'dots'))
        }
        .barHeight((this.tabHide || this.detailOpen) ? 0 : 64, true)
        .barOverlap(true)
        .barBackgroundColor(Color.Transparent)
        .scrollable(false)
        .animationDuration(WpMotion.quick)
        // 系统悬浮页签：胶囊底板由沉浸材质系统合成（折射 + 边缘高光 + 点光源），
        // mask 是底栏下方随内容滚动的渐隐遮罩，系统自带上沿渐变，不用再手绘沉降层。
        .barFloatingStyle((this.tabHide || this.detailOpen) ? undefined : {
          barSideMargin: 14,
          barBottomMargin: this.bottomInset + 10,
          maskColor: wpBarMask(this.materialLevel, this.dark),
          maskHeight: 56,
          systemMaterial: wpImmersiveMaterial(this.materialLevel)
        })
        .animation({ duration: WpMotion.base, curve: WpMotion.spring })
        .width('100%')
        .height('100%')
        .onChange((index: number) => {
          this.activeTab = index;
          WpNav.bind(this.stackOf(index));
          WpScroll.reset();
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.wp_bg'))
    }
    .mode(NavigationMode.Stack)
    .hideTitleBar(true)
    .hideToolBar(true)
    .navDestination(this.pageMap)
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.wp_bg'))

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
              .fontColor($r('app.color.wp_text_tertiary'))
          }
          .opacity(this.launchT)
        }
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.wp_bg'))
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
