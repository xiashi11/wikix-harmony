import { WpNav } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpStore } from '../model/WpStore';
import { WpRecList } from '../model/WpRecList';
import { promptAction } from '@kit.ArkUI';
import { WpHaptic } from '../common/WpMotion';

/**
 * 发现设置里的「发现是如何生成的」来源页（对应官方 RecommendedReadingListSourceFragment fromSettings=true）：
 * 只展示当前有数据的来源；切换来源前弹确认框；返回时持久化并标记待重算。
 */
@Component
export struct WpRecSourcePage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @State source: string = 'interests';
  private original: string = 'interests';
  private lang: string = 'zh';

  aboutToAppear(): void {
    this.lang = WpStore.lang;
    this.original = WpStore.recSource();
    this.source = this.original;
  }

  private showSaved(): boolean {
    return this.source === 'saved' || WpRecList.hasSourceData(this.lang, 'saved');
  }

  private showHistory(): boolean {
    return this.source === 'history' || WpRecList.hasSourceData(this.lang, 'history');
  }

  private confirmChange(src: string): void {
    if (src === this.source) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: '调整发现生成方式？',
      message: '如果调整发现的生成方式，当前推荐将被替换。',
      primaryButton: {
        value: '不用了',
        action: () => {
        }
      },
      secondaryButton: {
        value: '调整',
        action: () => {
          this.applyChange(src);
        }
      }
    });
  }

  private async applyChange(src: string): Promise<void> {
    this.source = src;
    WpHaptic.tap();
    await WpStore.setRecSource(src);
    if (src === 'interests') {
      // 官方：切到兴趣领域后直接进入兴趣选择页；返回时保存并重算
      WpNav.openRecInterests();
    } else {
      promptAction.showToast({ message: '你的推荐现在基于' + this.sourceSubtitleSuffix(src) });
    }
  }

  private sourceSubtitleSuffix(src: string): string {
    if (src === 'saved') {
      return '你保存的条目';
    }
    if (src === 'history') {
      return '你的阅读历史';
    }
    return '你的兴趣领域';
  }

  @Builder
  header() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Text('发现是如何生成的')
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
      this.confirmChange(src);
    })
  }

  build() {
    NavDestination() {
      Column() {
        Scroll() {
          Column({ space: 16 }) {
            Column().width('100%').height(this.topInset + 56 + 12)
            this.sourceCard('interests', 'shuffle', '让我根据兴趣选择')
            if (this.showSaved()) {
              this.sourceCard('saved', 'bookmark', '根据我保存的条目为我选择')
            }
            if (this.showHistory()) {
              this.sourceCard('history', 'clock', '根据我的阅读历史为我选择')
            }
            Column().height(this.bottomInset + 40)
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
        }
        .layoutWeight(1)
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .width('100%')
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