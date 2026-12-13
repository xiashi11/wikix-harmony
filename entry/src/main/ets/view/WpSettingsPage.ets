import { WpStore } from '../model/WpStore';
import { WpApi } from '../model/WpApi';
import { WpNav } from '../common/WpNav';
import { WpReminder } from '../common/WpReminder';
import { WpHaptic } from '../common/WpMotion';
import { WpBackButton } from '../common/WpIcon';
import { common } from '@kit.AbilityKit';
import { uiMaterial } from '@kit.ArkUI';
import { wpImmersiveMaterial } from '../common/WpGlass';

@CustomDialog
struct WpEndpointDialog {
  controller: CustomDialogController;
  initialBase: string = '';
  onConfirm: (base: string) => void = () => {
  };
  @State inputBase: string = '';

  aboutToAppear(): void {
    this.inputBase = this.initialBase;
  }

  build() {
    Column({ space: 14 }) {
      Text('自定义服务端点')
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.wp_text'))
      Text('留空则直连官方 wikipedia.org；企业镜像或受限网络下可填入镜像地址。')
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.wp_text_tertiary'))
      TextInput({ placeholder: 'https://zh.wikipedia.org', text: this.inputBase })
        .height(44)
        .fontSize(14)
        .borderRadius(12)
        .backgroundColor($r('app.color.wp_card_press'))
        .onChange((value: string) => {
          this.inputBase = value;
        })
      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .backgroundColor($r('app.color.wp_chip_bg'))
          .fontColor($r('app.color.wp_text_secondary'))
          .onClick(() => {
            this.controller.close();
          })
        Button('保存')
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .backgroundColor($r('app.color.wp_brand'))
          .fontColor(Color.White)
          .onClick(() => {
            this.onConfirm(this.inputBase);
            this.controller.close();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 22, right: 22, top: 22, bottom: 18 })
    .backgroundColor($r('app.color.wp_surface'))
    .borderRadius(20)
  }
}

@Component
export struct WpSettingsPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageLink('wpTheme') theme: string = 'system';
  @StorageLink('wpReaderTheme') readerTheme: string = 'auto';
  @StorageLink('wpFontScale') fontScale: number = 1.0;
  @StorageLink('wpShowImages') showImages: boolean = true;
  @StorageLink('wpMotionPreset') motionPreset: string = 'standard';
  @StorageLink('wpHaptic') haptic: string = 'standard';
  @StorageLink('wpMaterial') material: string = 'standard';
  @StorageLink('wpHistoryRev') historyRev: number = 0;
  @StorageLink('wpSavedRev') savedRev: number = 0;
  @State endpointLabel: string = WpStore.apiBase.length > 0 ? WpStore.apiBase : '官方站点';
  @State dailyReminder: boolean = false;

