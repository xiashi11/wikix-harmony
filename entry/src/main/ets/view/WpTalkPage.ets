import { WpArticleBody, WpBodyAnchor } from './WpArticleBody';
import { WpWikiDoc, WpWikiDocParser } from '../common/WpWikiDoc';
import { WpNav, WpPageParam } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpAuth } from '../common/WpAuth';
import { WpWiki } from '../model/WpWiki';
import { WpApi } from '../model/WpApi';
import { WpParsePayload, WpArticleParam, WpParseSection } from '../model/WpModels';
import { WpHaptic } from '../common/WpMotion';

/**
 * 讨论页（A3）：走和正文同一套原生排版管线渲染 Talk: 页面，
 * 底部「发起讨论」按 section=new 追加，签名由服务端把 ~~~~ 展开成用户名与时间。
 */
@Component
export struct WpTalkPage {
  private param: WpPageParam | null = WpNav.pendingTalk;
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @State loading: boolean = true;
  @State doc: WpWikiDoc = new WpWikiDoc();
  @State hasTalk: boolean = true;
  @State sheetOn: boolean = false;
  /** new=发起新话题，reply=回复已有话题 */
  @State sheetMode: string = 'new';
  @State heading: string = '';
  @State body: string = '';
  @State topics: WpParseSection[] = [];
  @State replyIndex: string = '';
  @State replyTitle: string = '';
  @State busy: boolean = false;
  @State msg: string = '';
  private anchor: WpBodyAnchor = new WpBodyAnchor();
  private scroller: Scroller = new Scroller();
  private lang: string = 'zh';
  private title: string = '';

  aboutToAppear(): void {
    WpAuth.load();
    const p: WpPageParam | null = this.param;
    if (p !== null) {
      this.lang = p.lang;
      this.title = p.title;
      this.load();
    } else {
      this.loading = false;
      this.hasTalk = false;
    }
  }

  private async load(): Promise<void> {
    this.loading = true;
    const payload: WpParsePayload | null = await WpWiki.talkDoc(this.lang, this.title);
    const html: string = (payload !== null && payload.text !== undefined) ? payload.text : '';
    if (html.length === 0) {
      this.doc = new WpWikiDoc();
      this.hasTalk = false;
      this.topics = [];
    } else {
      this.doc = WpWikiDocParser.parse(html);
      this.hasTalk = this.doc.blocks.length > 0;
      const parsed: WpParseSection[] = payload !== null && payload.sections !== undefined ? payload.sections : [];
      const out: WpParseSection[] = [];
      for (let i = 0; i < parsed.length; i++) {
        const sec: WpParseSection = parsed[i];
        const line: string = (sec.line ?? '').trim();
        // 只列一级话题标题（wikitext 的 == 标题在 parse 里 toclevel=1），回复时直接在该话题小节末尾追加
        if (line.length > 0 && sec.toclevel === 1 && (sec.index ?? '').length > 0) {
          out.push(sec);
        }
      }
      this.topics = out;
    }
    this.loading = false;
  }

  private openCompose(mode: string): void {
    this.sheetMode = mode;
    this.msg = WpAuth.signedIn() ? '' : '先登录才能发言';
    if (mode === 'reply') {
      if (this.topics.length === 0) {
        this.msg = '还没有可回复的话题，先发起一个讨论';
        return;
      }
      let hit: boolean = false;
      for (let i = 0; i < this.topics.length; i++) {
        if (this.topics[i].index === this.replyIndex) {
          hit = true;
          break;
        }
      }
      if (!hit) {
        this.replyIndex = this.topics[0].index ?? '';
        this.replyTitle = this.topics[0].line ?? '';
      }
    }
    this.sheetOn = true;
  }

  private pickTopic(sec: WpParseSection): void {
    this.replyIndex = sec.index ?? '';
    this.replyTitle = sec.line ?? '';
    WpHaptic.tap();
  }

