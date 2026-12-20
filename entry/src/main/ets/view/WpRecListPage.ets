import { WpNav } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpStore } from '../model/WpStore';
import { WpRecList } from '../model/WpRecList';
import { WpRecNotify } from '../common/WpRecNotify';
import { WpApi } from '../model/WpApi';
import { WpArticleParam, WpRecState, WpSavedEntry, WpSavedList } from '../model/WpModels';
import { promptAction } from '@kit.ArkUI';
import { WpHaptic } from '../common/WpMotion';

/** 官方 ReadingListPreviewSaveDialogView：保存发现列表时勾选条目并新建阅读列表 */
@CustomDialog
struct WpRecSaveDialog {
  controller: CustomDialogController;
  items: WpSavedEntry[] = [];
  existingNames: string[] = [];
  defaultTitle: string = '';
  onSave: (title: string, entries: WpSavedEntry[]) => void = () => {
  };
  @State title: string = '';
  @State selected: boolean[] = [];

  aboutToAppear(): void {
    this.title = this.defaultTitle;
    const arr: boolean[] = [];
    for (let i = 0; i < this.items.length; i++) {
      arr.push(true);
    }
    this.selected = arr;
  }

  private toggle(idx: number): void {
    const next: boolean[] = this.selected.slice(0);
    next[idx] = !next[idx];
    this.selected = next;
  }

  private pickedEntries(): WpSavedEntry[] {
    const out: WpSavedEntry[] = [];
    for (let i = 0; i < this.items.length; i++) {
      if (this.selected[i]) {
        out.push(this.items[i]);
      }
    }
    return out;
  }

  private errorText(): string {
    const t: string = this.title.trim();
    if (t.length === 0) {
      return '请输入列表名称';
    }
    if (this.existingNames.indexOf(t) >= 0) {
      return '已存在同名阅读列表';
    }
    if (this.pickedEntries().length === 0) {
      return '至少选择一篇文章';
    }
    return '';
  }

