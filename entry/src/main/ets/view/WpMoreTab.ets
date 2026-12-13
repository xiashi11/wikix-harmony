import { WpScroll } from '../common/WpScroll';
import { WpStore } from '../model/WpStore';
import { WpNav } from '../common/WpNav';
import { WpSectionHeader } from '../components/WpCommon';
import { WpMotion } from '../common/WpMotion';
import { WpIcon } from '../common/WpIcon';

@Component
export struct WpMoreTab {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpLang') lang: string = 'zh';
  @StorageProp('wpTheme') theme: string = 'system';
  @StorageLink('wpSavedRev') savedRev: number = 0;
  @StorageLink('wpHistoryRev') historyRev: number = 0;
  @State pressedRow: string = '';

  private themeLabel(): string {
    if (this.theme === 'light') {
      return '浅色';
    }
    if (this.theme === 'dark') {
      return '深色';
    }
    return '跟随系统';
  }

  /** 行内触摸高光：用 overlay 叠加，不参与布局，行高仍由内容决定 */
  @Builder
  rowHighlight(key: string) {
    Column()
      .width('100%')
      .height('100%')
      .linearGradient({
        angle: 135,
        colors: [['#00FFFFFF', 0.0], ['#1FFFFFFF', 0.42], ['#00FFFFFF', 1.0]]
      })
      .opacity(this.pressedRow === key ? 1 : 0)
      .animation({ duration: WpMotion.instant, curve: Curve.Friction })
      .hitTestBehavior(HitTestMode.Transparent)
  }

  @Builder
  menuRow(icon: string, title: string, value: string, onTap: () => void) {
    Row({ space: 14 }) {
      WpIcon({ iconName: icon, iconSize: 22, iconColor: $r('app.color.wp_text_secondary') })
      Text(title)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.wp_text'))
        .layoutWeight(1)
      if (value.length > 0) {
        Text(value)
          .fontSize(13)
          .fontColor($r('app.color.wp_text_tertiary'))
      }
      WpIcon({ iconName: 'chevronRight', iconSize: 17, iconColor: $r('app.color.wp_text_tertiary') })
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 14 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.pressedRow === title ? $r('app.color.wp_card_press') : Color.Transparent)
    .overlay(this.rowHighlight(title), { align: Alignment.Center })
    .scale({ x: this.pressedRow === title ? 0.99 : 1, y: this.pressedRow === title ? 0.99 : 1 })
    .animation({ duration: WpMotion.instant, curve: Curve.Friction })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressedRow = title;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressedRow = '';
      }
    })
    .onClick(() => {
      onTap();
    })
  }

  build() {
    Column() {
      Scroll() {
        Column() {
          Row({ space: 14 }) {
            Stack({ alignContent: Alignment.Center }) {
              Column()
                .width(56)
                .height(56)
                .borderRadius(28)
                .backgroundColor($r('app.color.wp_brand_soft'))
              Image($r('app.media.wikix_mark'))
                .width(36)
                .height(36)
                .objectFit(ImageFit.Contain)
                .draggable(false)
            }
            .width(56)
            .height(56)
            Column({ space: 3 }) {
              Text('WikiX · HarmonyOS')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.wp_text'))
              Text('原生 ArkUI 客户端 · 版本 1.0.0')
                .fontSize(12)
                .fontColor($r('app.color.wp_text_tertiary'))
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .padding(16)
          .borderRadius(18)
          .backgroundColor($r('app.color.wp_card'))

          WpSectionHeader({ title: '阅读', plain: true })
          Column() {
            this.menuRow('globe', '内容语言', WpStore.langName(this.lang), () => {
              WpNav.openLanguage();
            })
            Divider().color($r('app.color.wp_divider')).margin({ left: 52 })
            this.menuRow('sun', '外观与文字', this.themeLabel(), () => {
              WpNav.openSettings();
            })
            Divider().color($r('app.color.wp_divider')).margin({ left: 52 })
            this.menuRow('bookmarkLine', '阅读列表', WpStore.totalSaved().toString() + ' 个条目', () => {
              WpNav.openList('default');
            })
            Divider().color($r('app.color.wp_divider')).margin({ left: 52 })
            this.menuRow('pin', '附近条目', '按定位', () => {
              WpNav.openNearby();
            })
          }
          .width('100%')
          .borderRadius(18)
          .backgroundColor($r('app.color.wp_card'))
          .clip(true)

          WpSectionHeader({ title: '关于', plain: true })
          Column() {
            this.menuRow('info', '关于维基百科', '', () => {
              WpNav.openAbout();
            })
            Divider().color($r('app.color.wp_divider')).margin({ left: 52 })
            this.menuRow('copyright', '版权与许可', 'CC BY-SA 4.0', () => {
              WpNav.openAbout();
            })
          }
          .width('100%')
          .borderRadius(18)
          .backgroundColor($r('app.color.wp_card'))
          .clip(true)

          Text('维基百科内容由全球志愿者共同撰写，\n本应用仅作为阅读客户端，不存储任何条目内容。')
            .fontSize(11)
            .lineHeight(18)
            .fontColor($r('app.color.wp_text_tertiary'))
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 22, bottom: this.bottomInset + 96 })
        }
        .width('100%')
        .padding({ top: this.topInset + 60 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .clip(true)
      .edgeEffect(EdgeEffect.Spring)
      .onTouch((event: TouchEvent) => {
          WpScroll.track(event);
        })
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16 })
    .backgroundColor($r('app.color.wp_bg'))
  }
}

