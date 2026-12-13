import { WpScroll } from '../common/WpScroll';
import { WpStore } from '../model/WpStore';
import { WpApi } from '../model/WpApi';
import { WpArticleParam, WpHistoryEntry } from '../model/WpModels';
import { WpFormat, WpNav } from '../common/WpNav';
import { WpEmptyView } from '../components/WpCommon';

class WpHistoryGroup {
  label: string = '';
  items: WpHistoryEntry[] = [];
}

@Component
export struct WpHistoryTab {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageLink('wpHistoryRev') historyRev: number = 0;
  @State groups: WpHistoryGroup[] = [];
  @State total: number = 0;

  aboutToAppear(): void {
    this.refresh();
  }

  private refresh(): void {
    const all: WpHistoryEntry[] = WpStore.getHistory();
    this.total = all.length;
    const groups: WpHistoryGroup[] = [];
    let currentLabel: string = '';
    let currentGroup: WpHistoryGroup | null = null;
    for (let i = 0; i < all.length; i++) {
      const label: string = WpFormat.dayLabel(all[i].viewedAt);
      if (label !== currentLabel || currentGroup === null) {
        currentGroup = new WpHistoryGroup();
        currentGroup.label = label;
        groups.push(currentGroup);
        currentLabel = label;
      }
      currentGroup.items.push(all[i]);
    }
    this.groups = groups;
  }

  build() {
    Column() {
      Row() {
        Text('最近浏览')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(('app.color.wp_text_secondary'))
          .layoutWeight(1)

        if (this.total > 0) {
          Text('清除')
            .fontSize(13)
            .fontColor($r('app.color.wp_brand'))
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .borderRadius(16)
            .backgroundColor($r('app.color.wp_chip_bg'))
            .onClick(() => {
              this.getUIContext().showAlertDialog({
                title: '清除浏览历史',
                message: '将删除本机全部浏览记录，已保存的条目不受影响。',
                primaryButton: {
                  value: '取消',
                  action: () => {
                  }
                },
                secondaryButton: {
                  value: '清除',
                  fontColor: Color.Red,
                  action: () => {
                    WpStore.clearHistory().then(() => {
                      this.refresh();
                    });
                  }
                }
              });
            })
        }
      }
      .width('100%')
      .padding({ top: this.topInset + 58, bottom: 8 })
      .alignItems(VerticalAlign.Center)

      if (this.total === 0) {
        Column() {
          WpEmptyView({
            emptyTitle: '暂无浏览记录',
            emptyHint: '你阅读过的条目会自动出现在这里',
            icon: 'clock'
          })
        }
        .layoutWeight(1)
      } else {
        List() {
          ForEach(this.groups, (group: WpHistoryGroup) => {
            ListItemGroup({ header: this.groupHeader(group.label) }) {
              ForEach(group.items, (item: WpHistoryEntry) => {
                ListItem() {
                  Row({ space: 12 }) {
                    if (item.thumb.length > 0) {
                      Image(WpApi.imageUrl(item.thumb))
                        .width(52)
                        .height(52)
                        .borderRadius(10)
                        .objectFit(ImageFit.Cover)
                        .backgroundColor($r('app.color.wp_skeleton'))
                    }
                    Column({ space: 3 }) {
                      Text(item.title)
                        .fontSize(15)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.wp_text'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(WpStore.langName(item.lang) + ' · ' + WpFormat.timeLabel(item.viewedAt))
                        .fontSize(11)
                        .fontColor($r('app.color.wp_text_tertiary'))
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)
                  }
                  .width('100%')
                  .padding({ top: 12, bottom: 12 })
                  .onClick(() => {
                    WpNav.openArticle(new WpArticleParam(item.title, item.lang, item.description, item.thumb));
                  })
                }
                .swipeAction({ end: this.swipeDelete(item) })
              }, (item: WpHistoryEntry) => 'h_' + item.lang + item.title + item.viewedAt.toString())
            }
          }, (group: WpHistoryGroup) => 'g_' + group.label + '_' + group.items.length.toString() + '_' +
            (group.items.length > 0 ? group.items[0].viewedAt.toString() : '0'))
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .clip(true)
        .edgeEffect(EdgeEffect.Spring)
        .onTouch((event: TouchEvent) => {
          WpScroll.track(event);
        })
        .sticky(StickyStyle.Header)
        .contentEndOffset(this.bottomInset + 96)
        .divider({ strokeWidth: 1, color: $r('app.color.wp_divider'), startMargin: 64 })
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16 })
    .backgroundColor($r('app.color.wp_bg'))
  }

  @Builder
  swipeDelete(item: WpHistoryEntry) {
    Row() {
      Text('移除')
        .fontSize(13)
        .fontColor(Color.White)
    }
    .width(76)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#C9302C')
    .onClick(() => {
      WpStore.removeHistory(item.lang, item.title, item.viewedAt).then(() => {
        this.refresh();
      });
    })
  }

  @Builder
  groupHeader(label: string) {
    Row() {
      Text(label)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.wp_text_secondary'))
        .padding({ top: 14, bottom: 6 })
    }
    .width('100%')
    .backgroundColor($r('app.color.wp_bg'))
  }
}


