import { WpBlock, WpSeg, WpWikiDoc } from '../common/WpWikiDoc';
import { WpApi } from '../model/WpApi';

/** 正文滚动锚点：把每个块的纵向位置回报给页面，供目录跳转 */
export class WpBodyAnchor {
  /** 锚点 id → 二级标题的纵向位置 */
  byAnchor: Record<string, number> = {};
  /** 块下标 → 块的纵向位置（条目内查找跳转用） */
  byBlock: Record<number, number> = {};
}

/** 查找命中的文字片段：hit 为 true 时铺一层底色 */
export class WpHl {
  text: string;
  hit: boolean;

  constructor(text: string, hit: boolean) {
    this.text = text;
    this.hit = hit;
  }
}

@Component
export struct WpArticleBody {
  doc: WpWikiDoc = new WpWikiDoc();
  anchor: WpBodyAnchor = new WpBodyAnchor();
  scroller: Scroller = new Scroller();
  /** 条目内查找：关键词（命中片段铺底色） */
  @Prop findQuery: string = '';
  /** 正文顶部留白：常规态让出标题栏，查找栏展开时让位给查找栏 */
  @Prop headerPad: number = 56;
  /** 自累计的滚动位置（vp） */
  private scrollAcc: number = 0;
  title: string = '';
  desc: string = '';
  onLink: (href: string) => void = () => {
  };
  onImage: (url: string, caption: string) => void = () => {
  };
  onHeadVisible: (visible: boolean) => void = () => {
  };
  /** 当前所在章节锚点（滚动联动目录高亮） */
  onSection: (anchorId: string) => void = () => {
  };
  private lastSection: string = '';
  onScrollY: (y: number) => void = () => {
  };
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpFontScale') fontScale: number = 1.0;
  @StorageProp('wpShowImages') showImages: boolean = true;
  @StorageProp('wpDark') dark: boolean = false;

  private textColor(): string {
    return this.dark ? '#F2F4F8' : '#14181D';
  }

  private subTextColor(): string {
    return this.dark ? '#B6BDC8' : '#4A525C';
  }

  private faintColor(): string {
    return this.dark ? '#8A93A0' : '#727A85';
  }

  private linkColor(): string {
    return '#3866D6';
  }

  private dividerColor(): string {
    return this.dark ? '#252C35' : '#EBEDF0';
  }

  private bodySize(): number {
    return 16.5 * this.fontScale;
  }

  /** 用锚点实测位置反推当前章节：取最后一个「已经滚过探针线」的二级标题 */
  private syncSection(): void {
    const probe: number = this.scrollAcc + this.topInset + 96;
    let best: string = '';
    let bestY: number = -1;
    const keys: string[] = Object.keys(this.anchor.byAnchor);
    for (const k of keys) {
      const y: number = this.anchor.byAnchor[k];
      if (y <= probe && y > bestY) {
        bestY = y;
        best = k;
      }
    }
    if (best.length > 0 && best !== this.lastSection) {
      this.lastSection = best;
      this.onSection(best);
    }
  }

  /** 把 from 起的单元格拼成一行值，多值用间隔点分开（原标题/多列值都走这里） */
  private joinCells(cells: WpSeg[], from: number): string {
    let out: string = '';
    for (let i: number = from; i < cells.length; i++) {
      const t: string = cells[i].text.trim().replace(/^[·・]+|[·・]+$/g, '').trim();
      if (t.length === 0) {
        continue;
      }
      out = out.length === 0 ? t : out + ' · ' + t;
    }
    return out;
  }

  /** 信息框里的分组标题行：单列、短、不含数字 */
  private isSectionRow(t: string): boolean {
    return t.length > 0 && t.length <= 10 && !/[0-9０-９]/.test(t);
  }

  /** 命中文字：模拟器上 Span 的背景样式不生效，改用品牌色 + 加粗标出 */
  private hitInk(): string {
    return this.dark ? '#FFC44D' : '#B26A00';
  }

  /** 把一段文字按关键词切成「命中 / 未命中」交替的片段，供 Span 加底色 */
  private hlParts(t: string = '', q: string = ''): WpHl[] {
    const out: WpHl[] = [];
    if (q.length === 0 || t.length === 0) {
      out.push(new WpHl(t, false));
      return out;
    }
    const low: string = t.toLowerCase();
    const ql: string = q.toLowerCase();
    let i: number = 0;
    while (i < t.length) {
      const at: number = low.indexOf(ql, i);
      if (at < 0) {
        out.push(new WpHl(t.substring(i), false));
        break;
      }
      if (at > i) {
        out.push(new WpHl(t.substring(i, at), false));
      }
      out.push(new WpHl(t.substring(at, at + q.length), true));
      i = at + q.length;
    }
    return out;
  }

