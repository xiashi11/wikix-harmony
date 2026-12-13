import { WpScroll } from '../common/WpScroll';
import { WpStore } from '../model/WpStore';
import { WpApi } from '../model/WpApi';
import { WpSavedEntry, WpSavedList } from '../model/WpModels';
import { WpNav } from '../common/WpNav';
import { WpEmptyView } from '../components/WpCommon';

@CustomDialog
struct WpNewListDialog {
  controller: CustomDialogController;
  onConfirm: (name: string) => void = () => {
  };
  @State inputName: string = '';

  build() {
    Column({ space: 16 }) {
      Text('新建阅读列表')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.wp_text'))
      TextInput({ placeholder: '列表名称', text: this.inputName })
        .height(44)
        .fontSize(15)
        .borderRadius(12)
        .backgroundColor($r('app.color.wp_chip_bg'))
        .onChange((value: string) => {
          this.inputName = value;
        })
      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(42)
          .fontSize(15)
          .backgroundColor($r('app.color.wp_chip_bg'))
          .fontColor($r('app.color.wp_text_secondary'))
          .onClick(() => {
            this.controller.close();
          })
        Button('创建')
          .layoutWeight(1)
          .height(42)
          .fontSize(15)
          .backgroundColor($r('app.color.wp_brand'))
          .fontColor(Color.White)
          .onClick(() => {
            const name: string = this.inputName.trim();
            if (name.length > 0) {
              this.onConfirm(name);
            }
            this.controller.close();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 22, right: 22, top: 22, bottom: 18 })
    .backgroundColor($r('app.color.wp_surface'))
    .borderRadius(20)
  }
}

@Component
export struct WpSavedTab {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageLink('wpSavedRev') savedRev: number = 0;
  @State lists: WpSavedList[] = [];
  @State totalCount: number = 0;
  private dialog: CustomDialogController = new CustomDialogController({
    builder: WpNewListDialog({
      onConfirm: (name: string) => {
        WpStore.createList(name).then(() => {
          this.refresh();
        });
      }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    width: '84%'
  });

  aboutToAppear(): void {
    this.refresh();
  }

  private refresh(): void {
    this.lists = WpStore.getLists();
    this.totalCount = WpStore.totalSaved();
  }

  @Builder
  listCard(list: WpSavedList) {
    Row({ space: 14 }) {
      Column({ space: 4 }) {
        Text(list.name)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.wp_text'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(list.entries.length.toString() + ' 个条目')
          .fontSize(12)
          .fontColor($r('app.color.wp_text_tertiary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Row() {
        ForEach(list.entries.slice(0, 3), (entry: WpSavedEntry, index: number) => {
          if (entry.thumb.length > 0) {
            Image(WpApi.imageUrl(entry.thumb))
              .width(38)
              .height(38)
              .borderRadius(8)
              .objectFit(ImageFit.Cover)
              .margin({ left: index === 0 ? 0 : -14 })
              .border({ width: 2, color: $r('app.color.wp_surface') })
              .backgroundColor($r('app.color.wp_skeleton'))
          }
        }, (entry: WpSavedEntry) => 'cover_' + entry.lang + entry.title)
      }

      Text('›')
        .fontSize(20)
        .fontColor($r('app.color.wp_text_tertiary'))
    }
    .width('100%')
    .padding({ left: 16, right: 14, top: 16, bottom: 16 })
    .borderRadius(18)
    .backgroundColor($r('app.color.wp_card'))
    .onClick(() => {
      WpNav.openList(list.id);
    })
    .gesture(LongPressGesture().onAction(() => {
      if (list.id !== 'default') {
        this.getUIContext().showAlertDialog({
          title: '删除阅读列表',
          message: '「' + list.name + '」中的条目将被移除，条目本身不会被删除。',
          primaryButton: {
            value: '取消',
            action: () => {
            }
          },
          secondaryButton: {
            value: '删除',
            fontColor: Color.Red,
            action: () => {
              WpStore.deleteList(list.id).then(() => {
                this.refresh();
              });
            }
          }
        });
      }
    }))
  }

  build() {
    Column() {
      Row() {
        Text('阅读列表')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(('app.color.wp_text_secondary'))
          .layoutWeight(1)

        Text('＋ 新建')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.wp_brand'))
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .borderRadius(16)
          .backgroundColor($r('app.color.wp_chip_bg'))
          .onClick(() => {
            this.dialog.open();
          })
      }
      .width('100%')
      .padding({ top: this.topInset + 58, bottom: 12 })
      .alignItems(VerticalAlign.Center)

      if (this.totalCount === 0) {
        Column() {
          WpEmptyView({
            emptyTitle: '还没有保存任何条目',
            emptyHint: '在条目页点击「保存」，即可离线阅读或稍后查看',
            icon: 'bookmark'
          })
          this.listCard(this.lists[0])
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Start)
      } else {
        Scroll() {
          Column({ space: 10 }) {
            ForEach(this.lists, (list: WpSavedList) => {
              this.listCard(list)
            }, (list: WpSavedList) => 'list_' + list.id)
          }
          .width('100%')
          .padding({ bottom: this.bottomInset + 96 })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .clip(true)
        .edgeEffect(EdgeEffect.Spring)
        .onTouch((event: TouchEvent) => {
          WpScroll.track(event);
        })
        .width('100%')
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16 })
    .backgroundColor($r('app.color.wp_bg'))
  }
}

