import { WpNav } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpAuth } from '../common/WpAuth';
import { WpWiki, WpWatchItem, WpWatchResult } from '../model/WpWiki';
import { WpArticleParam } from '../model/WpModels';
import { WpHaptic } from '../common/WpMotion';
import { WpApi } from '../model/WpApi';

/** 监视列表（A4）：登录后可见，滑动行可以取消监视，点行进条目 */
@Component
export struct WpWatchlistPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @StorageProp('wpLang') lang: string = 'zh';
  @State items: WpWatchItem[] = [];
  @State loading: boolean = false;
  @State failed: string = '';
  @State signedIn: boolean = false;

  aboutToAppear(): void {
    WpAuth.load();
    this.signedIn = WpAuth.signedIn();
    if (this.signedIn) {
      this.reload();
    }
  }

  private async reload(): Promise<void> {
    if (this.loading) {
      return;
    }
    this.loading = true;
    this.failed = '';
    const res: WpWatchResult = await WpWiki.watchlist(this.lang, 100);
    this.items = res.items;
    this.loading = false;
    if (res.error.length > 0) {
      this.failed = res.error;
    } else if (res.items.length === 0) {
      this.failed = '监视列表是空的。在条目页右上角「更多」→「监视此条目」可以把条目加进来。';
    }
  }

  private async unwatch(title: string): Promise<void> {
    const err: string = await WpWiki.setWatch(this.lang, title, false);
    if (err.length > 0) {
      this.failed = err;
      return;
    }
    const kept: WpWatchItem[] = [];
    for (const it of this.items) {
      if (it.title !== title) {
        kept.push(it);
      }
    }
    this.items = kept;
    WpHaptic.tap();
  }

  @Builder
  header() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Text('监视列表')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .letterSpacing(-0.3)
        .layoutWeight(1)
      if (this.signedIn) {
        Stack({ alignContent: Alignment.Center }) {
          WpIcon({ iconName: 'refresh', iconSize: 18, iconColor: $r('sys.color.font_secondary') })
        }
        .width(38)
        .height(38)
        .borderRadius(19)
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .accessibilityText('刷新监视列表')
        .accessibilityLevel('yes')
        .onClick(() => {
          this.reload();
        })
      }
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  swipeRemove(title: string) {
    Text('取消监视')
      .fontSize(14)
      .fontColor('#FFFFFF')
      .height('100%')
      .padding({ left: 20, right: 20 })
      .textAlign(TextAlign.Center)
      .backgroundColor($r('sys.color.warning'))
      .onClick(() => {
        this.unwatch(title);
      })
  }

  build() {
    NavDestination() {
      Column() {
        Column().width('100%').height(56 + this.topInset)

        if (!this.signedIn) {
          Column({ space: 12 }) {
            WpIcon({ iconName: 'person', iconSize: 40, iconColor: $r('sys.color.font_tertiary') })
            Text('监视列表需要登录')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
            Text('登录后可以在这里跟进被监视条目的改动')
              .fontSize(13)
              .fontColor($r('sys.color.font_secondary'))
            Button('去登录')
              .height(42)
              .fontSize(15)
              .fontColor($r('app.color.wp_on_brand'))
              .backgroundColor($r('app.color.wp_brand'))
              .borderRadius(21)
              .margin({ top: 6 })
              .onClick(() => {
                WpNav.openLogin();
              })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.loading) {
          Column({ space: 10 }) {
            LoadingProgress()
              .width(30)
              .height(30)
              .color($r('app.color.wp_brand'))
            Text('正在读取监视列表…')
              .fontSize(12)
              .fontColor($r('sys.color.font_secondary'))
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.items.length === 0) {
          Text(this.failed.length > 0 ? this.failed : '监视列表是空的')
            .fontSize(13)
            .lineHeight(20)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
            .padding(16)
            .layoutWeight(1)
        } else {
          List() {
            ForEach(this.items, (it: WpWatchItem) => {
              ListItem() {
                Row({ space: 12 }) {
                  WpIcon({ iconName: 'bookmarkLine', iconSize: 18, iconColor: $r('sys.color.font_tertiary') })
                  Text(WpApi.display(it.title))
                    .fontSize(16)
                    .fontColor($r('sys.color.font_primary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                  WpIcon({ iconName: 'chevronRight', iconSize: 16, iconColor: $r('sys.color.font_tertiary') })
                }
                .width('100%')
                .height(56)
                .padding({ left: 16, right: 14 })
                .alignItems(VerticalAlign.Center)
                .onClick(() => {
                  WpNav.openArticle(new WpArticleParam(it.title, this.lang, '', ''));
                })
              }
              .swipeAction({ end: this.swipeRemove(it.title) })
            }, (it: WpWatchItem) => 'wl_' + it.title)
          }
          .layoutWeight(1)
          .width('100%')
          .divider({ strokeWidth: 0.5, color: $r('sys.color.comp_divider'), startMargin: 46 })
          .scrollBar(BarState.Off)
        }

        Column().height(this.bottomInset)
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16 })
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
