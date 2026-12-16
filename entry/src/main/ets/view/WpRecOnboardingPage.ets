import { WpNav } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpStore } from '../model/WpStore';
import { WpRecList } from '../model/WpRecList';
import { WpInterest } from '../model/WpModels';
import { promptAction } from '@kit.ArkUI';
import { WpHaptic } from '../common/WpMotion';
import { LengthMetrics } from '@kit.ArkUI';

/**
 * 官方 RecommendedReadingListOnboardingActivity 的流程：
 * 第一步选来源（兴趣领域 / 已保存 / 浏览历史，空数据来源不显示），选了兴趣领域再挑领域；
 * 最后生成推荐阅读列表并直接用发现页替换当前引导页。
 */
@Component
export struct WpRecOnboardingPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @State step: string = 'source';
  @State source: string = 'interests';
  @State picked: string[] = [];
  @State generating: boolean = false;
  @State hasSaved: boolean = false;
  @State hasHistory: boolean = false;
  private catalog: WpInterest[] = WpStore.interestCatalog();

  aboutToAppear(): void {
    this.source = WpStore.recSource();
    this.hasSaved = WpRecList.hasSourceData(WpStore.lang, 'saved');
    this.hasHistory = WpRecList.hasSourceData(WpStore.lang, 'history');
    if (this.source === 'saved' && !this.hasSaved) {
      this.source = 'interests';
    } else if (this.source === 'history' && !this.hasHistory) {
      this.source = 'interests';
    }
    const cur: string[] = WpStore.interests();
    const next: string[] = [];
    for (let i = 0; i < cur.length; i++) {
      next.push(cur[i]);
    }
    this.picked = next;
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

  private close(): void {
    // 未完成引导时直接返回，引导卡仍保留在收藏页
    WpNav.back();
  }

  private next(): void {
    if (this.step === 'source') {
      if (this.source === 'interests') {
        this.step = 'interests';
        return;
      }
      this.finish();
    } else {
      if (this.picked.length > 0) {
        this.finish();
      }
    }
  }

  private backStep(): void {
    if (this.generating) {
      return;
    }
    if (this.step === 'interests') {
      this.step = 'source';
    } else {
      this.close();
    }
  }

  private async finish(): Promise<void> {
    if (this.generating) {
      return;
    }
    this.generating = true;
    await WpStore.setRecEnabled(true);
    await WpStore.setRecSource(this.source);
    if (this.source === 'interests') {
      await WpStore.setInterests(this.picked);
    }
    await WpStore.markRecOnboardingShown();
    const n: number = await WpRecList.generate(true);
    this.generating = false;
    AppStorage.setOrCreate('wpSavedRev', Date.now());
    if (n > 0) {
      promptAction.showToast({ message: '已生成 ' + n.toString() + ' 篇推荐文章' });
    } else if (n === 0) {
      promptAction.showToast({ message: '推荐来源内容不足，请在发现设置中调整' });
    } else {
      promptAction.showToast({ message: '暂时没能生成推荐，请在发现页重试' });
    }
    WpNav.replaceRecOnboardingWithList();
  }

  @Builder
  header() {
    Row({ space: 14 }) {
      if (this.step === 'interests') {
        WpBackButton({
          onBack: () => {
            this.backStep();
          }
        })
      } else {
        Stack({ alignContent: Alignment.Center }) {
          WpIcon({ iconName: 'close', iconSize: 18, iconColor: $r('sys.color.font_primary') })
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .onClick(() => {
          this.close();
        })
      }
      Text('')
        .layoutWeight(1)
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  sourceCard(src: string, icon: string, label: string) {
    Row({ space: 14 }) {
      WpIcon({ iconName: icon, iconSize: 22, iconColor: $r('sys.color.font_primary') })
      Text(label)
        .fontSize(15)
        .fontWeight(this.source === src ? FontWeight.Bold : FontWeight.Normal)
        .fontColor($r('sys.color.font_primary'))
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 18, bottom: 18 })
    .borderRadius(14)
    .backgroundColor(this.source === src
      ? $r('app.color.wp_brand_soft')
      : $r('sys.color.comp_background_list_card'))
    .border({ width: 1, color: $r('sys.color.comp_divider') })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.source = src;
      WpHaptic.tap();
    })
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

  @Builder
  footerArrow() {
    Row() {
      Column().layoutWeight(1)
      Stack({ alignContent: Alignment.Center }) {
        WpIcon({
          iconName: 'chevronRight',
          iconSize: 22,
          iconColor: (this.step === 'source' || this.picked.length > 0)
            ? $r('sys.color.font_primary')
            : $r('sys.color.font_tertiary')
        })
      }
      .width(44)
      .height(44)
      .borderRadius(22)
      .backgroundColor((this.step === 'source' || this.picked.length > 0)
        ? $r('sys.color.comp_background_tertiary')
        : Color.Transparent)
      .opacity((this.step === 'source' || this.picked.length > 0) ? 1 : 0.4)
      .onClick(() => {
        if ((this.step === 'source' || this.picked.length > 0) && !this.generating) {
          this.next();
        }
      })
    }
    .width('100%')
    .height(56 + this.bottomInset)
    .padding({ left: 20, right: 16, bottom: this.bottomInset })
    .border({ width: { top: 1 }, color: $r('sys.color.comp_divider') })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  sourceStep() {
    Column() {
      Scroll() {
        Column({ space: 16 }) {
          Column().height(64)
          Text('你希望我们如何生成你的推荐阅读列表？')
            .fontSize(22)
            .fontFamily('serif')
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary'))
            .textAlign(TextAlign.Center)
            .lineHeight(30)
            .width('100%')
            .padding({ left: 8, right: 8 })
          Column().height(8)
          this.sourceCard('interests', 'shuffle', '让我根据兴趣选择')
          if (this.hasSaved) {
            this.sourceCard('saved', 'bookmark', '根据我保存的条目为我选择')
          }
          if (this.hasHistory) {
            this.sourceCard('history', 'clock', '根据我的阅读历史为我选择')
          }
          Column().height(40)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
        .alignItems(HorizontalAlign.Center)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  interestsStep() {
    Column() {
      Scroll() {
        Column({ space: 14 }) {
          Column().height(8)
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
            }, (item: WpInterest) => 'ob_int_' + item.id)
          }
          .width('100%')
          Text(this.picked.length === 0 ? '请至少选择一个兴趣领域' : '已选 ' + this.picked.length.toString() + ' 个领域')
            .fontSize(12)
            .fontColor(this.picked.length === 0 ? $r('app.color.wp_brand') : $r('sys.color.font_secondary'))
            .width('100%')
          Column().height(40)
        }
        .width('100%')
        .padding({ left: 20, right: 20 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
    }
    .width('100%')
    .height('100%')
  }

  build() {
    NavDestination() {
      Column() {
        Column() {
          Column().width('100%').height(this.topInset + 56 + 8)
          if (this.step === 'source') {
            this.sourceStep()
          } else {
            this.interestsStep()
          }
        }
        .layoutWeight(1)
        .width('100%')

        if (this.generating) {
          Row({ space: 10 }) {
            LoadingProgress()
              .width(22)
              .height(22)
              .color($r('app.color.wp_brand'))
            Text('正在生成你的发现列表…')
              .fontSize(14)
              .fontColor($r('sys.color.font_secondary'))
          }
          .width('100%')
          .height(56 + this.bottomInset)
          .padding({ bottom: this.bottomInset })
          .justifyContent(FlexAlign.Center)
          .border({ width: { top: 1 }, color: $r('sys.color.comp_divider') })
        } else {
          this.footerArrow()
        }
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