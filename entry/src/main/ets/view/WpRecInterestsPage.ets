import { WpNav } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpStore } from '../model/WpStore';
import { WpInterest } from '../model/WpModels';
import { WpHaptic } from '../common/WpMotion';
import { LengthMetrics } from '@kit.ArkUI';

/**
 * 发现设置里的兴趣领域选择页（对应官方 RecommendedReadingListInterestsFragment）：
 * 至少选一个领域；返回时保存，若选择变化则把当前推荐标记为待重算。
 */
@Component
export struct WpRecInterestsPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @State picked: string[] = [];
  private original: string[] = [];
  private catalog: WpInterest[] = WpStore.interestCatalog();

  aboutToAppear(): void {
    const cur: string[] = WpStore.interests();
    const copy: string[] = [];
    for (let i = 0; i < cur.length; i++) {
      copy.push(cur[i]);
    }
    this.original = copy;
    this.picked = cur.slice(0);
  }

  private has(id: string): boolean {
    return this.picked.indexOf(id) >= 0;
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

  private async finish(): Promise<void> {
    if (this.picked.length === 0) {
      return;
    }
    WpHaptic.tap();
    await WpStore.setInterests(this.picked);
    if (this.changed()) {
      await WpStore.markRecReset();
    }
    WpNav.back();
  }

  private onBack(): void {
    if (this.picked.length > 0) {
      this.finish();
    } else {
      WpNav.back();
    }
  }

  @Builder
  header() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          this.onBack();
        }
      })
      Text('兴趣领域')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .layoutWeight(1)
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 12, right: 16 })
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
      Column() {
        Scroll() {
          Column({ space: 14 }) {
            Column().width('100%').height(this.topInset + 56 + 12)
            Text('你对什么感兴趣？')
              .fontSize(22)
              .fontFamily('serif')
              .fontWeight(FontWeight.Bold)
              .fontColor($r('sys.color.font_primary'))
              .width('100%')
            Text('挑几个领域，发现会围绕它们为你挑选条目。至少选择一项。')
              .fontSize(14)
              .lineHeight(22)
              .fontColor($r('sys.color.font_secondary'))
              .width('100%')
            Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
              ForEach(this.catalog, (item: WpInterest) => {
                this.chip(item)
              }, (item: WpInterest) => 'rec_int_' + item.id)
            }
            .width('100%')
            Text(this.picked.length === 0 ? '请至少选择一个兴趣领域' : '已选 ' + this.picked.length.toString() + ' 个领域')
              .fontSize(12)
              .fontColor(this.picked.length === 0 ? $r('app.color.wp_brand') : $r('sys.color.font_secondary'))
              .width('100%')
            Column().height(this.bottomInset + 100)
          }
          .width('100%')
          .padding({ left: 20, right: 20 })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .width('100%')

        Row() {
          Button('完成')
            .width('100%')
            .height(48)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .backgroundColor($r('app.color.wp_brand'))
            .fontColor($r('app.color.wp_on_brand'))
            .enabled(this.picked.length > 0)
            .opacity(this.picked.length > 0 ? 1 : 0.45)
            .onClick(() => {
              this.finish();
            })
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 10, bottom: this.bottomInset + 20 })
      }
      .width('100%')
      .height('100%')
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