  private async submit(): Promise<void> {
    if (this.busy) {
      return;
    }
    const b: string = this.body.trim();
    if (this.sheetMode === 'reply') {
      if (this.replyIndex.length === 0) {
        this.msg = '先选一个要回复的话题';
        return;
      }
      if (b.length === 0) {
        this.msg = '回复内容不能为空';
        return;
      }
      if (!WpAuth.signedIn()) {
        this.msg = '先登录才能发言';
        return;
      }
      this.busy = true;
      this.msg = '正在回复…';
      const err: string = await WpWiki.replyTopic(this.lang, this.title, this.replyIndex, b);
      this.busy = false;
      if (err.length > 0) {
        this.msg = err;
        return;
      }
      this.msg = '';
      this.body = '';
      this.sheetOn = false;
      WpHaptic.tap();
      this.load();
      return;
    }
    const h: string = this.heading.trim();
    if (h.length === 0 || b.length === 0) {
      this.msg = '标题和正文都要填';
      return;
    }
    if (!WpAuth.signedIn()) {
      this.msg = '先登录才能发言';
      return;
    }
    this.busy = true;
    this.msg = '正在提交…';
    const err: string = await WpWiki.addTopic(this.lang, this.title, h, b);
    this.busy = false;
    if (err.length > 0) {
      this.msg = err;
      return;
    }
    this.msg = '';
    this.heading = '';
    this.body = '';
    this.sheetOn = false;
    WpHaptic.tap();
    this.load();
  }

