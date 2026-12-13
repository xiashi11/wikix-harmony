import { WpStore } from '../model/WpStore';
import { WpLanguage } from '../model/WpModels';
import { WpNav } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { uiMaterial } from '@kit.ArkUI';
import { wpImmersiveMaterial } from '../common/WpGlass';

@Component
export struct WpLanguagePage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @StorageLink('wpLang') lang: string = 'zh';
  @State keyword: string = '';
  @State filtered: WpLanguage[] = [];

  aboutToAppear(): void {
    this.filtered = WpStore.languages();
  }

  private applyFilter(value: string): void {
    this.keyword = value;
    const all: WpLanguage[] = WpStore.languages();
    if (value.trim().length === 0) {
      this.filtered = all;
      return;
    }
    const lower: string = value.trim().toLowerCase();
    const matched: WpLanguage[] = [];
    for (let i = 0; i < all.length; i++) {
      if (all[i].autonym.toLowerCase().includes(lower) || all[i].code.toLowerCase().includes(lower) ||
        all[i].name.toLowerCase().includes(lower)) {
        matched.push(all[i]);
      }
    }
    this.filtered = matched;
  }

  /** 系统标题栏内容（STACK 模式，材质由系统合成） */
  @Builder
  topBar() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Text('内容语言')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .letterSpacing(-0.3)
        .fontColor($r('app.color.wp_text'))
        .layoutWeight(1)
    }
    .width('100%')
    .height(60 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    NavDestination() {
      List() {
        // 让位：首项高度 = 标题栏高度，滚动后内容由系统标题栏盖住
        ListItem() {
          Column().width('100%').height(60 + this.topInset)
        }

        ListItem() {
          Row({ space: 8 }) {
            WpIcon({ iconName: 'search', iconSize: 17, iconColor: $r('app.color.wp_text_tertiary') })
            TextInput({ placeholder: '搜索语言', text: this.keyword })
              .layoutWeight(1)
              .height(40)
              .padding(0)
              .backgroundColor(Color.Transparent)
              .fontSize(14)
              .fontColor($r('app.color.wp_text'))
              .placeholderColor($r('app.color.wp_text_tertiary'))
              .onChange((value: string) => {
                this.applyFilter(value);
              })
          }
          .width('100%')
          .height(44)
          .padding({ left: 14, right: 14 })
          .borderRadius(22)
          .backgroundColor($r('app.color.wp_chip_bg'))
          .margin({ left: 16, right: 16, bottom: 8 })
        }

        ForEach(this.filtered, (item: WpLanguage) => {
          ListItem() {
            Row({ space: 12 }) {
              Text(item.autonym)
                .fontSize(16)
                .fontColor($r('app.color.wp_text'))
                .layoutWeight(1)
              Text(item.code)
                .fontSize(12)
                .fontColor($r('app.color.wp_text_tertiary'))
              if (item.code === this.lang) {
                Text('✓')
                  .fontSize(16)
                  .fontColor($r('app.color.wp_brand'))
              }
            }
            .width('100%')
            .height(52)
            .padding({ left: 16, right: 16 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              WpStore.setLang(item.code).then(() => {
                this.lang = item.code;
                WpNav.back();
              });
            })
          }
        }, (item: WpLanguage) => 'lang_' + item.code)
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .divider({ strokeWidth: 1, color: $r('app.color.wp_divider') })
      .contentEndOffset(this.bottomInset + 24)
      .backgroundColor($r('app.color.wp_bg'))
    }
    .title(this.topBar(), {
      barStyle: BarStyle.STACK,
      scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR },
      systemMaterial: wpImmersiveMaterial(this.material)
    })
    .hideBackButton(true)
    .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
    .backgroundColor($r('app.color.wp_bg'))
  }
}
