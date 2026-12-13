import { WpScroll } from '../common/WpScroll';
import { WpApi } from '../model/WpApi';
import { WpStore } from '../model/WpStore';
import { WpArticleParam, WpQueryPage, WpSummary } from '../model/WpModels';
import { WpNav } from '../common/WpNav';
import { WpChip, WpEmptyView } from '../components/WpCommon';
import { WpIcon } from '../common/WpIcon';

/** 搜索关键词高亮片段 */
class WpTextPart {
  text: string = '';
  hit: boolean = false;
}

@Component
export struct WpSearchTab {
  @StorageProp('wpLang') lang: string = 'zh';
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageLink('wpQueryRev') queryRev: number = 0;
  @State keyword: string = '';
  @State mode: string = 'idle';
  @State suggestions: WpQueryPage[] = [];
  @State results: WpQueryPage[] = [];
  @State searching: boolean = false;
  @State recentQueries: string[] = [];
  private timerId: number = -1;

  aboutToAppear(): void {
    this.recentQueries = WpStore.getRecentQueries();
  }

  private onQueryChanged(value: string): void {
    this.keyword = value;
    if (this.timerId >= 0) {
      clearTimeout(this.timerId);
      this.timerId = -1;
    }
    if (value.trim().length === 0) {
      this.mode = 'idle';
      this.suggestions = [];
      return;
    }
    this.mode = 'suggest';
    this.timerId = setTimeout(async () => {
      const list: WpQueryPage[] = await WpApi.suggest(this.lang, value.trim());
      this.suggestions = list;
    }, 260);
  }

  private async submitSearch(): Promise<void> {
    const query: string = this.keyword.trim();
    if (query.length === 0) {
      return;
    }
    this.mode = 'results';
    this.searching = true;
    this.suggestions = [];
    await WpStore.addQuery(query);
    this.recentQueries = WpStore.getRecentQueries();
    const list: WpQueryPage[] = await WpApi.search(this.lang, query, 20);
    this.results = list;
    this.searching = false;
  }

  private openPage(page: WpQueryPage): void {
    const thumb: string = page.thumbnail === undefined ? '' : page.thumbnail.source;
    const desc: string = page.description === undefined ? '' : page.description;
    WpNav.openArticle(new WpArticleParam(page.title, this.lang, desc, thumb));
  }

  private openTitle(title: string): void {
    WpNav.openArticle(new WpArticleParam(title, this.lang, '', ''));
  }

  /** 按当前关键词切分文本，供 Span 着色 */
  private highlightParts(text: string): WpTextPart[] {
    const parts: WpTextPart[] = [];
    const key: string = this.keyword.trim();
    if (key.length === 0) {
      const whole: WpTextPart = new WpTextPart();
      whole.text = text;
      whole.hit = false;
      parts.push(whole);
      return parts;
    }
    const lowerText: string = text.toLowerCase();
    const lowerKey: string = key.toLowerCase();
    let cursor: number = 0;
    let guard: number = 0;
    while (cursor < text.length && guard < 12) {
      const found: number = lowerText.indexOf(lowerKey, cursor);
      if (found < 0) {
        break;
      }
      if (found > cursor) {
        const before: WpTextPart = new WpTextPart();
        before.text = text.substring(cursor, found);
        parts.push(before);
      }
      const hit: WpTextPart = new WpTextPart();
      hit.text = text.substring(found, found + key.length);
      hit.hit = true;
      parts.push(hit);
      cursor = found + key.length;
      guard++;
    }
    if (cursor < text.length) {
      const tail: WpTextPart = new WpTextPart();
      tail.text = text.substring(cursor);
      parts.push(tail);
    }
    return parts;
  }

  @Builder
  richText(text: string, textSize: number, strong: boolean, lines: number) {
    Text() {
      ForEach(this.highlightParts(text), (part: WpTextPart, index: number) => {
        Span(part.text)
          .fontSize(textSize)
          .fontColor(part.hit ? $r('app.color.wp_brand') : $r('app.color.wp_text'))
          .fontWeight(part.hit || strong ? FontWeight.Medium : FontWeight.Normal)
      }, (part: WpTextPart, index: number) => 'sp_' + index.toString() + part.text)
    }
    .maxLines(lines)
    .textOverflow({ overflow: TextOverflow.Ellipsis })
    .width('100%')
  }

  @Builder
  searchBar() {
    Column() {
      Search({ value: $$this.keyword, placeholder: '搜索维基百科' })
        .width('100%')
        .height(46)
        .backgroundColor($r('app.color.wp_chip_bg'))
        .placeholderColor($r('app.color.wp_text_tertiary'))
        .placeholderFont({ size: 15 })
        .fontColor($r('app.color.wp_text'))
        .textFont({ size: 15 })
        .caretStyle({ color: $r('app.color.wp_brand') })
        .searchButton('搜索')
        .onChange((value: string) => {
          this.onQueryChanged(value);
        })
        .onSubmit((value: string) => {
          this.keyword = value;
          this.submitSearch();
        })
    }
    .width('100%')
    .padding({ top: this.topInset + 58, bottom: 8 })
  }

