import { WpScroll } from '../common/WpScroll';
import { WpTopBus } from '../common/WpTopBus';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WpStore, WpListImportResult } from '../model/WpStore';
import { WpApi } from '../model/WpApi';
import { WpRecList } from '../model/WpRecList';
import {
  WpSavedEntry,
  WpSavedList,
  WpArticleParam,
  WpRecState,
  WpPageSize
} from '../model/WpModels';
import { WpNav } from '../common/WpNav';
import { WpIcon } from '../common/WpIcon';
import { WpAuth } from '../common/WpAuth';
import { WpWiki } from '../model/WpWiki';
import { promptAction } from '@kit.ArkUI';
import { WpHaptic } from '../common/WpMotion';
import { fileIo, picker } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';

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
        Button('创建')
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

@CustomDialog
struct WpRenameSavedDialog {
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
      Text('重命名阅读列表')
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

/**
 * 已保存页，对齐官方 ReadingListsFragment / ReadingListsScreen：
 * 标签「所有条目 / 收藏」，收藏页依次为引导卡 → 发现卡 → 阅读列表；
 * 列表行显示「N篇条目, X MB」和四格封面拼贴；长按可重命名 / 删除（默认列表除外）。
 */
@Component
export struct WpSavedTab {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageLink('wpSavedRev') @Watch('onSavedChanged') savedRev: number = 0;
  @StorageLink('wpRecRev') @Watch('onSavedChanged') recRev: number = 0;
  /** 标题栏搜索按钮开合 Saved 页内搜索框 */
  @StorageProp('wpSavedSearchOpen') @Watch('onSearchOpenChanged') searchOpen: boolean = false;
  private listsScroll: Scroller = new Scroller();
  private hitScroll: Scroller = new Scroller();
  topBus: WpTopBus = new WpTopBus();

  @State lists: WpSavedList[] = [];
  /** 收藏标签只显示自定义列表，默认列表属于所有条目 */
  @State collections: WpSavedList[] = [];
  @State allEntries: WpSavedEntry[] = [];
  @State totalCount: number = 0;
  /** 官方两个标签：所有条目 / 收藏 */
  @State viewTab: string = 'all';
  @State onboarded: boolean = true;
  @State kw: string = '';
  @State hits: WpSavedEntry[] = [];
  @StorageProp('wpAuthUser') authUser: string = '';
  @State syncing: boolean = false;
  @State importing: boolean = false;
  @State pullRefreshing: boolean = false;
  @State sortMode: string = 'default';
  @State recEnabled: boolean = true;
  @State recHasItems: boolean = false;
  @State recNew: boolean = false;
  @State recThumbs: string[] = [];
  @State recFreqDesc: string = '';
  /** 字节数异步取回后用它触发列表重绘 */
  @State sizesRev: number = 0;
  /** 引导卡“不用了”后的轻提示 */
  @State toastText: string = '';

