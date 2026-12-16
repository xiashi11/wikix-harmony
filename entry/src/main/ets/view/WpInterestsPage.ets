import { WpNav } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { LengthMetrics } from '@kit.ArkUI';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpStore } from '../model/WpStore';
import { WpInterest } from '../model/WpModels';
import { WpHaptic } from '../common/WpMotion';

/**
 * 兴趣领域（C1）：勾选的领域决定「推荐给你」在没有足够阅读历史时拿什么条目当种子。
 * 官方 iOS 首次进入 Home 会问一次，这里同样只在第一次进入探索页时弹，之后可在更多页再改。
 */
@Component
export struct WpInterestsPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @State picked: string[] = [];
  private original: string[] = [];
  private catalog: WpInterest[] = WpStore.interestCatalog();

  aboutToAppear(): void {
    const cur: string[] = WpStore.interests();
    const next: string[] = [];
    for (let i = 0; i < cur.length; i++) {
      next.push(cur[i]);
    }
    this.original = cur.slice(0);
    this.picked = next;
  }

  private changed(): boolean {
    if (this.picked.length !== this.original.length) {
      return true;
    }
    for (let i = 0; i < this.picked.length; i++) {
      if (this.original.indexOf(this.picked[i]) < 0) {
        return true;
      }
    }
    return false;
  }

  private toggle(id: string): void {
    const next: string[] = [];
    let had: boolean = false;
    for (let i = 0; i < this.picked.length; i++) {
      if (this.picked[i] === id) {
        had = true;
      } else {
        next.push(this.picked[i]);
      }
    }
    if (!had) {
      next.push(id);
    }
    this.picked = next;
    WpHaptic.tap();
  }

  private has(id: string): boolean {
    return this.picked.indexOf(id) >= 0;
  }

  private async done(): Promise<void> {
    const wasChanged: boolean = this.changed();
    await WpStore.setInterests(this.picked);
    await WpStore.markInterestsAsked();
    AppStorage.setOrCreate('wpInterestsRev', Date.now());
    if (wasChanged && WpStore.recSource() === 'interests') {
      await WpStore.markRecReset();
    }
    WpNav.back();
  }

  @Builder
  header() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          this.done();
        }
      })
      Text('兴趣领域')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .letterSpacing(-0.3)
        .layoutWeight(1)
      Text('完成')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.wp_brand'))
        .padding({ left: 10, right: 4, top: 6, bottom: 6 })
        .onClick(() => {
          this.done();
        })
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  chip(item: WpInterest) {
    Row({ space: 6 }) {
      Text(item.label)
        .fontSize(15)
        .fontColor(this.has(item.id) ? $r('app.color.wp_on_brand') : $r('sys.color.font_primary'))
      if (this.has(item.id)) {
        WpIcon({ iconName: 'check', iconSize: 13, iconColor: $r('app.color.wp_on_brand') })
      }
    }
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .borderRadius(20)
    .backgroundColor(this.has(item.id)
      ? $r('sys.color.comp_background_emphasize')
      : $r('sys.color.comp_background_tertiary'))
    .onClick(() => {
      this.toggle(item.id);
    })
  }

  build() {
    NavDestination() {
      Scroll() {
        Column() {
          Column().width('100%').height(this.topInset + 56 + 16)

          Text('挑几个你感兴趣的领域')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary'))
            .width('100%')
            .margin({ top: 8 })

          Text('「推荐给你」会先按这些领域找条目。以后读过什么，它就跟着你的阅读记录走。')
            .fontSize(13)
            .lineHeight(20)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
            .margin({ top: 8 })

          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
            ForEach(this.catalog, (item: WpInterest) => {
              this.chip(item)
            }, (item: WpInterest) => 'int_' + item.id)
          }
          .width('100%')
          .margin({ top: 20 })

          Text(this.picked.length === 0 ? '可以一个都不选，推荐就跟着当天读得最多的走。' :
            '已选 ' + this.picked.length.toString() + ' 个领域')
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
            .margin({ top: 20 })

          Text('以后想改，随时可以在「更多」→「兴趣领域」里调整。')
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
            .margin({ top: 8 })

          Column().height(this.bottomInset + 40)
        }
        .width('100%')
        .constraintSize({ minHeight: '100%' })
        .justifyContent(FlexAlign.Start)
        .padding({ left: 20, right: 20 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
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
