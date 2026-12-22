import { WpScroll } from '../common/WpScroll';
import { wpSearchMaterial, wpSurfaceLevel } from '../common/WpGlass';
import { WpHz } from '../common/WpHz';
import { WpTopBus } from '../common/WpTopBus';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WpApi } from '../model/WpApi';
import { WpStore } from '../model/WpStore';
import { WpArticleParam, WpQueryPage, WpSummary } from '../model/WpModels';
import { WpNav } from '../common/WpNav';
import { WpChip, WpEmptyView } from '../components/WpCommon';
import { WpIcon } from '../common/WpIcon';
import { WpVoice } from '../common/WpVoice';
import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';

/** 搜索关键词高亮片段 */
class WpTextPart {
  text: string = '';
  hit: boolean = false;
}

@Component
export struct WpSearchTab {
  @StorageProp('wpLang') lang: string = 'zh';
  /** 简体界面要和首页同一套字形，否则结果列表里简繁混排 */
  @StorageProp('wpVariant') variant: string = 'zh-cn';
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @StorageProp('wpMatHeader') matHeader: string = 'auto';
  @StorageProp('wpGlassStrength') glassStrength: number = 70;
  @StorageProp('wpDark') dark: boolean = false;
  @StorageLink('wpQueryRev') queryRev: number = 0;
  /** 首页搜索框回车带过来的关键词 */
  @StorageLink('wpSearchSeed') @Watch('onSeedArrived') seed: string = '';
  @State keyword: string = '';
  /** 双击搜索页签时递增，用新 key 重建 Search 并把焦点交给输入框 */
  @State searchFocusRev: number = 0;
  @State mode: string = 'idle';
  @State suggestions: WpQueryPage[] = [];
  @State results: WpQueryPage[] = [];
  @State searching: boolean = false;
  @State recentQueries: string[] = [];
  /** 语音搜索录制中 */
  @State listening: boolean = false;
  private timerId: number = -1;
  /** 搜索结果列表：双击底栏「搜索」页签时回顶 */
  resultsScroll: Scroller = new Scroller();
  /** 双击派发由主页面注入 */
  topBus: WpTopBus = new WpTopBus();

  /** 结果列表回到顶部 */
  private backToTop(): void {
    try {
      this.resultsScroll.scrollEdge(Edge.Top);
    } catch (e) {
    }
  }

  /** 把焦点交给搜索框（等输入框挂好后再调用） */
  private requestSearchFocus(): void {
    try {
      this.getUIContext().getFocusController().activate(true);
      this.getUIContext().getFocusController().requestFocus('wpSearchInput');
    } catch (e) {
    }
  }

  /** 双击搜索页签：回顶并弹出输入框 */
  private focusInput(): void {
    this.searchFocusRev = this.searchFocusRev + 1;
    setTimeout(() => {
      this.requestSearchFocus();
    }, 80);
  }

  aboutToAppear(): void {
    // 双击页签：先回顶；聚焦等「切页完成」再要（切换动画中 requestFocus 会落空）
    this.topBus.onTab(2, () => {
      this.backToTop();
    });
    this.topBus.onLate(2, () => {
      this.focusInput();
    });
    this.topBus.onBar(2, () => {
      this.backToTop();
    });
    hilog.info(0x0000, 'WpTabs', 'WpSearchTab mount');
    this.recentQueries = WpStore.getRecentQueries();
    // Tab 是懒构建的：从首页带词过来时组件可能刚挂载，@Watch 收不到这次变化
    const q: string = this.seed.trim();
    if (q.length > 0) {
      this.seed = '';
      this.keyword = q;
      setTimeout(() => {
        this.submitSearch();
      }, 80);
    }
  }

