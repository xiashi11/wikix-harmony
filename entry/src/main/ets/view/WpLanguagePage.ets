import { WpStore } from '../model/WpStore';
import { WpLanguage } from '../model/WpModels';
import { WpNav } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { uiMaterial } from '@kit.ArkUI';
import { wpImmersiveMaterial } from '../common/WpGlass';

class WpLangRow {
  code: string = '';
  label: string = '';
  /** 空串表示该语言没有变体；中文为 zh-cn / zh-tw */
  variant: string = '';
}

@Component
export struct WpLanguagePage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @StorageLink('wpLang') lang: string = 'zh';
  @StorageProp('wpVariant') currentVariant: string = 'zh-cn';
  @State keyword: string = '';
  @State rows: WpLangRow[] = [];

  aboutToAppear(): void {
    this.rows = this.buildRows('');
  }

  private applyFilter(value: string): void {
    this.keyword = value;
    this.rows = this.buildRows(value);
  }

  /** 中文拆成简体 / 繁體两行，其余语言原样一行 */
  private buildRows(value: string): WpLangRow[] {
    const all: WpLanguage[] = WpStore.languages();
    const lower: string = value.trim().toLowerCase();
    const out: WpLangRow[] = [];
    for (let i = 0; i < all.length; i++) {
      const item: WpLanguage = all[i];
      if (lower.length > 0 && !(item.autonym.toLowerCase().includes(lower) ||
        item.code.toLowerCase().includes(lower) || item.name.toLowerCase().includes(lower))) {
        continue;
      }
      if (item.code === 'zh') {
        const cn: WpLangRow = new WpLangRow();
        cn.code = 'zh';
        cn.label = '中文（简体）';
        cn.variant = 'zh-cn';
        const tw: WpLangRow = new WpLangRow();
        tw.code = 'zh';
        tw.label = '中文（繁體）';
        tw.variant = 'zh-tw';
        out.push(cn);
        out.push(tw);
      } else {
        const row: WpLangRow = new WpLangRow();
        row.code = item.code;
        row.label = item.autonym;
        row.variant = '';
        out.push(row);
      }
    }
    return out;
  }

  private isActive(row: WpLangRow): boolean {
    if (row.code !== this.lang) {
      return false;
    }
    if (row.variant.length === 0) {
      return true;
    }
    return row.variant === this.currentVariant;
  }

  private pick(row: WpLangRow): void {
    if (row.variant.length > 0) {
      WpStore.setLang(row.code).then(() => {
        WpStore.setVariant(row.variant).then(() => {
          this.lang = row.code;
          WpNav.back();
        });
      });
      return;
    }
    WpStore.setLang(row.code).then(() => {
      this.lang = row.code;
      WpNav.back();
    });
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
        .fontColor($r('sys.color.font_primary'))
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
            WpIcon({ iconName: 'search', iconSize: 17, iconColor: $r('sys.color.font_tertiary') })
            TextInput({ placeholder: '搜索语言', text: this.keyword })
              .layoutWeight(1)
              .height(40)
              .padding(0)
              .backgroundColor(Color.Transparent)
              .fontSize(14)
              .fontColor($r('sys.color.font_primary'))
              .placeholderColor($r('sys.color.font_tertiary'))
              .onChange((value: string) => {
                this.applyFilter(value);
              })
          }
          .width('100%')
          .height(44)
          .padding({ left: 14, right: 14 })
          .borderRadius(22)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .margin({ left: 16, right: 16, bottom: 8 })
        }

        ForEach(this.rows, (item: WpLangRow) => {
          ListItem() {
            Row({ space: 12 }) {
              Text(item.label)
                .fontSize(16)
                .fontColor($r('sys.color.font_primary'))
                .layoutWeight(1)
              Text(item.variant.length > 0 ? item.variant : item.code)
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
              if (this.isActive(item)) {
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
              this.pick(item);
            })
          }
        }, (item: WpLangRow) => 'lang_' + item.code + '_' + item.variant)
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .divider({ strokeWidth: 1, color: $r('sys.color.comp_divider') })
      .contentEndOffset(this.bottomInset + 24)
      .backgroundColor($r('sys.color.background_primary'))
    }
    .title(this.topBar(), {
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
