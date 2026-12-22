import { WpStore } from '../model/WpStore';
import { WpApi } from '../model/WpApi';
import { WpNav } from '../common/WpNav';
import { WpReminder } from '../common/WpReminder';
import { WpHaptic } from '../common/WpMotion';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { uiMaterial } from '@kit.ArkUI';
import { wpImmersiveMaterial, wpMatLabel, wpStrengthLabel, wpComputeLabel, wpInvertState } from '../common/WpGlass';

@CustomDialog
struct WpEndpointDialog {
  controller: CustomDialogController;
  initialBase: string = '';
  onConfirm: (base: string) => void = () => {
  };
  @State inputBase: string = '';

  aboutToAppear(): void {
    this.inputBase = this.initialBase;
  }

  build() {
    Column({ space: 14 }) {
      Text('自定义服务端点')
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('sys.color.font_primary'))
      Text('留空则直连官方 wikipedia.org；企业镜像或受限网络下可填入镜像地址。')
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('sys.color.font_secondary'))
      TextInput({ placeholder: 'https://zh.wikipedia.org', text: this.inputBase })
        .height(44)
        .fontSize(14)
        .borderRadius(12)
        .backgroundColor($r('sys.color.interactive_pressed'))
        .onChange((value: string) => {
          this.inputBase = value;
        })
      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .fontColor($r('sys.color.font_secondary'))
          .onClick(() => {
            this.controller.close();
          })
        Button('保存')
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .backgroundColor($r('app.color.wp_brand'))
          .fontColor($r('app.color.wp_on_brand'))
          .onClick(() => {
            this.onConfirm(this.inputBase);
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
struct WpProxyDialog {
  controller: CustomDialogController;
  initialEnable: boolean = false;
  initialHost: string = '127.0.0.1';
  initialPort: number = 7897;
  onConfirm: (enable: boolean, host: string, port: number) => void = () => {
  };
  @State enable: boolean = false;
  @State host: string = '';
  @State port: string = '';
  @State testResult: string = '';
  @State testing: boolean = false;

  aboutToAppear(): void {
    this.enable = this.initialEnable;
    this.host = this.initialHost;
    this.port = this.initialPort.toString();
  }

  /** 用一次真实请求判断当前设置下能否拿到维基数据 */
  private async runTest(): Promise<void> {
    if (this.testing) {
      return;
    }
    this.testing = true;
    this.testResult = '测试中…';
    const t0: number = Date.now();
    try {
      const client: http.HttpRequest = http.createHttp();
      const resp: http.HttpResponse = await client.request(
        'https://zh.wikipedia.org/w/api.php?action=query&meta=siteinfo&format=json',
        { method: http.RequestMethod.GET, connectTimeout: 8000, readTimeout: 8000 });
      this.testResult = 'HTTP ' + resp.responseCode + ' · ' + (Date.now() - t0) + ' ms';
      client.destroy();
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      this.testResult = '失败 code=' + e.code + ' · ' + (Date.now() - t0) + ' ms';
    }
    this.testing = false;
  }

  build() {
    Column({ space: 14 }) {
      Text('网络代理')
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('sys.color.font_primary'))
      Text('只作用于本应用的 HTTP 请求。域名交给代理解析，可绕开本机 DNS 污染；模拟器需先在电脑端把代理端口映射进设备。')
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('sys.color.font_secondary'))
      Row() {
        Column({ space: 3 }) {
          Text('启用代理')
            .fontSize(15)
            .fontColor($r('sys.color.font_primary'))
          Text('关闭后恢复直连 wikipedia.org')
            .fontSize(11)
            .fontColor($r('sys.color.font_secondary'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.enable })
          .selectedColor($r('app.color.wp_brand'))
          .onChange((isOn: boolean) => {
            this.enable = isOn;
          })
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .alignItems(VerticalAlign.Center)
      .backgroundColor($r('sys.color.interactive_pressed'))

      Row({ space: 10 }) {
        TextInput({ placeholder: '127.0.0.1', text: this.host })
          .layoutWeight(2)
          .height(44)
          .fontSize(14)
          .borderRadius(12)
          .backgroundColor($r('sys.color.interactive_pressed'))
          .onChange((value: string) => {
            this.host = value;
          })
        TextInput({ placeholder: '7897', text: this.port })
          .layoutWeight(1)
          .height(44)
          .fontSize(14)
          .borderRadius(12)
          .type(InputType.Number)
          .backgroundColor($r('sys.color.interactive_pressed'))
          .onChange((value: string) => {
            this.port = value;
          })
      }
      .width('100%')

      Row({ space: 10 }) {
        Button('测试连接')
          .height(38)
          .fontSize(13)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .fontColor($r('app.color.wp_brand'))
          .onClick(() => {
            this.runTest();
          })
        Text(this.testResult)
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .layoutWeight(1)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .fontColor($r('sys.color.font_secondary'))
          .onClick(() => {
            this.controller.close();
          })
        Button('保存')
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .backgroundColor($r('app.color.wp_brand'))
          .fontColor($r('app.color.wp_on_brand'))
          .onClick(() => {
            const p: number = Number.parseInt(this.port, 10);
            this.onConfirm(this.enable, this.host, p > 0 ? p : 7897);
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
export struct WpSettingsPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageLink('wpTheme') theme: string = 'system';
  @StorageLink('wpReaderTheme') readerTheme: string = 'auto';
  @StorageLink('wpFontScale') fontScale: number = 1.0;
  @StorageLink('wpShowImages') showImages: boolean = true;
  @StorageLink('wpMotionPreset') motionPreset: string = 'standard';
  @StorageLink('wpHaptic') haptic: string = 'standard';
  @StorageLink('wpMaterial') material: string = 'standard';
  @StorageLink('wpGlassStrength') glassStrength: number = 70;
  @StorageLink('wpSmartInvert') smartInvert: boolean = true;
  @StorageLink('wpHandOn') handOn: boolean = true;
  @StorageLink('wpBarStyle') barStyle: string = 'glass';
  @StorageLink('wpWifiOnly') wifiOnly: boolean = false;
  @StorageLink('wpImageDim') imageDim: boolean = false;
  @StorageLink('wpEditorMono') editorMono: boolean = false;
  @StorageLink('wpPreferOffline') preferOffline: boolean = false;
  /** 探索页分区编辑的本地副本：改完即持久化，首页监听同一条 AppStorage */
  @State exploreKeys: string[] = [];
  @State exploreOff: string[] = [];
  /** 拖拽排序时提起的是第几行（-1 表示没在拖） */
  private dragFrom: number = -1;
  private exploreInited: boolean = false;
  @StorageLink('wpHistoryRev') historyRev: number = 0;
  @StorageLink('wpSavedRev') savedRev: number = 0;
  @State endpointLabel: string = WpStore.apiBase.length > 0 ? WpStore.apiBase : '官方站点';
  @State dailyReminder: boolean = false;
  @State proxyOn: boolean = WpStore.proxyEnable;
  @State proxyLabel: string = WpStore.proxyEnable ? WpStore.proxyHost + ':' + WpStore.proxyPort : '未启用';

  private applyReminder(isOn: boolean): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (isOn) {
      WpReminder.enable(ctx).then((ok: boolean) => {
        this.getUIContext().getPromptAction().showToast({
          message: ok ? '已开启每日 09:00 提醒' : '系统未授权提醒，请检查通知权限'
        });
        if (!ok) {
          this.dailyReminder = false;
        }
      });
    } else {
      WpReminder.disable();
      this.getUIContext().getPromptAction().showToast({ message: '已关闭每日提醒' });
    }
  }
  /** 对话框控制器懒创建：这两个弹窗内容不轻，别在首帧构建时拖住转场动画 */
  private endpointDialog: CustomDialogController | null = null;
  private proxyDialog: CustomDialogController | null = null;

  aboutToAppear(): void {
    this.initExplore();
  }

  /** 探索页分区：本地副本从已保存的顺序读一次，之后每次改动都持久化 */
  private initExplore(): void {
    if (this.exploreInited) {
      return;
    }
    this.exploreInited = true;
    const keys: string[] = [];
    for (const raw of WpStore.exploreOrder.split(',')) {
      const k: string = raw.trim();
      if (k.length > 0) {
        keys.push(k);
      }
    }
    this.exploreKeys = keys;
    const off: string[] = [];
    for (const raw of WpStore.exploreHidden.split(',')) {
      const k: string = raw.trim();
      if (k.length > 0) {
        off.push(k);
      }
    }
    this.exploreOff = off;
  }

  private exploreLabel(key: string): string {
    if (key === 'featured') {
      return '每日精选';
    }
    if (key === 'news') {
      return '新闻动态';
    }
    if (key === 'onthisday') {
      return '历史上的今天';
    }
    if (key === 'picture') {
      return '每日图片';
    }
    if (key === 'mostread') {
      return '最多阅读';
    }
    return key;
  }

  private exploreOn(key: string): boolean {
    return this.exploreOff.indexOf(key) < 0;
  }

  private toggleExplore(key: string, on: boolean): void {
    const off: string[] = [];
    for (const k of this.exploreOff) {
      if (k !== key) {
        off.push(k);
      }
    }
    if (!on) {
      off.push(key);
    }
    this.exploreOff = off;
    WpStore.setExploreHidden(off.join(','));
  }

  private setAllExplore(on: boolean): void {
    const off: string[] = [];
    if (!on) {
      for (const k of this.exploreKeys) {
        off.push(k);
      }
    }
    this.exploreOff = off;
    WpStore.setExploreHidden(off.join(','));
    WpHaptic.tap();
  }

  /** 官方 Explore 自定义菜单的 Restore default view：恢复默认顺序并全部显示 */
  private resetExplore(): void {
    const defaults: string[] = ['featured', 'news', 'onthisday', 'picture', 'mostread'];
    this.exploreKeys = defaults;
    this.exploreOff = [];
    WpStore.setExploreOrder(defaults.join(','));
    WpStore.setExploreHidden('');
    WpHaptic.tap();
  }

  private moveExplore(key: string, step: number): void {
    const list: string[] = [];
    for (const k of this.exploreKeys) {
      list.push(k);
    }
    const at: number = list.indexOf(key);
    const to: number = at + step;
    if (at < 0 || to < 0 || to >= list.length) {
      return;
    }
    const tmp: string = list[at];
    list[at] = list[to];
    list[to] = tmp;
    this.exploreKeys = list;
    WpStore.setExploreOrder(list.join(','));
    WpHaptic.tap();
  }

  private moveExploreTo(from: number, to0: number): void {
    const list: string[] = [];
    for (const k of this.exploreKeys) {
      list.push(k);
    }
    if (from < 0 || from >= list.length) {
      return;
    }
    let to: number = to0;
    if (to > list.length) {
      to = list.length;
    }
    const item: string = list.splice(from, 1)[0];
    if (to > from) {
      to = to - 1;
    }
    list.splice(to, 0, item);
    this.exploreKeys = list;
    WpStore.setExploreOrder(list.join(','));
    WpHaptic.tap();
  }

  /** 拖拽时跟手的小浮层：走系统模糊材质，不画边框 */
  @Builder
  dragFloat(label: string) {
    Row() {
      Text(label)
        .fontSize(15)
        .fontColor($r('sys.color.font_primary'))
    }
    .padding({ left: 18, right: 26, top: 12, bottom: 12 })
    .borderRadius(14)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
    .shadow({ radius: 16, color: $r('app.color.wp_shadow'), offsetY: 6 })
  }

  private openEndpointDialog(): void {
    if (this.endpointDialog === null) {
      this.endpointDialog = new CustomDialogController({
        builder: WpEndpointDialog({
          initialBase: WpStore.apiBase,
          onConfirm: (base: string) => {
            WpStore.setApiBase(base).then(() => {
              WpApi.overrideBase = WpStore.apiBase;
              this.endpointLabel = WpStore.apiBase.length > 0 ? WpStore.apiBase : '官方站点';
              this.getUIContext().getPromptAction().showToast({ message: '服务端点已更新' });
            });
          }
        }),
        autoCancel: true,
        alignment: DialogAlignment.Center,
        customStyle: false,
        width: '86%'
      });
    }
    this.endpointDialog.open();
  }

  private openProxyDialog(): void {
    if (this.proxyDialog === null) {
      this.proxyDialog = new CustomDialogController({
        builder: WpProxyDialog({
          initialEnable: WpStore.proxyEnable,
          initialHost: WpStore.proxyHost,
          initialPort: WpStore.proxyPort,
          onConfirm: (enable: boolean, host: string, port: number) => {
            WpStore.setProxy(enable, host, port).then((ok: boolean) => {
              this.proxyOn = WpStore.proxyEnable;
              this.proxyLabel = WpStore.proxyEnable ? WpStore.proxyHost + ':' + WpStore.proxyPort : '未启用';
              this.getUIContext().getPromptAction().showToast({
                message: enable
                  ? (ok ? '代理已生效，下拉刷新即可重试' : '代理设置被系统拒绝，请检查地址与端口')
                  : '已恢复直连'
              });
            });
          }
        }),
        autoCancel: true,
        alignment: DialogAlignment.Center,
        customStyle: false,
        width: '86%'
      });
    }
    this.proxyDialog.open();
  }

  @Builder
  topBar(title: string) {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Text(title)
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .letterSpacing(-0.3)
        .layoutWeight(1)
    }
    .width('100%')
    .height(60 + this.topInset)
    .padding({ top: this.topInset })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  themeOption(mode: string, label: string) {
    Text(label)
      .fontSize(14)
      .fontWeight(this.theme === mode ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.theme === mode ? $r('app.color.wp_on_brand') : $r('sys.color.font_secondary'))
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(38)
      .borderRadius(10)
      .backgroundColor(this.theme === mode ? $r('sys.color.comp_background_emphasize') : Color.Transparent)
      .onClick(() => {
        WpStore.setTheme(mode);
      })
  }

  /** 色卡上的 Aa 要用该主题自己的前景色，不能用界面令牌：深色主题下深字压深底会直接隐形 */
  private swatchInk(mode: string): string {
    if (mode === 'dark') {
      return '#E6EAF0';
    }
    if (mode === 'black') {
      return '#E8E8E8';
    }
    return '#202122';
  }

  @Builder
  readerThemeChip(mode: string, label: string, swatch: string) {
    Column({ space: 6 }) {
      Text('Aa')
        .fontSize(15)
        .fontColor(this.swatchInk(mode))
        .width('100%')
        .height(38)
        .textAlign(TextAlign.Center)
        .borderRadius(10)
        .backgroundColor(swatch)
        .border({
          width: mode === this.readerTheme ? 2 : 1,
          color: mode === this.readerTheme ? $r('app.color.wp_brand') : $r('sys.color.comp_divider')
        })
      Text(label)
        .fontSize(11)
        .fontColor(mode === this.readerTheme ? $r('app.color.wp_brand') : $r('sys.color.font_secondary'))
    }
    .layoutWeight(1)
    .onClick(() => {
      WpStore.setReaderTheme(mode);
    })
  }

  private isActive(group: string, value: string): boolean {
    if (group === 'motion') {
      return this.motionPreset === value;
    }
    if (group === 'haptic') {
      return this.haptic === value;
    }
    if (group === 'barStyle') {
      return this.barStyle === value;
    }
    return this.material === value;
  }

  @Builder
  prefChip(group: string, value: string, label: string) {
    Text(label)
      .fontSize(13)
      .fontWeight(this.isActive(group, value) ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.isActive(group, value) ? $r('app.color.wp_on_brand') : $r('sys.color.font_secondary'))
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(34)
      .borderRadius(9)
      .backgroundColor(this.isActive(group, value) ? $r('sys.color.comp_background_emphasize') : Color.Transparent)
      .onClick(() => {
        if (group === 'motion') {
          WpStore.setMotionPreset(value);
        } else if (group === 'haptic') {
          WpStore.setHaptic(value);
        } else if (group === 'barStyle') {
          WpStore.setBarStyle(value);
        } else {
          WpStore.setMaterial(value);
        }
        WpHaptic.tap();
      })
  }

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('sys.color.font_tertiary'))
      .width('100%')
      .padding({ top: 20, bottom: 8 })
  }

  build() {
    NavDestination() {
      Column() {
        Scroll() {
          Column() {
            Column().width('100%').height(60 + this.topInset)
            this.sectionTitle('主题')
            Row() {
              this.themeOption('system', '跟随系统')
              this.themeOption('light', '浅色')
              this.themeOption('dark', '深色')
              this.themeOption('black', '纯黑')
            }
            .width('100%')
            .padding(4)
            .borderRadius(12)
            .backgroundColor($r('sys.color.interactive_pressed'))

            this.sectionTitle('阅读主题')
            Row({ space: 8 }) {
              this.readerThemeChip('auto', '跟随系统', '#F2F3F5')
              this.readerThemeChip('light', '浅色', '#FFFFFF')
              this.readerThemeChip('sepia', '棕褐', '#F8F1E0')
              this.readerThemeChip('dark', '深色', '#101418')
              this.readerThemeChip('black', '纯黑', '#000000')
            }
            .width('100%')
            Text('仅作用于条目阅读界面，界面其余部分仍跟随系统深浅色')
              .fontSize(11)
              .fontColor($r('sys.color.font_secondary'))
              .width('100%')
              .padding({ top: 8 })

            this.sectionTitle('文字大小')
            Column({ space: 12 }) {
              Text('维基百科，自由的百科全书。任何人若能访问互联网，都可以编辑其中的条目。')
                .fontSize(15 * this.fontScale)
                .lineHeight(15 * this.fontScale * 1.78)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
              Row({ space: 10 }) {
                Text('A')
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
                Slider({
                  value: this.fontScale,
                  min: 0.85,
                  max: 1.5,
                  step: 0.05,
                  style: SliderStyle.OutSet
                })
                  .layoutWeight(1)
                  .trackColor($r('sys.color.comp_background_tertiary'))
                  .selectedColor($r('app.color.wp_brand'))
                  .blockColor($r('sys.color.comp_background_primary'))
                  .onChange((value: number) => {
                    WpStore.setFontScale(Math.round(value * 100) / 100);
                  })
                Text('A')
                  .fontSize(19)
                  .fontColor($r('sys.color.font_tertiary'))
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .padding(16)
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_list_card'))

            this.sectionTitle('动效与材质')
            Column({ space: 12 }) {
              Row() {
                this.prefChip('motion', 'lite', '轻快')
                this.prefChip('motion', 'standard', '标准')
                this.prefChip('motion', 'soft', '柔弹')
                this.prefChip('motion', 'low', '低动态')
              }
              .width('100%')
              .padding(4)
              .borderRadius(12)
              .backgroundColor($r('sys.color.interactive_pressed'))

              Text('动效：轻快 175ms / 标准 300ms / 柔弹 400ms，低动态关闭位移与弹性')
                .fontSize(11)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')

              Row() {
                this.prefChip('haptic', 'off', '关闭')
                this.prefChip('haptic', 'light', '轻')
                this.prefChip('haptic', 'standard', '标准')
                this.prefChip('haptic', 'strong', '强')
              }
              .width('100%')
              .padding(4)
              .borderRadius(12)
              .backgroundColor($r('sys.color.interactive_pressed'))

              Text('触感：切换标签、保存、开关时的震动强度')
                .fontSize(11)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')

              Row() {
                Column({ space: 3 }) {
                  Text('界面材质')
                    .fontSize(16)
                    .fontColor($r('sys.color.font_primary'))
                  Text('五档厚度，标题栏、页签、面板、对话框可分别设置')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                .padding({ right: 14 })

                Text(wpMatLabel(this.material))
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
                  .margin({ right: 2 })
                Text('›')
                  .fontSize(15)
                  .fontColor($r('sys.color.font_tertiary'))
              }
              .width('100%')
              .padding({ top: 6, bottom: 6 })
              .onClick(() => {
                WpNav.openMaterial();
              })
            }
            .width('100%')
            .padding(14)
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_list_card'))

            this.sectionTitle('底部导航栏')
            Column({ space: 10 }) {
              Row() {
                this.prefChip('barStyle', 'glass', '液态玻璃')
                this.prefChip('barStyle', 'light', '跟光')
              }
              .width('100%')
              .padding(4)
              .borderRadius(12)
              .backgroundColor($r('sys.color.interactive_pressed'))

              Text(this.barStyle === 'glass'
                ? '液态玻璃：选中页签外有独立玻璃透镜气泡，可拖动跟手、松手吸附切页'
                : '跟光：原始悬浮玻璃底栏，只有系统点光源随手势流动，无独立指示气泡')
                .fontSize(11)
                .lineHeight(16)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
            }
            .width('100%')
            .padding(14)
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_list_card'))

            this.sectionTitle('沉浸光感')
            Column({ space: 10 }) {
              Row() {
                Column({ space: 3 }) {
                  Text('光感强度')
                    .fontSize(16)
                    .fontColor($r('sys.color.font_primary'))
                  Text('控制点光源、材质流光、按压形变与底栏沉降的强弱')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Text(wpStrengthLabel(this.glassStrength))
                  .fontSize(12)
                  .fontColor($r('app.color.wp_brand'))
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Row({ space: 10 }) {
                Text('弱')
                  .fontSize(11)
                  .fontColor($r('sys.color.font_secondary'))
                Slider({
                  value: this.glassStrength,
                  min: 0,
                  max: 100,
                  step: 5,
                  style: SliderStyle.OutSet
                })
                  .layoutWeight(1)
                  .trackColor($r('sys.color.comp_background_tertiary'))
                  .selectedColor($r('app.color.wp_brand'))
                  .blockColor($r('sys.color.comp_background_primary'))
                  .onChange((value: number) => {
                    WpStore.setGlassStrength(value);
                  })
                Text('强')
                  .fontSize(11)
                  .fontColor($r('sys.color.font_secondary'))
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Text(wpComputeLabel())
                .fontSize(11)
                .lineHeight(16)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')

              Divider().color($r('sys.color.comp_divider'))

              Row() {
                Column({ space: 3 }) {
                  Text('智能反色')
                    .fontSize(16)
                    .fontColor($r('sys.color.font_primary'))
                  Text('系统按材质背后的亮度自动取互补前景色，标题栏与底栏文字不用手动切深色')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.smartInvert })
                  .selectedColor($r('app.color.wp_brand'))
                  .onChange((isOn: boolean) => {
                    WpStore.setSmartInvert(isOn);
                    WpHaptic.tap();
                  })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Text(wpInvertState(this.material, this.glassStrength))
                .fontSize(11)
                .lineHeight(16)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')

              Divider().color($r('sys.color.comp_divider'))

              Row() {
                Column({ space: 3 }) {
                  Text('智感握姿')
                    .fontSize(16)
                    .fontColor($r('sys.color.font_primary'))
                  Text('悬浮胶囊底栏按当前握持手左右贴靠，交给系统判定')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.handOn })
                  .selectedColor($r('app.color.wp_brand'))
                  .onChange((isOn: boolean) => {
                    WpStore.setHandOn(isOn);
                    WpHaptic.tap();
                  })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Divider().color($r('sys.color.comp_divider'))

              Row() {
                Column({ space: 3 }) {
                  Text('仅 Wi‑Fi 加载图片')
                    .fontSize(16)
                    .fontColor($r('sys.color.font_primary'))
                  Text('移动数据下条目正文不出图，正文与图片链接照常加载')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.wifiOnly })
                  .selectedColor($r('app.color.wp_brand'))
                  .onChange((isOn: boolean) => {
                    WpStore.setWifiOnlyImages(isOn);
                    WpHaptic.tap();
                  })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .padding(14)
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_list_card'))

            this.sectionTitle('阅读')
            Column() {
              Row() {
                Column({ space: 3 }) {
                  Text('显示图片')
                    .fontSize(16)
                    .fontColor($r('sys.color.font_primary'))
                  Text('关闭后条目正文只保留文字，节省流量')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.showImages })
                  .selectedColor($r('app.color.wp_brand'))
                  .onChange((isOn: boolean) => {
                    WpStore.setShowImages(isOn);
                  })
              }
              .width('100%')
              .padding(16)
              .alignItems(VerticalAlign.Center)

              Divider().color($r('sys.color.comp_divider'))

              Row() {
                Column({ space: 3 }) {
                  Text('图片调暗')
                    .fontSize(16)
                    .fontColor($r('sys.color.font_primary'))
                  Text('深色主题下给正文配图压一层黑，夜间阅读不刺眼（点开大图仍是原图）')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.imageDim })
                  .selectedColor($r('app.color.wp_brand'))
                  .onChange((isOn: boolean) => {
                    WpStore.setImageDim(isOn);
                    WpHaptic.tap();
                  })
              }
              .width('100%')
              .padding(16)
              .alignItems(VerticalAlign.Center)

              Divider().color($r('sys.color.comp_divider'))

              Row() {
                Column({ space: 3 }) {
                  Text('优先使用离线内容')
                    .fontSize(16)
                    .fontColor($r('sys.color.font_primary'))
                  Text('已保存离线的条目优先显示本地版本；关闭后联网获取最新内容，失败时仍自动回退离线')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.preferOffline })
                  .selectedColor($r('app.color.wp_brand'))
                  .onChange((isOn: boolean) => {
                    WpStore.setPreferOffline(isOn);
                    WpHaptic.tap();
                  })
              }
              .width('100%')
              .padding(16)
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_list_card'))

            this.sectionTitle('编辑')
            Column() {
              Row() {
                Column({ space: 3 }) {
                  Text('等宽字体')
                    .fontSize(16)
                    .fontColor($r('sys.color.font_primary'))
                  Text('源码编辑时使用等宽字体，便于对齐模板、表格与缩进')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.editorMono })
                  .selectedColor($r('app.color.wp_brand'))
                  .onChange((isOn: boolean) => {
                    WpStore.setEditorMono(isOn);
                    WpHaptic.tap();
                  })
              }
              .width('100%')
              .padding(16)
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_list_card'))

            this.sectionTitle('探索页内容')
            // 原版 Android 的 Explore 自定义是拖动排序：这里交给系统 List 的 itemDrag 能力，
            // 长按任意一行即可提起，落点自动换位，不再用上下箭头点。
            List() {
              ForEach(this.exploreKeys, (key: string, idx: number) => {
                ListItem() {
                  Row() {
                    Column({ space: 3 }) {
                      Text(this.exploreLabel(key))
                        .fontSize(16)
                        .fontColor($r('sys.color.font_primary'))
                      Text('第 ' + (idx + 1).toString() + ' 位')
                        .fontSize(12)
                        .fontColor($r('sys.color.font_secondary'))
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    Toggle({ type: ToggleType.Switch, isOn: this.exploreOn(key) })
                      .selectedColor($r('app.color.wp_brand'))
                      .onChange((isOn: boolean) => {
                        this.toggleExplore(key, isOn);
                      })

                    Stack({ alignContent: Alignment.Center }) {
                      WpIcon({ iconName: 'dots', iconSize: 16, iconColor: $r('sys.color.font_tertiary') })
                    }
                    .width(30)
                    .height(30)
                    .margin({ left: 6 })
                  }
                  .width('100%')
                  .height(64)
                  .padding({ left: 16, right: 16 })
                  .alignItems(VerticalAlign.Center)
                }
                .width('100%')
              }, (key: string) => key)
            }
            .width('100%')
            .height(this.exploreKeys.length * 64)
            .divider({ strokeWidth: 0.5, color: $r('sys.color.comp_divider'), startMargin: 16, endMargin: 16 })
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.None)
            .nestedScroll({
              scrollForward: NestedScrollMode.PARENT_FIRST,
              scrollBackward: NestedScrollMode.PARENT_FIRST
            })
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .onItemDragStart((event: ItemDragInfo, itemIndex: number) => {
              this.dragFrom = itemIndex;
              WpHaptic.tap();
              return this.dragFloat(this.exploreLabel(this.exploreKeys[itemIndex]));
            })
            .onItemDrop((event: ItemDragInfo, itemIndex: number, insertIndex: number, isSuccess: boolean) => {
              const from: number = this.dragFrom;
              this.dragFrom = -1;
              if (!isSuccess || from < 0 || insertIndex < 0) {
                return;
              }
              this.moveExploreTo(from, insertIndex);
            })

            Row({ space: 8 }) {
              Text('全部显示')
                .fontSize(13)
                .fontColor($r('app.color.wp_brand'))
                .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .borderRadius(18)
                .backgroundColor($r('sys.color.comp_background_list_card'))
                .onClick(() => {
                  this.setAllExplore(true);
                })
              Text('全部隐藏')
                .fontSize(13)
                .fontColor($r('sys.color.font_primary'))
                .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .borderRadius(18)
                .backgroundColor($r('sys.color.comp_background_list_card'))
                .onClick(() => {
                  this.setAllExplore(false);
                })
              Text('恢复默认')
                .fontSize(13)
                .fontColor($r('sys.color.font_primary'))
                .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .borderRadius(18)
                .backgroundColor($r('sys.color.comp_background_list_card'))
                .onClick(() => {
                  this.resetExplore();
                })
            }
            .width('100%')
            .margin({ top: 10 })
            .alignItems(VerticalAlign.Center)

            this.sectionTitle('通知')
            Column() {
              Row() {
                Column({ space: 3 }) {
                  Text('每日探索提醒')
                    .fontSize(16)
                    .fontColor($r('sys.color.font_primary'))
                  Text('每天 09:00 提醒你查看当日精选与历史上的今天')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.dailyReminder })
                  .selectedColor($r('app.color.wp_brand'))
                  .onChange((isOn: boolean) => {
                    this.dailyReminder = isOn;
                    this.applyReminder(isOn);
                  })
              }
              .width('100%')
              .padding(16)
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_list_card'))

            this.sectionTitle('高级')
            Column() {
              Row() {
                Column({ space: 3 }) {
                  Text('服务端点')
                    .fontSize(16)
                    .fontColor($r('sys.color.font_primary'))
                  Text('默认直连官方 wikipedia.org，可切换为镜像或代理地址')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Text(this.endpointLabel)
                  .fontSize(12)
                  .fontColor($r('app.color.wp_brand'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: 130 })
                  .onClick(() => {
                    this.openEndpointDialog();
                  })
              }
              .width('100%')
              .padding(16)
              .alignItems(VerticalAlign.Center)

              Divider().color($r('sys.color.comp_divider')).margin({ left: 16 })

              Row() {
                Column({ space: 3 }) {
                  Text('网络代理')
                    .fontSize(16)
                    .fontColor($r('sys.color.font_primary'))
                  Text('应用级 HTTP 代理，绕开 DNS 污染；不影响系统全局设置')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Text(this.proxyLabel)
                  .fontSize(12)
                  .fontColor(this.proxyOn ? $r('app.color.wp_brand') : $r('sys.color.font_secondary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: 130 })
              }
              .width('100%')
              .padding(16)
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.openProxyDialog();
              })
            }
            .width('100%')
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .clip(true)

            this.sectionTitle('数据')
            Column() {
              Row() {
                Text('浏览历史')
                  .fontSize(16)
                  .fontColor($r('sys.color.font_primary'))
                  .layoutWeight(1)
                Text(WpStore.getHistory().length.toString() + ' 条 · 清除')
                  .fontSize(13)
                  .fontColor($r('app.color.wp_brand'))
                  .onClick(() => {
                    WpStore.clearHistory();
                  })
              }
              .width('100%')
              .padding(16)

              Divider().color($r('sys.color.comp_divider')).margin({ left: 16 })

              Row() {
                Text('离线正文')
                  .fontSize(16)
                  .fontColor($r('sys.color.font_primary'))
                  .layoutWeight(1)
                Text(WpStore.offlineCount().toString() + ' 篇 · 清除')
                  .fontSize(13)
                  .fontColor($r('app.color.wp_brand'))
                  .onClick(() => {
                    WpStore.clearOffline();
                  })
              }
              .width('100%')
              .padding(16)
            }
            .width('100%')
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .clip(true)

            Text('设置会实时生效，并保存在本机。')
              .fontSize(11)
              .fontColor($r('sys.color.font_secondary'))
              .width('100%')
              .textAlign(TextAlign.Center)
              .margin({ top: 24, bottom: this.bottomInset + 32 })
          }
          .width('100%')
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .clip(true)
        .edgeEffect(EdgeEffect.Spring)
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16 })
      .backgroundColor($r('sys.color.background_primary'))
    }
    .title(this.topBar('外观与文字'), {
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