  private sortOf(src: WpSavedList[]): WpSavedList[] {
    const out: WpSavedList[] = src.slice(0);
    if (this.sortMode === 'name') {
      out.sort((a: WpSavedList, b: WpSavedList) => a.name.localeCompare(b.name, 'zh-Hans-CN'));
    } else if (this.sortMode === 'count') {
      out.sort((a: WpSavedList, b: WpSavedList) => b.entries.length - a.entries.length);
    }
    return out;
  }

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
    customStyle: false,
    width: '84%'
  });

  private renameDialog: CustomDialogController | null = null;

  private async syncNow(): Promise<void> {
    if (this.syncing) {
      return;
    }
    if (!WpAuth.signedIn()) {
      this.pullRefreshing = false;
      promptAction.showToast({ message: '先到「更多 → 账号」登录' });
      return;
    }
    this.syncing = true;
    const pulled: number = await WpWiki.pullLists();
    const pushed: number = await WpWiki.pushLists();
    this.syncing = false;
    this.pullRefreshing = false;
    this.refresh();
    if (pulled < 0 || pushed < 0) {
      promptAction.showToast({ message: '同步失败，请检查网络或代理' });
      return;
    }
    promptAction.showToast({ message: '已拉回 ' + pulled.toString() + ' 条，已上传 ' + pushed.toString() + ' 条' });
  }

  private backToTop(): void {
    try {
      this.listsScroll.scrollEdge(Edge.Top);
    } catch (e) {
    }
    try {
      this.hitScroll.scrollEdge(Edge.Top);
    } catch (e) {
    }
  }

  /** 从系统文件选择器挑一个 JSON（官方 readingListsV1 或 WikiX 导出）并导入合并 */
  private async importLists(): Promise<void> {
    if (this.importing) {
      return;
    }
    this.importing = true;
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const opts = new picker.DocumentSelectOptions();
      opts.maxSelectNumber = 1;
      opts.fileSuffixFilters = ['JSON|.json'];
      const uris: string[] = await new picker.DocumentViewPicker(ctx).select(opts);
      if (uris.length === 0) {
        this.importing = false;
        return;
      }
      const file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_ONLY);
      const size: number = fileIo.statSync(file.fd).size;
      const buf: ArrayBuffer = new ArrayBuffer(size);
      fileIo.readSync(file.fd, buf);
      fileIo.closeSync(file.fd);
      const raw: string = util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(buf));
      const result: WpListImportResult = await WpStore.importListsJson(raw);
      this.importing = false;
      if (result.error.length > 0) {
        promptAction.showToast({ message: result.error });
        return;
      }
      this.viewTab = 'collection';
      this.refresh();
      WpHaptic.tap();
      promptAction.showToast({
        message: '已导入 ' + result.lists.toString() + ' 个列表，新增 ' + result.entries.toString() + ' 条'
      });
    } catch (err) {
      this.importing = false;
      promptAction.showToast({ message: '未导入（已取消或文件无法读取）' });
    }
  }

  aboutToAppear(): void {
    WpAuth.load();
    AppStorage.setOrCreate('wpAuthUser', WpAuth.user);
    this.topBus.onTab(1, () => {
      this.backToTop();
    });
    this.topBus.onBar(1, () => {
      this.backToTop();
    });
    hilog.info(0x0000, 'WpTabs', 'WpSavedTab mount');
    this.refresh();
    WpRecList.ensureFresh().then((changed: boolean) => {
      if (changed) {
        this.refresh();
      }
    });
  }

  onSavedChanged(): void {
    this.refresh();
  }

  onSearchOpenChanged(): void {
    if (!this.searchOpen) {
      this.kw = '';
      this.hits = [];
    }
  }

  private refresh(): void {
    const all: WpSavedList[] = this.sortOf(WpStore.getLists());
    this.lists = all;
    const cols: WpSavedList[] = [];
    for (let i = 0; i < all.length; i++) {
      if (all[i].id !== 'default') {
        cols.push(all[i]);
      }
    }
    this.collections = cols;
    this.totalCount = WpStore.totalSaved();
    const flat: WpSavedEntry[] = [];
    const keys: string[] = [];
    for (let i = 0; i < all.length; i++) {
      const entries: WpSavedEntry[] = all[i].entries;
      for (let j = 0; j < entries.length; j++) {
        const e: WpSavedEntry = entries[j];
        const k: string = e.lang + '|' + e.title;
        if (keys.indexOf(k) < 0) {
          keys.push(k);
          flat.push(e);
        }
      }
    }
    this.allEntries = flat;
    this.recEnabled = WpStore.recEnabled();
    const st: WpRecState = WpStore.getRecState();
    this.recHasItems = this.recEnabled && st.items.length > 0;
    this.recNew = this.recHasItems && st.isNew;
    const thumbs: string[] = [];
    for (let i = 0; i < st.items.length && thumbs.length < 4; i++) {
      if (st.items[i].thumb.length > 0) {
        thumbs.push(st.items[i].thumb);
      }
    }
    this.recThumbs = thumbs;
    this.recFreqDesc = WpRecList.frequencyDesc(WpStore.recFrequency());
    this.onboarded = WpStore.recOnboardingShown() || !this.recEnabled;
    if (this.kw.trim().length > 0) {
      this.filter(this.kw);
    }
    this.ensureSizes(flat);
  }

  /** 列表行大小：用已缓存的 wikitext 字节数求和，缺的异步补拉一次 */
  private async ensureSizes(entries: WpSavedEntry[]): Promise<void> {
    const byLang: Map<string, string[]> = new Map<string, string[]>();
    for (let i = 0; i < entries.length; i++) {
      const e: WpSavedEntry = entries[i];
      if (WpStore.pageSizeOf(e.lang, e.title) > 0) {
        continue;
      }
      let arr: string[] | undefined = byLang.get(e.lang);
      if (arr === undefined) {
        arr = [];
        byLang.set(e.lang, arr);
      }
      if (arr.indexOf(e.title) < 0) {
        arr.push(e.title);
      }
    }
    let changed: boolean = false;
    const langs: string[] = Array.from(byLang.keys());
    for (let i = 0; i < langs.length; i++) {
      const titles: string[] | undefined = byLang.get(langs[i]);
      if (titles === undefined || titles.length === 0) {
        continue;
      }
      const map: Map<string, number> = await WpApi.pageLengths(langs[i], titles);
      const pairs: WpPageSize[] = [];
      map.forEach((v: number, k: string) => {
        pairs.push({ k: k, v: v } as WpPageSize);
      });
      if (pairs.length > 0) {
        await WpStore.cachePageSizes(langs[i], pairs);
        changed = true;
      }
    }
    if (changed) {
      this.sizesRev = this.sizesRev + 1;
    }
  }

  private listSizeText(list: WpSavedList): string {
    const n: number = list.entries.length;
    let bytes: number = 0;
    for (let i = 0; i < n; i++) {
      bytes += WpStore.pageSizeOf(list.entries[i].lang, list.entries[i].title);
    }
    if (bytes <= 0) {
      return n.toString() + ' 篇条目';
    }
    return n.toString() + ' 篇条目, ' + (bytes / 1048576).toFixed(2) + ' MB';
  }

  /** 跨所有阅读列表按标题/摘要过滤 */
  private filter(text: string): void {
    this.kw = text;
    const q: string = text.trim().toLowerCase();
    if (q.length === 0) {
      this.hits = [];
      return;
    }
    const out: WpSavedEntry[] = [];
    const lists: WpSavedList[] = WpStore.getLists();
    for (let i = 0; i < lists.length; i++) {
      const entries: WpSavedEntry[] = lists[i].entries;
      for (let j = 0; j < entries.length; j++) {
        const entry: WpSavedEntry = entries[j];
        if (entry.title.toLowerCase().indexOf(q) >= 0 ||
          entry.description.toLowerCase().indexOf(q) >= 0) {
          out.push(entry);
        }
      }
    }
    this.hits = out;
  }

  /** 引导卡：开始 → 进入官方同款推荐列表引导流程；不用了 → 收起并持久化 */
  private startOnboard(): void {
    WpHaptic.tap();
    WpNav.openRecOnboarding();
  }

  private dismissOnboard(): void {
    WpHaptic.tap();
    this.onboarded = true;
    WpStore.markRecOnboardingShown();
    this.toastText = '以后可在「更多 → 阅读 → 发现」中开启';
    promptAction.showToast({ message: this.toastText });
  }

  /** 列表里某条已保存条目所属的收藏列表名 */
  private listNamesOf(entry: WpSavedEntry): string[] {
    const out: string[] = [];
    for (let i = 0; i < this.collections.length; i++) {
      const entries: WpSavedEntry[] = this.collections[i].entries;
      for (let j = 0; j < entries.length; j++) {
        if (entries[j].lang === entry.lang && entries[j].title === entry.title) {
          out.push(this.collections[i].name);
          break;
        }
      }
    }
    return out;
  }

  private confirmDeleteList(list: WpSavedList): void {
    if (list.id === 'default') {
      return;
    }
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
          this.doDeleteList(list);
        }
      }
    });
  }

  private async doDeleteList(list: WpSavedList): Promise<void> {
    await WpStore.deleteList(list.id);
    let remote: boolean = false;
    if (WpAuth.signedIn()) {
      remote = await WpWiki.deleteRemoteList(list.name);
    }
    promptAction.showToast({ message: remote ? '列表已删除，账号上也已删除' : '列表已在本机删除' });
    this.refresh();
  }

  private openRename(list: WpSavedList): void {
    if (list.id === 'default') {
      return;
    }
    this.renameDialog = new CustomDialogController({
      builder: WpRenameSavedDialog({
        initialName: list.name,
        onConfirm: (name: string) => {
          this.doRenameList(list, name);
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: false,
      width: '84%'
    });
    this.renameDialog.open();
  }

  private async doRenameList(list: WpSavedList, name: string): Promise<void> {
    const oldName: string = list.name;
    await WpStore.renameList(list.id, name);
    this.refresh();
    if (oldName === name) {
      return;
    }
    let remote: boolean = false;
    if (WpAuth.signedIn()) {
      remote = await WpWiki.renameRemoteList(oldName, name);
    }
    promptAction.showToast({
      message: remote ? ('已改名为「' + name + '」，账号上也已同步') : ('已改名为「' + name + '」（仅本机）')
    });
  }

  /** 官方标签：选中用品牌色，下划线宽度跟文字一致、3dp 顶圆角 */
  @Builder
  tabChip(mode: string, label: string, badge: boolean) {
    Column({ space: 6 }) {
      Row({ space: 5 }) {
        Text(label)
          .fontSize(15)
          .fontWeight(this.viewTab === mode ? FontWeight.Bold : FontWeight.Normal)
          .fontColor(this.viewTab === mode ? $r('app.color.wp_brand') : $r('sys.color.font_secondary'))
        if (badge) {
          Row()
            .width(6)
            .height(6)
            .borderRadius(3)
            .backgroundColor('#D93025')
        }
      }
      .alignItems(VerticalAlign.Center)

      Row()
        .width(label.length * 15)
        .height(3)
        .borderRadius({ topLeft: 3, topRight: 3 })
        .backgroundColor($r('app.color.wp_brand'))
        .opacity(this.viewTab === mode ? 1 : 0)
    }
    .alignItems(HorizontalAlign.Center)
    .padding({ top: 8, bottom: 0, left: 6, right: 6 })
    .onClick(() => {
      this.viewTab = mode;
      this.kw = '';
      this.hits = [];
      WpScroll.reset();
      WpHaptic.tap();
    })
  }

  /** 官方四格拼贴：72dp、外圆角 16、格子间 1dp、无图用边框色占位 */
  @Builder
  collage(thumbs: string[], size: number) {
    Column({ space: 1 }) {
      Row({ space: 1 }) {
        this.collageCell(thumbs.length > 0 ? thumbs[0] : '', size)
        this.collageCell(thumbs.length > 1 ? thumbs[1] : '', size)
      }
      Row({ space: 1 }) {
        this.collageCell(thumbs.length > 2 ? thumbs[2] : '', size)
        this.collageCell(thumbs.length > 3 ? thumbs[3] : '', size)
      }
    }
    .width(size)
    .height(size)
    .borderRadius(16)
    .clip(true)
  }

  @Builder
  collageCell(thumb: string, size: number) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('sys.color.comp_background_tertiary'))
      if (thumb.length > 0) {
        Image(WpApi.imageUrl(thumb))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
      }
    }
    .width((size - 1) / 2)
    .height((size - 1) / 2)
  }

  /** 官方默认列表为空时：灰色书签图标占位 */
  @Builder
  emptyBookmark() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(72)
        .height(72)
        .borderRadius(8)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
      WpIcon({ iconName: 'bookmark', iconSize: 22, iconColor: $r('sys.color.font_tertiary') })
    }
    .width(72)
    .height(72)
  }

  @Builder
  guideCard() {
    Column({ space: 10 }) {
      Text('新的！')
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_secondary'))
        .padding({ left: 8, right: 8, top: 3, bottom: 3 })
        .borderRadius(8)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
      Text('发现为你挑选的条目')
        .fontSize(20)
        .fontFamily('serif')
        .fontWeight(FontWeight.Bold)
        .fontColor($r('sys.color.font_primary'))
      Text('你的每周维基百科阅读列表，为你精心挑选。')
        .fontSize(13)
        .fontColor($r('sys.color.font_secondary'))
        .lineHeight(19)
      Row({ space: 10 }) {
        Text('开始使用')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.wp_brand'))
          .textAlign(TextAlign.Center)
          .height(38)
          .padding({ left: 26, right: 26 })
          .borderRadius(19)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .onClick(() => {
            this.startOnboard();
          })
        Text('不用了，谢谢')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_secondary'))
          .textAlign(TextAlign.Center)
          .height(38)
          .padding({ left: 18, right: 18 })
          .onClick(() => {
            this.dismissOnboard();
          })
      }
      .margin({ top: 4 })
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 16, bottom: 16 })
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .border({ width: 1, color: $r('sys.color.comp_divider') })
  }

  /** Discover 卡右侧 2×2 缩略图网格：宽度跟随 0.9 栏，不会挤到文字 */
  private recThumbAt(thumbs: string[], idx: number): string {
    return idx < thumbs.length ? thumbs[idx] : '';
  }

  @Builder
  recCell(thumb: string) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('sys.color.comp_background_tertiary'))
      if (thumb.length > 0) {
        Image(WpApi.imageUrl(thumb))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .draggable(false)
      }
    }
    .layoutWeight(1)
    .height('100%')
  }

  @Builder
  recCollage(thumbs: string[]) {
    Column({ space: 2 }) {
      Row({ space: 2 }) {
        this.recCell(this.recThumbAt(thumbs, 0))
        this.recCell(this.recThumbAt(thumbs, 1))
      }
      .width('100%')
      .layoutWeight(1)
      Row({ space: 2 }) {
        this.recCell(this.recThumbAt(thumbs, 2))
        this.recCell(this.recThumbAt(thumbs, 3))
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height(140)
    .borderRadius(14)
    .clip(true)
    .backgroundColor($r('sys.color.comp_background_tertiary'))
  }

  /** 官方发现卡：左 1.1 文案（发现 / 为 X 打造 / 频率说明），右 0.9 的 140 高 2×2 缩略图 */
  @Builder
  discoveryCard() {
    Row({ space: 14 }) {
      Column({ space: 5 }) {
        Row({ space: 5 }) {
          Text('发现')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_primary'))
          if (this.recNew) {
            Row()
              .width(6)
              .height(6)
              .borderRadius(3)
              .backgroundColor('#D93025')
          }
        }
        Row({ space: 5 }) {
          Text('W')
            .fontSize(16)
            .fontFamily('serif')
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.wp_brand'))
          if (this.authUser.length > 0) {
            Text() {
              Span('为 ')
              Span(this.authUser).fontWeight(FontWeight.Bold)
              Span(' 打造')
            }
            .fontSize(14)
            .fontFamily('serif')
            .fontColor($r('sys.color.font_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          } else {
            Text('专为你打造')
              .fontSize(14)
              .fontFamily('serif')
              .fontColor($r('sys.color.font_primary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        Text(this.recFreqDesc)
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .lineHeight(18)
          .maxLines(4)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1.1)

      Column() {
        this.recCollage(this.recThumbs)
      }
      .layoutWeight(0.9)
      .height(140)
    }
    .width('100%')
    .padding(16)
    .borderRadius(16)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .shadow({ radius: 8, color: '#1A000000', offsetY: 2 })
    .alignItems(VerticalAlign.Top)
    .onClick(() => {
      WpHaptic.tap();
      WpNav.openRecList();
    })
  }

  @Builder
  listMenu(list: WpSavedList) {
    Menu() {
      if (list.id !== 'default') {
        MenuItem({ content: '重命名' })
          .onClick(() => {
            this.openRename(list);
          })
        MenuItem({ content: '删除' })
          .onClick(() => {
            this.confirmDeleteList(list);
          })
      } else {
        MenuItem({ content: '默认列表不能重命名或删除' })
      }
    }
  }

  @Builder
  listRow(list: WpSavedList) {
    Row({ space: 12 }) {
      Column({ space: 3 }) {
        Text(list.name)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.listSizeText(list))
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
          .maxLines(2)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (list.entries.length > 0) {
        this.collage(this.listThumbs(list), 72)
      } else if (list.id === 'default') {
        this.emptyBookmark()
      } else {
        this.collage([], 72)
      }
    }
    .width('100%')
    .padding({ top: 16, bottom: 16 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      WpNav.openList(list.id);
    })
    .bindContextMenu(this.listMenu(list), ResponseType.LongPress)
  }

  private listThumbs(list: WpSavedList): string[] {
    const out: string[] = [];
    for (let i = 0; i < list.entries.length && out.length < 4; i++) {
      const t: string = list.entries[i].thumb;
      if (t.length > 0 && out.indexOf(t) < 0) {
        out.push(t);
      }
    }
    return out;
  }

  /** 官方 ReadingListPageRow：封面、标题、描述、所属收藏标签 */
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
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width(56)
            .height(56)
            .borderRadius(10)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
          WpIcon({ iconName: 'character', iconSize: 20, iconColor: $r('sys.color.font_tertiary') })
        }
        .width(56)
        .height(56)
      }

      Column({ space: 3 }) {
        Text(WpApi.display(entry.title))
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        if (entry.description.length > 0) {
          Text(WpApi.display(entry.description))
            .fontSize(13)
            .fontColor($r('sys.color.font_secondary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        if (this.listNamesOf(entry).length > 0) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.listNamesOf(entry), (name: string) => {
              Row({ space: 4 }) {
                WpIcon({ iconName: 'list', iconSize: 11, iconColor: $r('sys.color.font_secondary') })
                Text(name)
                  .fontSize(11)
                  .fontColor($r('sys.color.font_secondary'))
                  .maxLines(1)
              }
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(10)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .margin({ right: 6, top: 4 })
            }, (name: string) => 'chip_' + name)
          }
          .width('100%')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      WpNav.openArticle(new WpArticleParam(entry.title, entry.lang, entry.description, entry.thumb));
    })
  }

  @Builder
  hitRow(entry: WpSavedEntry) {
    this.entryRow(entry)
  }

  @Builder
  sortMenu() {
    Menu() {
      MenuItem({ content: (this.sortMode === 'default' ? '✓ ' : '') + '默认顺序' })
        .onClick(() => {
          this.sortMode = 'default';
          this.refresh();
        })
      MenuItem({ content: (this.sortMode === 'name' ? '✓ ' : '') + '按名称' })
        .onClick(() => {
          this.sortMode = 'name';
          this.refresh();
        })
      MenuItem({ content: (this.sortMode === 'count' ? '✓ ' : '') + '按条目数' })
        .onClick(() => {
          this.sortMode = 'count';
          this.refresh();
        })
    }
  }

  /** 收藏标签内容：引导卡 → 发现卡 → 阅读列表 / 空状态 */
  @Builder
  collectionsView() {
    Refresh({ refreshing: $$this.pullRefreshing }) {
      Scroll(this.listsScroll) {
        Column({ space: 0 }) {
          if (!this.onboarded && this.recEnabled) {
            Column() {
              this.guideCard()
            }.margin({ top: 12, bottom: 12 })
          }
          if (this.recHasItems) {
            this.discoveryCard()
          }

          if (this.collections.length === 0) {
            Column({ space: 10 }) {
              Stack({ alignContent: Alignment.Center }) {
                Column()
                  .width(64)
                  .height(64)
                  .borderRadius(32)
                  .backgroundColor($r('sys.color.comp_background_tertiary'))
                WpIcon({ iconName: 'bookmark', iconSize: 26, iconColor: $r('sys.color.font_tertiary') })
              }
              .margin({ top: 28 })
              Text('还没有创建任何收藏')
                .fontSize(18)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_primary'))
              Text('把条目收进一个个阅读列表，按主题整理你想读的内容。')
                .fontSize(13)
                .lineHeight(20)
                .fontColor($r('sys.color.font_secondary'))
                .textAlign(TextAlign.Center)
              Button('新建收藏')
                .height(40)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .backgroundColor($r('app.color.wp_brand'))
                .fontColor($r('app.color.wp_on_brand'))
                .margin({ top: 6 })
                .onClick(() => {
                  this.dialog.open();
                })
              Text(this.importing ? '导入中…' : '导入阅读列表')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.wp_brand'))
                .height(40)
                .padding({ left: 18, right: 18 })
                .onClick(() => {
                  this.importLists();
                })
            }
            .width('100%')
            .padding({ left: 28, right: 28, top: 10, bottom: 30 })
            .alignItems(HorizontalAlign.Center)
          } else {
            Row({ space: 8 }) {
              Text('阅读列表')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_secondary'))
                .layoutWeight(1)
              Text('排序 ▾')
                .fontSize(13)
                .fontColor($r('app.color.wp_brand'))
                .padding({ left: 8, right: 8, top: 8, bottom: 8 })
                .bindMenu(this.sortMenu())
              if (this.authUser.length > 0) {
                Text(this.syncing ? '同步中' : '同步')
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.syncing ? $r('sys.color.font_tertiary') : $r('app.color.wp_brand'))
                  .padding({ left: 10, right: 10, top: 8, bottom: 8 })
                  .onClick(() => {
                    this.pullRefreshing = true;
                    this.syncNow();
                  })
              }
              Text(this.importing ? '导入中…' : '导入')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.importing ? $r('sys.color.font_tertiary') : $r('app.color.wp_brand'))
                .padding({ left: 8, right: 8, top: 8, bottom: 8 })
                .onClick(() => {
                  this.importLists();
                })
              Text('＋ 新建')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.wp_brand'))
                .padding({ left: 10, right: 8, top: 8, bottom: 8 })
                .onClick(() => {
                  this.dialog.open();
                })
            }
            .width('100%')
            .padding({ top: 14, bottom: 2 })
            .alignItems(VerticalAlign.Center)

            ForEach(this.collections, (list: WpSavedList) => {
              Column() {
                this.listRow(list)
                Divider().color($r('sys.color.comp_divider'))
              }
            }, (list: WpSavedList) => 'list_' + list.id + '_' + list.entries.length.toString() + '_' +
              this.sizesRev.toString() + '_' + this.sortMode)
          }
          Column().height(this.bottomInset + 96)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .clip(true)
      .edgeEffect(EdgeEffect.Spring)
      .onScroll((xOffset: number, yOffset: number) => {
        let y: number = yOffset;
        try {
          y = this.listsScroll.currentOffset().yOffset;
        } catch (e) {
        }
        WpScroll.headSolid(y > 6);
        WpScroll.observe(y);
      })
      .width('100%')
    }
    .layoutWeight(1)
    .onRefreshing(() => {
      this.syncNow();
    })
    .width('100%')
  }

  build() {
    Column() {
      Row() {
        this.tabChip('all', '所有条目', false)
        this.tabChip('collection', '收藏', this.recNew)
      }
      .width('100%')
      .padding({ top: this.topInset + 58, bottom: 0 })
      .backgroundColor($r('sys.color.background_primary'))

      Divider()
        .strokeWidth(0.5)
        .color($r('sys.color.comp_divider'))
        .width('100%')

      if (this.searchOpen) {
        Row() {
          Search({ value: $$this.kw, placeholder: this.viewTab === 'all' ? '搜索已保存的条目' : '搜索收藏' })
            .width('100%')
            .height(40)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .borderRadius(20)
            .textFont({ size: 14 })
            .placeholderColor($r('sys.color.font_tertiary'))
            .onChange((value: string) => {
              this.filter(value);
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 10 })
      }

      if (this.kw.trim().length > 0) {
        if (this.hits.length === 0) {
          Column({ space: 8 }) {
            Text('没有匹配的条目')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
            Text(this.viewTab === 'all' ? '换个条目名里的两三个字试试' : '换个收藏名或条目名试试')
              .fontSize(12)
              .fontColor($r('sys.color.font_secondary'))
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          List({ scroller: this.hitScroll }) {
            ForEach(this.hits, (entry: WpSavedEntry) => {
              ListItem() {
                this.hitRow(entry)
              }
            }, (entry: WpSavedEntry) => 'hit_' + entry.lang + entry.title)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .padding({ left: 16, right: 16 })
        }
      } else if (this.viewTab === 'all') {
        if (this.allEntries.length === 0) {
          Column({ space: 10 }) {
            Stack({ alignContent: Alignment.Center }) {
              Column()
                .width(64)
                .height(64)
                .borderRadius(32)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
              WpIcon({ iconName: 'bookmark', iconSize: 26, iconColor: $r('sys.color.font_tertiary') })
            }
            Text('还没有保存任何条目')
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
            Text('在条目页点击「保存」，即可离线阅读或稍后查看')
              .fontSize(13)
              .fontColor($r('sys.color.font_secondary'))
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding({ left: 28, right: 28 })
        } else {
          List({ scroller: this.hitScroll }) {
            ForEach(this.allEntries, (entry: WpSavedEntry) => {
              ListItem() {
                this.entryRow(entry)
              }
            }, (entry: WpSavedEntry) => 'all_' + entry.lang + entry.title)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .padding({ left: 16, right: 16, bottom: this.bottomInset + 96 })
          .onScroll((offset: number, state: ScrollState) => {
            let y: number = offset;
            try {
              y = this.hitScroll.currentOffset().yOffset;
            } catch (e) {
            }
            WpScroll.observe(y);
          })
        }
      } else {
        this.collectionsView()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.background_primary'))
  }
}