  onSeedArrived(): void {
    const q: string = this.seed.trim();
    if (q.length === 0) {
      return;
    }
    this.seed = '';
    this.keyword = q;
    this.submitSearch();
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
      this.suggestions = this.localizeList(list);
    }, 260);
  }

  /** 搜索接口按条目的原始字形返回，简体界面要统一成简体，否则一条列表里简繁混着 */
  private localizeList(list: WpQueryPage[]): WpQueryPage[] {
    if (this.lang !== 'zh' || this.variant === 'zh-tw') {
      return list;
    }
    for (let i = 0; i < list.length; i++) {
      const row: WpQueryPage = list[i];
      // 真名先留一份：中文维基标题不做简繁互换，用简体字形去请求会直接 missing
      row.page = row.title;
      row.title = WpHz.toSimplified(row.title);
      if (row.description !== undefined) {
        row.description = WpHz.toSimplified(row.description);
      }
    }
    return list;
  }

  /** 单行文案也走一遍字形兜底：接口的 description 和标题不一定是同一套字形 */
  private locText(text: string): string {
    if (this.lang !== 'zh' || this.variant === 'zh-tw') {
      return text;
    }
    return WpHz.toSimplified(text);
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
    this.results = this.localizeList(list);
    this.searching = false;
  }

  private pageName(page: WpQueryPage): string {
    const p: string | undefined = page.page;
    return (p !== undefined && p.length > 0) ? p : page.title;
  }

  private openPage(page: WpQueryPage): void {
    const thumb: string = page.thumbnail === undefined ? '' : page.thumbnail.source;
    const desc: string = page.description === undefined ? '' : page.description;
    WpNav.openArticle(new WpArticleParam(this.pageName(page), this.lang, desc, thumb));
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
          .fontColor(part.hit ? $r('app.color.wp_brand') : $r('sys.color.font_primary'))
          .fontWeight(part.hit || strong ? FontWeight.Medium : FontWeight.Normal)
      }, (part: WpTextPart, index: number) => 'sp_' + index.toString() + part.text)
    }
    .maxLines(lines)
    .textOverflow({ overflow: TextOverflow.Ellipsis })
    .width('100%')
  }

  private toast(msg: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
    } catch (err) {
      // 提示失败不影响主流程
    }
  }

  /** 语音搜索：点一下开录、再点一下出结果（系统离线识别，不联网） */
  private async toggleVoice(): Promise<void> {
    if (WpVoice.isRecording() || this.listening) {
      WpVoice.stop();
      return;
    }
    const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    await WpVoice.start(ctx, (text: string) => {
      this.keyword = text;
      this.onQueryChanged(text);
      this.submitSearch();
    }, (msg: string) => {
      this.toast(msg);
    }, (on: boolean) => {
      this.listening = on;
    });
    this.listening = WpVoice.isRecording();
  }

  /** 语音按钮：系统符号 mic，录制中换成实心方块，不自己画图形 */
  @Builder
  micButton() {
    Stack() {
      if (this.listening) {
        SymbolGlyph($r('sys.symbol.square_fill'))
          .fontSize(18)
          .fontColor([$r('app.color.wp_on_brand')])
          .renderingStrategy(SymbolRenderingStrategy.SINGLE)
      } else {
        SymbolGlyph($r('sys.symbol.mic'))
          .fontSize(22)
          .fontColor([$r('sys.color.font_secondary')])
          .renderingStrategy(SymbolRenderingStrategy.SINGLE)
      }
    }
    .width(46)
    .height(46)
    .borderRadius(23)
    .backgroundColor(this.listening ? $r('app.color.wp_brand') : $r('sys.color.comp_background_tertiary'))
    .onClick(() => {
      this.toggleVoice();
    })
  }

  /** 搜索框是否启用系统通透玻璃：不支持或强度归零时退回普通底色 */
  private searchGlassOn(): boolean {
    return this.glassStrength > 0;
  }

  @Builder
  searchField(autoFocus: boolean) {
    Stack() {
      Search({ value: $$this.keyword, placeholder: '搜索维基百科' })
        .id('wpSearchInput')
        .key('wpSearchInput')
        .onAppear(() => {
          if (autoFocus) {
            this.requestSearchFocus();
          }
        })
        .width('100%')
        .height(46)
        .backgroundColor(Color.Transparent)
        .placeholderColor($r('sys.color.font_tertiary'))
        .placeholderFont({ size: 15 })
        .fontColor($r('sys.color.font_primary'))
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
    .layoutWeight(1)
    .height(46)
    .borderRadius(23)
    .backgroundColor(this.searchGlassOn() ? Color.Transparent : $r('sys.color.comp_background_tertiary'))
    .backgroundBlurStyle(this.searchGlassOn() ? BlurStyle.NONE : BlurStyle.COMPONENT_THIN)
    .systemMaterial(this.searchGlassOn() ? wpSearchMaterial(wpSurfaceLevel(this.matHeader, this.material)) : undefined)
    .border({ width: 0.5, color: this.dark ? '#33FFFFFF' : '#18000000' })
  }

  @Builder
  searchBar() {
    Column() {
      Row({ space: 8 }) {
        // 换 key 强制重建搜索框，搜索框挂载后在 onAppear 里请求焦点并弹出键盘
        ForEach([this.searchFocusRev], (rev: number) => {
          this.searchField(rev > 0)
        }, (rev: number) => 'searchField_' + rev.toString())
        this.micButton()
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ top: this.topInset + 70, bottom: 8 })
  }

  @Builder
  idleView() {
    Column() {
      if (this.recentQueries.length > 0) {
        Row() {
          Text('最近搜索')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary'))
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
        WpIcon({ iconName: 'search', iconSize: 40, iconColor: $r('sys.color.font_tertiary') })
          .margin({ bottom: 4 })
        Text('搜索' + WpStore.langName(this.lang) + '维基百科')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
        Text('输入词条名称，即可检索全部条目')
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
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
          .fontColor($r('sys.color.font_secondary'))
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
              .backgroundColor($r('sys.color.comp_background_tertiary'))
          } else {
            Text('⌕')
              .fontSize(14)
              .fontColor($r('sys.color.font_tertiary'))
              .width(38)
              .height(38)
              .textAlign(TextAlign.Center)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .borderRadius(8)
          }
          Column({ space: 2 }) {
            this.richText(this.locText(item.title), 15, false, 1)
            if (item.description !== undefined && item.description.length > 0) {
              Text(this.locText(item.description))
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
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
          .fontColor($r('sys.color.font_secondary'))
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
      List({ scroller: this.resultsScroll }) {
        ForEach(this.results, (item: WpQueryPage) => {
          ListItem() {
            Row({ space: 12 }) {
              if (item.thumbnail !== undefined) {
                Image(WpApi.imageUrl(item.thumbnail.source))
                  .width(56)
                  .height(56)
                  .borderRadius(10)
                  .objectFit(ImageFit.Cover)
                  .backgroundColor($r('sys.color.comp_background_tertiary'))
              }
              Column({ space: 4 }) {
                this.richText(this.locText(item.title), 16, true, 1)
                if (item.description !== undefined && item.description.length > 0) {
                  this.richText(this.locText(item.description), 13, false, 2)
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
      .onScroll((offset: number, state: ScrollState) => {
        let y: number = offset;
        try {
          y = this.resultsScroll.currentOffset().yOffset;
        } catch (e) {
        }
        WpScroll.headSolid(y > 6);
        WpScroll.observe(y);
      })
      .divider({ strokeWidth: 1, color: $r('sys.color.comp_divider'), startMargin: 68 })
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
    .backgroundColor($r('sys.color.background_primary'))
  }
}


