import { WpNav, WpFormat } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpAuth } from '../common/WpAuth';
import { WpNotify, WpNotifyItem } from '../model/WpNotify';
import { WpArticleParam } from '../model/WpModels';
import { WpHaptic } from '../common/WpMotion';

/**
 * 通知流（A3）：讨论页留言、条目编辑、提及都进这一条流。
 * 数据是 Echo 的 meta=notifications，需要登录会话；未登录时只给去登录的入口。
 */
@Component
export struct WpNotificationsPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @StorageProp('wpLang') lang: string = 'zh';
  @State items: WpNotifyItem[] = [];
  @State loading: boolean = false;
  @State failed: string = '';
  @State signedIn: boolean = false;
  @State unread: number = 0;
  /** 筛选：all / unread / mention / talk / edit */
  @State filter: string = 'all';

  private filtered(): WpNotifyItem[] {
    const out: WpNotifyItem[] = [];
    for (let i = 0; i < this.items.length; i++) {
      const it: WpNotifyItem = this.items[i];
      let keep: boolean = true;
      if (this.filter === 'unread') {
        keep = !it.read;
      } else if (this.filter === 'mention') {
        keep = it.kind() === 'mention';
      } else if (this.filter === 'talk') {
        keep = it.kind() === 'talk';
      } else if (this.filter === 'edit') {
        keep = it.kind() === 'edit';
      }
      if (keep) {
        out.push(it);
      }
    }
    return out;
  }

  private countOf(kind: string): number {
    let n: number = 0;
    for (let i = 0; i < this.items.length; i++) {
      const it: WpNotifyItem = this.items[i];
      if (kind === 'all' || (kind === 'unread' && !it.read) || it.kind() === kind) {
        n++;
      }
    }
    return n;
  }

  @Builder
  filterBar() {
    Scroll() {
      Row({ space: 8 }) {
        this.filterChip('all', '全部')
        this.filterChip('unread', '未读')
        this.filterChip('mention', '提及')
        this.filterChip('talk', '留言')
        this.filterChip('edit', '编辑')
      }
      .padding({ top: 4, bottom: 8 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .align(Alignment.Start)
  }

  @Builder
  filterChip(key: string, label: string) {
    Text(label + (this.countOf(key) > 0 ? ' ' + this.countOf(key).toString() : ''))
      .fontSize(13)
      .fontWeight(this.filter === key ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.filter === key ? $r('app.color.wp_on_brand') : $r('sys.color.font_primary'))
      .height(32)
      .padding({ left: 12, right: 12 })
      .borderRadius(16)
      .backgroundColor(this.filter === key ? $r('app.color.wp_brand')
        : $r('sys.color.comp_background_tertiary'))
      .textAlign(TextAlign.Center)
      .onClick(() => {
        WpHaptic.tap();
        this.filter = key;
      })
  }

  aboutToAppear(): void {
    WpAuth.load();
    this.signedIn = WpAuth.signedIn();
    if (this.signedIn) {
      this.reload();
    }
  }

  private countUnread(list: WpNotifyItem[]): number {
    let n: number = 0;
    for (let i = 0; i < list.length; i++) {
      if (!list[i].read) {
        n++;
      }
    }
    return n;
  }

  private async reload(): Promise<void> {
    if (this.loading) {
      return;
    }
    this.loading = true;
    this.failed = '';
    const list: WpNotifyItem[] = await WpNotify.list(50);
    this.items = list;
    this.unread = this.countUnread(list);
    this.loading = false;
    if (list.length === 0) {
      this.failed = '暂时没有通知。别人在你的讨论页留言、或提到你之后，会出现在这里。';
    }
  }

  private async readAll(): Promise<void> {
    if (this.unread === 0) {
      return;
    }
    const ok: boolean = await WpNotify.markAllRead();
    if (!ok) {
      this.failed = '标记失败，可能是登录会话过期了，重新登录一次再试。';
      return;
    }
    const next: WpNotifyItem[] = [];
    for (let i = 0; i < this.items.length; i++) {
      const it: WpNotifyItem = this.items[i];
      next.push(new WpNotifyItem(it.id, it.type, it.agent, it.title, it.text, it.ts, true));
    }
    this.items = next;
    this.unread = 0;
    WpHaptic.tap();
  }

  private openItem(it: WpNotifyItem): void {
    if (!it.read) {
      WpNotify.markRead(it.id);
      // 类字段不是可观察的，直接改 it.read 界面不会刷新；整表换新触发重建
      const next: WpNotifyItem[] = [];
      let unread: number = 0;
      for (let i = 0; i < this.items.length; i++) {
        const one: WpNotifyItem = this.items[i];
        if (one.id === it.id) {
          next.push(new WpNotifyItem(one.id, one.type, one.agent, one.title, one.text, one.ts, true));
        } else {
          next.push(one);
          if (!one.read) {
            unread++;
          }
        }
      }
      this.items = next;
      this.unread = unread;
    }
    const title: string = WpNotify.targetTitle(it.title);
    if (title.length === 0) {
      return;
    }
    WpNav.openArticle(new WpArticleParam(title, this.lang, '', ''));
  }

  private iconOf(kind: string): string {
    if (kind === 'talk') {
      return 'character';
    }
    if (kind === 'edit') {
      return 'text';
    }
    return 'person';
  }

  private timeOf(it: WpNotifyItem): string {
    if (it.ts === 0) {
      return '';
    }
    return WpFormat.dayLabel(it.ts) + ' ' + WpFormat.timeLabel(it.ts);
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
        Text('通知')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
          .letterSpacing(-0.3)
        if (this.signedIn && this.unread > 0) {
          Text(this.unread.toString() + ' 条未读')
            .fontSize(11)
            .fontColor($r('sys.color.font_secondary'))
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.signedIn) {
        Text('刷新')
          .fontSize(14)
          .fontColor($r('sys.color.font_secondary'))
          .padding({ left: 8, right: 8, top: 6, bottom: 6 })
          .onClick(() => {
            this.reload();
          })
        // 没登录/没未读也把入口摆在那儿，功能在哪一眼能看到；无未读时灰着，点了提示
        Text('全部已读')
          .fontSize(14)
          .fontColor(this.unread > 0 ? $r('app.color.wp_brand') : $r('sys.color.font_tertiary'))
          .padding({ left: 8, right: 4, top: 6, bottom: 6 })
          .onClick(() => {
            if (this.unread > 0) {
              this.readAll();
            } else {
              this.getUIContext().getPromptAction().showToast({ message: '没有未读通知' });
            }
          })
      }
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  row(it: WpNotifyItem) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(34)
          .height(34)
          .borderRadius(17)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
        WpIcon({ iconName: this.iconOf(it.kind()), iconSize: 17, iconColor: $r('sys.color.font_secondary') })
      }
      .width(34)
      .height(34)

      Column({ space: 3 }) {
        Row({ space: 6 }) {
          Text(WpNotify.agentLabel(it.agent))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 140 })
          Text(it.verb())
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
            .maxLines(1)
        }
        .width('100%')

        if (it.text.length > 0) {
          Text(it.text)
            .fontSize(13)
            .lineHeight(19)
            .fontColor($r('sys.color.font_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        if (this.timeOf(it).length > 0) {
          Text(this.timeOf(it))
            .fontSize(11)
            .fontColor($r('sys.color.font_secondary'))
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (!it.read) {
        Column()
          .width(8)
          .height(8)
          .borderRadius(4)
          .backgroundColor($r('app.color.wp_brand'))
      }
    }
    .width('100%')
    .padding({ top: 12, bottom: 12, left: 4, right: 4 })
    .alignItems(VerticalAlign.Top)
    .onClick(() => {
      this.openItem(it);
    })
  }

  build() {
    NavDestination() {
      Column() {
        Column().width('100%').height(56 + this.topInset)

        if (!this.signedIn) {
          Column({ space: 12 }) {
            WpIcon({ iconName: 'person', iconSize: 40, iconColor: $r('sys.color.font_tertiary') })
            Text('通知需要登录')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
            Text('登录后，别人在你讨论页的留言、对你的提及、你编辑的条目变更都会汇总到这里')
              .fontSize(13)
              .lineHeight(20)
              .fontColor($r('sys.color.font_secondary'))
              .textAlign(TextAlign.Center)
              .padding({ left: 24, right: 24 })
            Button('去登录')
              .height(42)
              .fontSize(15)
              .fontColor($r('app.color.wp_on_brand'))
              .backgroundColor($r('app.color.wp_brand'))
              .borderRadius(21)
              .margin({ top: 6 })
              .onClick(() => {
                WpNav.openLogin();
              })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.loading) {
          Column({ space: 10 }) {
            LoadingProgress()
              .width(30)
              .height(30)
              .color($r('app.color.wp_brand'))
            Text('正在读取通知…')
              .fontSize(12)
              .fontColor($r('sys.color.font_secondary'))
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          this.filterBar()
          Refresh({ refreshing: $$this.loading }) {
            List() {
              if (this.filtered().length === 0) {
                ListItem() {
                  Text(this.items.length === 0 ? this.failed : '这个筛选下没有通知')
                    .fontSize(13)
                    .lineHeight(20)
                    .fontColor($r('sys.color.font_secondary'))
                    .width('100%')
                    .padding({ top: 20 })
                }
              }
              ForEach(this.filtered(), (it: WpNotifyItem) => {
                ListItem() {
                  this.row(it)
                }
              }, (it: WpNotifyItem) => 'nt_' + it.id.toString() + '_' + (it.read ? 'r' : 'u'))
            }
            .width('100%')
            .layoutWeight(1)
            .divider({ strokeWidth: 0.5, color: $r('sys.color.comp_divider'), startMargin: 46 })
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
