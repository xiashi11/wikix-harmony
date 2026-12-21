import { WpNav, WpFormat, WpPageParam } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpApi } from '../model/WpApi';
import { WpWiki } from '../model/WpWiki';
import { WpRevision } from '../model/WpModels';
import { WpHaptic } from '../common/WpMotion';

/** 一行修订：把「与上一版的字节差」也算好，避免在 @Builder 里做逻辑 */
class WpRevRow {
  rev: WpRevision;
  delta: number;
  known: boolean;

  constructor(rev: WpRevision, delta: number, known: boolean) {
    this.rev = rev;
    this.delta = delta;
    this.known = known;
  }
}

/** 修订摘要来自 wikitext：去掉链接方括号、章节注释符与 HTML 标签，按当前变体显示 */
function cleanRevComment(raw: string): string {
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

/**
 * 修订历史（对应官方 iOS 的 Article History / Android 的 View edit history）。
 * 列表是原生 List，数据来自 action=query&prop=revisions；
 * 选两条之后走 compare 接口进对比页，不在本地算 diff。
 */
@Component
export struct WpRevisionsPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @State rows: WpRevRow[] = [];
  @State visible: WpRevRow[] = [];
  @State loading: boolean = true;
  @State failed: string = '';
  @State selA: number = 0;
  @State selB: number = 0;
  @State query: string = '';
  /** 筛选：all / user / anon / bot，对齐官方「Search or filter edits」 */
  @State filter: string = 'all';
  /** 单条修订的操作面板：感谢 / 撤销 / 回退 */
  @State actionSheet: boolean = false;
  @State actRevId: number = 0;
  @State actParent: number = 0;
  @State actUser: string = '';
  @State actTime: string = '';
  @State actLatest: boolean = false;
  @State actBusy: boolean = false;
  @State actMsg: string = '';
  private lang: string = 'zh';
  private title: string = '';

  aboutToAppear(): void {
    const param: WpPageParam | null = WpNav.pendingRevisions;
    if (param !== null) {
      this.lang = param.lang;
      this.title = param.title;
    }
    this.reload();
  }

  private async reload(): Promise<void> {
    this.loading = true;
    this.failed = '';
    const list: WpRevision[] = await WpApi.revisions(this.lang, this.title, 40);
    this.rows = this.buildRows(list);
    this.loading = false;
    if (list.length === 0) {
      this.failed = '没取到修订记录，可能是网络问题，下拉重试一次。';
    }
    this.rebuildView();
  }

  /** rvprop=flags 的 bot 字段多数维基不返回，补一层用户名约定兜底（Bot / -bot / 机器人） */
  private isBotRev(rev: WpRevision): boolean {
    if (rev.bot === true) {
      return true;
    }
    const u: string = rev.user ?? '';
    return /bot$/i.test(u) || u.indexOf('机器人') >= 0;
  }

  /** 本地筛选：全部 / 注册用户 / 未注册 / 机器人，再按用户、摘要或版本号搜索 */
  private rebuildView(): void {
    const q: string = this.query.trim().toLowerCase();
    const out: WpRevRow[] = [];
    for (let i = 0; i < this.rows.length; i++) {
      const row: WpRevRow = this.rows[i];
      const rev: WpRevision = row.rev;
      const isBot: boolean = this.isBotRev(rev);
      if (this.filter === 'user' && (rev.anon === true || isBot)) {
        continue;
      }
      if (this.filter === 'anon' && rev.anon !== true) {
        continue;
      }
      if (this.filter === 'bot' && !isBot) {
        continue;
      }
      if (q.length > 0) {
        const hay: string = ((rev.user ?? '') + ' ' + cleanRevComment(rev.comment ?? '') + ' ' +
          rev.revid.toString()).toLowerCase();
        if (hay.indexOf(q) < 0) {
          continue;
        }
      }
      out.push(row);
    }
    this.visible = out;
  }

  private countOf(kind: string): number {
    let n: number = 0;
    for (let i = 0; i < this.rows.length; i++) {
      const rev: WpRevision = this.rows[i].rev;
      if (kind === 'all' ||
        (kind === 'user' && rev.anon !== true && !this.isBotRev(rev)) ||
        (kind === 'anon' && rev.anon === true) ||
        (kind === 'bot' && this.isBotRev(rev))) {
        n++;
      }
    }
    return n;
  }

  private resetFilter(): void {
    this.filter = 'all';
    this.query = '';
    this.rebuildView();
  }

  private buildRows(list: WpRevision[]): WpRevRow[] {
    const out: WpRevRow[] = [];
    for (let i = 0; i < list.length; i++) {
      const cur: WpRevision = list[i];
      const older: WpRevision | null = i + 1 < list.length ? list[i + 1] : null;
      const curSize: number = cur.size ?? 0;
      if (older === null) {
        // 最旧的一条没有可比对象，不显示字节差
        out.push(new WpRevRow(cur, 0, false));
      } else {
        out.push(new WpRevRow(cur, curSize - (older.size ?? 0), true));
      }
    }
    return out;
  }

  private tsOf(iso: string): number {
    if (iso.length === 0) {
      return 0;
    }
    const t: number = new Date(iso).getTime();
    return Number.isNaN(t) ? 0 : t;
  }

  private timeOf(iso: string): string {
    const ts: number = this.tsOf(iso);
    if (ts === 0) {
      return '';
    }
    return WpFormat.dayLabel(ts) + ' ' + WpFormat.timeLabel(ts);
  }

  private isSel(revid: number): boolean {
    return this.selA === revid || this.selB === revid;
  }

  /** 最多留两条：再选第三条时顶掉先选的那条，和官方「选两版对比」的手感一致 */
  private toggle(revid: number): void {
    if (this.selA === revid) {
      this.selA = this.selB;
      this.selB = 0;
      return;
    }
    if (this.selB === revid) {
      this.selB = 0;
      return;
    }
    if (this.selA === 0) {
      this.selA = revid;
    } else if (this.selB === 0) {
      this.selB = revid;
    } else {
      this.selA = this.selB;
      this.selB = revid;
    }
    WpHaptic.tap();
  }

  private compare(): void {
    if (this.selA === 0 || this.selB === 0) {
      return;
    }
    const from: number = Math.min(this.selA, this.selB);
    const to: number = Math.max(this.selA, this.selB);
    WpNav.openDiff(this.lang, this.title, from, to);
  }

  /** 长按：直接和这条的上一版比（官方历史页的「与上一版比较」） */
  private compareWithPrev(revid: number): void {
    let idx: number = -1;
    for (let i = 0; i < this.rows.length; i++) {
      if (this.rows[i].rev.revid === revid) {
        idx = i;
        break;
      }
    }
    if (idx < 0 || idx + 1 >= this.rows.length) {
      return;
    }
    const older: WpRevision = this.rows[idx + 1].rev;
    WpNav.openDiff(this.lang, this.title, older.revid, revid);
  }

  private openActions(revid: number): void {
    let row: WpRevRow | null = null;
    let idx: number = -1;
    for (let i = 0; i < this.rows.length; i++) {
      if (this.rows[i].rev.revid === revid) {
        row = this.rows[i];
        idx = i;
        break;
      }
    }
    if (row === null) {
      return;
    }
    const rev: WpRevision = row.rev;
    this.actRevId = rev.revid;
    this.actParent = rev.parentid ?? 0;
    this.actUser = rev.user ?? '';
    this.actTime = this.timeOf(rev.timestamp ?? '');
    this.actLatest = idx === 0;
    this.actBusy = false;
    this.actMsg = '';
    this.actionSheet = true;
    WpHaptic.tap();
  }

  private selectedActRev(): number {
    return this.selB !== 0 ? this.selB : this.selA;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  private async doThank(): Promise<void> {
    if (this.actBusy) {
      return;
    }
    this.actBusy = true;
    this.actMsg = '正在发送感谢…';
    const err: string = await WpWiki.thank(this.lang, this.actRevId);
    this.actBusy = false;
    if (err.length > 0) {
      this.actMsg = err;
      return;
    }
    this.actionSheet = false;
    this.toast('已感谢 ' + (this.actUser.length > 0 ? this.actUser : '作者'));
  }

  private confirmUndo(): void {
    if (this.actBusy) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: '撤销这次编辑',
      message: '将撤销 ' + (this.actUser.length > 0 ? this.actUser : '该用户') + ' 的 #' +
        this.actRevId.toString() + ' 修订，并生成一条新的还原编辑。',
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
    this.actBusy = true;
    this.actMsg = '正在撤销…';
    const err: string = await WpWiki.undo(this.lang, this.title, this.actRevId, this.actParent);
    this.actBusy = false;
    if (err.length > 0) {
      this.actMsg = err;
      return;
    }
    this.actionSheet = false;
    this.selA = 0;
    this.selB = 0;
    this.toast('已撤销这次编辑');
    await this.reload();
  }

  private confirmRollback(): void {
    if (this.actBusy) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: '回退连续编辑',
      message: '将回退 ' + this.actUser + ' 最近连续的编辑（需要回退权限）。',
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
    this.actBusy = true;
    this.actMsg = '正在回退…';
    const err: string = await WpWiki.rollback(this.lang, this.title, this.actUser);
    this.actBusy = false;
    if (err.length > 0) {
      this.actMsg = err;
      return;
    }
    this.actionSheet = false;
    this.selA = 0;
    this.selB = 0;
    this.toast('已回退 ' + this.actUser + ' 的编辑');
    await this.reload();
  }

  @Builder
  actionSheetView() {
    Column() {
      Column({ space: 3 }) {
        Text('版本操作')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
        Text('#' + this.actRevId.toString() + ' · ' + this.actUser + ' · ' + this.actTime)
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 20, right: 56, top: 12, bottom: 10 })

      Text('感谢作者')
        .fontSize(15)
        .fontColor($r('app.color.wp_brand'))
        .width('100%')
        .height(50)
        .padding({ left: 20 })
        .textAlign(TextAlign.Start)
        .opacity(this.actBusy ? 0.4 : 1)
        .onClick(() => {
          this.doThank();
        })
      if (this.actParent > 0) {
        Text('撤销这次编辑')
          .fontSize(15)
          .fontColor('#C9302C')
          .width('100%')
          .height(50)
          .padding({ left: 20 })
          .textAlign(TextAlign.Start)
          .opacity(this.actBusy ? 0.4 : 1)
          .onClick(() => {
            this.confirmUndo();
          })
      }
      if (this.actLatest) {
        Text('回退 ' + this.actUser + ' 的连续编辑')
          .fontSize(15)
          .fontColor('#C9302C')
          .width('100%')
          .height(50)
          .padding({ left: 20 })
          .textAlign(TextAlign.Start)
          .opacity(this.actBusy ? 0.4 : 1)
          .onClick(() => {
            this.confirmRollback();
          })
      }
      if (this.actMsg.length > 0) {
        Text(this.actMsg)
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
          .padding({ left: 20, right: 20, top: 6, bottom: 8 })
      }
      Text('取消')
        .fontSize(15)
        .fontColor($r('sys.color.font_secondary'))
        .width('100%')
        .height(50)
        .textAlign(TextAlign.Center)
        .border({ width: { top: 0.5 }, color: $r('sys.color.comp_divider') })
        .onClick(() => {
          if (!this.actBusy) {
            this.actionSheet = false;
          }
        })
    }
    .width('100%')
    .padding({ bottom: this.bottomInset + 8 })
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
        Text('修订历史')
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
  filterChip(key: string, label: string) {
    Text(label + ' ' + this.countOf(key).toString())
      .fontSize(12)
      .fontWeight(this.filter === key ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.filter === key ? $r('app.color.wp_on_brand') : $r('sys.color.font_primary'))
      .height(30)
      .padding({ left: 11, right: 11 })
      .borderRadius(15)
      .backgroundColor(this.filter === key ? $r('app.color.wp_brand')
        : $r('sys.color.comp_background_tertiary'))
      .textAlign(TextAlign.Center)
      .onClick(() => {
        this.filter = key;
        this.rebuildView();
        WpHaptic.tap();
      })
  }

  @Builder
  filterBar() {
    Column({ space: 8 }) {
      Search({ value: this.query, placeholder: '搜索或筛选编辑' })
        .width('100%')
        .height(38)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .borderRadius(19)
        .textFont({ size: 13 })
        .placeholderColor($r('sys.color.font_tertiary'))
        .onChange((value: string) => {
          this.query = value;
          this.rebuildView();
        })
      Scroll() {
        Row({ space: 8 }) {
          this.filterChip('all', '全部')
          this.filterChip('user', '用户')
          this.filterChip('anon', '未注册')
          this.filterChip('bot', '机器人')
        }
        .padding({ right: 8 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .align(Alignment.Start)
    }
    .width('100%')
    .padding({ top: 2, bottom: 8 })
  }

  @Builder
  row(item: WpRevRow) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.isSel(item.rev.revid)) {
          Column()
            .width(22)
            .height(22)
            .borderRadius(11)
            .backgroundColor($r('app.color.wp_brand'))
          WpIcon({ iconName: 'check', iconSize: 13, iconColor: $r('app.color.wp_on_brand') })
        } else {
          Column()
            .width(22)
            .height(22)
            .borderRadius(11)
            .border({ width: 1.5, color: $r('sys.color.comp_divider') })
        }
      }
      .width(22)
      .height(22)

      Column({ space: 4 }) {
        Row({ space: 6 }) {
          Text(this.timeOf(item.rev.timestamp ?? ''))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_primary'))
          if (item.rev.minor === true) {
            Text('小')
              .fontSize(10)
              .fontColor($r('sys.color.font_secondary'))
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .borderRadius(4)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
          }
          if (this.isBotRev(item.rev)) {
            Text('机器人')
              .fontSize(10)
              .fontColor($r('sys.color.font_secondary'))
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .borderRadius(4)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
          } else if (item.rev.anon === true) {
            Text('未注册')
              .fontSize(10)
              .fontColor($r('sys.color.font_secondary'))
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .borderRadius(4)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
          }
          Blank()
          if (item.known && item.delta !== 0) {
            Text((item.delta > 0 ? '+' : '−') + Math.abs(item.delta).toString())
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(item.delta > 0 ? '#2E7D32' : '#C62828')
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text((item.rev.user ?? '') + ' · ' +
          ((item.rev.comment ?? '').length > 0 ? cleanRevComment(item.rev.comment ?? '') : '（无编辑摘要）'))
          .fontSize(12)
          .lineHeight(17)
          .fontColor($r('sys.color.font_secondary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ top: 12, bottom: 12, left: 4, right: 4 })
    .backgroundColor(this.isSel(item.rev.revid) ? $r('sys.color.comp_background_tertiary') : Color.Transparent)
    .borderRadius(12)
    .alignItems(VerticalAlign.Top)
    .onClick(() => {
      this.toggle(item.rev.revid);
    })
    .gesture(LongPressGesture().onAction(() => {
      this.compareWithPrev(item.rev.revid);
    }))
  }

  @Builder
  actionBar() {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text(this.selB === 0 ? '已选 1 个版本' : '两个版本已选')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
        Text(this.selB === 0 ? '点「操作」可感谢 / 撤销 / 回退' : '点「对比」查看两版差异')
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Button('操作')
        .height(38)
        .fontSize(14)
        .fontColor($r('app.color.wp_brand'))
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .borderRadius(19)
        .padding({ left: 16, right: 16 })
        .onClick(() => {
          this.openActions(this.selectedActRev());
        })

      if (this.selB !== 0) {
        Button('对比')
          .height(38)
          .fontSize(14)
          .fontColor($r('app.color.wp_on_brand'))
          .backgroundColor($r('app.color.wp_brand'))
          .borderRadius(19)
          .padding({ left: 16, right: 16 })
          .onClick(() => {
            this.compare();
          })
      }
    }
    .width('100%')
    .padding({ left: 18, right: 12, top: 10, bottom: 10 })
    .borderRadius(26)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .shadow({ radius: 18, color: 'rgba(0,0,0,0.10)', offsetY: 6 })
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Bottom }) {
        Column() {
          Column().width('100%').height(56 + this.topInset)

          if (this.rows.length > 0) {
            this.filterBar()
          }

          if (this.loading && this.rows.length === 0) {
            Column({ space: 10 }) {
              LoadingProgress()
                .width(30)
                .height(30)
                .color($r('app.color.wp_brand'))
              Text('正在读取修订记录…')
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          } else {
            Refresh({ refreshing: $$this.loading }) {
              List() {
                if (this.rows.length === 0) {
                  ListItem() {
                    Text(this.failed)
                      .fontSize(13)
                      .lineHeight(20)
                      .fontColor($r('sys.color.font_secondary'))
                      .width('100%')
                      .padding({ top: 20 })
                  }
                } else if (this.visible.length === 0) {
                  ListItem() {
                    Column({ space: 10 }) {
                      Text('没有符合条件的编辑')
                        .fontSize(14)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('sys.color.font_primary'))
                      Text('换个关键词，或恢复全部筛选')
                        .fontSize(12)
                        .fontColor($r('sys.color.font_secondary'))
                      Text('恢复全部')
                        .fontSize(13)
                        .fontColor($r('app.color.wp_brand'))
                        .padding({ left: 14, right: 14, top: 7, bottom: 7 })
                        .borderRadius(16)
                        .backgroundColor($r('sys.color.comp_background_tertiary'))
                        .onClick(() => {
                          this.resetFilter();
                        })
                    }
                    .width('100%')
                    .padding({ top: 32, bottom: 20 })
                    .alignItems(HorizontalAlign.Center)
                  }
                }
                ForEach(this.visible, (item: WpRevRow) => {
                  ListItem() {
                    this.row(item)
                  }
                }, (item: WpRevRow) => 'rv_' + item.rev.revid.toString() +
                  (this.isSel(item.rev.revid) ? '_s' : '_n'))

                ListItem() {
                  Column().height(this.selA !== 0 ? this.bottomInset + 96 : this.bottomInset + 24)
                }
              }
              .width('100%')
              .layoutWeight(1)
              .divider({ strokeWidth: 0.5, color: $r('sys.color.comp_divider'), startMargin: 34 })
              .scrollBar(BarState.Off)
            }
            .layoutWeight(1)
            .width('100%')
            .onRefreshing(() => {
              this.reload();
            })
          }

          Column().height(this.bottomInset)
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16 })

        if (this.selA !== 0) {
          Column() {
            this.actionBar()
          }
          .width('100%')
          .padding({ left: 14, right: 14 })
        }
      }
      .width('100%')
      .height('100%')
      .padding({ bottom: this.selA !== 0 ? this.bottomInset + 16 : 0 })
    }
    .title(this.header(), {
      barStyle: BarStyle.STACK,
      scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR },
      systemMaterial: wpImmersiveMaterial(this.material)
    })
    .hideBackButton(true)
    .bindSheet($$this.actionSheet, this.actionSheetView(), {
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      showClose: true,
      onDisappear: () => {
        this.actionSheet = false;
        this.actMsg = '';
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
