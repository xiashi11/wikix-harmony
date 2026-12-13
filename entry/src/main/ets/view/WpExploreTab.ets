import { WpScroll } from '../common/WpScroll';
import { WpApi } from '../model/WpApi';
import { WpHtmlBuilder } from '../common/WpHtmlBuilder';
import { WpStore } from '../model/WpStore';
import {
  WpArticleParam,
  WpFeed,
  WpFeedImage,
  WpFeedImageDesc,
  WpHistoryEntry,
  WpMostRead,
  WpMostReadArticle,
  WpNewsItem,
  WpNewsStory,
  WpOnThisDayItem,
  WpSummary
} from '../model/WpModels';
import { WpFormat, WpImageParam, WpNav } from '../common/WpNav';
import { WpFont } from '../common/WpFont';
import { WpSectionHeader, WpSkeletonBlock } from '../components/WpCommon';
import { WpIcon } from '../common/WpIcon';
import { WpGlassPlate } from '../common/WpGlass';

class ExploreRow {
  title: string = '';
  description: string = '';
  thumb: string = '';
}

@Component
export struct WpExploreTab {
  onOpenSearch: () => void = () => {
  };
  @StorageProp('wpLang') @Watch('onLangChanged') lang: string = 'zh';
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageLink('wpHistoryRev') historyRev: number = 0;
  @State loading: boolean = true;
  @State failed: boolean = false;
  @State refreshing: boolean = false;
  @State tfaTitle: string = '';
  @State tfaExtract: string = '';
  @State tfaDesc: string = '';
  @State tfaThumb: string = '';
  @State newsRows: ExploreRow[] = [];
  @State otdYear: string = '';
  @State otdText: string = '';
  @State otdThumb: string = '';
  @State otdTitle: string = '';
  @State potdThumb: string = '';
  @State potdCaption: string = '';
  @State potdTitle: string = '';
  @State mostReadRows: ExploreRow[] = [];
  @State continueRows: WpHistoryEntry[] = [];
  @State headT: number = 0;
  @State pullT: number = 0;
  private scrollAcc: number = 0;
  private loadedLang: string = '';

  aboutToAppear(): void {
    this.loadContinue();
    this.load(true);
  }

  private loadContinue(): void {
    const all: WpHistoryEntry[] = WpStore.getHistory();
    this.continueRows = all.slice(0, 6);
  }

  private onLangChanged(): void {
    if (this.lang !== this.loadedLang) {
      this.loading = true;
      this.load(true);
    }
  }

  private async load(showSkeleton: boolean): Promise<void> {
    if (showSkeleton) {
      this.loading = true;
    }
    this.failed = false;
    const feed: WpFeed | null = await WpApi.feed(this.lang, new Date());
    if (feed === null) {
      this.loading = false;
      this.refreshing = false;
      this.failed = true;
      return;
    }
    const tfa: WpSummary | undefined = feed.tfa;
    if (tfa !== undefined) {
      this.tfaTitle = tfa.title;
      this.tfaDesc = tfa.description ?? '';
      this.tfaExtract = tfa.extract ?? '';
      this.tfaThumb = tfa.thumbnail === undefined ? '' : tfa.thumbnail.source;
    }
    const newsRows: ExploreRow[] = [];
    const news: WpNewsItem[] | undefined = feed.news;
    if (news !== undefined) {
      for (let i = 0; i < news.length; i++) {
        const item: WpNewsItem = news[i];
        const story: WpNewsStory | undefined = item.story;
        if (story !== undefined) {
          const row: ExploreRow = new ExploreRow();
          row.title = story.title;
          row.description = story.extract ?? '';
          row.thumb = story.thumbnail === undefined ? '' : story.thumbnail.source;
          newsRows.push(row);
        }
      }
    }
    this.newsRows = newsRows;

    const otd: WpOnThisDayItem[] | undefined = feed.onthisday;
    if (otd !== undefined && otd.length > 0) {
      const item: WpOnThisDayItem = otd[0];
      this.otdYear = item.year === undefined ? '' : item.year.toString() + '年';
      this.otdText = item.text ?? '';
      const pages: WpSummary[] | undefined = item.pages;
      if (pages !== undefined && pages.length > 0) {
        const first: WpSummary = pages[0];
        this.otdTitle = first.title;
        this.otdThumb = first.thumbnail === undefined ? '' : first.thumbnail.source;
      }
    }

    const image: WpFeedImage | undefined = feed.image;
    if (image !== undefined) {
      this.potdTitle = image.title.replace('File:', '').replace(/\.(jpg|jpeg|png|gif|svg)$/i, '');
      this.potdThumb = image.thumbnail === undefined ? '' : image.thumbnail.source;
      const desc: WpFeedImageDesc | undefined = image.description;
      this.potdCaption = desc === undefined ? '' : (desc.text ?? '');
    }

    const mostReadRows: ExploreRow[] = [];
    const mostread: WpMostRead | undefined = feed.mostread;
    if (mostread !== undefined) {
      const articles: WpMostReadArticle[] | undefined = mostread.articles;
      if (articles !== undefined) {
        for (let i = 0; i < articles.length && i < 6; i++) {
          const art: WpMostReadArticle = articles[i];
          const row: ExploreRow = new ExploreRow();
          row.title = art.title;
          row.description = art.description ?? '';
          row.thumb = art.thumbnail === undefined ? '' : art.thumbnail.source;
          mostReadRows.push(row);
        }
      }
    }
    this.mostReadRows = mostReadRows;
    this.loading = false;
    this.refreshing = false;
    this.loadedLang = this.lang;
  }

