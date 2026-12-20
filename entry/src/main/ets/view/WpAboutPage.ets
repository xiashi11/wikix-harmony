import { uiMaterial } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { WpNav } from '../common/WpNav';
import { WpBackButton } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';

@Component
export struct WpAboutPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';

  // 系统标题栏（沉浸材质）：STACK 模式让内容从栏下穿过，材质由系统合成
  @Builder
  header() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Text('关于')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .letterSpacing(-0.3)
        .layoutWeight(1)
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  paragraph(title: string, body: string) {
    Column({ space: 6 }) {
      Text(title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
      Text(body)
        .fontSize(13)
        .lineHeight(21)
        .fontColor($r('sys.color.font_secondary'))
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding({ top: 16, bottom: 16 })
  }

  /** 官方 About 有 Send app feedback，这里打开项目 Issue 页 */
  private openFeedback(): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      ctx.startAbility({
        action: 'ohos.want.action.viewData',
        uri: 'https://github.com/xiashi11/wikix-harmony/issues'
      });
    } catch (err) {
    }
  }

  build() {
    NavDestination() {
      Column() {
        Scroll() {
          Column() {
            Column().width('100%').height(56 + this.topInset)
            Column({ space: 10 }) {
              Stack({ alignContent: Alignment.Center }) {
                Column()
                  .width(72)
                  .height(72)
                  .borderRadius(20)
                  .backgroundColor($r('app.color.wp_brand_soft'))
                Image($r('app.media.wikix_mark'))
                  .width(46)
                  .height(46)
                  .objectFit(ImageFit.Contain)
                  .draggable(false)
              }
              .width(72)
              .height(72)
              Text('WikiX')
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('sys.color.font_primary'))
              Text('HarmonyOS 原生客户端 · 1.2')
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
            }
            .width('100%')
            .padding({ top: 20, bottom: 8 })

            Divider().color($r('sys.color.comp_divider'))

            this.paragraph('关于本应用',
              '本应用基于 ArkTS 与 ArkUI 声明式开发框架构建，使用 Navigation、Tabs、List、Web 等系统原生组件与系统主题资源，深浅色随系统自适应。')
            Divider().color($r('sys.color.comp_divider'))
            this.paragraph('版权声明',
              '维基百科的条目内容由全球志愿者共同撰写，采用 CC BY-SA 4.0 许可协议发布；文本可在署名相同方式共享的前提下自由使用。')
            Divider().color($r('sys.color.comp_divider'))
            this.paragraph('数据来源',
              '条目正文、每日推荐、图片与搜索均由 wikipedia.org 官方 MediaWiki API 提供；离线内容只保存在本机，编辑与讨论直接提交至维基百科。')

            Divider().color($r('sys.color.comp_divider'))
            Row() {
              Column({ space: 4 }) {
                Text('反馈与源码')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('sys.color.font_primary'))
                Text('问题反馈与源码托管在 GitHub')
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Text('打开')
                .fontSize(13)
                .fontColor($r('app.color.wp_brand'))
                .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .borderRadius(18)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .onClick(() => {
                  this.openFeedback();
                })
            }
            .width('100%')
            .padding({ top: 16, bottom: 16 })
            .alignItems(VerticalAlign.Center)

            Text('© 2026 Wikipedia HarmonyOS Port')
              .fontSize(11)
              .fontColor($r('sys.color.font_secondary'))
              .width('100%')
              .textAlign(TextAlign.Center)
              .margin({ top: 20, bottom: this.bottomInset + 32 })
          }
          .width('100%')
          .padding({ bottom: this.bottomInset + 8 })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16 })
      .backgroundColor($r('sys.color.background_primary'))
    }
    .title(this.header(), {
      barStyle: BarStyle.STACK,
      scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR },
      systemMaterial: wpImmersiveMaterial(this.material)
    })
    .hideBackButton(true)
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
