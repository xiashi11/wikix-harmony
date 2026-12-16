import { WpStore } from '../model/WpStore';
import { WpNav } from '../common/WpNav';
import { WpBackButton } from '../common/WpIcon';
import { wpSurfaceLevel, wpSurfaceMaterial, wpBlurStyle, wpMatLabel, wpMatPresets, wpComputeNote, wpImmersiveSupported, wpStrengthLabel, WpMatPreset, WP_MAT_KEYS, WP_MAT_LABELS } from '../common/WpGlass';
import { WpMotion, WpHaptic } from '../common/WpMotion';

/** 一个材质面：标题、说明、当前档位 */
class MatGroup {
  key: string;
  title: string;
  desc: string;
  level: string;

  constructor(key: string, title: string, desc: string, level: string) {
    this.key = key;
    this.title = title;
    this.desc = desc;
    this.level = level;
  }
}

/**
 * 界面材质（独立二级页）：标题栏 / 底部页签 / 半模态面板 / 对话框 四个面各自可调，
 * 五档厚度全部映射到系统 ImmersiveStyle，不切图、不自绘。
 */
@Component
export struct WpMaterialPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @StorageLink('wpGlassStrength') glassStrength: number = 70;
  @StorageProp('wpMatHeader') matHeader: string = 'auto';
  @StorageProp('wpMatBar') matBar: string = 'auto';
  @StorageProp('wpMatSheet') matSheet: string = 'auto';
  @StorageProp('wpMatDialog') matDialog: string = 'auto';
  @StorageProp('wpDark') dark: boolean = false;
  /** 当前展开的组，空串表示全部收起 */
  @State openKey: string = '';
  /** 示例块是否展开 */
  @State previewOn: boolean = false;
  /** 示例块用的档位，跟随当前展开组 */
  @State previewLevel: string = 'standard';

  private groups(): MatGroup[] {
    return [
      new MatGroup('header', '标题栏', '标志、切换样式、沉浸效果和玻璃厚度', this.matHeader),
      new MatGroup('bar', '底部页签', '首页底部页签的沉浸材质档位，切换后立即生效', this.matBar),
      new MatGroup('sheet', '半模态面板', '条目工具条、目录与操作面板统一使用该材质', this.matSheet),
      new MatGroup('dialog', '对话框与提示', '应用内对话框与提示层的玻璃厚度', this.matDialog)
    ];
  }

  private ownLevel(key: string): string {
    if (key === 'header') {
      return this.matHeader;
    }
    if (key === 'bar') {
      return this.matBar;
    }
    if (key === 'sheet') {
      return this.matSheet;
    }
    if (key === 'dialog') {
      return this.matDialog;
    }
    return 'auto';
  }

  private pick(key: string, level: string): void {
    WpHaptic.tap();
    WpStore.setSurfaceMaterial(key, level);
    this.previewLevel = wpSurfaceLevel(level, this.material);
  }

  /** 一键预设：四个面同时换档 */
  private applyPreset(preset: WpMatPreset): void {
    WpHaptic.tap();
    WpStore.setSurfaceMaterial('header', preset.header);
    WpStore.setSurfaceMaterial('bar', preset.bar);
    WpStore.setSurfaceMaterial('sheet', preset.sheet);
    WpStore.setSurfaceMaterial('dialog', preset.dialog);
    this.previewLevel = preset.bar;
  }

  private toggle(key: string): void {
    this.getUIContext().animateTo({ duration: WpMotion.quick, curve: WpMotion.soft }, () => {
      this.openKey = this.openKey === key ? '' : key;
      this.previewOn = false;
      this.previewLevel = wpSurfaceLevel(this.ownLevel(key), this.material);
    });
  }

  @Builder
  topBar() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Text('界面材质')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .letterSpacing(-0.3)
        .layoutWeight(1)
    }
    .width('100%')
    .height(60 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  /** 设备诊断：沉浸材质是否支持、算力档说明 */
  @Builder
  probeCard() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(wpImmersiveSupported() ? '沉浸光感已启用' : '沉浸光感不可用')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(wpImmersiveSupported() ? $r('app.color.wp_brand') : $r('sys.color.font_secondary'))
        Text(wpImmersiveSupported() ? '系统合成' : '降级为磨砂')
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
      }
      .width('100%')

      Text(wpComputeNote())
        .fontSize(11)
        .lineHeight(16)
        .fontColor($r('sys.color.font_secondary'))

      Row({ space: 6 }) {
        ForEach(['EXQUISITE', 'GENTLE', 'SMOOTH', 'ADAPTIVE'], (name: string) => {
          Text(name)
            .fontSize(9)
            .fontColor($r('sys.color.font_secondary'))
            .padding({ left: 6, right: 6, top: 3, bottom: 3 })
            .borderRadius(6)
            .backgroundColor($r('sys.color.interactive_pressed'))
        }, (name: string) => name)
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .borderRadius(16)
    .backgroundColor($r('sys.color.comp_background_list_card'))
  }

  /** 光感强度：与设置页同一份偏好，这里调完四个面一起变 */
  @Builder
  strengthRow() {
    Column({ space: 8 }) {
      Row() {
        Text('光感强度')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
          .layoutWeight(1)
        Text(wpStrengthLabel(this.glassStrength))
          .fontSize(12)
          .fontColor($r('app.color.wp_brand'))
      }
      .width('100%')

      Row({ space: 10 }) {
        Text('弱')
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
        Slider({
          value: this.glassStrength,
          min: 0,
          max: 100,
          step: 5,
          style: SliderStyle.OutSet
        })
          .layoutWeight(1)
          .trackColor($r('sys.color.comp_background_tertiary'))
          .selectedColor($r('app.color.wp_brand'))
          .blockColor($r('sys.color.comp_background_primary'))
          .onChange((value: number) => {
            WpStore.setGlassStrength(value);
          })
        Text('强')
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 光感预设：精美 / 轻柔 / 流畅 */
  @Builder
  presetRow() {
    Column({ space: 8 }) {
      Text('光感预设')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
      Row({ space: 8 }) {
        ForEach(wpMatPresets(), (preset: WpMatPreset) => {
          Text(preset.title)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_primary'))
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(36)
            .borderRadius(10)
            .backgroundColor($r('sys.color.interactive_pressed'))
            .backgroundBlurStyle(wpBlurStyle(preset.bar))
            .onClick(() => {
              this.applyPreset(preset);
            })
        }, (preset: WpMatPreset) => preset.key)
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  chips(group: MatGroup) {
    Row({ space: 4 }) {
      ForEach(WP_MAT_LABELS, (label: string, index: number) => {
        Text(label)
          .fontSize(12)
          .fontWeight(group.level === WP_MAT_KEYS[index] ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(group.level === WP_MAT_KEYS[index]
            ? $r('app.color.wp_brand')
            : $r('sys.color.font_secondary'))
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
          .height(32)
          .borderRadius(9)
          .backgroundColor(group.level === WP_MAT_KEYS[index]
            ? $r('app.color.wp_brand_soft')
            : Color.Transparent)
          .onClick(() => {
            this.pick(group.key, WP_MAT_KEYS[index]);
          })
      }, (label: string) => group.key + label)
    }
    .width('100%')
    .padding(4)
    .borderRadius(12)
    .backgroundColor($r('sys.color.interactive_pressed'))
  }

  @Builder
  preview(level: string) {
    Column({ space: 8 }) {
      Text('点按展开示例')
        .fontSize(11)
        .fontColor($r('sys.color.font_secondary'))
      // 示例块：系统模糊材质厚度随档位变；支持沉浸光感时叠加系统材质
      Column()
        .width('100%')
        .height(this.previewOn ? 148 : 56)
        .borderRadius(this.previewOn ? 20 : 16)
        .backgroundBlurStyle(wpBlurStyle(level))
        .backgroundColor($r('app.color.wp_tabbar'))
        .animation({ duration: WpMotion.base, curve: WpMotion.spring })
        .onClick(() => {
          this.getUIContext().animateTo({ duration: WpMotion.base, curve: WpMotion.spring }, () => {
            this.previewOn = !this.previewOn;
          });
        })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    NavDestination() {
      List() {
        ListItem() {
          Column({ space: 4 }) {
            Text('修改后立即生效，示例块可点按展开。')
              .fontSize(13)
              .fontColor($r('sys.color.font_secondary'))
            Text('材质由系统合成：折射、边缘高光、阴影都随档位变化，应用不画位图。')
              .fontSize(11)
              .lineHeight(16)
              .fontColor($r('sys.color.font_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .padding({ left: 20, right: 20, top: 8, bottom: 12 })
        }

        ListItem() {
          Column({ space: 12 }) {
            this.probeCard()
            this.strengthRow()
            this.presetRow()
          }
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 12 })
        }

        ForEach(this.groups(), (group: MatGroup) => {
          ListItem() {
            Column({ space: 12 }) {
              Row({ space: 10 }) {
                Column({ space: 3 }) {
                  Text(group.title)
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('sys.color.font_primary'))
                  Text(group.desc)
                    .fontSize(12)
                    .lineHeight(17)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text(this.labelOf(group.level))
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
                Text(this.openKey === group.key ? '⌃' : '›')
                  .fontSize(15)
                  .fontColor($r('sys.color.font_tertiary'))
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.toggle(group.key);
              })

              if (this.openKey === group.key) {
                this.chips(group)
                this.preview(wpSurfaceLevel(group.level, this.material))
              }
            }
            .width('100%')
            .padding(16)
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_list_card'))
          }
          .padding({ left: 16, right: 16, bottom: 10 })
        }, (group: MatGroup) => group.key + group.level)

        ListItem() {
          Text('标题栏、底部页签即时生效；面板与对话框档位作用于应用内浮层，系统级弹窗仍由系统决定。')
            .fontSize(11)
            .lineHeight(16)
            .fontColor($r('sys.color.font_secondary'))
            .padding({ left: 20, right: 20, top: 8, bottom: this.bottomInset + 24 })
        }
      }
      .width('100%')
      .height('100%')
      .padding({ top: 60 + this.topInset })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .divider({ strokeWidth: 0 })
      .backgroundColor($r('sys.color.background_primary'))
    }
    .title(this.topBar(), {
      barStyle: BarStyle.STACK,
      scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR },
      systemMaterial: wpSurfaceMaterial(this.matHeader, this.material)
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

  private labelOf(level: string): string {
    return level === 'auto' ? '跟随' : wpMatLabel(level);
  }
}