  private openArticle(title: string, description: string, thumb: string): void {
    if (title.length === 0) {
      return;
    }
    WpNav.openArticle(new WpArticleParam(title, this.lang, description, thumb));
  }

  /** 下拉刷新指示器：小胶囊 + 系统加载圈，和卡片同一套颜色与圆角 */
  @Builder
  pullIndicator() {
    Row({ space: 7 }) {
      LoadingProgress()
        .width(16)
        .height(16)
        .color($r('app.color.wp_brand'))
        .visibility(this.refreshing ? Visibility.Visible : Visibility.Hidden)
      Text(this.refreshing ? '正在更新' : '下拉刷新')
        .fontSize(12)
        .fontColor($r('app.color.wp_text_tertiary'))
    }
    .padding({ left: 13, right: 13, top: 7, bottom: 7 })
    .borderRadius(15)
    .backgroundColor($r('app.color.wp_card'))
    .margin({ top: this.topInset + 56, bottom: 6 })
  }

  @Builder
  header() {
    Row() {
      Column({ space: 4 }) {
        Text('维基百科')
          .fontSize(WpFont.s(26))
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.wp_text'))
          .letterSpacing(-0.4)
        Text(WpFormat.todayLabel())
          .fontSize(12)
          .fontColor($r('app.color.wp_text_tertiary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Row({ space: 6 }) {
        Text(WpStore.langName(this.lang))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.wp_brand'))
        Text('▾')
          .fontSize(10)
          .fontColor($r('app.color.wp_brand'))
      }
      .padding({ left: 12, right: 12, top: 7, bottom: 7 })
      .borderRadius(16)
      .backgroundColor($r('app.color.wp_chip_bg'))
      .onClick(() => {
        WpNav.openLanguage();
      })
    }
    .width('100%')
    .padding({ top: this.topInset + 10, bottom: 4, left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  searchEntry() {
    Row({ space: 9 }) {
      WpIcon({ iconName: 'search', iconSize: 18, iconColor: $r('app.color.wp_text_tertiary') })
      Text('搜索维基百科')
        .fontSize(14)
        .fontColor($r('app.color.wp_text_tertiary'))
        .layoutWeight(1)
    }
    .width('100%')
    .height(44)
    .padding({ left: 14, right: 14 })
    .borderRadius(22)
    .backgroundColor($r('app.color.wp_chip_bg'))
    .margin({ top: 12 })
    .onClick(() => {
      this.onOpenSearch();
    })
  }

  @Builder
  continueCard() {
    Column({ space: 10 }) {
      WpSectionHeader({ title: '继续阅读', subtitle: '来自你的浏览历史' })
      Scroll() {
        Row({ space: 12 }) {
          ForEach(this.continueRows, (item: WpHistoryEntry) => {
            Column({ space: 8 }) {
              if (item.thumb.length > 0) {
                Image(WpApi.imageUrl(item.thumb))
                  .width(96)
                  .height(64)
                  .borderRadius(12)
                  .objectFit(ImageFit.Cover)
                  .backgroundColor($r('app.color.wp_skeleton'))
              } else {
                Column() {
                  Text(item.title.length > 0 ? item.title.substring(0, 1) : 'W')
                    .fontSize(28)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.wp_brand'))
                }
                .width(96)
                .height(64)
                .borderRadius(12)
                .backgroundColor($r('app.color.wp_brand_soft'))
                .justifyContent(FlexAlign.Center)
              }
              Text(item.title)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.wp_text'))
                .maxLines(2)
                .width(108)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .onClick(() => {
              WpNav.openArticle(new WpArticleParam(item.title, item.lang, item.description, item.thumb));
            })
          }, (item: WpHistoryEntry) => item.lang + item.title + item.viewedAt.toString())
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .clip(true)
      .width('100%')
      .height(96)
      .align(Alignment.TopStart)
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }

  @Builder
  featuredCard() {
    Column() {
      if (this.tfaThumb.length > 0) {
        Image(WpApi.imageUrl(this.tfaThumb))
          .width('100%')
          .height(190)
          .objectFit(ImageFit.Cover)
          .backgroundColor($r('app.color.wp_skeleton'))
      }
      Column({ space: 8 }) {
        Text('特色条目')
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.wp_brand'))
          .letterSpacing(0.6)
        Text(this.tfaTitle)
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.wp_text'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.tfaDesc.length > 0) {
          Text(this.tfaDesc)
            .fontSize(12)
            .fontColor($r('app.color.wp_text_tertiary'))
        }
        Text(this.tfaExtract)
          .fontSize(14)
          .lineHeight(23)
          .fontColor($r('app.color.wp_text_secondary'))
          .maxLines(5)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .padding(16)
    }
    .width('100%')
    .clip(true)
    .borderRadius(16)
    .backgroundColor($r('app.color.wp_card'))
    .onClick(() => {
      this.openArticle(this.tfaTitle, this.tfaDesc, this.tfaThumb);
    })
  }

  @Builder
  newsSection() {
    Column() {
      WpSectionHeader({ title: '新闻动态' })
      Column() {
        ForEach(this.newsRows, (item: ExploreRow, index: number) => {
          Column() {
            Text(item.title)
              .fontSize(15)
              .lineHeight(22)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.wp_text'))
              .padding({ top: 10, bottom: 10 })
              .width('100%')
            if (index < this.newsRows.length - 1) {
              Divider().color($r('app.color.wp_divider'))
            }
          }
          .width('100%')
          .onClick(() => {
            this.openArticle(item.title, '', '');
          })
        }, (item: ExploreRow) => 'news_' + item.title)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(16)
      .backgroundColor($r('app.color.wp_card'))
    }
    .width('100%')
  }

  @Builder
  onThisDaySection() {
    Column() {
      WpSectionHeader({ title: '历史上的今天' })
      Row({ space: 12 }) {
        Column({ space: 6 }) {
          Text(this.otdYear)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.wp_brand'))
          Text(this.otdText)
            .fontSize(14)
            .lineHeight(22)
            .fontColor($r('app.color.wp_text_secondary'))
            .maxLines(4)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        if (this.otdThumb.length > 0) {
          Image(WpApi.imageUrl(this.otdThumb))
            .width(84)
            .height(84)
            .borderRadius(12)
            .objectFit(ImageFit.Cover)
            .backgroundColor($r('app.color.wp_skeleton'))
        }
      }
      .width('100%')
      .padding(16)
      .borderRadius(16)
      .backgroundColor($r('app.color.wp_card'))
      .alignItems(VerticalAlign.Top)
      .onClick(() => {
        if (this.otdTitle.length > 0) {
          this.openArticle(this.otdTitle, '', this.otdThumb);
        }
      })
    }
    .width('100%')
  }

  @Builder
  pictureSection() {
    Column() {
      WpSectionHeader({ title: '每日图片' })
      Column() {
        Image(WpApi.imageUrl(this.potdThumb))
          .width('100%')
          .height(220)
          .objectFit(ImageFit.Cover)
          .backgroundColor($r('app.color.wp_skeleton'))
          .geometryTransition('wpPotdImage', { follow: true })
        Column({ space: 6 }) {
          Text(this.potdCaption)
            .fontSize(13)
            .lineHeight(20)
            .fontColor($r('app.color.wp_text_secondary'))
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text('查看大图')
            .fontSize(12)
            .fontColor($r('app.color.wp_brand'))
        }
        .alignItems(HorizontalAlign.Start)
        .padding(14)
      }
      .width('100%')
      .clip(true)
      .borderRadius(16)
      .backgroundColor($r('app.color.wp_card'))
      .onClick(() => {
        if (this.potdThumb.length > 0) {
          WpNav.openImage(new WpImageParam(WpApi.imageUrl(this.potdThumb), this.potdCaption, 'wpPotdImage'));
        }
      })
    }
    .width('100%')
  }

  @Builder
  mostReadSection() {
    Column() {
      WpSectionHeader({ title: '最多阅读', subtitle: '今日浏览量最高的条目' })
      Column() {
        ForEach(this.mostReadRows, (item: ExploreRow, index: number) => {
          Row({ space: 12 }) {
            Text((index + 1).toString())
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.wp_text_tertiary'))
              .width(20)
            Column({ space: 3 }) {
              Text(item.title)
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.wp_text'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (item.description.length > 0) {
                Text(item.description)
                  .fontSize(12)
                  .fontColor($r('app.color.wp_text_secondary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .padding({ top: 11, bottom: 11 })
          .onClick(() => {
            this.openArticle(item.title, item.description, item.thumb);
          })
        }, (item: ExploreRow) => 'most_' + item.title)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .borderRadius(16)
      .backgroundColor($r('app.color.wp_card'))
    }
    .width('100%')
  }

  @Builder
  randomEntry() {
    Row({ space: 8 }) {
      WpIcon({ iconName: 'shuffle', iconSize: 18, iconColor: $r('app.color.wp_brand') })
      Text('随机条目')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.wp_brand'))
    }
    .width('100%')
    .height(48)
    .justifyContent(FlexAlign.Center)
    .borderRadius(16)
    .backgroundColor($r('app.color.wp_brand_soft'))
    .margin({ top: 22 })
    .onClick(async () => {
      const summary: WpSummary | null = await WpApi.randomSummary(this.lang);
      if (summary !== null) {
        const thumb: string = summary.thumbnail === undefined ? '' : summary.thumbnail.source;
        const desc: string = summary.description === undefined ? '' : summary.description;
        WpNav.openArticle(new WpArticleParam(summary.title, this.lang, desc, thumb));
      }
    })
  }

  @Builder
  skeleton() {
    Column({ space: 14 }) {
      WpSkeletonBlock({ blockHeight: 34, blockRadius: 10 })
      WpSkeletonBlock({ blockHeight: 44, blockRadius: 22 })
      WpSkeletonBlock({ blockHeight: 300 })
      WpSkeletonBlock({ blockHeight: 160 })
      WpSkeletonBlock({ blockHeight: 120 })
    }
    .width('100%')
    .padding({ top: 16 })
  }

  @Builder
  content() {
    Column({ space: 4 }) {
      if (this.continueRows.length > 0) {
        this.continueCard()
      }
      Column() {
        WpSectionHeader({ title: '每日精选', subtitle: '由维基百科社群维护' })
        this.featuredCard()
      }
      .width('100%')

      if (this.newsRows.length > 0) {
        this.newsSection()
      }
      if (this.otdText.length > 0) {
        this.onThisDaySection()
      }
      if (this.potdThumb.length > 0) {
        this.pictureSection()
      }
      if (this.mostReadRows.length > 0) {
        this.mostReadSection()
      }
      this.randomEntry()
      Text('内容来自维基百科 · CC BY-SA 4.0')
        .fontSize(11)
        .fontColor($r('app.color.wp_text_tertiary'))
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ top: 18 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ bottom: this.bottomInset + 96 })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        if (this.loading) {
          Column() {
            this.skeleton()
          }
          .layoutWeight(1)
          .padding({ left: 16, right: 16, top: this.topInset + 66 })
        } else if (this.failed) {
          Column({ space: 14 }) {
            Text('◍')
              .fontSize(46)
              .fontColor($r('app.color.wp_text_tertiary'))
            Text('内容加载失败')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.wp_text'))
            Text('请检查网络连接后重试')
              .fontSize(13)
              .fontColor($r('app.color.wp_text_tertiary'))
            Button('重新加载')
              .fontSize(14)
              .height(40)
              .backgroundColor($r('app.color.wp_brand'))
              .fontColor(Color.White)
              .onClick(() => {
                this.load(true);
              })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          Refresh({ refreshing: $$this.refreshing }) {
            Scroll() {
              Column() {
                // 让位：首屏内容从系统标题栏下方开始，滚动后由标题栏材质盖住
                Column()
                  .width('100%')
                  .height(this.topInset + 58)
                this.searchEntry()
                this.content()
              }
              .width('100%')
              .padding({ left: 16, right: 16 })
            }
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
            .onScroll((xOffset: number, yOffset: number) => {
              // onDidScroll 的 scrollOffset 在本机恒 0，这里用增量自己累计
              this.scrollAcc = Math.max(0, this.scrollAcc + yOffset);
              const t: number = Math.min(1, this.scrollAcc / 84);
              if (Math.abs(t - this.headT) > 0.008) {
                this.headT = t;
              }
            })
            .onTouch((event: TouchEvent) => {
              WpScroll.track(event);
            })
            .width('100%')
            .height('100%')
          }
          .layoutWeight(1)
          .onOffsetChange((value: number) => {
            this.pullT = Math.min(1, value / 72);
          })
          .onRefreshing(() => {
            this.load(false);
          })
        }
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.topInset })
    .backgroundColor($r('app.color.wp_bg'))
  }
}
