import { WpNav } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpStore } from '../model/WpStore';
import { WpRecList } from '../model/WpRecList';
import { WpRecNotify } from '../common/WpRecNotify';
import { promptAction } from '@kit.ArkUI';
import { WpHaptic } from '../common/WpMotion';

@CustomDialog
struct WpRecFreqDialog {
  controller: CustomDialogController;
  current: string = 'weekly';
  onPick: (freq: string) => void = () => {
  };

  @Builder
  option(freq: string, label: string) {
    Row({ space: 12 }) {
      Radio({ value: freq, group: 'wpRecFreqDialog' })
        .checked(this.current === freq)
        .onChange((isChecked: boolean) => {
          if (isChecked) {
            this.current = freq;
            this.onPick(freq);
            this.controller.close();
          }
        })
      Text(label)
        .fontSize(16)
        .fontColor($r('sys.color.font_primary'))
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.current = freq;
      this.onPick(freq);
      this.controller.close();
    })
  }

  build() {
    Column({ space: 8 }) {
      Text('更新频率')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('sys.color.font_primary'))
        .width('100%')
        .margin({ bottom: 4 })
      this.option('daily', '每天')
      this.option('weekly', '每周')
      this.option('monthly', '每月')
    }
    .width('100%')
    .padding({ left: 22, right: 22, top: 20, bottom: 16 })
  }
}

/**
 * 发现设置页（对应官方 RecommendedReadingListSettingsActivity）：
 * 开关（关闭需确认）、每期条数输入框、更新频率单选弹窗、
 * 「发现是如何生成的」二级来源页、兴趣领域入口、通知开关（关闭需确认）。
 * 退出时若有重置标记则按新设置重算推荐。
 */
