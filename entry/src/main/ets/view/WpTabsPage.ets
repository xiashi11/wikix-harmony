import { WpArticleParam, WpTabEntry } from '../model/WpModels';
import { WpStore } from '../model/WpStore';
import { WpNav } from '../common/WpNav';
import { WpIcon, WpBackButton } from '../common/WpIcon';
import { wpSurfaceMaterial } from '../common/WpGlass';
import { WpApi } from '../model/WpApi';

/**
 * 标签页面板：对应官方右上角那个方框数字。
 * 语义是浏览器标签 —— 打开中的条目各占一格，可关闭、可切换，当前标签蓝描边；
 * 与「活动」页的浏览历史是两套数据（历史永久，标签可关）。
 */
@Component
export struct WpTabsPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @StorageProp('wpMatHeader') matHeader: string = 'auto';
  @State items: WpTabEntry[] = [];
  @State current: string = '';

  aboutToAppear(): void {
    this.reload();
  }

  private reload(): void {
    this.items = WpStore.getTabs();
    this.current = WpStore.activeTabKey();
  }

  /** 切换标签：清栈重开，不叠页面 */
  private open(item: WpTabEntry): void {
    WpNav.switchTab(new WpArticleParam(item.title, item.lang, item.description, item.thumb));
  }

  private close(item: WpTabEntry): void {
    const wasActive: boolean = this.current === WpStore.tabKeyOf(item.lang, item.title);
    WpStore.closeTab(item.lang, item.title).then(() => {
      this.reload();
      // 关掉正在看的标签：像浏览器一样落到下一个标签，没有就留在空面板
      if (wasActive && this.items.length > 0) {
        const next: WpTabEntry = this.items[0];
        WpNav.switchTab(new WpArticleParam(next.title, next.lang, next.description, next.thumb));
      }
    });
  }

  private closeAll(): void {
    this.getUIContext().showAlertDialog({
      title: '关闭全部标签',
      message: '只关闭打开中的标签，浏览记录、收藏和离线内容都不受影响。',
      primaryButton: {
        value: '关闭全部',
        action: () => {
          WpStore.clearTabs().then(() => {
            this.reload();
          });
        }
      },
      secondaryButton: {
        value: '取消',
        action: () => {
        }
      }
    });
  }

  @Builder
  topBar() {
    Row({ space: 10 }) {
      WpBackButton({
        buttonSize: 40,
        onBack: () => {
          WpNav.back();
        }
      })
      Text('＋')
        .fontSize(24)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .width(34)
        .height(34)
        .textAlign(TextAlign.Center)
        .onClick(() => {
          WpNav.requestSearch();
        })

      Blank()

      Text(this.items.length.toString())
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .textAlign(TextAlign.Center)
        .width(28)
        .height(26)
        .borderRadius(7)
        .border({ width: 1.5, color: $r('sys.color.font_primary') })

      // 功能是「关闭全部标签」，所以用垃圾桶；三横线在别处是「更多/选项」，会误读
      WpIcon({ iconName: 'trash', iconSize: 20, iconColor: $r('sys.color.font_secondary') })
        .accessibilityText('关闭全部标签')
        .accessibilityLevel('yes')
        .onClick(() => {
          this.closeAll();
        })
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 12, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  card(item: WpTabEntry) {
    Column({ space: 8 }) {
      Row() {
        Text(WpApi.display(item.title))
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        WpIcon({ iconName: 'close', iconSize: 13, iconColor: $r('sys.color.font_tertiary') })
          .width(24)
          .height(24)
          .accessibilityText('关闭此标签')
          .accessibilityLevel('yes')
          .onClick(() => {
            this.close(item);
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      if (item.description.length > 0) {
        Text(WpApi.display(item.description))
          .fontSize(11)
          .lineHeight(16)
          .fontColor($r('sys.color.font_secondary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      } else {
        Text(WpStore.langName(item.lang))
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
      }

      // 正文预览占位：三条不等长的骨架线，和官方同一形态
      Column({ space: 7 }) {
        Column().width('100%').height(6).borderRadius(3).backgroundColor($r('sys.color.comp_background_tertiary'))
        Column().width('86%').height(6).borderRadius(3).backgroundColor($r('sys.color.comp_background_tertiary'))
        Column().width('62%').height(6).borderRadius(3).backgroundColor($r('sys.color.comp_background_tertiary'))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .margin({ top: 2 })
    }
    .width('100%')
    .height(196)
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .borderRadius(18)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .border({
      width: this.current === WpStore.tabKeyOf(item.lang, item.title) ? 1.5 : 1,
      color: this.current === WpStore.tabKeyOf(item.lang, item.title)
        ? $r('app.color.wp_brand')
        : $r('sys.color.comp_divider')
    })
    .onClick(() => {
      this.open(item);
    })
  }

  build() {
    NavDestination() {
      if (this.items.length === 0) {
        Column({ space: 10 }) {
          Image($r('app.media.wikix_mark')).width(48).height(48).objectFit(ImageFit.Contain)
          Text('现在只开着首页')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_primary'))
          Text('点左上角 ＋ 搜索，打开过的条目会各占一格标签，可随时切回。')
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
            .textAlign(TextAlign.Center)
            .padding({ left: 32, right: 32 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: this.topInset + 56, bottom: this.bottomInset })
      } else {
        Grid() {
          ForEach(this.items, (item: WpTabEntry) => {
            GridItem() {
              this.card(item)
            }
          }, (item: WpTabEntry) => item.lang + item.title)
        }
        .columnsTemplate('1fr 1fr')
        .columnsGap(12)
        .rowsGap(12)
        .padding({ left: 16, right: 16, top: this.topInset + 68, bottom: this.bottomInset + 24 })
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .backgroundColor($r('sys.color.background_primary'))
      }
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
}