  @Builder
  header() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Column({ space: 2 }) {
        Text('讨论')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
          .letterSpacing(-0.3)
        Text(this.title)
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  composeSheet() {
    Column({ space: 12 }) {
      Row() {
        Text(this.sheetMode === 'reply' ? '回复话题' : '发起讨论')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 20, right: 56, top: 10 })

      if (this.sheetMode === 'reply') {
        Text('回复到：' + (this.replyTitle.length > 0 ? this.replyTitle : '选择一个话题'))
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: 20, right: 20 })
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.topics, (sec: WpParseSection) => {
              Text(sec.line ?? '')
                .fontSize(12)
                .fontColor(this.replyIndex === (sec.index ?? '')
                  ? $r('app.color.wp_on_brand') : $r('sys.color.font_primary'))
                .height(32)
                .padding({ left: 12, right: 12 })
                .borderRadius(16)
                .backgroundColor(this.replyIndex === (sec.index ?? '')
                  ? $r('app.color.wp_brand') : $r('sys.color.comp_background_tertiary'))
                .maxLines(1)
                .onClick(() => {
                  this.pickTopic(sec);
                })
            }, (sec: WpParseSection) => 'tp_' + (sec.index ?? '') + '_' + (sec.index === this.replyIndex ? '1' : '0'))
          }
          .padding({ left: 20, right: 20 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .align(Alignment.Start)
      } else {
        TextInput({ placeholder: '话题标题', text: this.heading })
          .height(44)
          .fontSize(15)
          .borderRadius(12)
          .backgroundColor($r('sys.color.comp_background_secondary'))
          .margin({ left: 20, right: 20 })
          .onChange((v: string) => {
            this.heading = v;
          })
      }

      TextArea({ placeholder: this.sheetMode === 'reply' ? '写回复…（会自动附上你的签名）' : '写点什么…（会自动附上你的签名）', text: this.body })
        .height(this.sheetMode === 'reply' ? 170 : 150)
        .fontSize(14)
        .borderRadius(12)
        .backgroundColor($r('sys.color.comp_background_secondary'))
        .margin({ left: 20, right: 20 })
        .onChange((v: string) => {
          this.body = v;
        })

      if (this.msg.length > 0) {
        Text(this.msg)
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .padding({ left: 20, right: 20 })
      }

      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .fontColor($r('sys.color.font_primary'))
          .backgroundColor($r('sys.color.comp_background_secondary'))
          .borderRadius(22)
          .onClick(() => {
            this.sheetOn = false;
          })
        Button(this.busy ? '提交中…' : (this.sheetMode === 'reply' ? '回复' : '发布'))
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .fontColor($r('app.color.wp_on_brand'))
          .backgroundColor($r('app.color.wp_brand'))
          .borderRadius(22)
          .enabled(!this.busy)
          .onClick(() => {
            this.submit();
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: this.bottomInset + 16 })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Bottom }) {
        if (this.loading) {
          Column({ space: 10 }) {
            LoadingProgress()
              .width(30)
              .height(30)
              .color($r('app.color.wp_brand'))
            Text('正在读取讨论页…')
              .fontSize(12)
              .fontColor($r('sys.color.font_secondary'))
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
        } else if (!this.hasTalk) {
          Column({ space: 12 }) {
            WpIcon({ iconName: 'copyright', iconSize: 36, iconColor: $r('sys.color.font_tertiary') })
            Text('这个条目还没有讨论页')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
            Text('你可以开第一个话题')
              .fontSize(13)
              .fontColor($r('sys.color.font_secondary'))
            Button('发起讨论')
              .height(42)
              .fontSize(15)
              .fontColor($r('app.color.wp_on_brand'))
              .backgroundColor($r('app.color.wp_brand'))
              .borderRadius(21)
              .margin({ top: 6 })
              .onClick(() => {
                this.openCompose('new');
              })
          }
          .width('100%')
          .height('100%')
          .padding({ left: 24, right: 24 })
          .justifyContent(FlexAlign.Center)
        } else {
          WpArticleBody({
            doc: this.doc,
            anchor: this.anchor,
            scroller: this.scroller,
            title: '',
            desc: '',
            // NavDestination 的 STACK 标题栏是盖在内容上的，正文得自己让出 56vp，否则第一段会顶到状态栏和标题下面
            headerPad: 56,
            onLink: (href: string) => {
              const cut: number = href.indexOf('#');
              let t: string = cut >= 0 ? href.substring(0, cut) : href;
              if (t.startsWith('./') || t.startsWith('/wiki/') || t.startsWith('wiki/')) {
                t = t.replace('./', '').replace('/wiki/', '').replace('wiki/', '');
              }
              if (t.length > 0 && t.indexOf('http') !== 0) {
                try {
                  t = decodeURIComponent(t).replace(/_/g, ' ');
                } catch (err) {
                  t = t;
                }
                WpNav.openArticle(new WpArticleParam(t, this.lang, '', ''));
              }
            }
          })
            .width('100%')
            .height('100%')
        }

        Row({ space: 10 }) {
          if (this.hasTalk && this.topics.length > 0) {
            Row({ space: 6 }) {
              WpIcon({ iconName: 'text', iconSize: 16, iconColor: $r('app.color.wp_brand') })
              Text('回复话题')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.wp_brand'))
            }
            .height(46)
            .padding({ left: 18, right: 18 })
            .borderRadius(23)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .border({ width: 1, color: $r('sys.color.comp_divider') })
            .onClick(() => {
              this.openCompose('reply');
            })
          }
          Row({ space: 8 }) {
            WpIcon({ iconName: 'plus', iconSize: 18, iconColor: '#FFFFFF' })
            Text('发起讨论')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.wp_on_brand'))
          }
          .height(46)
          .padding({ left: 20, right: 20 })
          .borderRadius(23)
          .backgroundColor($r('app.color.wp_brand'))
          .onClick(() => {
            this.openCompose('new');
          })
        }
        .margin({ bottom: this.bottomInset + 18 })
      }
      .width('100%')
      .height('100%')
    }
    .title(this.header(), {
      barStyle: BarStyle.STACK,
      scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR },
      systemMaterial: wpImmersiveMaterial(this.material)
    })
    .hideBackButton(true)
    .bindSheet(this.sheetOn, this.composeSheet(), {
      height: 420,
      dragBar: true,
      showClose: true,
      preferType: SheetType.BOTTOM,
      onDisappear: () => {
        this.sheetOn = false;
      }
    })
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
