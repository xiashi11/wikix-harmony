import { WpStore } from '../model/WpStore';
import { promptAction } from '@kit.ArkUI';
import { WpApi } from '../model/WpApi';
import { WpArticleParam, WpSavedEntry, WpSavedList } from '../model/WpModels';
import { WpNav, WpListParam } from '../common/WpNav';
import { WpEmptyView } from '../components/WpCommon';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { uiMaterial } from '@kit.ArkUI';
import { wpImmersiveMaterial } from '../common/WpGlass';

@CustomDialog
struct WpRenameDialog {
  controller: CustomDialogController;
  initialName: string = '';
  onConfirm: (name: string) => void = () => {
  };
  @State inputName: string = '';

  aboutToAppear(): void {
    this.inputName = this.initialName;
  }

  build() {
    Column({ space: 16 }) {
      Text('重命名列表')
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
        Button('保存')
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
export struct WpSavedListPage {
  private param: WpListParam | null = WpNav.pendingList;
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @StorageLink('wpSavedRev') savedRev: number = 0;
  @State entries: WpSavedEntry[] = [];
  @State listName: string = '阅读列表';
  @State showMenu: boolean = false;
  private renameDialog: CustomDialogController | null = null;

  private openRename(): void {
    const param: WpListParam | null = this.param;
    if (param === null) {
      return;
    }
    this.renameDialog = new CustomDialogController({
      builder: WpRenameDialog({
        initialName: this.listName,
        onConfirm: (name: string) => {
          WpStore.renameList(param.listId, name).then(() => {
            this.refresh();
            this.getUIContext().getPromptAction().showToast({ message: '已重命名为「' + name + '」' });
          });
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true,
      width: '84%'
    });
    this.renameDialog.open();
  }

  aboutToAppear(): void {
    this.refresh();
  }

  private refresh(): void {
    if (this.param === null) {
      return;
    }
    const list: WpSavedList | null = WpStore.getList(this.param.listId);
    if (list !== null) {
      this.listName = list.name;
      this.entries = list.entries.slice(0);
    }
  }

  private openListMenu(): void {
    this.showMenu = true;
  }

  private confirmDelete(): void {
    const param: WpListParam | null = this.param;
    if (param === null) {
      return;
    }
    this.showMenu = false;
    WpStore.deleteList(param.listId).then(() => {
      this.getUIContext().getPromptAction().showToast({ message: '列表已删除' });
      WpNav.back();
    });
  }

  @Builder
  menuSheet() {
    Column() {
      Row() {
        Text(this.listName)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.wp_text'))
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('✕')
          .fontSize(14)
          .fontColor($r('app.color.wp_text_tertiary'))
          .padding(8)
          .onClick(() => {
            this.showMenu = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 16, top: 12, bottom: 8 })

      Text('重命名')
        .fontSize(15)
        .fontColor($r('app.color.wp_brand'))
        .width('100%')
        .height(50)
        .padding({ left: 20 })
        .textAlign(TextAlign.Start)
        .onClick(() => {
          this.showMenu = false;
          this.openRename();
        })
      if (this.param !== null && this.param.listId !== 'default') {
        Text('删除列表')
          .fontSize(15)
          .fontColor('#C9302C')
          .width('100%')
          .height(50)
          .padding({ left: 20 })
          .textAlign(TextAlign.Start)
          .onClick(() => {
            this.confirmDelete();
          })
      }
      Text('列表内条目会一并移出，条目本身不会被删除')
        .fontSize(11)
        .fontColor($r('app.color.wp_text_tertiary'))
        .width('100%')
        .padding({ left: 20, right: 20, top: 8, bottom: 12 })
    }
    .width('100%')
    .backgroundColor($r('app.color.wp_surface'))
    .borderRadius({ topLeft: 20, topRight: 20 })
  }

  @Builder
  topBar() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Text(this.listName)
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .letterSpacing(-0.3)
        .fontColor($r('app.color.wp_text'))
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(this.entries.length.toString() + ' 条')
        .fontSize(12)
        .fontColor($r('app.color.wp_text_tertiary'))
      Stack({ alignContent: Alignment.Center }) {
        WpIcon({ iconName: 'dots', iconSize: 20, iconColor: $r('app.color.wp_text_secondary') })
      }
      .width(36)
      .height(36)
      .accessibilityText('列表管理')
      .accessibilityLevel('yes')
      .onClick(() => {
        this.openListMenu();
      })
    }
    .width('100%')
    .height(60 + this.topInset)
    .padding({ top: this.topInset })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  entryRow(entry: WpSavedEntry) {
    Row({ space: 12 }) {
      if (entry.thumb.length > 0) {
        Image(WpApi.imageUrl(entry.thumb))
          .width(56)
          .height(56)
          .borderRadius(10)
          .objectFit(ImageFit.Cover)
          .backgroundColor($r('app.color.wp_skeleton'))
      } else {
        Text('W')
          .width(56)
          .height(56)
          .fontSize(20)
          .textAlign(TextAlign.Center)
          .fontColor($r('app.color.wp_text_tertiary'))
          .backgroundColor($r('app.color.wp_chip_bg'))
          .borderRadius(10)
      }
      Column({ space: 4 }) {
        Text(entry.title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.wp_text'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (entry.description.length > 0) {
          Text(entry.description)
            .fontSize(13)
            .fontColor($r('app.color.wp_text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        Row({ space: 6 }) {
          Text(WpStore.langName(entry.lang))
            .fontSize(11)
            .fontColor($r('app.color.wp_text_tertiary'))
          if (entry.offlinePath.length > 0) {
            Text('离线可用')
              .fontSize(11)
              .fontColor($r('app.color.wp_accent_green'))
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(6)
              .backgroundColor($r('app.color.wp_chip_bg'))
          }
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
    .onClick(() => {
      WpNav.openArticle(new WpArticleParam(entry.title, entry.lang, entry.description, entry.thumb));
    })
  }

  @Builder
  deleteAction(entry: WpSavedEntry) {
    Text('移除')
      .fontSize(14)
      .fontColor(Color.White)
      .width(76)
      .height('100%')
      .textAlign(TextAlign.Center)
      .backgroundColor('#D9432F')
      .onClick(() => {
        WpStore.removeEntry(entry.lang, entry.title).then(() => {
          this.refresh();
        });
      })
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Bottom }) {
        Column() {
          if (this.entries.length === 0) {
            WpEmptyView({
              emptyTitle: '这个列表还是空的',
              emptyHint: '在条目页点击「保存」，即可加入阅读列表',
              icon: 'bookmark'
            })
          } else {
            List() {
              ListItem() {
                Column().width('100%').height(60 + this.topInset)
              }
              ForEach(this.entries, (entry: WpSavedEntry) => {
                ListItem() {
                  this.entryRow(entry)
                }
                .swipeAction({ end: this.deleteAction(entry) })
              }, (entry: WpSavedEntry) => entry.lang + entry.title)
            }
            .layoutWeight(1)
            .width('100%')
            .scrollBar(BarState.Off)
            .clip(true)
            .divider({ strokeWidth: 1, color: $r('app.color.wp_divider'), startMargin: 68 })
            .contentEndOffset(this.bottomInset + 24)
          }
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16 })

        if (this.showMenu) {
          Column() {
            Column() {
              this.menuSheet()
            }
            .width('100%')
            .padding({ bottom: this.bottomInset + 8 })
            .onClick(() => {
            })
            .transition(TransitionEffect.move(TransitionEdge.BOTTOM)
              .animation({ duration: 240, curve: Curve.EaseOut }))
          }
          .width('100%')
          .height('100%')
          .backgroundColor('#66000000')
          .justifyContent(FlexAlign.End)
          .onClick(() => {
            this.showMenu = false;
          })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.wp_bg'))
    }
    .title(this.topBar(), {
      barStyle: BarStyle.STACK,
      scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR },
      systemMaterial: wpImmersiveMaterial(this.material)
    })
    .hideBackButton(true)
    .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
    .backgroundColor($r('app.color.wp_bg'))
  }
}


