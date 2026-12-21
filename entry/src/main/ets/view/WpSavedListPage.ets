import { WpStore } from '../model/WpStore';
import { WpAuth } from '../common/WpAuth';
import { WpWiki } from '../model/WpWiki';
import { promptAction } from '@kit.ArkUI';
import { WpApi } from '../model/WpApi';
import { WpArticleParam, WpSavedEntry, WpSavedList, WpParsePayload } from '../model/WpModels';
import { WpNav, WpListParam } from '../common/WpNav';
import { WpEmptyView } from '../components/WpCommon';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { uiMaterial } from '@kit.ArkUI';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { fileIo, picker } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { util } from '@kit.ArkTS';

interface WpShareListPayload {
  list: Record<string, string[]>;
  name: string;
  description: string;
}

/** 批量离线时写到本地的快照结构，与条目页 saveOffline 写的一致 */
interface WpBatchSnap {
  display: string;
  desc: string;
  body: string;
}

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
        .fontColor($r('sys.color.font_primary'))
      TextInput({ placeholder: '列表名称', text: this.inputName })
        .height(44)
        .fontSize(15)
        .borderRadius(12)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .onChange((value: string) => {
          this.inputName = value;
        })
      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(42)
          .fontSize(15)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .fontColor($r('sys.color.font_secondary'))
          .onClick(() => {
            this.controller.close();
          })
        Button('保存')
          .layoutWeight(1)
          .height(42)
          .fontSize(15)
          .backgroundColor($r('app.color.wp_brand'))
          .fontColor($r('app.color.wp_on_brand'))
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
    .padding({ left: 22, right: 22, top: 20, bottom: 16 })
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
  /** 整列表离线下载：downloading 时标题右侧显示进度 */
  @State downloading: boolean = false;
  @State doneCount: number = 0;
  @State totalCount: number = 0;
  private renameDialog: CustomDialogController | null = null;

  private openRename(): void {
    const param: WpListParam | null = this.param;
    if (param === null) {
      return;
    }
    const oldName: string = this.listName;
    this.renameDialog = new CustomDialogController({
      builder: WpRenameDialog({
        initialName: this.listName,
        onConfirm: (name: string) => {
          this.doRename(param.listId, oldName, name);
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: false,
      width: '84%'
    });
    this.renameDialog.open();
  }

  /**
   * 改名：本地先改，登录状态下再改账号上的同名列表（ReadingLists 的 command=update）。
   * 远端没成功就明说「仅本机」，不当成已同步。
   */
  private async doRename(listId: string, oldName: string, name: string): Promise<void> {
    await WpStore.renameList(listId, name);
    this.refresh();
    if (oldName === name) {
      return;
    }
    let remote: boolean = false;
    if (WpAuth.signedIn()) {
      remote = await WpWiki.renameRemoteList(oldName, name);
    }
    this.getUIContext().getPromptAction().showToast({
      message: remote ? ('已改名为「' + name + '」，账号上也已同步') : ('已改名为「' + name + '」（仅本机）')
    });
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

  private safeName(name: string): string {
    const cleaned: string = name.replace(/[\\/:*?"<>|]/g, '_').trim();
    return cleaned.length > 0 ? cleaned.substring(0, 32) : '阅读列表';
  }

  /** 导出当前列表为官方 Android readingListsV1 JSON 文件（系统文件保存面板） */
  private async exportList(): Promise<void> {
    this.showMenu = false;
    const param: WpListParam | null = this.param;
    if (param === null) {
      return;
    }
    const list: WpSavedList | null = WpStore.getList(param.listId);
    if (list === null) {
      return;
    }
    try {
      const json: string = WpStore.exportListsJson([list.id]);
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const opts = new picker.DocumentSaveOptions();
      opts.newFileNames = ['WikiX-' + this.safeName(list.name) + '.json'];
      opts.fileSuffixChoices = ['JSON|.json'];
      const uris: string[] = await new picker.DocumentViewPicker(ctx).save(opts);
      if (uris.length === 0) {
        return;
      }
      const file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(file.fd, json);
      fileIo.closeSync(file.fd);
      this.getUIContext().getPromptAction().showToast({ message: '已导出 JSON 文件' });
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: '未导出（已取消或保存失败）' });
    }
  }

  /** 分享列表：生成官方 Special:ReadingLists?limport=... 链接，可被官方客户端接收 */
  private shareList(): void {
    this.showMenu = false;
    const param: WpListParam | null = this.param;
    if (param === null) {
      return;
    }
    const list: WpSavedList | null = WpStore.getList(param.listId);
    if (list === null) {
      return;
    }
    if (list.entries.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '列表还是空的，先保存几条再分享' });
      return;
    }
    try {
      const grouped: Record<string, string[]> = {};
      for (let i = 0; i < list.entries.length; i++) {
        const e: WpSavedEntry = list.entries[i];
        let arr: string[] | undefined = grouped[e.lang];
        if (arr === undefined) {
          arr = [];
          grouped[e.lang] = arr;
        }
        if (arr.indexOf(e.title) < 0) {
          arr.push(e.title);
        }
      }
      const payload: WpShareListPayload = { list: grouped, name: list.name, description: '' };
      const bytes: Uint8Array = new util.TextEncoder().encodeInto(JSON.stringify(payload));
      const b64: string = new util.Base64Helper().encodeToStringSync(bytes);
      const lang: string = list.entries[0].lang.length > 0 ? list.entries[0].lang : 'zh';
      const url: string = WpApi.baseUrl(lang) + '/wiki/Special:ReadingLists?limport=' +
        encodeURIComponent(b64) + '&wprov=rlsa1';
      const text: string = '维基百科阅读列表「' + list.name + '」（' + list.entries.length.toString() + ' 篇）\n' + url;
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const data: systemShare.SharedData = new systemShare.SharedData({
        utd: utd.UniformDataType.PLAIN_TEXT,
        content: text
      });
      const controller: systemShare.ShareController = new systemShare.ShareController(data);
      controller.show(ctx, {
        previewMode: systemShare.SharePreviewMode.DETAIL,
        selectionMode: systemShare.SelectionMode.SINGLE
      });
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: '分享暂不可用' });
    }
  }

  /**
   * 整列表离线（官方 iOS 的「Download」按钮）：逐条拉 parse 结果写成离线快照。
   * 已经离线过的条目跳过，不重复下载。
   */
  private async downloadAll(): Promise<void> {
    if (this.downloading) {
      return;
    }
    this.showMenu = false;
    this.downloading = true;
    this.doneCount = 0;
    this.totalCount = this.entries.length;
    let ok: number = 0;
    const queue: WpSavedEntry[] = this.entries.slice(0);
    for (let i = 0; i < queue.length; i++) {
      const entry: WpSavedEntry = queue[i];
      if (entry.offlinePath.length === 0) {
        const hit: boolean = await this.downloadOne(entry);
        if (hit) {
          ok++;
        }
      }
      this.doneCount = i + 1;
    }
    this.downloading = false;
    this.refresh();
    this.getUIContext().getPromptAction().showToast({
      message: ok > 0 ? ('已离线 ' + ok.toString() + ' 条') : '都已经离线过了'
    });
  }

  private pendingOffline(): number {
    let n: number = 0;
    for (let i = 0; i < this.entries.length; i++) {
      if (this.entries[i].offlinePath.length === 0) {
        n++;
      }
    }
    return n;
  }

  private async downloadOne(entry: WpSavedEntry): Promise<boolean> {
    const payload: WpParsePayload | null = await WpApi.parse(entry.lang, entry.title);
    if (payload === null) {
      return false;
    }
    const body: string = payload.text ?? '';
    if (body.length === 0) {
      return false;
    }
    const snapText: string = JSON.stringify({
      display: payload.displaytitle !== undefined ? payload.displaytitle : entry.title,
      desc: entry.description,
      body: body
    } as WpBatchSnap);
    const name: string = WpStore.safeFileName(entry.lang, entry.title);
    const path: string = WpStore.writeHtml(WpStore.offlineDir(), name, snapText);
    if (path.length === 0) {
      return false;
    }
    WpStore.markOffline(entry.lang, entry.title, path);
    return true;
  }

  private confirmDelete(): void {
    const param: WpListParam | null = this.param;
    if (param === null) {
      return;
    }
    this.showMenu = false;
    this.doDelete(param.listId, this.listName);
  }

  /** 删除：本地删完再删账号上的同名列表（command=delete），远端失败单独说明 */
  private async doDelete(listId: string, name: string): Promise<void> {
    await WpStore.deleteList(listId);
    let remote: boolean = false;
    if (WpAuth.signedIn()) {
      remote = await WpWiki.deleteRemoteList(name);
    }
    this.getUIContext().getPromptAction().showToast({
      message: remote ? '列表已删除，账号上也已删除' : '列表已在本机删除'
    });
    WpNav.back();
  }

  @Builder
  menuSheet() {
    Column() {
      Row() {
        Text(this.listName)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .padding({ left: 20, right: 56, top: 12, bottom: 8 })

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

      Text('导出列表（JSON）')
        .fontSize(15)
        .fontColor($r('app.color.wp_brand'))
        .width('100%')
        .height(50)
        .padding({ left: 20 })
        .textAlign(TextAlign.Start)
        .onClick(() => {
          this.exportList();
        })

      Text('分享列表')
        .fontSize(15)
        .fontColor($r('app.color.wp_brand'))
        .width('100%')
        .height(50)
        .padding({ left: 20 })
        .textAlign(TextAlign.Start)
        .onClick(() => {
          this.shareList();
        })

      Text('全部下载离线')
        .fontSize(15)
        .fontColor($r('app.color.wp_brand'))
        .width('100%')
        .height(50)
        .padding({ left: 20 })
        .textAlign(TextAlign.Start)
        .onClick(() => {
          this.downloadAll();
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
        Text('列表内条目会一并移出，条目本身不会被删除；登录时账号上的同名列表一起删除')
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
          .padding({ left: 20, right: 20, top: 8, bottom: 12 })
      } else {
        Text('下载全部离线：逐条抓取正文存到本机，没网也能读')
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
          .padding({ left: 20, right: 20, top: 8, bottom: 12 })
      }
    }
    .width('100%')
    .padding({ bottom: this.bottomInset + 8 })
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
        .fontColor($r('sys.color.font_primary'))
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.downloading) {
        Text('离线中 ' + this.doneCount.toString() + '/' + this.totalCount.toString())
          .fontSize(12)
          .fontColor($r('app.color.wp_brand'))
      }
      Text(this.entries.length.toString() + ' 条')
        .fontSize(12)
        .fontColor($r('sys.color.font_secondary'))
      Stack({ alignContent: Alignment.Center }) {
        WpIcon({ iconName: 'dots', iconSize: 20, iconColor: $r('sys.color.font_secondary') })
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
          .backgroundColor($r('sys.color.comp_background_tertiary'))
      } else {
        Text('W')
          .width(56)
          .height(56)
          .fontSize(20)
          .textAlign(TextAlign.Center)
          .fontColor($r('sys.color.font_tertiary'))
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .borderRadius(10)
      }
      Column({ space: 4 }) {
        Text(WpApi.display(entry.title))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (entry.description.length > 0) {
          Text(WpApi.display(entry.description))
            .fontSize(13)
            .fontColor($r('sys.color.font_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        Row({ space: 6 }) {
          Text(WpStore.langName(entry.lang))
            .fontSize(11)
            .fontColor($r('sys.color.font_secondary'))
          if (entry.offlinePath.length > 0) {
            Text('离线可用')
              .fontSize(11)
              .fontColor($r('app.color.wp_accent_green'))
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(6)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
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
        const p: WpListParam | null = this.param;
        if (p === null) {
          return;
        }
        WpStore.removeFromList(p.listId, entry.lang, entry.title).then(() => {
          this.refresh();
          if (WpAuth.signedIn()) {
            WpWiki.removeEntry(this.listName, entry.lang, entry.title);
          }
        });
      })
  }

  @Builder
  offlineBar() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(34)
          .height(34)
          .borderRadius(17)
          .backgroundColor($r('app.color.wp_brand_soft'))
        WpIcon({ iconName: 'bookmark', iconSize: 16, iconColor: $r('app.color.wp_brand') })
      }
      .width(34)
      .height(34)

      Column({ space: 2 }) {
        Text(this.downloading
          ? ('正在离线 ' + this.doneCount.toString() + '/' + this.totalCount.toString())
          : (this.pendingOffline() > 0 ? '下载全部离线' : '全部已离线'))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
        Text('把正文存到本机，没网也能读')
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (!this.downloading && this.pendingOffline() > 0) {
        Text('开始')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.wp_brand'))
          .padding({ left: 12, right: 4, top: 6, bottom: 6 })
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 12, bottom: 12 })
    .margin({ top: 6, bottom: 10 })
    .borderRadius(16)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.downloadAll();
    })
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Bottom }) {
        Column() {
          if (this.entries.length === 0) {
            Column() {
              Column().width('100%').height(60 + this.topInset)
              Column() {
                WpEmptyView({
                  emptyTitle: '这个列表还是空的',
                  emptyHint: '在条目页点击「保存」，即可加入阅读列表',
                  icon: 'bookmark'
                })
              }
              .width('100%')
              .layoutWeight(1)
              .justifyContent(FlexAlign.Center)
            }
            .width('100%')
            .height('100%')
          } else {
            List() {
              ListItem() {
                Column().width('100%').height(60 + this.topInset)
              }
              ListItem() {
                Column() {
                  this.offlineBar()
                }
                .width('100%')
                .padding({ left: 16, right: 16 })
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
            .divider({ strokeWidth: 1, color: $r('sys.color.comp_divider'), startMargin: 68 })
            .contentEndOffset(this.bottomInset + 24)
          }
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('sys.color.background_primary'))
    }
    .title(this.topBar(), {
      barStyle: BarStyle.STACK,
      scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR },
      systemMaterial: wpImmersiveMaterial(this.material)
    })
    .hideBackButton(true)
    // 列表管理面板走系统半模态：形变、边缘流光与玻璃底板都由系统合成，不再手搭遮罩层
    .bindSheet($$this.showMenu, this.menuSheet, {
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      showClose: true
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