  /** 正文里一个文字片段（可能带链接/加粗/斜体），关键词命中时铺底色 */
  @Builder
  richSpan(t: string, size: number, color: string, bold: boolean, italic: boolean, href: string,
    keyPrefix: string) {
    ForEach(this.hlParts(t, this.findQuery), (p: WpHl, i: number) => {
      Span(p.text)
        .fontSize(size)
        .fontColor(p.hit ? this.hitInk() : color)
        .fontWeight(p.hit || bold ? FontWeight.Bold : FontWeight.Normal)
        .fontStyle(italic ? FontStyle.Italic : FontStyle.Normal)
        .onClick(() => {
          if (href.length > 0) {
            this.onLink(href);
          }
        })
    }, (p: WpHl, i: number) => keyPrefix + '_' + i.toString())
  }

  /** 没有任何可见内容的块：正文/引文无片段、图无地址也无图注、表无行 */
  private isEmptyBlock(b: WpBlock): boolean {
    if (b.kind === 'p' || b.kind === 'quote' || b.kind === 'h2' || b.kind === 'h3' || b.kind === 'h4') {
      return b.segs.length === 0;
    }
    if (b.kind === 'figure') {
      return b.src.length === 0 && b.caption.length === 0;
    }
    if (b.kind === 'infobox' || b.kind === 'table') {
      return b.rows.length === 0;
    }
    if (b.kind === 'ul' || b.kind === 'ol') {
      return b.items.length === 0;
    }
    return false;
  }