  @Builder
  idleView() {
    Column() {
      if (this.recentQueries.length > 0) {
        Row() {
          Text('最近搜索')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.wp_text'))
            .layoutWeight(1)
          Text('清除')
            .fontSize(13)
            .fontColor($r('app.color.wp_brand'))
            .onClick(async () => {
              await WpStore.clearQueries();
              this.recentQueries = [];
            })
        }
        .width('100%')
        .padding({ top: 20, bottom: 10 })

        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.recentQueries, (item: string) => {
            Row() {
              WpChip({
                chipLabel: item,
                onTap: () => {
                  this.keyword = item;
                  this.submitSearch();
                }
              })
            }
            .margin({ right: 8, bottom: 8 })
          }, (item: string) => 'q_' + item)
        }
        .width('100%')
      }

      Column({ space: 12 }) {
        WpIcon({ iconName: 'search', iconSize: 40, iconColor: $r('app.color.wp_text_tertiary') })
          .margin({ bottom: 4 })
        Text('搜索' + WpStore.langName(this.lang) + '维基百科')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.wp_text'))
        Text('输入词条名称，即可检索全部条目')
          .fontSize(13)
          .fontColor($r('app.color.wp_text_tertiary'))
        Button('随机条目')
          .fontSize(14)
          .height(40)
          .backgroundColor($r('app.color.wp_brand_soft'))
          .fontColor($r('app.color.wp_brand'))
          .margin({ top: 8 })
          .onClick(async () => {
            const summary: WpSummary | null = await WpApi.randomSummary(this.lang);
            if (summary !== null) {
              const thumb: string = summary.thumbnail === undefined ? '' : summary.thumbnail.source;
              const desc: string = summary.description === undefined ? '' : summary.description;
              WpNav.openArticle(new WpArticleParam(summary.title, this.lang, desc, thumb));
            }
          })
      }
      .width('100%')
      .padding({ top: 60 })
    }
    .width('100%')
  }

  @Builder
  suggestionList() {
    Column() {
      if (this.suggestions.length === 0) {
        Text('按下回车以搜索“' + this.keyword + '”')
          .fontSize(13)
          .fontColor($r('app.color.wp_text_tertiary'))
          .width('100%')
          .padding({ top: 22, bottom: 22 })
          .textAlign(TextAlign.Center)
      }
      ForEach(this.suggestions, (item: WpQueryPage) => {
        Row({ space: 12 }) {
          if (item.thumbnail !== undefined) {
            Image(WpApi.imageUrl(item.thumbnail.source))
              .width(38)
              .height(38)
              .borderRadius(8)
              .objectFit(ImageFit.Cover)
              .backgroundColor($r('app.color.wp_skeleton'))
          } else {
            Text('⌕')
              .fontSize(14)
              .fontColor($r('app.color.wp_text_tertiary'))
              .width(38)
              .height(38)
              .textAlign(TextAlign.Center)
              .backgroundColor($r('app.color.wp_chip_bg'))
              .borderRadius(8)
          }
          Column({ space: 2 }) {
            this.richText(item.title, 15, false, 1)
            if (item.description !== undefined && item.description.length > 0) {
              Text(item.description)
                .fontSize(12)
                .fontColor($r('app.color.wp_text_tertiary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .padding({ top: 10, bottom: 10 })
        .onClick(() => {
          this.openPage(item);
        })
      }, (item: WpQueryPage) => 'sg_' + item.title)
    }
    .width('100%')
  }

  @Builder
  resultList() {
    if (this.searching) {
      Column({ space: 12 }) {
        LoadingProgress().width(36).height(36).color($r('app.color.wp_brand'))
        Text('正在搜索…')
          .fontSize(13)
          .fontColor($r('app.color.wp_text_tertiary'))
      }
      .width('100%')
      .padding({ top: 60 })
    } else if (this.results.length === 0) {
      WpEmptyView({
        emptyTitle: '没有找到相关条目',
        emptyHint: '换个关键词试试，或检查当前语言是否为「' + WpStore.langName(this.lang) + '」',
        icon: 'search'
      })
    } else {
      List() {
        ForEach(this.results, (item: WpQueryPage) => {
          ListItem() {
            Row({ space: 12 }) {
              if (item.thumbnail !== undefined) {
                Image(WpApi.imageUrl(item.thumbnail.source))
                  .width(56)
                  .height(56)
                  .borderRadius(10)
                  .objectFit(ImageFit.Cover)
                  .backgroundColor($r('app.color.wp_skeleton'))
              }
              Column({ space: 4 }) {
                this.richText(item.title, 16, true, 1)
                if (item.description !== undefined && item.description.length > 0) {
                  this.richText(item.description, 13, false, 2)
                }
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })
            .onClick(() => {
              this.openPage(item);
            })
          }
        }, (item: WpQueryPage) => 'rs_' + item.title)
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .clip(true)
      .edgeEffect(EdgeEffect.Spring)
      .onTouch((event: TouchEvent) => {
          WpScroll.track(event);
        })
      .divider({ strokeWidth: 1, color: $r('app.color.wp_divider'), startMargin: 68 })
    }
  }

  build() {
    Column() {
      this.searchBar()
      Column() {
        if (this.mode === 'idle') {
          this.idleView()
        } else if (this.mode === 'suggest') {
          this.suggestionList()
        } else {
          this.resultList()
        }
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 16, right: 16, bottom: this.bottomInset + 84 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16 })
    .backgroundColor($r('app.color.wp_bg'))
  }
}