  build() {
    Column({ space: 12 }) {
      Text('保存到阅读列表')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('sys.color.font_primary'))
        .width('100%')
      TextInput({ text: this.title, placeholder: '列表名称' })
        .height(44)
        .fontSize(15)
        .borderRadius(12)
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .onChange((value: string) => {
          this.title = value;
        })
      if (this.errorText().length > 0) {
        Text(this.errorText())
          .fontSize(12)
          .fontColor('#D93025')
          .width('100%')
      }
      Scroll() {
        Column() {
          ForEach(this.items, (item: WpSavedEntry, idx: number) => {
            Row({ space: 10 }) {
              Checkbox()
                .select(this.selected[idx])
                .selectedColor($r('app.color.wp_brand'))
                .hitTestBehavior(HitTestMode.None)
              Column({ space: 2 }) {
                Text(WpApi.display(item.title))
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('sys.color.font_primary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
                if (item.description.length > 0) {
                  Text(WpApi.display(item.description))
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                }
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            .padding({ top: 8, bottom: 8 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.toggle(idx);
            })
          }, (item: WpSavedEntry) => item.lang + '|' + item.title)
        }
        .width('100%')
      }
      .height(220)
      .scrollBar(BarState.Off)
      .width('100%')
      Text('已选 ' + this.pickedEntries().length.toString() + ' 篇文章')
        .fontSize(12)
        .fontColor($r('sys.color.font_secondary'))
        .width('100%')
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
          .enabled(this.errorText().length === 0)
          .opacity(this.errorText().length === 0 ? 1 : 0.45)
          .onClick(() => {
            if (this.errorText().length > 0) {
              return;
            }
            this.onSave(this.title.trim(), this.pickedEntries());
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
 * 发现页（对应官方 ReadingListMode.RECOMMENDED）：
 * 顶部为「为 X 打造 + 篇数 + 频率说明」，右上角通知开关、保存到阅读列表、
 * 更多菜单（自定义发现 / 关于此功能）；条目不足时展示空态与重试/设置入口。
 */
@Component
export struct WpRecListPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @StorageProp('wpAuthUser') authUser: string = '';
  @StorageLink('wpRecRev') @Watch('onRecChanged') recRev: number = 0;
  @StorageLink('wpSavedRev') @Watch('onSavedChanged') savedRev: number = 0;
  @State items: WpSavedEntry[] = [];
  @State loading: boolean = true;
  @State generating: boolean = false;
  @State errorText: string = '';
  @State recOn: boolean = true;
  @State notifyOn: boolean = false;
  @State freq: string = 'weekly';
  @State savedKeys: string[] = [];
  private saveDialog: CustomDialogController | null = null;

  aboutToAppear(): void {
    AppStorage.setOrCreate('wpDetailOpen', true);
    this.loadMeta();
    this.refreshFromStore();
    this.bootstrap();
  }

  private loadMeta(): void {
    this.recOn = WpStore.recEnabled();
    this.notifyOn = WpStore.recNotify();
    this.freq = WpStore.recFrequency();
  }

  private refreshFromStore(): void {
    const st: WpRecState = WpStore.getRecState();
    this.items = st.items.slice(0);
    const keys: string[] = [];
    for (let i = 0; i < this.items.length; i++) {
      if (WpStore.isSaved(this.items[i].lang, this.items[i].title)) {
        keys.push(this.items[i].lang + '|' + this.items[i].title);
      }
    }
    this.savedKeys = keys;
  }

  onRecChanged(): void {
    this.loadMeta();
    this.refreshFromStore();
  }

  onSavedChanged(): void {
    this.refreshFromStore();
  }

  private async bootstrap(): Promise<void> {
    this.loadMeta();
    if (!this.recOn) {
      this.loading = false;
      return;
    }
    const st: WpRecState = WpStore.getRecState();
    const reset: boolean = WpStore.recResetPending();
    const due: boolean = WpStore.recDue(Date.now());
    if (st.items.length === 0 || reset || due) {
      if (WpRecList.readyToGenerate()) {
        this.generating = true;
        this.errorText = '';
        const n: number = await WpRecList.generate(true);
        this.generating = false;
        this.loading = false;
        if (n > 0) {
          await WpStore.markRecSeen();
          this.refreshFromStore();
        } else {
          this.errorText = n === 0 ? '当前推荐来源还没有足够内容，请调整发现设置。' : '没能连上维基百科，请检查网络或代理后重试。';
          this.refreshFromStore();
        }
      } else {
        this.loading = false;
        this.errorText = '还没有足够的推荐依据，请先调整发现设置。';
        this.refreshFromStore();
      }
    } else {
      await WpStore.markRecSeen();
      this.loading = false;
      this.refreshFromStore();
    }
  }

  private async regenerate(): Promise<void> {
    if (this.generating) {
      return;
    }
    if (!WpRecList.readyToGenerate()) {
      this.errorText = '还没有足够的推荐依据，请先调整发现设置。';
      return;
    }
    this.generating = true;
    this.errorText = '';
    const n: number = await WpRecList.generate(true);
    this.generating = false;
    if (n > 0) {
      await WpStore.markRecSeen();
      promptAction.showToast({ message: '已更新发现列表' });
    } else {
      this.errorText = n === 0 ? '当前推荐来源还没有足够内容，请调整发现设置。' : '没能连上维基百科，请检查网络或代理后重试。';
    }
    this.refreshFromStore();
  }

  private isSavedOf(e: WpSavedEntry): boolean {
    return this.savedKeys.indexOf(e.lang + '|' + e.title) >= 0;
  }

  private toggleSave(e: WpSavedEntry): void {
    WpHaptic.tap();
    if (WpStore.isSaved(e.lang, e.title)) {
      WpStore.removeEntry(e.lang, e.title).then(() => {
        this.refreshFromStore();
      });
    } else {
      WpStore.saveToDefault(e.lang, e.title, e.description, e.thumb).then(() => {
        this.refreshFromStore();
      });
    }
  }

  private defaultListName(): string {
    const d: Date = new Date();
    const h: string = d.getHours() < 10 ? '0' + d.getHours().toString() : d.getHours().toString();
    const m: string = d.getMinutes() < 10 ? '0' + d.getMinutes().toString() : d.getMinutes().toString();
    return '发现 ' + (d.getMonth() + 1).toString() + '月' + d.getDate().toString() + '日 ' + h + ':' + m;
  }

  private openSaveDialog(): void {
    if (this.items.length === 0) {
      return;
    }
    const names: string[] = [];
    const lists: WpSavedList[] = WpStore.getLists();
    for (let i = 0; i < lists.length; i++) {
      names.push(lists[i].name);
    }
    this.saveDialog = new CustomDialogController({
      builder: WpRecSaveDialog({
        items: this.items.slice(0),
        existingNames: names,
        defaultTitle: this.defaultListName(),
        onSave: (title: string, entries: WpSavedEntry[]) => {
          WpStore.createListWithEntries(title, entries).then(() => {
            promptAction.showToast({ message: '已保存到「' + title + '」' });
          });
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: false,
      width: '88%'
    });
    this.saveDialog.open();
  }

  private confirmNotifyOff(): void {
    this.getUIContext().showAlertDialog({
      title: '关闭通知？',
      message: '如果关闭通知，你将不再收到发现更新时的提醒。',
      primaryButton: {
        value: '不用了',
        action: () => {
        }
      },
      secondaryButton: {
        value: '关闭通知',
        action: () => {
          this.setNotify(false);
        }
      }
    });
  }

  private async setNotify(on: boolean): Promise<void> {
    if (on === this.notifyOn) {
      return;
    }
    WpHaptic.tap();
    if (on) {
      const ok: boolean = await WpRecNotify.enable(this.freq);
      if (!ok) {
        this.notifyOn = false;
        promptAction.showToast({ message: '系统未授权提醒，请检查通知权限' });
        return;
      }
      await WpStore.setRecNotify(true);
      this.notifyOn = true;
      promptAction.showToast({ message: '已开启发现更新提醒' });
    } else {
      await WpRecNotify.disable();
      await WpStore.setRecNotify(false);
      this.notifyOn = false;
      promptAction.showToast({ message: '已关闭发现通知' });
    }
  }

  private toggleNotify(): void {
    if (this.notifyOn) {
      this.confirmNotifyOff();
    } else {
      this.setNotify(true);
    }
  }

  private showAbout(): void {
    this.getUIContext().showAlertDialog({
      title: '关于此功能',
      message: '发现会按你设置的更新频率推荐维基百科条目。推荐依据可以是兴趣领域、已保存条目或阅读历史；推荐内容保存在本机设备上，可在「自定义发现」中调整。',
      primaryButton: {
        value: '知道了',
        action: () => {
        }
      }
    });
  }

  private updatedLabel(): string {
    const t: number = WpStore.getRecState().generatedAt;
    if (t <= 0) {
      return '';
    }
    const d: Date = new Date(t);
    return (d.getMonth() + 1).toString() + '月' + d.getDate().toString() + '日更新 · ' +
      WpRecList.frequencyLabel(this.freq) + '更新';
  }

  @Builder
  header() {
    Row({ space: 2 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Text('发现')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .layoutWeight(1)
      Stack({ alignContent: Alignment.Center }) {
        WpIcon({
          iconName: 'bell',
          iconSize: 20,
          iconColor: this.notifyOn ? $r('app.color.wp_brand') : $r('sys.color.font_primary')
        })
      }
      .width(40)
      .height(40)
      .onClick(() => {
        if (this.recOn) {
          this.toggleNotify();
        }
      })
      if (this.items.length > 0) {
        Stack({ alignContent: Alignment.Center }) {
          WpIcon({ iconName: 'bookmarkLine', iconSize: 20, iconColor: $r('sys.color.font_primary') })
        }
        .width(40)
        .height(40)
        .onClick(() => {
          this.openSaveDialog();
        })
      }
      Stack({ alignContent: Alignment.Center }) {
        WpIcon({ iconName: 'dots', iconSize: 20, iconColor: $r('sys.color.font_primary') })
      }
      .width(40)
      .height(40)
      .bindMenu(this.moreMenu())
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 12, right: 8 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  moreMenu() {
    Menu() {
      MenuItem({ content: '自定义发现' })
        .onClick(() => {
          WpNav.openRecSettings();
        })
      MenuItem({ content: '关于此功能' })
        .onClick(() => {
          this.showAbout();
        })
    }
  }

  @Builder
  infoHeader() {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Text('W')
          .fontSize(18)
          .fontFamily('serif')
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.wp_brand'))
        if (this.authUser.length > 0) {
          Text() {
            Span('为 ')
            Span(this.authUser).fontWeight(FontWeight.Bold)
            Span(' 打造')
          }
          .fontSize(18)
          .fontFamily('serif')
          .fontColor($r('sys.color.font_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        } else {
          Text('专为你打造')
            .fontSize(18)
            .fontFamily('serif')
            .fontColor($r('sys.color.font_primary'))
            .layoutWeight(1)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text('• ' + this.items.length.toString() + ' 篇文章')
        .fontSize(13)
        .fontColor($r('sys.color.font_secondary'))
      Text(WpRecList.frequencyDesc(this.freq))
        .fontSize(13)
        .lineHeight(20)
        .fontColor($r('sys.color.font_secondary'))
        .width('100%')
      if (this.updatedLabel().length > 0) {
        Text(this.updatedLabel())
          .fontSize(11)
          .fontColor($r('sys.color.font_tertiary'))
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 4, bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  recRow(e: WpSavedEntry) {
    Row({ space: 12 }) {
      if (e.thumb.length > 0) {
        Image(WpApi.imageUrl(e.thumb))
          .width(56)
          .height(56)
          .borderRadius(10)
          .objectFit(ImageFit.Cover)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .draggable(false)
      } else {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width(56)
            .height(56)
            .borderRadius(10)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
          Text(e.title.length > 0 ? e.title.substring(0, 1) : 'W')
            .fontSize(22)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.wp_brand'))
        }
        .width(56)
        .height(56)
      }
      Column({ space: 3 }) {
        Text(WpApi.display(e.title))
          .fontSize(16)
          .fontFamily('serif')
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        if (e.description.length > 0) {
          Text(WpApi.display(e.description))
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Row() {
        if (this.isSavedOf(e)) {
          SymbolGlyph($r('sys.symbol.bookmark_fill'))
            .fontSize(19)
            .fontColor([$r('app.color.wp_brand')])
        } else {
          WpIcon({ iconName: 'bookmark', iconSize: 19, iconColor: $r('sys.color.font_secondary') })
        }
      }
      .width(38)
      .height(38)
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        this.toggleSave(e);
      })
    }
    .width('100%')
    .padding({ top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      WpNav.openArticle(new WpArticleParam(e.title, e.lang, e.description, e.thumb));
    })
  }

  @Builder
  emptyView() {
    Column({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(64)
          .height(64)
          .borderRadius(32)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
        WpIcon({ iconName: 'shuffle', iconSize: 26, iconColor: $r('sys.color.font_tertiary') })
      }
      Text(this.recOn ? '还没有推荐内容' : '发现已关闭')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
      Text(this.recOn
        ? (this.errorText.length > 0 ? this.errorText : '先设置推荐来源和兴趣领域，或稍后重试。')
        : '重新开启发现，即可继续获得为你挑选的阅读推荐。')
        .fontSize(13)
        .lineHeight(20)
        .fontColor($r('sys.color.font_secondary'))
        .textAlign(TextAlign.Center)
        .padding({ left: 24, right: 24 })
      if (this.recOn && WpRecList.readyToGenerate()) {
        Button(this.generating ? '正在更新…' : '重试')
          .height(42)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .backgroundColor($r('app.color.wp_brand'))
          .fontColor($r('app.color.wp_on_brand'))
          .enabled(!this.generating)
          .onClick(() => {
            this.regenerate();
          })
      }
      Button('发现设置')
        .height(42)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .backgroundColor(this.recOn && WpRecList.readyToGenerate()
          ? $r('sys.color.comp_background_tertiary')
          : $r('app.color.wp_brand'))
        .fontColor(this.recOn && WpRecList.readyToGenerate()
          ? $r('sys.color.font_primary')
          : $r('app.color.wp_on_brand'))
        .onClick(() => {
          WpNav.openRecSettings();
        })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 72, bottom: 40 })
    .alignItems(HorizontalAlign.Center)
  }

  build() {
    NavDestination() {
      Column() {
        if (this.loading) {
          Column({ space: 12 }) {
            LoadingProgress()
              .width(34)
              .height(34)
              .color($r('app.color.wp_brand'))
            Text('正在加载发现…')
              .fontSize(13)
              .fontColor($r('sys.color.font_secondary'))
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (!this.recOn || this.items.length === 0) {
          Scroll() {
            Column() {
              Column().width('100%').height(this.topInset + 56)
              this.emptyView()
              Column().height(this.bottomInset + 40)
            }
            .width('100%')
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .width('100%')
        } else {
          Scroll() {
            Column() {
              Column().width('100%').height(this.topInset + 56)
              this.infoHeader()
              if (this.generating) {
                Row({ space: 8 }) {
                  LoadingProgress()
                    .width(18)
                    .height(18)
                    .color($r('app.color.wp_brand'))
                  Text('正在更新推荐…')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .width('100%')
                .padding({ left: 20, right: 20, top: 4, bottom: 8 })
              }
              ForEach(this.items, (e: WpSavedEntry) => {
                Column() {
                  this.recRow(e)
                  Divider().color($r('sys.color.comp_divider'))
                }
                .padding({ left: 20, right: 20 })
              }, (e: WpSavedEntry) => e.lang + '|' + e.title)
              Column().height(this.bottomInset + 48)
            }
            .width('100%')
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .width('100%')
        }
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
      this.loadMeta();
      this.refreshFromStore();
      if (this.recOn && WpStore.recResetPending() && !this.generating && WpRecList.readyToGenerate()) {
        this.regenerate();
      }
    })
    .onHidden(() => {
      AppStorage.setOrCreate('wpDetailOpen', false);
    })
    .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
    .backgroundColor($r('sys.color.background_primary'))
  }
}