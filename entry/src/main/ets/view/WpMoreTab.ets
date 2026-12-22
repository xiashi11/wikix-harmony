import { WpScroll } from '../common/WpScroll';
import { WpTopBus } from '../common/WpTopBus';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WpStore } from '../model/WpStore';
import { WpRecList } from '../model/WpRecList';
import { WpNav } from '../common/WpNav';
import { WpSectionHeader } from '../components/WpCommon';
import { WpMotion } from '../common/WpMotion';
import { WpIcon } from '../common/WpIcon';
import { WpAuth } from '../common/WpAuth';
import { common } from '@kit.AbilityKit';

interface WpMenuRowParams {
  icon: string;
  title: string;
  value: string;
  onTap: () => void;
}

@Component
export struct WpMoreTab {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpLang') lang: string = 'zh';
  @StorageProp('wpTheme') theme: string = 'system';
  @StorageProp('wpInterestsRev') interestsRev: number = 0;
  @StorageLink('wpSavedRev') savedRev: number = 0;
  @StorageLink('wpRecRev') recRev: number = 0;
  @StorageLink('wpHistoryRev') historyRev: number = 0;
  @StorageProp('wpAuthUser') authUser: string = '';
  @State pressedRow: string = '';
  /** 「更多」页主滚动：双击底栏「更多」页签时回顶 */
  mainScroller: Scroller = new Scroller();
  /** 累计滚动量：标题栏要不要换实心由它决定 */
  private scrollAcc: number = 0;
  /** 双击派发由主页面注入 */
  topBus: WpTopBus = new WpTopBus();

  private backToTop(): void {
    try {
      this.mainScroller.scrollEdge(Edge.Top);
    } catch (e) {
    }
  }

  aboutToAppear(): void {
    this.topBus.onTab(4, () => {
      this.backToTop();
    });
    this.topBus.onBar(4, () => {
      this.backToTop();
    });
    hilog.info(0x0000, 'WpTabs', 'WpMoreTab mount');
    WpScroll.clearHead();
    WpAuth.load();
    AppStorage.setOrCreate('wpAuthUser', WpAuth.user);
  }

