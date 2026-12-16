import { WpNav } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpStore } from '../model/WpStore';
import { WpRecList } from '../model/WpRecList';
import { WpApi } from '../model/WpApi';
import { WpArticleParam, WpRecState, WpSavedEntry } from '../model/WpModels';
import { promptAction } from '@kit.ArkUI';
import { WpHaptic } from '../common/WpMotion';

/**
 * 官方 Discover / Recommended reading list 页面：
 * 展示按兴趣/已保存/历史生成的推荐阅读列表；右上角设置页与官方
 * RecommendedReadingListSettingsScreen 对应（开关、数量、频率、来源、立即更新）。
 */
@Component
export struct WpRecListPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @StorageProp('wpAuthUser') authUser: string = '';
  @StorageLink('wpRecRev') recRev: number = 0;
  @StorageLink('wpSavedRev') savedRev: number = 0;
  @State items: WpSavedEntry[] = [];
  @State loading: boolean = true;
  @State showSettings: boolean = false;
  @State recOn: boolean = true;
  @State countText: string = '5';
  @State freq: string = 'weekly';
  @State source: string = 'interests';
  @State generating: boolean = false;
  @State savedKeys: string[] = [];

  aboutToAppear(): void {
    AppStorage.setOrCreate('wpDetailOpen', true);
    this.loadSettings();
    this.refreshFromStore();
    if (this.recOn) {
      this.bootstrap();
    }
  }

  private loadSettings(): void {
    this.recOn = WpStore.recEnabled();
    this.countText = WpStore.recCount().toString();
    this.freq = WpStore.recFrequency();
    this.source = WpStore.recSource();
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
    this.loading = false;
  }

  private async bootstrap(): Promise<void> {
    if (this.items.length === 0) {
      await this.regenerate();
    } else {
      await WpStore.markRecSeen();
      const needFresh: boolean = await WpRecList.ensureFresh();
      if (WpStore.getRecState().generatedAt === 0 || needFresh) {
        this.refreshFromStore();
      }
    }
  }

  private async regenerate(): Promise<void> {
    if (this.generating) {
      return;
    }
    this.generating = true;
    const n: number = await WpRecList.generate();
    this.generating = false;
    if (n < 0) {
      promptAction.showToast({ message: '生成推荐失败，请检查网络后重试' });
    } else {
      await WpStore.markRecSeen();
      this.refreshFromStore();
      AppStorage.setOrCreate('wpSavedRev', Date.now());
      if (n > 0) {
        promptAction.showToast({ message: '已生成 ' + n.toString() + ' 篇推荐文章' });
      }
    }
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

  private async saveAll(): Promise<void> {
    let n: number = 0;
    for (let i = 0; i < this.items.length; i++) {
      const e: WpSavedEntry = this.items[i];
      if (!WpStore.isSaved(e.lang, e.title)) {
        await WpStore.saveToDefault(e.lang, e.title, e.description, e.thumb);
        n++;
      }
    }
    this.refreshFromStore();
    promptAction.showToast({ message: n > 0 ? ('已保存 ' + n.toString() + ' 篇到默认列表') : '都已经保存过了' });
  }

  private updatedLabel(): string {
    const t: number = WpStore.getRecState().generatedAt;
    if (t <= 0) {
      return '';
    }
    const d: Date = new Date(t);
    return (d.getMonth() + 1).toString() + '月' + d.getDate().toString() + '日更新 · ' +
      WpRecList.frequencyLabel(WpStore.recFrequency()) + '更新';
  }

  private closeSettings(): void {
    this.showSettings = false;
    this.refreshFromStore();
    if (this.recOn && (this.items.length === 0 || WpStore.getRecState().generatedAt === 0)) {
      this.regenerate();
    }
  }

  @Builder
  header() {
    Row({ space: 12 }) {
      WpBackButton({
        onBack: () => {
          if (this.showSettings) {
            this.closeSettings();
          } else {
            WpNav.back();
          }
        }
      })
      Text(this.showSettings ? '推荐阅读列表设置' : '发现')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .layoutWeight(1)
      if (!this.showSettings) {
        Text('设置')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.wp_brand'))
          .padding({ left: 10, right: 4, top: 8, bottom: 8 })
          .onClick(() => {
            this.loadSettings();
            this.showSettings = true;
          })
      }
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 12, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  heroCard() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text('W')
          .fontSize(20)
          .fontFamily('serif')
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.wp_brand'))
        Text('为' + (this.authUser.length > 0 ? this.authUser : '你') + '私人定制')
          .fontSize(20)
          .fontFamily('serif')
          .fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.font_primary'))
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(WpRecList.frequencyDesc(this.freq))
        .fontSize(13)
        .lineHeight(20)
        .fontColor($r('sys.color.font_secondary'))
        .width('100%')

      if (this.updatedLabel().length > 0) {
        Text(this.updatedLabel())
          .fontSize(11)
          .fontColor($r('sys.color.font_tertiary'))
          .width('100%')
      }

      Row({ space: 10 }) {
        Text(this.generating ? '正在生成…' : '换一批')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.wp_brand'))
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .borderRadius(16)
          .backgroundColor($r('app.color.wp_brand_soft'))
          .onClick(() => {
            if (!this.generating) {
              this.regenerate();
            }
          })
        if (this.items.length > 0) {
          Text('全部保存')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.wp_brand'))
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .borderRadius(16)
            .backgroundColor($r('app.color.wp_brand_soft'))
            .onClick(() => {
              this.saveAll();
            })
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .borderRadius(18)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .border({ width: 1, color: $r('sys.color.comp_divider') })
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
          Text(e.description)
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
  settingRow(iconName: string, title: string, sub: string) {
    Row({ space: 12 }) {
      WpIcon({ iconName: iconName, iconSize: 20, iconColor: $r('sys.color.font_primary') })
      Column({ space: 2 }) {
        Text(title)
          .fontSize(15)
          .fontColor($r('sys.color.font_primary'))
        if (sub.length > 0) {
          Text(sub)
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  freqChip(f: string, label: string) {
    Text(label)
      .fontSize(14)
      .fontWeight(this.freq === f ? FontWeight.Bold : FontWeight.Normal)
      .fontColor(this.freq === f ? $r('app.color.wp_on_brand') : $r('sys.color.font_primary'))
      .padding({ left: 18, right: 18, top: 8, bottom: 8 })
      .borderRadius(18)
      .backgroundColor(this.freq === f ? $r('app.color.wp_brand') : $r('sys.color.comp_background_tertiary'))
      .onClick(() => {
        this.freq = f;
        WpStore.setRecFrequency(f);
      })
  }

  @Builder
  sourceRow(src: string, title: string, sub: string, disabled: boolean) {
    Row({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(20)
          .height(20)
          .borderRadius(10)
          .border({ width: 2, color: this.source === src ? $r('app.color.wp_brand') : $r('sys.color.font_tertiary') })
        if (this.source === src) {
          Column()
            .width(10)
            .height(10)
            .borderRadius(5)
            .backgroundColor($r('app.color.wp_brand'))
        }
      }
      Column({ space: 2 }) {
        Text(title)
          .fontSize(15)
          .fontColor(disabled ? $r('sys.color.font_tertiary') : $r('sys.color.font_primary'))
        Text(sub)
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .opacity(disabled ? 0.45 : 1)
    .onClick(() => {
      if (disabled) {
        return;
      }
      this.source = src;
      WpStore.setRecSource(src);
    })
  }

  @Builder
  settingsView() {
    Scroll() {
      Column({ space: 12 }) {
        Row({ space: 12 }) {
          Column({ space: 2 }) {
            Text('推荐阅读列表')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.font_primary'))
            Text(this.recOn ? '开启后在保存页显示「发现」卡片' : '关闭后保存页不再显示发现入口')
              .fontSize(12)
              .fontColor($r('sys.color.font_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.recOn })
            .selectedColor($r('app.color.wp_brand'))
            .onChange((on: boolean) => {
              if (on === this.recOn) {
                return;
              }
              this.recOn = on;
              WpStore.setRecEnabled(on);
            })
        }
        .width('100%')
        .padding(16)
        .borderRadius(16)
        .backgroundColor($r('sys.color.comp_background_list_card'))
        .alignItems(VerticalAlign.Center)

        if (!this.recOn) {
          Text('推荐阅读列表已关闭。重新打开后会根据所选来源重新生成。')
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
            .padding({ left: 4, right: 4 })
        } else {
          Column() {
            Row({ space: 12 }) {
              WpIcon({ iconName: 'list', iconSize: 20, iconColor: $r('sys.color.font_primary') })
              Text('每期条目数')
                .fontSize(15)
                .fontColor($r('sys.color.font_primary'))
                .layoutWeight(1)
              Text('−')
                .fontSize(20)
                .fontColor($r('app.color.wp_brand'))
                .width(34)
                .height(34)
                .textAlign(TextAlign.Center)
                .borderRadius(17)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .onClick(() => {
                  const n: number = Math.max(1, WpStore.recCount() - 1);
                  this.countText = n.toString();
                  WpStore.setRecCount(n);
                })
              Text(this.countText)
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('sys.color.font_primary'))
                .width(32)
                .textAlign(TextAlign.Center)
              Text('+')
                .fontSize(20)
                .fontColor($r('app.color.wp_brand'))
                .width(34)
                .height(34)
                .textAlign(TextAlign.Center)
                .borderRadius(17)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .onClick(() => {
                  const n: number = Math.min(20, WpStore.recCount() + 1);
                  this.countText = n.toString();
                  WpStore.setRecCount(n);
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })
            .alignItems(VerticalAlign.Center)

            Divider().color($r('sys.color.comp_divider')).margin({ left: 16, right: 16 })

            Column({ space: 10 }) {
              Row({ space: 12 }) {
                WpIcon({ iconName: 'refresh', iconSize: 20, iconColor: $r('sys.color.font_primary') })
                Text('更新频率')
                  .fontSize(15)
                  .fontColor($r('sys.color.font_primary'))
              }
              .width('100%')
              Row({ space: 10 }) {
                this.freqChip('daily', '每天')
                this.freqChip('weekly', '每周')
                this.freqChip('monthly', '每月')
              }
              .width('100%')
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor($r('sys.color.comp_background_list_card'))

          Column() {
            this.settingRow('globe', '推荐来源', '生成推荐列表时参考哪些条目')
            Divider().color($r('sys.color.comp_divider')).margin({ left: 16, right: 16 })
            this.sourceRow('interests', '兴趣领域', '按你勾选的兴趣领域找相关条目', false)
            Divider().color($r('sys.color.comp_divider')).margin({ left: 16, right: 16 })
            this.sourceRow('saved', '已保存的条目', '根据你在阅读列表里保存的条目推荐', WpStore.totalSaved() === 0)
            Divider().color($r('sys.color.comp_divider')).margin({ left: 16, right: 16 })
            this.sourceRow('history', '浏览历史', '根据你最近读过的条目推荐', WpStore.getHistory().length === 0)
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor($r('sys.color.comp_background_list_card'))

          if (this.source === 'interests') {
            Row({ space: 12 }) {
              WpIcon({ iconName: 'sun', iconSize: 20, iconColor: $r('sys.color.font_primary') })
              Column({ space: 2 }) {
                Text('兴趣领域')
                  .fontSize(15)
                  .fontColor($r('sys.color.font_primary'))
                Text('已选 ' + WpStore.interests().length.toString() + ' 个领域')
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Text('›')
                .fontSize(20)
                .fontColor($r('sys.color.font_tertiary'))
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })
            .borderRadius(16)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .onClick(() => {
              WpNav.openInterests();
            })
          }

          Button(this.generating ? '正在生成…' : '立即更新推荐列表')
            .width('100%')
            .height(46)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .backgroundColor($r('app.color.wp_brand'))
            .fontColor($r('app.color.wp_on_brand'))
            .enabled(!this.generating)
            .onClick(() => {
              this.regenerate();
            })

          Text('推荐列表仅保存在本机，不会同步到维基百科账号。')
            .fontSize(12)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')
            .padding({ left: 4, right: 4 })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: this.topInset + 64, bottom: this.bottomInset + 40 })
    }
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .width('100%')
  }

  @Builder
  listView() {
    if (this.loading || this.generating && this.items.length === 0) {
      Column({ space: 12 }) {
        LoadingProgress().width(32).height(32).color($r('app.color.wp_brand'))
        Text('正在生成推荐列表…')
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
    } else {
      List() {
        ListItem() {
          this.heroCard()
        }
        .padding({ bottom: 12 })

        if (this.items.length === 0) {
          ListItem() {
            Column({ space: 8 }) {
              Text('暂时没能生成推荐')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_primary'))
              Text('检查网络后点「换一批」重试；也可以在设置里换一个推荐来源。')
                .fontSize(13)
                .fontColor($r('sys.color.font_secondary'))
                .textAlign(TextAlign.Center)
            }
            .width('100%')
            .padding({ top: 36, bottom: 36, left: 24, right: 24 })
            .alignItems(HorizontalAlign.Center)
          }
        } else {
          ForEach(this.items, (e: WpSavedEntry) => {
            ListItem() {
              this.recRow(e)
            }
          }, (e: WpSavedEntry) => 'rec_' + e.lang + e.title)
        }
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .padding({ left: 16, right: 16, top: this.topInset + 68, bottom: this.bottomInset + 30 })
      .divider({ strokeWidth: 1, color: $r('sys.color.comp_divider'), startMargin: 68 })
    }
  }

  build() {
    NavDestination() {
      Column() {
        if (this.showSettings) {
          this.settingsView()
        } else {
          this.listView()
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
    .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
    .onShown(() => {
      this.loadSettings();
      this.refreshFromStore();
    })
    .onHidden(() => {
      AppStorage.setOrCreate('wpDetailOpen', false);
    })
    .backgroundColor($r('sys.color.background_primary'))
  }
}
