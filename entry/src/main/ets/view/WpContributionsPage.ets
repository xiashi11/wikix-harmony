import { WpNav, WpFormat } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpAuth } from '../common/WpAuth';
import { WpWiki, WpContribution, WpContribResult } from '../model/WpWiki';
import { WpArticleParam } from '../model/WpModels';
import { WpApi } from '../model/WpApi';

/** 贡献摘要来自 wikitext：去掉链接方括号、章节注释符与 HTML 标签 */
function cleanContribComment(raw: string): string {
  let s: string = raw;
  for (let i = 0; i < 3; i++) {
    s = s.replace(/\[\[(?:[^\]|]*\|)?([^\]]+)\]\]/g, '$1');
  }
  s = s.replace(/\/\*\s*([^*]*?)\s*\*\//g, '→ $1');
  s = s.replace(/<[^>]+>/g, '');
  s = s.replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&amp;/g, '&');
  s = s.replace(/\s+/g, ' ').trim();
  return WpApi.display(s);
}

function contribTime(c: WpContribution): string {
  if (c.ts <= 0) {
    return c.timestamp;
  }
  const d: Date = new Date(c.ts);
  return d.getFullYear().toString() + '年' + (d.getMonth() + 1).toString() + '月' +
    d.getDate().toString() + '日 ' + WpFormat.pad(d.getHours()) + ':' + WpFormat.pad(d.getMinutes());
}

function contribDelta(diff: number): string {
  if (diff > 0) {
    return '+' + diff.toString();
  }
  if (diff < 0) {
    return '−' + Math.abs(diff).toString();
  }
  return '0';
}

