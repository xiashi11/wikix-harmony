import { WpNav, WpDiffParam } from '../common/WpNav';
import { WpBackButton } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpApi } from '../model/WpApi';
import { WpWiki } from '../model/WpWiki';
import { WpRevision } from '../model/WpModels';

/** 一段行内 diff：kind 0=原文 1=删除 2=新增 */
class DiffSeg {
  text: string = '';
  kind: number = 0;

  constructor(text: string, kind: number) {
    this.text = text;
    this.kind = kind;
  }
}

/** 一行 diff：kind 0=行号头 1=未改动 2=有改动 */
class DiffLine {
  kind: number = 1;
  header: string = '';
  plain: string = '';
  segs: DiffSeg[] = [];

  constructor(kind: number, header: string, plain: string, segs: DiffSeg[]) {
    this.kind = kind;
    this.header = header;
    this.plain = plain;
    this.segs = segs;
  }
}

/**
 * 版本对比页：diff 由服务端 action=compare（difftype=inline）生成，官方也是服务端算 diff。
 * 服务端回的是 div.mw-diff-inline-* 片段，这里直接解析成原生段落渲染，
 * 不再挂 Web 组件——模拟器上冷启动 ArkWeb 会卡主线程 6s+，直接触发 appfreeze。
 */
@Component
export struct WpDiffPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @State lines: DiffLine[] = [];
  @State loading: boolean = true;
  @State failed: string = '';
  /** 目标版本的作者与父版本：感谢/撤销/回退要用 */
  @State meta: WpRevision | null = null;
  @State acting: boolean = false;
  @State actMsg: string = '';
  private lang: string = 'zh';
  private title: string = '';
  private fromRev: number = 0;
  private toRev: number = 0;
  private static COL_DEL: string = '#D64545';
  private static COL_INS: string = '#1F8F52';

  aboutToAppear(): void {
    const param: WpDiffParam | null = WpNav.pendingDiff;
    if (param !== null) {
      this.lang = param.lang;
      this.title = param.title;
      this.fromRev = param.fromRev;
      this.toRev = param.toRev;
    }
    this.load();
    this.loadMeta();
  }

  private async loadMeta(): Promise<void> {
    this.meta = await WpApi.revision(this.lang, this.toRev);
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  private async doThank(): Promise<void> {
    if (this.acting) {
      return;
    }
    this.acting = true;
    this.actMsg = '正在发送感谢…';
    const err: string = await WpWiki.thank(this.lang, this.toRev);
    this.acting = false;
    if (err.length > 0) {
      this.actMsg = err;
      return;
    }
    this.actMsg = '';
    this.toast('已感谢 ' + (this.meta !== null && (this.meta.user ?? '').length > 0 ? this.meta.user ?? '' : '作者'));
  }

  private confirmUndo(): void {
    if (this.acting || this.meta === null) {
      return;
    }
    const author: string = this.meta.user ?? '该用户';
    this.getUIContext().showAlertDialog({
      title: '撤销这次编辑',
      message: '将撤销 ' + author + ' 的 #' + this.toRev.toString() + ' 修订，并生成一条新的还原编辑。',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '撤销',
        fontColor: '#C9302C',
        action: () => {
          this.doUndo();
        }
      }
    });
  }

  private async doUndo(): Promise<void> {
    if (this.meta === null) {
      return;
    }
    this.acting = true;
    this.actMsg = '正在撤销…';
    const err: string = await WpWiki.undo(this.lang, this.title, this.toRev, this.meta.parentid ?? 0);
    this.acting = false;
    if (err.length > 0) {
      this.actMsg = err;
      return;
    }
    this.actMsg = '';
    this.toast('已撤销这次编辑');
  }

  private confirmRollback(): void {
    if (this.acting || this.meta === null) {
      return;
    }
    const author: string = this.meta.user ?? '';
    this.getUIContext().showAlertDialog({
      title: '回退连续编辑',
      message: '将回退 ' + author + ' 最近连续的编辑（需要回退权限）。',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '回退',
        fontColor: '#C9302C',
        action: () => {
          this.doRollback();
        }
      }
    });
  }

  private async doRollback(): Promise<void> {
    if (this.meta === null) {
      return;
    }
    this.acting = true;
    this.actMsg = '正在回退…';
    const err: string = await WpWiki.rollback(this.lang, this.title, this.meta.user ?? '');
    this.acting = false;
    if (err.length > 0) {
      this.actMsg = err;
      return;
    }
    this.actMsg = '';
    this.toast('已回退 ' + (this.meta.user ?? '') + ' 的编辑');
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.failed = '';
    this.lines = [];
    const body: string = await WpApi.compare(this.lang, this.fromRev, this.toRev);
    this.loading = false;
    if (body.length === 0) {
      this.failed = '这两个版本之间没有差异，或对比没有生成出来（多半是网络断了）。';
      return;
    }
    const parsed: DiffLine[] = this.parse(body);
    if (parsed.length === 0) {
      this.failed = '对比结果解析不出来，返回再进来一次试试。';
      return;
    }
    this.lines = parsed;
  }

  private dec(s: string): string {
    let out: string = s.replace(new RegExp('&lt;', 'g'), '<')
      .replace(new RegExp('&gt;', 'g'), '>')
      .replace(new RegExp('&quot;', 'g'), '"')
      .replace(new RegExp('&#0?39;', 'g'), '\'')
      .replace(new RegExp('&#160;', 'g'), ' ')
      .replace(new RegExp('&nbsp;', 'g'), ' ');
    // 其余数字实体 &#123; 统一转成字符
    const re: RegExp = new RegExp('&#(\\d+);', 'g');
    let m: RegExpExecArray | null = re.exec(out);
    while (m !== null) {
      const code: number = Number(m[1]);
      const ch: string = isNaN(code) || code <= 0 || code > 0xFFFF ? '' : String.fromCharCode(code);
      out = out.substring(0, m.index) + ch + out.substring(m.index + m[0].length);
      re.lastIndex = m.index + ch.length;
      m = re.exec(out);
    }
    return out.replace(new RegExp('&amp;', 'g'), '&');
  }

  private strip(s: string): string {
    return s.replace(new RegExp('<[^>]+>', 'g'), '');
  }

  private parse(body: string): DiffLine[] {
    const out: DiffLine[] = [];
    const re: RegExp = new RegExp('<div class="mw-diff-inline-([a-z]+)">([\\s\\S]*?)</div>', 'g');
    const reSeg: RegExp = new RegExp('<del[^>]*>([\\s\\S]*?)</del>|<ins[^>]*>([\\s\\S]*?)</ins>', 'g');
    let m: RegExpExecArray | null = re.exec(body);
    while (m !== null) {
      const cls: string = m[1];
      const inner: string = m[2];
      if (cls === 'header') {
        out.push(new DiffLine(0, this.dec(this.strip(inner)), '', []));
      } else if (cls === 'context') {
        out.push(new DiffLine(1, '', this.dec(this.strip(inner)), []));
      } else {
        const segs: DiffSeg[] = [];
        let last: number = 0;
        let mm: RegExpExecArray | null = reSeg.exec(inner);
        while (mm !== null) {
          if (mm.index > last) {
            segs.push(new DiffSeg(this.dec(this.strip(inner.substring(last, mm.index))), 0));
          }
          const delText: string = mm[1] === undefined ? '' : mm[1];
          const insText: string = mm[2] === undefined ? '' : mm[2];
          if (delText.length > 0) {
            segs.push(new DiffSeg(this.dec(this.strip(delText)), 1));
          } else if (insText.length > 0) {
            segs.push(new DiffSeg(this.dec(this.strip(insText)), 2));
          }
          last = reSeg.lastIndex;
          mm = reSeg.exec(inner);
        }
        if (last < inner.length) {
          segs.push(new DiffSeg(this.dec(this.strip(inner.substring(last))), 0));
        }
        out.push(new DiffLine(2, '', '', segs));
      }
      m = re.exec(body);
    }
    return out;
  }

  @Builder
  header() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Column({ space: 1 }) {
        Text('版本对比')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
          .letterSpacing(-0.3)
        Text('#' + this.fromRev.toString() + ' → #' + this.toRev.toString())
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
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
  legend() {
    Row({ space: 14 }) {
      Row({ space: 5 }) {
        Column()
          .width(10)
          .height(10)
          .borderRadius(2)
          .backgroundColor(WpDiffPage.COL_DEL)
        Text('删除')
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
      }
      Row({ space: 5 }) {
        Column()
          .width(10)
          .height(10)
          .borderRadius(2)
          .backgroundColor(WpDiffPage.COL_INS)
        Text('新增')
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
      }
      Blank()
      Text(this.title)
        .fontSize(11)
        .fontColor($r('sys.color.font_tertiary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 180 })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 6, bottom: 8 })
  }

  @Builder
  lineView(line: DiffLine) {
    if (line.kind === 0) {
      Text(line.header)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_tertiary'))
        .padding({ top: 10, bottom: 2 })
        .width('100%')
    } else {
      Text() {
        if (line.kind === 1) {
          Span(line.plain)
            .fontColor($r('sys.color.font_primary'))
        } else {
          ForEach(line.segs, (seg: DiffSeg, idx: number) => {
            if (seg.kind === 1) {
              Span(seg.text)
                .fontColor(WpDiffPage.COL_DEL)
                .decoration({ type: TextDecorationType.LineThrough, color: WpDiffPage.COL_DEL })
            } else if (seg.kind === 2) {
              Span(seg.text)
                .fontColor(WpDiffPage.COL_INS)
                .fontWeight(FontWeight.Medium)
            } else {
              Span(seg.text)
                .fontColor($r('sys.color.font_primary'))
            }
          }, (seg: DiffSeg, idx: number) => 'seg_' + idx.toString() + '_' + seg.kind.toString() + '_' + seg.text)
        }
      }
      .fontSize(13)
      .lineHeight(21)
      .width('100%')
      .padding(line.kind === 2 ? 8 : 2)
      .borderRadius(8)
      .backgroundColor(line.kind === 2 ? $r('sys.color.comp_background_secondary') : Color.Transparent)
      .copyOption(CopyOptions.LocalDevice)
    }
  }

  build() {
    NavDestination() {
      Column() {
        Column().width('100%').height(56 + this.topInset)

        if (this.loading) {
          Column({ space: 10 }) {
            LoadingProgress()
              .width(30)
              .height(30)
              .color($r('app.color.wp_brand'))
            Text('正在生成对比…')
              .fontSize(12)
              .fontColor($r('sys.color.font_secondary'))
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.failed.length > 0) {
          Column({ space: 10 }) {
            Text(this.failed)
              .fontSize(13)
              .lineHeight(20)
              .fontColor($r('sys.color.font_secondary'))
              .textAlign(TextAlign.Center)
              .padding({ left: 30, right: 30 })
            Button('重试')
              .height(38)
              .fontSize(14)
              .fontColor($r('app.color.wp_on_brand'))
              .backgroundColor($r('app.color.wp_brand'))
              .borderRadius(19)
              .margin({ top: 4 })
              .onClick(() => {
                this.load();
              })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          this.legend()
          Scroll() {
            Column({ space: 4 }) {
              ForEach(this.lines, (line: DiffLine, idx: number) => {
                this.lineView(line)
              }, (line: DiffLine, idx: number) => 'dl_' + idx.toString() + '_' + line.kind.toString() + '_' +
                (line.kind === 0 ? line.header : (line.kind === 1 ? line.plain : line.segs.length.toString())))
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({ left: 14, right: 14, top: 2, bottom: 24 + this.bottomInset })
          }
          .width('100%')
          .layoutWeight(1)
          .align(Alignment.Top)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }

        if (this.meta !== null) {
          Column({ space: 6 }) {
            Row({ space: 8 }) {
              Column({ space: 1 }) {
                Text('新版本 #' + this.toRev.toString())
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('sys.color.font_primary'))
                Text((this.meta.user ?? '') + (this.meta.anon === true ? '（未注册）' : ''))
                  .fontSize(11)
                  .fontColor($r('sys.color.font_secondary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Text('感谢')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.wp_brand'))
                .padding({ left: 10, right: 10, top: 8, bottom: 8 })
                .onClick(() => {
                  this.doThank();
                })
              if ((this.meta.parentid ?? 0) > 0) {
                Text('撤销')
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#C9302C')
                  .padding({ left: 8, right: 8, top: 8, bottom: 8 })
                  .onClick(() => {
                    this.confirmUndo();
                  })
              }
              Text('回退')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor('#C9302C')
                .padding({ left: 8, right: 4, top: 8, bottom: 8 })
                .onClick(() => {
                  this.confirmRollback();
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            if (this.actMsg.length > 0) {
              Text(this.actMsg)
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
            }
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 10, bottom: 8 })
          .backgroundColor($r('sys.color.comp_background_list_card'))
          .border({ width: { top: 0.5 }, color: $r('sys.color.comp_divider') })
        }

        Column().height(this.bottomInset)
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