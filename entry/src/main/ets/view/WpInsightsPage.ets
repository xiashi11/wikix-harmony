import { WpNav } from '../common/WpNav';
import { WpBackButton } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpStore } from '../model/WpStore';
import { WpArticleParam, WpReadLogEntry } from '../model/WpModels';
import { WpHaptic } from '../common/WpMotion';

/** 阅读洞察（C6）：条目数 / 字数 / 时长 / 每周节律 / 语言分布 / 最常读，全部来自本机阅读日志 */
@Component
export struct WpInsightsPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  /** week = 本周（周一 00:00 起）　all = 全部 */
  @State range: string = 'week';
  @State artCount: number = 0;
  @State charCount: number = 0;
  @State seconds: number = 0;
  @State perDay: number = 0;
  @State dayLabels: string[] = [];
  @State dayValues: number[] = [];
  @State langLabels: string[] = [];
  @State langValues: number[] = [];
  @State topTitles: string[] = [];
  @State topSeconds: number[] = [];
  @State topLangs: string[] = [];
  @State empty: boolean = true;

  aboutToAppear(): void {
    this.compute();
  }

  private startOfWeek(): number {
    const now: Date = new Date();
    const today0: number = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
    const dow: number = (now.getDay() + 6) % 7; // 周一 = 0
    return today0 - dow * 86400000;
  }

  private compute(): void {
    const all: WpReadLogEntry[] = WpStore.getReadLog();
    const weekStart: number = this.startOfWeek();
    const from: number = this.range === 'week' ? weekStart : 0;
    const picked: WpReadLogEntry[] = [];
    for (let i = 0; i < all.length; i++) {
      if (all[i].ts >= from) {
        picked.push(all[i]);
      }
    }
    this.empty = picked.length === 0;

    // 1) 条目数 / 字数 / 时长
    const seenTitle: Map<string, number> = new Map<string, number>();
    const secByTitle: Map<string, number> = new Map<string, number>();
    const secByLang: Map<string, number> = new Map<string, number>();
    let totalSec: number = 0;
    let totalChars: number = 0;
    for (let i = 0; i < picked.length; i++) {
      const it: WpReadLogEntry = picked[i];
      const key: string = it.lang + '|' + it.title;
      const prevChars: number | undefined = seenTitle.get(key);
      if (prevChars === undefined || it.chars > prevChars) {
        seenTitle.set(key, it.chars);
      }
      const st: number | undefined = secByTitle.get(key);
      secByTitle.set(key, (st === undefined ? 0 : st) + it.seconds);
      const sl: number | undefined = secByLang.get(it.lang);
      secByLang.set(it.lang, (sl === undefined ? 0 : sl) + it.seconds);
      totalSec += it.seconds;
    }
    seenTitle.forEach((v: number) => {
      totalChars += v;
    });
    this.artCount = seenTitle.size;
    this.charCount = totalChars;
    this.seconds = totalSec;

    // 2) 日均：按"真有阅读的天数"平均，比按 7 天摊更符合直觉
    const activeDays: Set<string> = new Set<string>();
    for (let i = 0; i < picked.length; i++) {
      const d: Date = new Date(picked[i].ts);
      activeDays.add(d.getFullYear().toString() + '-' + d.getMonth().toString() + '-' + d.getDate().toString());
    }
    this.perDay = activeDays.size > 0 ? Math.round(totalSec / activeDays.size) : 0;

    // 3) 每周节律：本周固定周一…周日；全部也按本周的周一…周日归集
    const labels: string[] = ['一', '二', '三', '四', '五', '六', '日'];
    const values: number[] = [0, 0, 0, 0, 0, 0, 0];
    const now: Date = new Date();
    const today0: number = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
    const dow: number = (now.getDay() + 6) % 7;
    const anchor: number = this.range === 'week' ? weekStart : today0 - dow * 86400000;
    for (let i = 0; i < picked.length; i++) {
      const dayIdx: number = Math.floor((picked[i].ts - anchor) / 86400000);
      if (dayIdx >= 0 && dayIdx < 7) {
        values[dayIdx] += picked[i].seconds;
      }
    }
    this.dayLabels = labels;
    this.dayValues = values;

    // 4) 语言分布：按时长取前三
    const langPairs: string[] = [];
    secByLang.forEach((v: number, k: string) => {
      langPairs.push(k + '\u0001' + v.toString());
    });
    langPairs.sort((a: string, b: string) => {
      const av: number = Number(a.split('\u0001')[1]);
      const bv: number = Number(b.split('\u0001')[1]);
      return bv - av;
    });
    const ll: string[] = [];
    const lv: number[] = [];
    for (let i = 0; i < langPairs.length && i < 3; i++) {
      const parts: string[] = langPairs[i].split('\u0001');
      ll.push(parts[0]);
      lv.push(Number(parts[1]));
    }
    this.langLabels = ll;
    this.langValues = lv;

    // 5) 最常读：按时长取前五
    const pairs: string[] = [];
    secByTitle.forEach((v: number, k: string) => {
      pairs.push(k + '\u0001' + v.toString());
    });
    pairs.sort((a: string, b: string) => {
      const av: number = Number(a.split('\u0001')[1]);
      const bv: number = Number(b.split('\u0001')[1]);
      return bv - av;
    });
    const tt: string[] = [];
    const ts: number[] = [];
    const tl: string[] = [];
    for (let i = 0; i < pairs.length && i < 5; i++) {
      const parts: string[] = pairs[i].split('\u0001');
      const k: string = parts[0];
      const cut: number = k.indexOf('|');
      tl.push(k.substring(0, cut));
      tt.push(k.substring(cut + 1));
      ts.push(Number(parts[1]));
    }
    this.topTitles = tt;
    this.topSeconds = ts;
    this.topLangs = tl;
  }

  private formatNum(n: number): string {
    const s: string = Math.round(n).toString();
    let out: string = '';
    for (let i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 === 0) {
        out += ',';
      }
      out += s.charAt(i);
    }
    return out;
  }

  private formatDur(sec: number): string {
    const s: number = Math.round(sec);
    if (s < 60) {
      return s.toString() + ' 秒';
    }
    if (s < 3600) {
      return Math.round(s / 60).toString() + ' 分钟';
    }
    const h: number = Math.floor(s / 3600);
    const m: number = Math.round((s % 3600) / 60);
    return m > 0 ? h.toString() + ' 小时 ' + m.toString() + ' 分' : h.toString() + ' 小时';
  }

  private dayMax(): number {
    let m: number = 0;
    for (let i = 0; i < this.dayValues.length; i++) {
      if (this.dayValues[i] > m) {
        m = this.dayValues[i];
      }
    }
    return m;
  }

  private langMax(): number {
    let m: number = 0;
    for (let i = 0; i < this.langValues.length; i++) {
      if (this.langValues[i] > m) {
        m = this.langValues[i];
      }
    }
    return m > 0 ? m : 1;
  }

  @Builder
  header() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Text('阅读洞察')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .letterSpacing(-0.3)
        .layoutWeight(1)
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  rangeChip(value: string, label: string) {
    Text(label)
      .fontSize(14)
      .fontWeight(this.range === value ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.range === value ? $r('app.color.wp_on_brand') : $r('sys.color.font_secondary'))
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(38)
      .borderRadius(10)
      .backgroundColor(this.range === value ? $r('sys.color.comp_background_emphasize') : Color.Transparent)
      .onClick(() => {
        if (this.range !== value) {
          this.range = value;
          this.compute();
          WpHaptic.tap();
        }
      })
  }

  @Builder
  metric(value: string, label: string) {
    Column({ space: 3 }) {
      Text(value)
        .fontSize(19)
        .minFontSize(11)
        .maxFontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('sys.color.font_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
      Text(label)
        .fontSize(12)
        .fontColor($r('sys.color.font_secondary'))
    }
    .layoutWeight(1)
    .padding({ left: 6, right: 6 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  weekBars() {
    Row({ space: 8 }) {
      ForEach(this.dayLabels, (label: string, idx: number) => {
        Column({ space: 6 }) {
          Column() {
            Blank()
            Column()
              .width(18)
              .height(this.dayMax() > 0 ? Math.max(4, Math.round(64 * this.dayValues[idx] / this.dayMax())) : 4)
              .borderRadius(5)
              .backgroundColor(this.dayValues[idx] > 0 ? $r('app.color.wp_brand') : $r('sys.color.comp_background_tertiary'))
          }
          .width('100%')
          .height(64)
          .justifyContent(FlexAlign.End)

          Text(label)
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
      }, (label: string, idx: number) => 'day_' + idx.toString() + '_' + label + '_' +
        (idx < this.dayValues.length ? this.dayValues[idx].toString() : '0'))
    }
    .width('100%')
    .alignItems(VerticalAlign.Bottom)
  }

  @Builder
  emptyCard() {
    Column({ space: 8 }) {
      Text('还没有阅读记录')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
      Text(this.range === 'week'
        ? '本周还没有打开过条目。读几篇再回来，这里会统计条目数、字数、时长和每周节律。'
        : '本机还没有阅读记录。读几篇再回来，这里会统计条目数、字数、时长和每周节律。')
        .fontSize(13)
        .lineHeight(20)
        .fontColor($r('sys.color.font_secondary'))
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding(24)
    .borderRadius(18)
    .backgroundColor($r('sys.color.comp_background_tertiary'))
    .alignItems(HorizontalAlign.Center)
    .margin({ top: 12 })
  }

  build() {
    NavDestination() {
      Scroll() {
        Column() {
          // 自定义标题栏是 STACK 浮层，内容自己让出高度（同账号页/设置页口径）
          Column().width('100%').height(this.topInset + 56)

          Row() {
            this.rangeChip('week', '本周')
            this.rangeChip('all', '全部')
          }
          .width('100%')
          .padding(4)
          .borderRadius(12)
          .backgroundColor($r('sys.color.comp_background_tertiary'))

          if (this.empty) {
            this.emptyCard()
          } else {
            // ── 主指标 ──
            Column({ space: 4 }) {
              Row({ space: 6 }) {
                Text(this.artCount.toString())
                  .fontSize(40)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('sys.color.font_primary'))
                Text('条')
                  .fontSize(15)
                  .fontColor($r('sys.color.font_secondary'))
                  .margin({ bottom: 8 })
              }
              .alignItems(VerticalAlign.Bottom)
              Text(this.range === 'week' ? '本周读过的不重复条目' : '读过的全部不重复条目')
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
            }
            .width('100%')
            .padding({ top: 20, bottom: 18 })
            .alignItems(HorizontalAlign.Start)

            Row() {
              this.metric(this.formatNum(this.charCount), '正文字数')
              Divider()
                .vertical(true)
                .height(28)
                .color($r('sys.color.comp_divider'))
              this.metric(this.formatDur(this.seconds), '总时长')
              Divider()
                .vertical(true)
                .height(28)
                .color($r('sys.color.comp_divider'))
              this.metric(this.formatDur(this.perDay), '日均')
            }
            .width('100%')
            .padding({ top: 14, bottom: 14 })
            .borderRadius(16)
            .backgroundColor($r('sys.color.comp_background_list_card'))

            // ── 每周节律 ──
            Text(this.range === 'week' ? '本周节律' : '整周节律（周一至周日）')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_secondary'))
              .width('100%')
              .margin({ top: 26, bottom: 10 })
            Column() {
              this.weekBars()
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 16, bottom: 12 })
            .borderRadius(16)
            .backgroundColor($r('sys.color.comp_background_list_card'))

            // ── 语言分布 ──
            if (this.langLabels.length > 0) {
              Text('阅读语言')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
                .margin({ top: 26, bottom: 10 })
              Column({ space: 14 }) {
                ForEach(this.langLabels, (code: string, idx: number) => {
                  Column({ space: 6 }) {
                    Row() {
                      Text(WpStore.langLabel(code))
                        .fontSize(14)
                        .fontColor($r('sys.color.font_primary'))
                        .layoutWeight(1)
                      Text(this.formatDur(this.langValues[idx]))
                        .fontSize(12)
                        .fontColor($r('sys.color.font_secondary'))
                    }
                    .width('100%')

                    // 系统 Progress：自带轨道与圆角，不自绘
                    Progress({
                      value: this.langValues[idx],
                      total: this.langMax(),
                      type: ProgressType.Linear
                    })
                      .width('100%')
                      .height(6)
                      .color($r('app.color.wp_brand'))
                      .backgroundColor($r('sys.color.comp_background_tertiary'))
                      .borderRadius(3)
                  }
                  .width('100%')
                  .alignItems(HorizontalAlign.Start)
                }, (code: string, idx: number) => 'lang_' + idx.toString() + '_' + code + '_' +
                  (idx < this.langValues.length ? this.langValues[idx].toString() : '0'))
              }
              .width('100%')
              .padding(16)
              .borderRadius(16)
              .backgroundColor($r('sys.color.comp_background_list_card'))
            }

            // ── 最常读 ──
            if (this.topTitles.length > 0) {
              Text('读得最久')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
                .margin({ top: 26, bottom: 10 })
              Column() {
                ForEach(this.topTitles, (title: string, idx: number) => {
                  Row({ space: 12 }) {
                    Text((idx + 1).toString())
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('sys.color.font_secondary'))
                      .width(18)
                    Text(title)
                      .fontSize(15)
                      .fontColor($r('sys.color.font_primary'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)
                    Text(this.formatDur(this.topSeconds[idx]))
                      .fontSize(12)
                      .fontColor($r('sys.color.font_secondary'))
                  }
                  .width('100%')
                  .padding({ left: 16, right: 16 })
                  .height(52)
                  .alignItems(VerticalAlign.Center)
                  .onClick(() => {
                    WpNav.openArticle(new WpArticleParam(title, this.topLangs[idx], '', ''));
                  })

                  if (idx < this.topTitles.length - 1) {
                    Divider()
                      .color($r('sys.color.comp_divider'))
                      .margin({ left: 46, right: 16 })
                  }
                }, (title: string, idx: number) => 'top_' + idx.toString() + '_' + title + '_' +
                  (idx < this.topSeconds.length ? this.topSeconds[idx].toString() : '0'))
              }
              .width('100%')
              .borderRadius(16)
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .clip(true)
            }

            Text('统计来自本机阅读记录，不联网、不上传。清空浏览历史不会清空这里。')
              .fontSize(12)
              .lineHeight(18)
              .fontColor($r('sys.color.font_secondary'))
              .width('100%')
              .margin({ top: 18 })
          }

          Column().height(this.bottomInset + 40)
        }
        .width('100%')
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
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
    })
    .onHidden(() => {
      AppStorage.setOrCreate('wpDetailOpen', false);
    })
    .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
    .backgroundColor($r('sys.color.background_primary'))
  }
}