/** 我的贡献：当前账号在本站的编辑记录，支持继续翻页与打开条目/差异 */
@Component
export struct WpContributionsPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @StorageProp('wpLang') lang: string = 'zh';
  @State items: WpContribution[] = [];
  @State loading: boolean = false;
  @State loadingMore: boolean = false;
  @State failed: string = '';
  @State signedIn: boolean = false;
  private user: string = '';
  private cont: string = '';

  aboutToAppear(): void {
    WpAuth.load();
    this.signedIn = WpAuth.signedIn();
    this.user = WpAuth.user.length > 0 ? WpAuth.user : WpAuth.account;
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
    this.cont = '';
    const res: WpContribResult = await WpWiki.contributions(50, '');
    this.items = res.items;
    this.cont = res.cont;
    this.loading = false;
    if (res.error.length > 0) {
      this.failed = res.error;
    }
  }

  private async loadMore(): Promise<void> {
    if (this.loading || this.loadingMore || this.cont.length === 0) {
      return;
    }
    this.loadingMore = true;
    const res: WpContribResult = await WpWiki.contributions(50, this.cont);
    this.loadingMore = false;
    if (res.error.length > 0) {
      this.failed = res.error;
      return;
    }
    if (res.items.length > 0) {
      const next: WpContribution[] = this.items.slice();
      for (let i = 0; i < res.items.length; i++) {
        next.push(res.items[i]);
      }
      this.items = next;
    }
    this.cont = res.cont;
    this.failed = '';
  }

  @Builder
  header() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Text('我的贡献')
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
        .accessibilityText('刷新贡献记录')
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
  signedOut() {
    Column({ space: 12 }) {
      WpIcon({ iconName: 'list', iconSize: 40, iconColor: $r('sys.color.font_tertiary') })
      Text('贡献记录需要登录')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
      Text('登录后可以查看你在本站的编辑记录')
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
  }

  @Builder
  loadingState() {
    Column({ space: 10 }) {
      LoadingProgress()
        .width(30)
        .height(30)
        .color($r('app.color.wp_brand'))
      Text('正在读取贡献记录…')
        .fontSize(12)
        .fontColor($r('sys.color.font_secondary'))
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  emptyState() {
    Column({ space: 12 }) {
      WpIcon({
        iconName: this.failed.length > 0 ? 'info' : 'list',
        iconSize: 40,
        iconColor: $r('sys.color.font_tertiary')
      })
      Text(this.failed.length > 0 ? '贡献记录加载失败' : '还没有贡献记录')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
      Text(this.failed.length > 0 ? this.failed : '你在这个站点的编辑会出现在这里')
        .fontSize(13)
        .lineHeight(20)
        .fontColor($r('sys.color.font_secondary'))
        .textAlign(TextAlign.Center)
        .padding({ left: 12, right: 12 })
      if (this.failed.length > 0) {
        Button('重试')
          .height(42)
          .fontSize(15)
          .fontColor($r('app.color.wp_on_brand'))
          .backgroundColor($r('app.color.wp_brand'))
          .borderRadius(21)
          .margin({ top: 6 })
          .onClick(() => {
            this.reload();
          })
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  row(it: WpContribution) {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Text(contribTime(it))
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
        if (it.minor) {
          Text('小')
            .fontSize(10)
            .fontColor($r('sys.color.font_secondary'))
            .padding({ left: 5, right: 5, top: 2, bottom: 2 })
            .borderRadius(5)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
        }
        if (it.top) {
          Text('最新')
            .fontSize(10)
            .fontColor($r('app.color.wp_brand'))
            .padding({ left: 5, right: 5, top: 2, bottom: 2 })
            .borderRadius(5)
            .backgroundColor($r('app.color.wp_brand_soft'))
        }
        Blank()
        Text(contribDelta(it.sizediff))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(it.sizediff > 0 ? '#2E7D32' : (it.sizediff < 0 ? '#C62828' : $r('sys.color.font_secondary')))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(WpApi.display(it.title))
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .onClick(() => {
          WpNav.openArticle(new WpArticleParam(it.title, this.lang, '', ''));
        })

      Row({ space: 8 }) {
        Text(it.comment.length > 0 ? cleanContribComment(it.comment) : '（无编辑摘要）')
          .fontSize(13)
          .lineHeight(18)
          .fontColor($r('sys.color.font_secondary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (it.parentid > 0 && it.revid > 0) {
          Text('差异 ›')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.wp_brand'))
            .padding({ left: 6, top: 2, bottom: 2 })
            .onClick(() => {
              WpNav.openDiff(this.lang, it.title, it.parentid, it.revid);
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .padding({ top: 12, bottom: 12, left: 2, right: 2 })
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    NavDestination() {
      Column() {
        Column().width('100%').height(56 + this.topInset)

        if (!this.signedIn) {
          this.signedOut()
        } else if (this.loading && this.items.length === 0) {
          this.loadingState()
        } else if (this.items.length === 0) {
          this.emptyState()
        } else {
          Text(this.user + ' · ' + WpAuth.host + ' · 已加载 ' + this.items.length.toString() + ' 条')
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
            .padding({ top: 2, bottom: 6 })

          List() {
            ForEach(this.items, (it: WpContribution) => {
              ListItem() {
                this.row(it)
              }
            }, (it: WpContribution) => 'uc_' + it.revid.toString())

            ListItem() {
              Row() {
                if (this.loadingMore) {
                  LoadingProgress()
                    .width(16)
                    .height(16)
                    .color($r('app.color.wp_brand'))
                  Text('正在加载更多…')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                    .margin({ left: 8 })
                } else if (this.failed.length > 0) {
                  Text(this.failed + '，点这里重试')
                    .fontSize(12)
                    .fontColor($r('sys.color.warning'))
                } else if (this.cont.length > 0) {
                  Text('加载更多')
                    .fontSize(13)
                    .fontColor($r('app.color.wp_brand'))
                } else {
                  Text('没有更多了')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_tertiary'))
                }
              }
              .width('100%')
              .height(48)
              .justifyContent(FlexAlign.Center)
              .onClick(() => {
                if (!this.loadingMore) {
                  if (this.failed.length > 0) {
                    this.loadMore();
                  } else if (this.cont.length > 0) {
                    this.loadMore();
                  }
                }
              })
            }
          }
          .layoutWeight(1)
          .width('100%')
          .divider({ strokeWidth: 0.5, color: $r('sys.color.comp_divider') })
          .scrollBar(BarState.Off)
          .onReachEnd(() => {
            this.loadMore();
          })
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
      WpAuth.load();
      if (WpAuth.signedIn() && !this.signedIn) {
        this.signedIn = true;
        this.user = WpAuth.user.length > 0 ? WpAuth.user : WpAuth.account;
        this.reload();
      }
    })
    .onHidden(() => {
      AppStorage.setOrCreate('wpDetailOpen', false);
    })
    .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
    .backgroundColor($r('sys.color.background_primary'))
  }
}