  @Builder
  blockView(b: WpBlock, idx: number) {
    if (b.kind === 'h2') {
      Column() {
        Text() {
          ForEach(b.segs, (s: WpSeg, i: number) => {
            Span(s.text)
              .fontSize(21 * this.fontScale)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.textColor())
          }, (s: WpSeg, i: number) => 'sh2_' + idx + '_' + i)
        }
        .width('100%')
        .lineHeight(29 * this.fontScale)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 30, bottom: 10 })
      .onAreaChange((_o: Area, n: Area) => {
        if (b.anchorId.length > 0) {
          this.anchor.byAnchor[b.anchorId] = Number(n.position.y);
        }
      })
    } else if (b.kind === 'h3' || b.kind === 'h4') {
      Text() {
        ForEach(b.segs, (s: WpSeg, i: number) => {
          Span(s.text)
            .fontSize((b.kind === 'h3' ? 17.5 : 16) * this.fontScale)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.textColor())
        }, (s: WpSeg, i: number) => 'sh3_' + idx + '_' + i)
      }
      .width('100%')
      .lineHeight(25 * this.fontScale)
      .padding({ left: 20, right: 20, top: 20, bottom: 8 })
    } else if (b.kind === 'figure') {
      Column({ space: 8 }) {
        if (this.showImages && b.src.length > 0) {
          Image(WpApi.imageUrl(b.src))
            .width('100%')
            .borderRadius(12)
            .objectFit(ImageFit.Contain)
            .constraintSize({ minHeight: 120 })
            .draggable(false)
            .onClick(() => {
              this.onImage(b.src, b.caption);
            })
        }
        if (b.caption.length > 0) {
          Text(b.caption)
            .fontSize(12.5 * this.fontScale)
            .fontColor(this.faintColor())
            .width('100%')
        }
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 12 })
    } else if (b.kind === 'ul' || b.kind === 'ol') {
      Column({ space: 8 }) {
        ForEach(b.items, (item: WpSeg[], i: number) => {
          Row() {
            Text(b.kind === 'ol' ? (i + 1).toString() + '.' : '·')
              .fontSize(this.bodySize())
              .fontColor(this.faintColor())
              .width(22)
            Text() {
              ForEach(item, (s: WpSeg, j: number) => {
                this.richSpan(s.text, this.bodySize(), s.href.length > 0 ? this.linkColor() : this.textColor(),
                  s.bold, false, s.href, 'li_' + idx.toString() + '_' + i.toString() + '_' + j.toString())
              }, (s: WpSeg, j: number) => 'li_' + idx + '_' + i + '_' + j)
            }
            .layoutWeight(1)
            .lineHeight(26 * this.fontScale)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        }, (item: WpSeg[], i: number) => 'it_' + idx + '_' + i)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 6, bottom: 10 })
    } else if (b.kind === 'quote') {
      // 引文竖线改用左边框：不再用 height('100%') 的占位块，
      // 否则引文为空时那条线会被撑到整个滚动内容的高度（一整屏空白 + 一根长蓝线）
      Text() {
        ForEach(b.segs, (s: WpSeg, i: number) => {
          this.richSpan(s.text, this.bodySize(), this.subTextColor(), false, true, s.href,
            'q_' + idx.toString() + '_' + i.toString())
        }, (s: WpSeg, i: number) => 'q_' + idx + '_' + i + '_q' + this.findQuery.length.toString())
      }
      .width('100%')
      .lineHeight(27 * this.fontScale)
      .padding({ left: 12 })
      .border({ width: { left: 3 }, color: this.linkColor() })
      .margin({ left: 20, right: 20, top: 8, bottom: 8 })
    } else if (b.kind === 'infobox' || b.kind === 'table') {
      Column() {
        Column({ space: 0 }) {
          ForEach(b.rows, (cells: WpSeg[], r: number) => {
            if (b.kind === 'infobox' && r === 0) {
              // 首行是信息框标题：整行居中，后面跟的简称/外文名降一级当副标题
              Column({ space: 3 }) {
                Text(cells[0].text)
                  .fontSize(15.5 * this.fontScale)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.textColor())
                if (cells.length > 1) {
                  Text(this.joinCells(cells, 1))
                    .fontSize(12 * this.fontScale)
                    .fontColor(this.faintColor())
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Center)
              .padding({ top: 11, bottom: 11 })
              .border({ width: { bottom: 0.5 }, color: this.dividerColor() })
            } else if (cells.length === 1 && b.kind === 'infobox' && this.isSectionRow(cells[0].text)) {
              // 信息框里的分组标题（历史 / 技术数据 / 政府 …）：单列、短、不含数字
              Text(cells[0].text)
                .fontSize(13 * this.fontScale)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.subTextColor())
                .width('100%')
                .padding({ top: 12, bottom: 5 })
            } else {
              Row({ space: 8 }) {
                Text(cells[0].text)
                  .fontSize((b.kind === 'infobox' ? 13.5 : 13) * this.fontScale)
                  .fontWeight(b.kind === 'table' && r === 0 ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(cells.length > 1 || b.kind === 'table' ? this.faintColor() : this.textColor())
                  .width(cells.length > 1 ? '34%' : '100%')
                  .lineHeight(20 * this.fontScale)
                  .padding({ top: 7, bottom: 7 })
                if (cells.length > 1) {
                  Text(this.joinCells(cells, 1))
                    .fontSize((b.kind === 'infobox' ? 13.5 : 13) * this.fontScale)
                    .fontColor(this.textColor())
                    .layoutWeight(1)
                    .lineHeight(20 * this.fontScale)
                    .padding({ top: 7, bottom: 7 })
                }
              }
              .width('100%')
              .alignItems(VerticalAlign.Top)
              .border({ width: { bottom: 0.5 }, color: this.dividerColor() })
            }
          }, (cells: WpSeg[], r: number) => 'row_' + idx + '_' + r)
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 4, bottom: 4 })
        .backgroundColor(this.dark ? '#171C22' : '#F5F6F8')
        .borderRadius(12)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 12 })
    } else {
      this.paragraphView(b, idx)
    }
  }

  @Builder
  paragraphView(b: WpBlock, idx: number) {
    Text() {
      ForEach(b.segs, (s: WpSeg, i: number) => {
        this.richSpan(s.text, this.bodySize(), s.href.length > 0 ? this.linkColor() : this.textColor(),
          s.bold, s.italic, s.href, 'pv_' + idx.toString() + '_' + i.toString())
      }, (s: WpSeg, i: number) => 'pv_' + idx + '_' + i + '_' + s.href.length.toString() +
        '_q' + this.findQuery.length.toString())
    }
    .width('100%')
    .lineHeight(28 * this.fontScale)
    .padding({ left: 20, right: 20, top: 6, bottom: 10 })
  }

  build() {
    Scroll(this.scroller) {
      Column() {
        // 首屏把正文推到标题栏下方（查找栏展开时改由查找栏占位）
        Column()
          .width('100%')
          .height(this.headerPad + this.topInset)
        // 文章头：大标题 + 描述（原生排版，与官方 App 一致）
        Column({ space: 8 }) {
          Text(this.title)
            .fontSize(30 * this.fontScale)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.textColor())
            .width('100%')
          if (this.desc.length > 0) {
            Text(this.desc)
              .fontSize(13.5 * this.fontScale)
              .fontColor(this.faintColor())
              .width('100%')
          }
          Divider()
            .color(this.dividerColor())
            .strokeWidth(0.5)
            .margin({ top: 10 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 20, right: 20, top: 6, bottom: 16 })
        // 标题块离开屏幕就收起悬浮工具条，回来就还原（不依赖滚动偏移，本机取不到）
        .onVisibleAreaChange([0.0, 1.0], (isExpanding: boolean, ratio: number) => {
          this.onHeadVisible(ratio > 0.12);
        })

        ForEach(this.doc.blocks, (b: WpBlock, i: number) => {
          if (this.isEmptyBlock(b)) {
            // 空块直接不渲染：既省布局，也避免又出现一条无内容的留白
          } else if (b.kind === 'p') {
            this.paragraphView(b, i)
          } else {
            this.blockView(b, i)
          }
        }, (b: WpBlock, i: number) => 'blk_' + i + '_' + b.kind)

        // 末尾留出让位，避免最后一行被悬浮底栏盖住
        Column()
          .width('100%')
          .height(120 + this.fontScale * 8)
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .onScrollFrameBegin((offset: number, state: ScrollState) => {
      // onDidScroll 的 currentOffset 在本机恒为 0，改用逐帧滚动量自己累计
      this.scrollAcc += offset;
      this.onScrollY(this.scrollAcc);
      this.syncSection();
      return { offsetRemain: offset };
    })
  }
}
