import { WpNav } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpAuth } from '../common/WpAuth';
import { WpApi, WpSuggestItem } from '../model/WpApi';
import { WpArticleParam } from '../model/WpModels';
import { WpHaptic } from '../common/WpMotion';

/**
 * 建议编辑（A2）：官方 Suggested Edits 是一屏「小事可做」的任务卡。
 * 这里的任务由「随机一批条目 + 本地判据」生成，点进去直接进编辑器改这一条。
 */
@Component
export struct WpSuggestedPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @StorageProp('wpLang') lang: string = 'zh';
  @State items: WpSuggestItem[] = [];
  @State loading: boolean = true;
  @State failed: string = '';
  @State signedIn: boolean = false;

  aboutToAppear(): void {
    WpAuth.load();
    this.signedIn = WpAuth.signedIn();
    this.load();
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.failed = '';
    const list: WpSuggestItem[] = await WpApi.suggestedTasks(this.lang, 12);
    this.items = list;
    this.loading = false;
    if (list.length === 0) {
      this.failed = '没抽到任务，换个网络或者稍后再试。';
    }
  }

  private colorOf(kind: string): ResourceColor {
    if (kind === 'expand') {
      return $r('app.color.wp_brand');
    }
    if (kind === 'image') {
      return $r('sys.color.warning');
    }
    return $r('sys.color.font_secondary');
  }

  @Builder
  header() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Text('建议编辑')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .letterSpacing(-0.3)
        .layoutWeight(1)
      Text('换一批')
        .fontSize(14)
        .fontColor($r('app.color.wp_brand'))
        .padding({ left: 8, right: 4, top: 6, bottom: 6 })
        .onClick(() => {
          WpHaptic.tap();
          this.load();
        })
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  card(it: WpSuggestItem) {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Text(it.kindLabel())
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colorOf(it.kind))
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(6)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
        if (it.bytes > 0) {
          Text(it.bytes.toString() + ' 字节')
            .fontSize(11)
            .fontColor($r('sys.color.font_secondary'))
        }
        Blank()
        WpIcon({ iconName: 'chevronRight', iconSize: 14, iconColor: $r('sys.color.font_tertiary') })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(WpApi.display(it.title))
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      Text(it.hint)
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('sys.color.font_secondary'))
        .width('100%')

      if (it.extract.length > 0) {
        Text(it.extract)
          .fontSize(13)
          .lineHeight(20)
          .fontColor($r('sys.color.font_primary'))
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .padding({ top: 2 })
      }

      Row({ space: 8 }) {
        Text('去编辑')
          .fontSize(13)
          .fontColor($r('app.color.wp_on_brand'))
          .padding({ left: 14, right: 14, top: 7, bottom: 7 })
          .borderRadius(15)
          .backgroundColor($r('app.color.wp_brand'))
          .onClick(() => {
            if (!this.signedIn) {
              WpNav.openLogin();
              return;
            }
            // 带着任务说明进编辑器：顶部提示条告诉你这条要改什么，摘要预填由编辑器自己管
            WpNav.openEdit(this.lang, it.title, it.hint);
          })
        Text('先看看')
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
          .padding({ left: 14, right: 14, top: 7, bottom: 7 })
          .borderRadius(15)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .onClick(() => {
            WpNav.openArticle(new WpArticleParam(it.title, this.lang, '', it.thumb));
          })
      }
      .width('100%')
      .margin({ top: 4 })
    }
    .width('100%')
    .padding(14)
    .borderRadius(16)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .alignItems(HorizontalAlign.Start)
    .margin({ bottom: 10 })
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
            Text('正在挑任务…')
              .fontSize(12)
              .fontColor($r('sys.color.font_secondary'))
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.items.length === 0) {
          Column({ space: 10 }) {
            WpIcon({ iconName: 'text', iconSize: 36, iconColor: $r('sys.color.font_tertiary') })
            Text(this.failed)
              .fontSize(13)
              .lineHeight(20)
              .fontColor($r('sys.color.font_secondary'))
              .textAlign(TextAlign.Center)
            Button('重试')
              .height(40)
              .fontSize(14)
              .fontColor($r('sys.color.font_primary'))
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .borderRadius(20)
              .onClick(() => {
                this.load();
              })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          List() {
            ForEach(this.items, (it: WpSuggestItem) => {
              ListItem() {
                this.card(it)
              }
            }, (it: WpSuggestItem) => 'sg_' + it.kind + '_' + it.title)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .padding({ top: 4, bottom: this.bottomInset + 12 })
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