  private applyReminder(isOn: boolean): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (isOn) {
      WpReminder.enable(ctx).then((ok: boolean) => {
        this.getUIContext().getPromptAction().showToast({
          message: ok ? '已开启每日 09:00 提醒' : '系统未授权提醒，请检查通知权限'
        });
        if (!ok) {
          this.dailyReminder = false;
        }
      });
    } else {
      WpReminder.disable();
      this.getUIContext().getPromptAction().showToast({ message: '已关闭每日提醒' });
    }
  }
  private endpointDialog: CustomDialogController = new CustomDialogController({
    builder: WpEndpointDialog({
      initialBase: WpStore.apiBase,
      onConfirm: (base: string) => {
        WpStore.setApiBase(base).then(() => {
          WpApi.overrideBase = WpStore.apiBase;
          this.endpointLabel = WpStore.apiBase.length > 0 ? WpStore.apiBase : '官方站点';
          this.getUIContext().getPromptAction().showToast({ message: '服务端点已更新' });
        });
      }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    width: '86%'
  });

  @Builder
  topBar(title: string) {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Text(title)
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.wp_text'))
        .letterSpacing(-0.3)
        .layoutWeight(1)
    }
    .width('100%')
    .height(60 + this.topInset)
    .padding({ top: this.topInset })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  themeOption(mode: string, label: string) {
    Text(label)
      .fontSize(14)
      .fontWeight(this.theme === mode ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.theme === mode ? $r('app.color.wp_brand') : $r('app.color.wp_text_secondary'))
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(38)
      .borderRadius(10)
      .backgroundColor(this.theme === mode ? $r('app.color.wp_selected') : Color.Transparent)
      .onClick(() => {
        WpStore.setTheme(mode);
      })
  }

  /** 色卡上的 Aa 要用该主题自己的前景色，不能用界面令牌：深色主题下深字压深底会直接隐形 */
  private swatchInk(mode: string): string {
    if (mode === 'dark') {
      return '#E6EAF0';
    }
    if (mode === 'black') {
      return '#E8E8E8';
    }
    return '#202122';
  }

  @Builder
  readerThemeChip(mode: string, label: string, swatch: string) {
    Column({ space: 6 }) {
      Text('Aa')
        .fontSize(15)
        .fontColor(this.swatchInk(mode))
        .width('100%')
        .height(38)
        .textAlign(TextAlign.Center)
        .borderRadius(10)
        .backgroundColor(swatch)
        .border({
          width: mode === this.readerTheme ? 2 : 1,
          color: mode === this.readerTheme ? $r('app.color.wp_brand') : $r('app.color.wp_divider')
        })
      Text(label)
        .fontSize(11)
        .fontColor(mode === this.readerTheme ? $r('app.color.wp_brand') : $r('app.color.wp_text_secondary'))
    }
    .layoutWeight(1)
    .onClick(() => {
      WpStore.setReaderTheme(mode);
    })
  }

  private isActive(group: string, value: string): boolean {
    if (group === 'motion') {
      return this.motionPreset === value;
    }
    if (group === 'haptic') {
      return this.haptic === value;
    }
    return this.material === value;
  }

  @Builder
  prefChip(group: string, value: string, label: string) {
    Text(label)
      .fontSize(13)
      .fontWeight(this.isActive(group, value) ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.isActive(group, value) ? $r('app.color.wp_brand') : $r('app.color.wp_text_secondary'))
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(34)
      .borderRadius(9)
      .backgroundColor(this.isActive(group, value) ? $r('app.color.wp_selected') : Color.Transparent)
      .onClick(() => {
        if (group === 'motion') {
          WpStore.setMotionPreset(value);
        } else if (group === 'haptic') {
          WpStore.setHaptic(value);
        } else {
          WpStore.setMaterial(value);
        }
        WpHaptic.tap();
      })
  }

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.wp_text_tertiary'))
      .width('100%')
      .padding({ top: 20, bottom: 8 })
  }

  build() {
    NavDestination() {
      Column() {
        Scroll() {
          Column() {
            Column().width('100%').height(60 + this.topInset)
            this.sectionTitle('主题')
            Row() {
              this.themeOption('system', '跟随系统')
              this.themeOption('light', '浅色')
              this.themeOption('dark', '深色')
            }
            .width('100%')
            .padding(4)
            .borderRadius(12)
            .backgroundColor($r('app.color.wp_card_press'))

            this.sectionTitle('阅读主题')
            Row({ space: 8 }) {
              this.readerThemeChip('auto', '跟随系统', '#F2F3F5')
              this.readerThemeChip('light', '浅色', '#FFFFFF')
              this.readerThemeChip('sepia', '棕褐', '#F8F1E0')
              this.readerThemeChip('dark', '深色', '#101418')
              this.readerThemeChip('black', '纯黑', '#000000')
            }
            .width('100%')
            Text('仅作用于条目阅读界面，界面其余部分仍跟随系统深浅色')
              .fontSize(11)
              .fontColor($r('app.color.wp_text_tertiary'))
              .width('100%')
              .padding({ top: 8 })

            this.sectionTitle('文字大小')
            Column({ space: 12 }) {
              Text('维基百科，自由的百科全书。任何人若能访问互联网，都可以编辑其中的条目。')
                .fontSize(15 * this.fontScale)
                .lineHeight(15 * this.fontScale * 1.78)
                .fontColor($r('app.color.wp_text_secondary'))
                .width('100%')
              Row({ space: 10 }) {
                Text('A')
                  .fontSize(12)
                  .fontColor($r('app.color.wp_text_tertiary'))
                Slider({
                  value: this.fontScale,
                  min: 0.85,
                  max: 1.5,
                  step: 0.05,
                  style: SliderStyle.OutSet
                })
                  .layoutWeight(1)
                  .trackColor($r('app.color.wp_chip_bg'))
                  .selectedColor($r('app.color.wp_brand'))
                  .blockColor($r('app.color.wp_surface'))
                  .onChange((value: number) => {
                    WpStore.setFontScale(Math.round(value * 100) / 100);
                  })
                Text('A')
                  .fontSize(19)
                  .fontColor($r('app.color.wp_text_tertiary'))
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .padding(16)
            .borderRadius(18)
            .backgroundColor($r('app.color.wp_card'))

            this.sectionTitle('动效与材质')
            Column({ space: 12 }) {
              Row() {
                this.prefChip('motion', 'lite', '轻快')
                this.prefChip('motion', 'standard', '标准')
                this.prefChip('motion', 'soft', '柔弹')
                this.prefChip('motion', 'low', '低动态')
              }
              .width('100%')
              .padding(4)
              .borderRadius(12)
              .backgroundColor($r('app.color.wp_card_press'))

              Text('动效：轻快 175ms / 标准 300ms / 柔弹 400ms，低动态关闭位移与弹性')
                .fontSize(11)
                .fontColor($r('app.color.wp_text_tertiary'))
                .width('100%')

              Row() {
                this.prefChip('haptic', 'off', '关闭')
                this.prefChip('haptic', 'light', '轻')
                this.prefChip('haptic', 'standard', '标准')
                this.prefChip('haptic', 'strong', '强')
              }
              .width('100%')
              .padding(4)
              .borderRadius(12)
              .backgroundColor($r('app.color.wp_card_press'))

              Text('触感：切换标签、保存、开关时的震动强度')
                .fontSize(11)
                .fontColor($r('app.color.wp_text_tertiary'))
                .width('100%')

              Row() {
                this.prefChip('material', 'thin', '轻薄')
                this.prefChip('material', 'standard', '标准')
                this.prefChip('material', 'thick', '厚重')
              }
              .width('100%')
              .padding(4)
              .borderRadius(12)
              .backgroundColor($r('app.color.wp_card_press'))

              Text('界面材质：底栏、条目工具条、顶栏统一换档，层次与描边不变')
                .fontSize(11)
                .fontColor($r('app.color.wp_text_tertiary'))
                .width('100%')
            }
            .width('100%')
            .padding(14)
            .borderRadius(18)
            .backgroundColor($r('app.color.wp_card'))

            this.sectionTitle('阅读')
            Column() {
              Row() {
                Column({ space: 3 }) {
                  Text('显示图片')
                    .fontSize(16)
                    .fontColor($r('app.color.wp_text'))
                  Text('关闭后条目正文只保留文字，节省流量')
                    .fontSize(12)
                    .fontColor($r('app.color.wp_text_tertiary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.showImages })
                  .selectedColor($r('app.color.wp_brand'))
                  .onChange((isOn: boolean) => {
                    WpStore.setShowImages(isOn);
                  })
              }
              .width('100%')
              .padding(16)
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .borderRadius(18)
            .backgroundColor($r('app.color.wp_card'))

            this.sectionTitle('通知')
            Column() {
              Row() {
                Column({ space: 3 }) {
                  Text('每日探索提醒')
                    .fontSize(16)
                    .fontColor($r('app.color.wp_text'))
                  Text('每天 09:00 提醒你查看当日精选与历史上的今天')
                    .fontSize(12)
                    .fontColor($r('app.color.wp_text_tertiary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.dailyReminder })
                  .selectedColor($r('app.color.wp_brand'))
                  .onChange((isOn: boolean) => {
                    this.dailyReminder = isOn;
                    this.applyReminder(isOn);
                  })
              }
              .width('100%')
              .padding(16)
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .borderRadius(18)
            .backgroundColor($r('app.color.wp_card'))

            this.sectionTitle('高级')
            Column() {
              Row() {
                Column({ space: 3 }) {
                  Text('服务端点')
                    .fontSize(16)
                    .fontColor($r('app.color.wp_text'))
                  Text('默认直连官方 wikipedia.org，可切换为镜像或代理地址')
                    .fontSize(12)
                    .fontColor($r('app.color.wp_text_tertiary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Text(this.endpointLabel)
                  .fontSize(12)
                  .fontColor($r('app.color.wp_brand'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: 130 })
                  .onClick(() => {
                    this.endpointDialog.open();
                  })
              }
              .width('100%')
              .padding(16)
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .borderRadius(18)
            .backgroundColor($r('app.color.wp_card'))

            this.sectionTitle('数据')
            Column() {
              Row() {
                Text('浏览历史')
                  .fontSize(16)
                  .fontColor($r('app.color.wp_text'))
                  .layoutWeight(1)
                Text(WpStore.getHistory().length.toString() + ' 条 · 清除')
                  .fontSize(13)
                  .fontColor($r('app.color.wp_brand'))
                  .onClick(() => {
                    WpStore.clearHistory();
                  })
              }
              .width('100%')
              .padding(16)

              Divider().color($r('app.color.wp_divider')).margin({ left: 16 })

              Row() {
                Text('离线正文')
                  .fontSize(16)
                  .fontColor($r('app.color.wp_text'))
                  .layoutWeight(1)
                Text(WpStore.offlineCount().toString() + ' 篇 · 清除')
                  .fontSize(13)
                  .fontColor($r('app.color.wp_brand'))
                  .onClick(() => {
                    WpStore.clearOffline();
                  })
              }
              .width('100%')
              .padding(16)
            }
            .width('100%')
            .borderRadius(18)
            .backgroundColor($r('app.color.wp_card'))
            .clip(true)

            Text('设置会实时生效，并保存在本机。')
              .fontSize(11)
              .fontColor($r('app.color.wp_text_tertiary'))
              .width('100%')
              .textAlign(TextAlign.Center)
              .margin({ top: 24, bottom: this.bottomInset + 32 })
          }
          .width('100%')
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .clip(true)
        .edgeEffect(EdgeEffect.Spring)
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16 })
      .backgroundColor($r('app.color.wp_bg'))
    }
    .title(this.topBar('外观与文字'), {
      barStyle: BarStyle.STACK,
      scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR },
      systemMaterial: wpImmersiveMaterial(this.material)
    })
    .hideBackButton(true)
    .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
    .backgroundColor($r('app.color.wp_bg'))
  }
}

