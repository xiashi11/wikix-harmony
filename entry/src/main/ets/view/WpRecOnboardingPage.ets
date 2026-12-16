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
 * 第一步选来源（兴趣领域 / 已保存 / 浏览历史），选了兴趣领域再挑领域；
 * 最后生成推荐阅读列表并回到保存页。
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
  private catalog: WpInterest[] = WpStore.interestCatalog();

  aboutToAppear(): void {
    this.source = WpStore.recSource();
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

  private skip(): void {
    WpStore.markRecOnboardingShown();
    AppStorage.setOrCreate('wpSavedRev', Date.now());
    WpNav.back();
  }

  private next(): void {
    if (this.source === 'interests') {
      this.step = 'interests';
      return;
    }
    this.finish();
  }

  private async finish(): Promise<void> {
    if (this.generating) {
      return;
    }
    this.generating = true;
    await WpStore.setRecSource(this.source);
    if (this.source === 'interests') {
      await WpStore.setInterests(this.picked);
    }
    await WpStore.markRecOnboardingShown();
    const n: number = await WpRecList.generate();
    this.generating = false;
    AppStorage.setOrCreate('wpSavedRev', Date.now());
    if (n > 0) {
      promptAction.showToast({ message: '已生成 ' + n.toString() + ' 篇推荐文章' });
      WpNav.openRecList();
    } else {
      promptAction.showToast({ message: '暂时没能生成推荐，稍后可在「发现」里重试' });
      WpNav.back();
    }
  }

  @Builder
  header() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          if (this.step === 'interests') {
            this.step = 'source';
          } else {
            this.skip();
          }
        }
      })
      Text(this.step === 'source' ? '探索专为您挑选的条目' : '选择兴趣领域')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 12, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  sourceOption(src: string, title: string, sub: string, icon: string, disabled: boolean) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(22)
          .height(22)
          .borderRadius(11)
          .border({
            width: 2,
            color: this.source === src ? $r('app.color.wp_brand') : $r('sys.color.font_tertiary')
          })
        if (this.source === src) {
          Column()
            .width(11)
            .height(11)
            .borderRadius(6)
            .backgroundColor($r('app.color.wp_brand'))
        }
      }
      WpIcon({ iconName: icon, iconSize: 20, iconColor: $r('sys.color.font_primary') })
      Column({ space: 2 }) {
        Text(title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
        Text(sub)
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .lineHeight(18)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding(16)
    .borderRadius(16)
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .border({
      width: 1.5,
      color: this.source === src ? $r('app.color.wp_brand') : $r('sys.color.comp_divider')
    })
    .opacity(disabled ? 0.45 : 1)
    .onClick(() => {
      if (disabled) {
        return;
      }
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
  sourceStep() {
    Column({ space: 12 }) {
      Text('新的!')
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_secondary'))
        .padding({ left: 8, right: 8, top: 3, bottom: 3 })
        .borderRadius(8)
        .backgroundColor($r('sys.color.comp_background_tertiary'))

      Text('为您精心挑选的维基百科条目每周收藏。先选一个推荐依据：')
        .fontSize(14)
        .lineHeight(22)
        .fontColor($r('sys.color.font_secondary'))
        .width('100%')

      this.sourceOption('interests', '兴趣领域', '按你勾选的领域找相关条目，可以接着挑具体领域', 'sun', false)
      this.sourceOption('saved', '已保存的条目', '根据你阅读列表里已经保存的条目推荐', 'bookmark',
        WpStore.totalSaved() === 0)
      this.sourceOption('history', '浏览历史', '根据你最近读过的条目推荐', 'clock',
        WpStore.getHistory().length === 0)

      if (WpStore.totalSaved() === 0 || WpStore.getHistory().length === 0) {
        Text('已保存条目和浏览历史目前为空，对应选项暂不可用。')
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  interestsStep() {
    Column({ space: 14 }) {
      Text('挑几个你感兴趣的领域，推荐列表会围绕它们找条目。')
        .fontSize(14)
        .lineHeight(22)
        .fontColor($r('sys.color.font_secondary'))
        .width('100%')
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
        ForEach(this.catalog, (item: WpInterest) => {
          this.chip(item)
        }, (item: WpInterest) => 'int_' + item.id)
      }
      .width('100%')
      Text(this.picked.length === 0 ? '可以一个都不选，会按当天最多阅读的条目来找。' :
        '已选 ' + this.picked.length.toString() + ' 个领域')
        .fontSize(12)
        .fontColor($r('sys.color.font_secondary'))
        .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    NavDestination() {
      Column() {
        Scroll() {
          Column() {
            Column().width('100%').height(this.topInset + 56 + 12)
            if (this.step === 'source') {
              this.sourceStep()
            } else {
              this.interestsStep()
            }
            Column().height(this.bottomInset + 120)
          }
          .width('100%')
          .padding({ left: 20, right: 20 })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .width('100%')

        Row({ space: 10 }) {
          if (this.step === 'source') {
            Button('不用了，谢谢')
              .height(46)
              .fontSize(14)
              .padding({ left: 14, right: 14 })
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .fontColor($r('sys.color.font_secondary'))
              .onClick(() => {
                this.skip();
              })
          }
          Button(this.step === 'source' ? '下一步' : (this.generating ? '正在生成…' : '生成我的发现列表'))
            .layoutWeight(1)
            .height(46)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .backgroundColor($r('app.color.wp_brand'))
            .fontColor($r('app.color.wp_on_brand'))
            .enabled(!this.generating)
            .onClick(() => {
              if (this.step === 'source') {
                this.next();
              } else {
                this.finish();
              }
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