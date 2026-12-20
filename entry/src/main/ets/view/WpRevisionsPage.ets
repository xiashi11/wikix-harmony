import { WpNav, WpFormat, WpPageParam } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpApi } from '../model/WpApi';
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
  @State loading: boolean = true;
  @State failed: string = '';
  @State selA: number = 0;
  @State selB: number = 0;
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
        Text(this.selB === 0 ? '再选一个版本' : '两个版本已选')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
        Text('点行选中 · 长按和上一版对比')
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Button('对比')
        .height(38)
        .fontSize(14)
        .fontColor($r('app.color.wp_on_brand'))
        .backgroundColor($r('app.color.wp_brand'))
        .borderRadius(19)
        .padding({ left: 22, right: 22 })
        .enabled(this.selB !== 0)
        .opacity(this.selB !== 0 ? 1 : 0.4)
        .onClick(() => {
          this.compare();
        })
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
                }
                ForEach(this.rows, (item: WpRevRow) => {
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