@Component
export struct WpRecSettingsPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @State recOn: boolean = true;
  @State countText: string = '5';
  @State freq: string = 'weekly';
  @State source: string = 'interests';
  @State notifyOn: boolean = false;
  @State interestCount: number = 0;
  @State generating: boolean = false;
  private leaving: boolean = false;
  private navigatingChild: boolean = false;
  private freqDialog: CustomDialogController | null = null;

  aboutToAppear(): void {
    this.loadState();
  }

  private loadState(): void {
    this.recOn = WpStore.recEnabled();
    this.countText = WpStore.recCount().toString();
    this.freq = WpStore.recFrequency();
    this.source = WpStore.recSource();
    this.notifyOn = WpStore.recNotify();
    this.interestCount = WpStore.interests().length;
  }

  private openFreqDialog(): void {
    if (!this.recOn) {
      return;
    }
    this.freqDialog = new CustomDialogController({
      builder: WpRecFreqDialog({
        current: this.freq,
        onPick: (f: string) => {
          this.pickFreq(f);
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: false,
      width: '84%'
    });
    this.freqDialog.open();
  }

  private async pickFreq(f: string): Promise<void> {
    if (f === this.freq) {
      return;
    }
    this.freq = f;
    WpHaptic.tap();
    await WpStore.setRecFrequency(f);
    if (this.notifyOn) {
      const ok: boolean = await WpRecNotify.enable(f);
      if (!ok) {
        await WpStore.setRecNotify(false);
        this.notifyOn = false;
        promptAction.showToast({ message: '更新提醒排程失败，已关闭通知开关' });
      }
    }
  }

  private confirmTurnOff(): void {
    this.getUIContext().showAlertDialog({
      title: '关闭发现？',
      message: '如果关闭发现，你将不再收到维基百科的' + WpRecList.frequencyLabel(this.freq) + '阅读推荐。',
      primaryButton: {
        value: '不用了',
        action: () => {
          this.recOn = true;
        }
      },
      secondaryButton: {
        value: '关闭',
        action: () => {
          this.turnOff();
        }
      }
    });
  }

  private async turnOff(): Promise<void> {
    WpHaptic.tap();
    await WpRecNotify.disable();
    await WpStore.setRecEnabled(false);
    await WpStore.setRecNotify(false);
    this.recOn = false;
    this.notifyOn = false;
    promptAction.showToast({ message: '发现已关闭，之后可随时在设置中重新开启。' });
  }

  private async turnOn(): Promise<void> {
    WpHaptic.tap();
    await WpStore.setRecEnabled(true);
    this.recOn = true;
  }

  private onToggleChange(isOn: boolean): void {
    if (isOn === this.recOn) {
      return;
    }
    if (!isOn) {
      // 先让 Toggle 落在关闭态；取消确认时再拨回开启
      this.recOn = false;
      this.confirmTurnOff();
    } else {
      this.turnOn();
    }
  }

  private onCountChange(value: string): void {
    const digits: string = value.replace(/[^0-9]/g, '');
    if (digits.length === 0) {
      this.countText = '';
      WpStore.setRecCount(1);
      return;
    }
    let n: number = parseInt(digits, 10);
    if (isNaN(n) || n < 1) {
      n = 1;
    }
    if (n > 20) {
      n = 20;
    }
    this.countText = n.toString();
    WpStore.setRecCount(n);
  }

  private confirmNotifyOff(): void {
    this.getUIContext().showAlertDialog({
      title: '关闭通知？',
      message: '如果关闭通知，你将不再收到发现更新时的提醒。',
      primaryButton: {
        value: '不用了',
        action: () => {
          this.notifyOn = true;
        }
      },
      secondaryButton: {
        value: '关闭通知',
        action: () => {
          this.doNotifyOff();
        }
      }
    });
  }

  private async enableNotify(): Promise<void> {
    this.notifyOn = true;
    WpHaptic.tap();
    const ok: boolean = await WpRecNotify.enable(this.freq);
    if (!ok) {
      this.notifyOn = false;
      promptAction.showToast({ message: '系统未授权提醒，请检查通知权限' });
      return;
    }
    await WpStore.setRecNotify(true);
    promptAction.showToast({ message: '已开启发现更新提醒' });
  }

  private async doNotifyOff(): Promise<void> {
    WpHaptic.tap();
    await WpRecNotify.disable();
    await WpStore.setRecNotify(false);
    this.notifyOn = false;
    promptAction.showToast({ message: '已关闭发现通知' });
  }

  private onNotifyChange(isOn: boolean): void {
    if (isOn === this.notifyOn) {
      return;
    }
    if (!isOn) {
      this.notifyOn = false;
      this.confirmNotifyOff();
    } else {
      this.enableNotify();
    }
  }

  private openSource(): void {
    if (!this.recOn) {
      return;
    }
    this.navigatingChild = true;
    WpNav.openRecSource();
  }

  private openInterests(): void {
    if (!this.recOn) {
      return;
    }
    this.navigatingChild = true;
    WpNav.openRecInterests();
  }

  private needRegenerate(): boolean {
    return this.recOn && WpStore.recResetPending() && WpRecList.readyToGenerate();
  }

  private async goBack(): Promise<void> {
    if (this.leaving) {
      return;
    }
    this.leaving = true;
    if (this.needRegenerate()) {
      this.generating = true;
      await WpRecList.generate(true);
      this.generating = false;
    }
    WpNav.back();
  }

  @Builder
  header() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          if (!this.generating) {
            this.goBack();
          }
        }
      })
      Text('发现设置')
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
  navRow(icon: string, title: string, sub: string, trailing: string, onTap: () => void) {
    Row({ space: 12 }) {
      WpIcon({ iconName: icon, iconSize: 21, iconColor: $r('sys.color.font_primary') })
      Column({ space: 2 }) {
        Text(title)
          .fontSize(15)
          .fontColor($r('sys.color.font_primary'))
        if (sub.length > 0) {
          Text(sub)
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
            .lineHeight(17)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (trailing.length > 0) {
        Text(trailing)
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
      }
      WpIcon({ iconName: 'chevronRight', iconSize: 17, iconColor: $r('sys.color.font_secondary') })
    }
    .width('100%')
    .padding({ left: 16, right: 14, top: 14, bottom: 14 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      onTap();
    })
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.TopStart }) {
        Scroll() {
          Column() {
            Column().width('100%').height(this.topInset + 56 + 12)
            // 发现阅读列表开关
            Column() {
              Row({ space: 12 }) {
                WpIcon({ iconName: 'shuffle', iconSize: 21, iconColor: $r('sys.color.font_primary') })
                Text('发现阅读列表')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('sys.color.font_primary'))
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.recOn })
                  .selectedColor($r('app.color.wp_brand'))
                  .onChange((isOn: boolean) => {
                    this.onToggleChange(isOn);
                  })
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 14, bottom: 14 })
              .alignItems(VerticalAlign.Center)

              if (!this.recOn) {
                Text('发现已关闭，维基百科将不再为你推荐阅读条目。')
                  .fontSize(13)
                  .lineHeight(20)
                  .fontColor($r('sys.color.font_secondary'))
                  .padding({ left: 16, right: 16, bottom: 16 })
                  .width('100%')
              } else {
                Divider().color($r('sys.color.comp_divider')).margin({ left: 16, right: 16 })
                Row({ space: 8 }) {
                  WpIcon({ iconName: 'list', iconSize: 21, iconColor: $r('sys.color.font_primary') })
                  Text('每期文章数')
                    .fontSize(15)
                    .fontColor($r('sys.color.font_primary'))
                    .layoutWeight(1)
                  TextInput({ text: this.countText, placeholder: '5' })
                    .width(56)
                    .height(38)
                    .fontSize(16)
                    .textAlign(TextAlign.Center)
                    .type(InputType.Number)
                    .maxLength(2)
                    .backgroundColor($r('sys.color.comp_background_tertiary'))
                    .borderRadius(10)
                    .onChange((value: string) => {
                      this.onCountChange(value);
                    })
                    .onBlur(() => {
                      if (this.countText.length === 0) {
                        this.countText = WpStore.recCount().toString();
                      }
                    })
                  Text('篇')
                    .fontSize(14)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 14, bottom: 14 })
                .alignItems(VerticalAlign.Center)

                Divider().color($r('sys.color.comp_divider')).margin({ left: 16, right: 16 })
                this.navRow('refresh', '更新频率', '', WpRecList.frequencyLabel(this.freq), () => {
                  this.openFreqDialog();
                })

                Divider().color($r('sys.color.comp_divider')).margin({ left: 16, right: 16 })
                this.navRow('globe', '发现是如何生成的', WpRecList.sourceSubtitle(this.source), '', () => {
                  this.openSource();
                })

                if (this.source === 'interests') {
                  Divider().color($r('sys.color.comp_divider')).margin({ left: 16, right: 16 })
                  this.navRow('sun', '兴趣领域', '', this.interestCount.toString() + ' 个', () => {
                    this.openInterests();
                  })
                }
              }
            }
            .width('100%')
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .margin({ top: 8 })
            .clip(true)

            if (this.recOn) {
              Text('通知')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
                .padding({ left: 4, top: 20, bottom: 8 })
              Row({ space: 12 }) {
                WpIcon({ iconName: 'bell', iconSize: 21, iconColor: $r('sys.color.font_primary') })
                Column({ space: 2 }) {
                  Text('更新提醒')
                    .fontSize(15)
                    .fontColor($r('sys.color.font_primary'))
                  Text(this.notifyOn
                    ? '当发现更新时，维基百科会向你发送通知。'
                    : '发现更新通知已关闭。更新时你不会收到通知。')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                    .lineHeight(17)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.notifyOn })
                  .selectedColor($r('app.color.wp_brand'))
                  .onChange((isOn: boolean) => {
                    this.onNotifyChange(isOn);
                  })
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 14, bottom: 14 })
              .borderRadius(18)
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .alignItems(VerticalAlign.Center)
            }
            Column().height(this.bottomInset + 40)
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
        }
        .width('100%')
        .height('100%')
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)

        if (this.generating) {
          Column() {
            Column({ space: 12 }) {
              LoadingProgress()
                .width(34)
                .height(34)
                .color($r('app.color.wp_brand'))
              Text('正在按新设置更新发现…')
                .fontSize(13)
                .fontColor($r('sys.color.font_secondary'))
            }
            .padding({ left: 24, right: 24, top: 20, bottom: 20 })
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .shadow({ radius: 16, color: '#22000000', offsetY: 4 })
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .hitTestBehavior(HitTestMode.None)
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
      this.navigatingChild = false;
      this.loadState();
    })
    .onHidden(() => {
      AppStorage.setOrCreate('wpDetailOpen', false);
      if (!this.navigatingChild && this.needRegenerate() && !WpRecList.isGenerating()) {
        WpRecList.generate(true);
      }
    })
    .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
    .backgroundColor($r('sys.color.background_primary'))
  }
}