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

/** 段落里一段链接占用的字符区间（下标基于段落纯文本），长按命中用 */
export class WpLinkRange {
  start: number;
  end: number;
  href: string;

  constructor(start: number, end: number, href: string) {
    this.start = start;
    this.end = end;
    this.href = href;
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
  /** 点正文里的脚注上标 [1]：把 href 与记号文本交给页面去查脚注正文 */
  onRef: (href: string, label: string) => void = () => {
  };
  /** 长按链接 →「在新标签页打开」：把原始 href 交给页面解析标题并开标签 */
  onNewTab: (href: string) => void = () => {
  };
  /** 长按链接 →「复制链接」：由页面拼成完整 URL 再写剪贴板 */
  onCopyLink: (href: string) => void = () => {
  };
  onHeadVisible: (visible: boolean) => void = () => {
  };
  /** 当前所在章节锚点（滚动联动目录高亮） */
  onSection: (anchorId: string) => void = () => {
  };
  private lastSection: string = '';
  /** 最近一次文本选择的区间（下标基于该段纯文本），菜单据此判断长按是否落在链接上 */
  private selA: number = -1;
  private selB: number = -1;
  onScrollY: (y: number) => void = () => {
  };
  /** 长按选词后点「维基词典」：把选中的词交给页面去查释义 */
  onDefine: (word: string) => void = () => {
  };
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpFontScale') fontScale: number = 1.0;
  @StorageProp('wpImagesOn') showImages: boolean = true;
  @StorageProp('wpImageDim') imageDim: boolean = false;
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
    return this.dark ? '#8FB6FF' : '#3866D6';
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

  /** 解析器插的单元格分隔标记（U+0002）：渲染成间隔点，而不是当文字显示 */
  private isCellSep(t: string): boolean {
    return t === '\u0002';
  }

  /** 表格/信息框的值单元格：拼成 Span，脚注上标也能点开 */
  @Builder
  cellValue(cells: WpSeg[], from: number, size: number, prefix: string) {
    ForEach(cells, (s: WpSeg, j: number) => {
      if (j >= from) {
        if (this.isCellSep(s.text)) {
          if (j > from) {
            Span(' · ')
              .fontSize(size)
              .fontColor(this.faintColor())
          }
        } else {
          this.richSpan(s.text, size, s.href.length > 0 ? this.linkColor() : this.textColor(), s.bold,
            s.italic, s.href, prefix + '_' + j.toString())
        }
      }
    }, (s: WpSeg, j: number) => prefix + '_k' + j.toString())
  }

  /** 这一行是否还有第二个单元格（出现分隔标记即算） */
  private hasValueCell(cells: WpSeg[]): boolean {
    for (const c of cells) {
      if (this.isCellSep(c.text)) {
        return true;
      }
    }
    return false;
  }

  private joinCells(cells: WpSeg[], from: number): string {
    let out: string = '';
    for (let i: number = from; i < cells.length; i++) {
      if (this.isCellSep(cells[i].text)) {
        continue;
      }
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
  private hlParts(t: string | undefined, q: string | undefined): WpHl[] {
    const out: WpHl[] = [];
    // 解析产物里个别 span 的 text 可能缺失，这里兜底，避免 length of undefined
    const tt: string = t === undefined || t === null ? '' : t;
    const qq: string = q === undefined || q === null ? '' : q;
    if (qq.length === 0 || tt.length === 0) {
      out.push(new WpHl(tt, false));
      return out;
    }
    const low: string = tt.toLowerCase();
    const ql: string = qq.toLowerCase();
    let i: number = 0;
    while (i < tt.length) {
      const at: number = low.indexOf(ql, i);
      if (at < 0) {
        out.push(new WpHl(tt.substring(i), false));
        break;
      }
      if (at > i) {
        out.push(new WpHl(tt.substring(i, at), false));
      }
      out.push(new WpHl(tt.substring(at, at + qq.length), true));
      i = at + qq.length;
    }
    return out;
  }

  /** 脚注上标：[1] 这类 href 走脚注卡，其余链接照旧 */
  private isCiteHref(href: string): boolean {
    return href.indexOf('cite') >= 0 || href.indexOf('note-') >= 0;
  }

  /** 记号本身长得就是 [1] / [2a]：单元格里 href 会被截断，这里靠形状兜底 */
  private isCiteLabel(text: string): boolean {
    return /^\[[0-9a-zA-Z]{1,4}\]$/.test(text.trim());
  }

  private isCite(href: string, text: string): boolean {
    return this.isCiteHref(href) || this.isCiteLabel(text);
  }

  private citeSize(size: number, href: string, text: string): number {
    return this.isCite(href, text) ? Math.round(size * 0.72) : size;
  }

  private segTap(href: string, text: string): void {
    if (this.isCite(href, text)) {
      this.onRef(href, text);
    } else if (href.length > 0) {
      this.onLink(href);
    }
  }

  /** 正文里一个文字片段（可能带链接/加粗/斜体），关键词命中时铺底色 */
  @Builder
  richSpan(t: string, size: number, color: string, bold: boolean, italic: boolean, href: string,
    keyPrefix: string) {
    ForEach(this.hlParts(t, this.findQuery), (p: WpHl, i: number) => {
      Span(p.text)
        .fontSize(this.citeSize(size, href, t))
        .fontColor(p.hit ? this.hitInk() : (this.isCite(href, t) ? this.linkColor() : color))
        .fontWeight(p.hit || bold ? FontWeight.Bold : FontWeight.Normal)
        .fontStyle(italic ? FontStyle.Italic : FontStyle.Normal)
        .onClick(() => {
          this.segTap(href, t);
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
            // 图还没解码出来时先铺一层底色，否则版面像被挖了个白洞
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .draggable(false)
            // 图片调暗（夜间阅读）：只在深色系主题下压暗，白天不压，避免把图看灰
            .opacity(this.imageDim && this.dark ? 0.62 : 1)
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
      Column() {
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
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8, bottom: 8 })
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
                if (this.hasValueCell(cells)) {
                  Text(this.joinCells(cells, 1))
                    .fontSize(12 * this.fontScale)
                    .fontColor(this.faintColor())
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Center)
              .padding({ top: 11, bottom: 11 })
              .border({ width: { bottom: 0.5 }, color: this.dividerColor() })
            } else if (!this.hasValueCell(cells) && b.kind === 'infobox' && this.isSectionRow(cells[0].text)) {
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
                  .fontColor(this.hasValueCell(cells) || b.kind === 'table' ? this.faintColor() : this.textColor())
                  .width(this.hasValueCell(cells) ? '34%' : '100%')
                  .lineHeight(20 * this.fontScale)
                  .padding({ top: 7, bottom: 7 })
                if (this.hasValueCell(cells)) {
                  Text() {
                    this.cellValue(cells, 1, (b.kind === 'infobox' ? 13.5 : 13) * this.fontScale,
                      'rv' + idx.toString() + '_' + r.toString())
                  }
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

  /** 段落纯文本：给「长按选词」的选中区间做下标切片 */
  private paraText(b: WpBlock): string {
    let out: string = '';
    for (const s of b.segs) {
      out += s.text;
    }
    return out;
  }

  /** 段落里每段链接占的字符区间：长按落在链接上时改出「新标签/复制链接」 */
  private paraLinks(b: WpBlock): WpLinkRange[] {
    const out: WpLinkRange[] = [];
    let at: number = 0;
    for (const s of b.segs) {
      if (s.href.length > 0) {
        out.push(new WpLinkRange(at, at + s.text.length, s.href));
      }
      at += s.text.length;
    }
    return out;
  }

  /** 选区完全落在某段链接里 → 返回那段链接，否则 null */
  private linkAt(links: WpLinkRange[], s: number, e: number): WpLinkRange | null {
    if (s < 0 || e < 0) {
      return null;
    }
    const from: number = Math.min(s, e);
    const to: number = Math.max(s, e);
    for (const l of links) {
      if (from >= l.start && to <= l.end) {
        return l;
      }
    }
    return null;
  }

  /** 系统文本选择菜单：长按链接出链接菜单，长按普通文字追加「维基词典」 */
  private defineMenu(b: WpBlock): EditMenuOptions {
    const plain: string = this.paraText(b);
    const links: WpLinkRange[] = this.paraLinks(b);
    const menu: EditMenuOptions = {
      onCreateMenu: (items: Array<TextMenuItem>): Array<TextMenuItem> => {
        // 长按落在链接上：换成官方 iOS 同款链接菜单（打开/复制），不再出现查词项
        const hit: WpLinkRange | null = this.linkAt(links, this.selA, this.selB);
        if (hit !== null) {
          return [
            { content: '在新标签页打开', id: TextMenuItemId.of('wxNewTab') },
            { content: '复制链接', id: TextMenuItemId.of('wxCopyLink') }
          ];
        }
        const out: Array<TextMenuItem> = [];
        for (const it of items) {
          out.push(it);
        }
        out.push({ content: '维基词典', id: TextMenuItemId.of('wxDefine') });
        return out;
      },
      onMenuItemClick: (item: TextMenuItem, range: TextRange): boolean => {
        const s: number = range.start === undefined ? 0 : range.start;
        const e: number = range.end === undefined ? 0 : range.end;
        if (item.id.equals(TextMenuItemId.of('wxNewTab')) || item.id.equals(TextMenuItemId.of('wxCopyLink'))) {
          let hit: WpLinkRange | null = this.linkAt(links, s, e);
          if (hit === null) {
            hit = this.linkAt(links, this.selA, this.selB);
          }
          if (hit === null) {
            return false;
          }
          if (item.id.equals(TextMenuItemId.of('wxNewTab'))) {
            this.onNewTab(hit.href);
          } else {
            this.onCopyLink(hit.href);
          }
          return true;
        }
        if (!item.id.equals(TextMenuItemId.of('wxDefine'))) {
          return false;
        }
        const from: number = Math.max(0, Math.min(s, e));
        const to: number = Math.min(plain.length, Math.max(s, e));
        if (to <= from) {
          return false;
        }
        let w: string = plain.substring(from, to).trim();
        // 选中常带标点，剥掉再查，避免 Wiktionary 查不到
        w = w.replace(/^[，。、；：！？…—\-“”‘’（）()《》〈〉「」·,.;:!?]+/g, '');
        w = w.replace(/[，。、；：！？…—\-“”‘’（）()《》〈〉「」·,.;:!?]+$/g, '');
        if (w.length === 0) {
          return false;
        }
        this.onDefine(w);
        return true;
      }
    };
    return menu;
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
    // 长按选词：系统选择手柄 + 复制菜单，菜单里多一项「维基词典」
    .copyOption(CopyOptions.LocalDevice)
    .editMenuOptions(this.defineMenu(b))
    // 记下选区：长按落在链接上时菜单要换成「在新标签页打开 / 复制链接」
    .onTextSelectionChange((s: number, e: number) => {
      this.selA = s;
      this.selB = e;
    })
  }

  build() {
    Scroll(this.scroller) {
      Column() {
        // 首屏把正文推到标题栏下方（查找栏展开时改由查找栏占位）
        // headerPad 传 0 表示页面已自行让出标题栏（讨论页这类），不再重复留白
        Column()
          .width('100%')
          .height(this.headerPad > 0 ? this.headerPad + this.topInset : 0)
        // 文章头：大标题 + 描述（原生排版，与官方 App 一致）
        // 讨论页这类不带标题的场景传空串，这里整块不渲染，避免空标题占一大截
        if (this.title.length > 0) {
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
        }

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