  /** 官方两端「关于」里都有捐款入口，这里交给系统浏览器打开官网捐款页 */
  private openDonate(): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      ctx.startAbility({ action: 'ohos.want.action.viewData', uri: 'https://donate.wikimedia.org/' });
    } catch (err) {
    }
  }

  private themeLabel(): string {
    if (this.theme === 'light') {
      return '浅色';
    }
    if (this.theme === 'dark') {
      return '深色';
    }
    if (this.theme === 'black') {
      return '纯黑';
    }
    return '跟随系统';
  }

  private savedLabel(): string {
    const rev: number = this.savedRev;
    if (rev < 0) {
      return '';
    }
    return WpStore.totalSaved().toString() + ' 个条目';
  }

  private discoverLabel(): string {
    const rev: number = this.recRev;
    if (rev < 0) {
      return '';
    }
    return WpStore.recEnabled() ? ('推荐阅读列表 · ' + WpRecList.frequencyLabel(WpStore.recFrequency()) + '更新') : '已关闭';
  }

  /** 兴趣领域副标题：已选几个 / 未选 */
  private interestLabel(): string {
    const rev: number = this.interestsRev;
    if (rev < 0) {
      return '';
    }
    const picked: string[] = WpStore.interests();
    if (picked.length === 0) {
      return '未设置';
    }
    const cat = WpStore.interestCatalog();
    const names: string[] = [];
    for (let i = 0; i < picked.length && names.length < 2; i++) {
      for (let j = 0; j < cat.length; j++) {
        if (cat[j].id === picked[i]) {
          names.push(cat[j].label);
          break;
        }
      }
    }
    const more: string = picked.length > 2 ? ' 等 ' + picked.length.toString() + ' 个' : '';
    return names.join('、') + more;
  }

  @Builder
  menuRow($$: WpMenuRowParams) {
    Row({ space: 14 }) {
      WpIcon({ iconName: $$.icon, iconSize: 22, iconColor: $r('sys.color.font_secondary') })
      Text($$.title)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .layoutWeight(1)
      if ($$.value.length > 0) {
        Text($$.value)
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
      }
      WpIcon({ iconName: 'chevronRight', iconSize: 17, iconColor: $r('sys.color.font_secondary') })
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 14 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.pressedRow === $$.title ? $r('sys.color.interactive_pressed') : Color.Transparent)
    .scale({ x: this.pressedRow === $$.title ? 0.99 : 1, y: this.pressedRow === $$.title ? 0.99 : 1 })
    .animation({ duration: WpMotion.instant, curve: Curve.Friction })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressedRow = $$.title;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressedRow = '';
      }
    })
    .onClick(() => {
      $$.onTap();
    })
  }

  private accountInitial(): string {
    const n: string = this.authUser.trim();
    if (n.length === 0) {
      return '';
    }
    return n.substring(0, 1).toUpperCase();
  }

  build() {
    Scroll(this.mainScroller) {
      Column() {
          Row({ space: 14 }) {
            Stack({ alignContent: Alignment.Center }) {
              Column()
                .width(56)
                .height(56)
                .borderRadius(28)
                .backgroundColor($r('app.color.wp_brand_soft'))
              if (this.authUser.length > 0) {
                Text(this.accountInitial())
                  .fontSize(24)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.wp_brand'))
              } else {
                WpIcon({ iconName: 'person', iconSize: 28, iconColor: $r('app.color.wp_brand') })
              }
            }
            .width(56)
            .height(56)
            Column({ space: 3 }) {
              Text(this.authUser.length > 0 ? this.authUser : '登录维基百科')
                .fontSize(18)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.authUser.length > 0 ? '维基百科账号 · 点击管理' : '同步阅读列表 · 参与讨论与编辑')
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            WpIcon({ iconName: 'chevronRight', iconSize: 18, iconColor: $r('sys.color.font_secondary') })
          }
          .width('100%')
          .padding({ left: 16, right: 14, top: 16, bottom: 16 })
          .borderRadius(18)
          .alignItems(VerticalAlign.Center)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .onClick(() => {
            WpNav.openLogin();
          })

          WpSectionHeader({ title: '阅读', plain: true })
          Column() {
            this.menuRow({
              icon: 'globe', title: '内容语言', value: WpStore.langLabel(this.lang), onTap: () => {
                WpNav.openLanguage();
              }
            })
            Divider().color($r('sys.color.comp_divider')).margin({ left: 52 })
            this.menuRow({
              icon: 'sun', title: '外观与文字', value: this.themeLabel(), onTap: () => {
                WpNav.openSettings();
              }
            })
            Divider().color($r('sys.color.comp_divider')).margin({ left: 52 })
            this.menuRow({
              icon: 'bookmarkLine', title: '阅读列表', value: this.savedLabel(), onTap: () => {
                WpNav.openList('default');
              }
            })
            Divider().color($r('sys.color.comp_divider')).margin({ left: 52 })
            this.menuRow({
              icon: 'shuffle', title: '发现', value: this.discoverLabel(), onTap: () => {
                WpNav.openRecSettings();
              }
            })
            Divider().color($r('sys.color.comp_divider')).margin({ left: 52 })
            this.menuRow({
              icon: 'text', title: '建议编辑', value: '挑条目补内容', onTap: () => {
                WpNav.openSuggested();
              }
            })
            Divider().color($r('sys.color.comp_divider')).margin({ left: 52 })
            this.menuRow({
              icon: 'pin', title: '附近条目', value: '按定位', onTap: () => {
                WpNav.openNearby();
              }
            })
            Divider().color($r('sys.color.comp_divider')).margin({ left: 52 })
            this.menuRow({
              icon: 'clock', title: '阅读洞察', value: '条目数 · 字数 · 时长', onTap: () => {
                WpNav.openInsights();
              }
            })
            Divider().color($r('sys.color.comp_divider')).margin({ left: 52 })
            this.menuRow({
              icon: 'character', title: '兴趣领域', value: this.interestLabel(), onTap: () => {
                WpNav.openInterests();
              }
            })
          }
          .width('100%')
          .borderRadius(18)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .clip(true)

          WpSectionHeader({ title: '账号', plain: true })
          Column() {
            this.menuRow({
              icon: 'bookmarkLine', title: '监视列表', value: '跟进他人修改', onTap: () => {
                WpNav.openWatchlist();
              }
            })
            Divider().color($r('sys.color.comp_divider')).margin({ left: 52 })
            this.menuRow({
              icon: 'bell', title: '通知', value: '讨论留言 · 提及 · 编辑', onTap: () => {
                WpNav.openNotifications();
              }
            })
          }
          .width('100%')
          .borderRadius(18)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .clip(true)

          WpSectionHeader({ title: '关于', plain: true })
          Column() {
            this.menuRow({
              icon: 'info', title: '关于维基百科', value: '', onTap: () => {
                WpNav.openAbout();
              }
            })
            Divider().color($r('sys.color.comp_divider')).margin({ left: 52 })
            this.menuRow({
              icon: 'copyright', title: '版权与许可', value: 'CC BY-SA 4.0', onTap: () => {
                WpNav.openAbout();
              }
            })
            Divider().color($r('sys.color.comp_divider')).margin({ left: 52 })
            this.menuRow({
              icon: 'share', title: '支持维基百科', value: '前往官方捐款页', onTap: () => {
                this.openDonate();
              }
            })
          }
          .width('100%')
          .borderRadius(18)
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .clip(true)

          Text('维基百科内容由全球志愿者共同撰写，采用 CC BY-SA 4.0 许可协议。\n登录后可同步阅读列表、参与编辑与讨论。')
            .fontSize(11)
            .lineHeight(18)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 22, bottom: this.bottomInset + 96 })
      }
      .width('100%')
      .padding({ top: this.topInset + 88, left: 16, right: 16 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .backgroundColor($r('sys.color.background_primary'))
    .onScroll((xOffset: number, yOffset: number) => {
      // 与其他一级页统一：读取真实绝对偏移，避免自累计在回弹/程序滚动后漂移
      this.scrollAcc = WpScroll.readOffset(this.mainScroller, this.scrollAcc + yOffset);
      // 系统沉浸材质在模拟器上不采样栏下内容，滚起来就把标题栏换成实心，别和正文叠字
      WpScroll.headSolid(this.scrollAcc > 6);
      WpScroll.observe(this.scrollAcc);
    })
  }
}

