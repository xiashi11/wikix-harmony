import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { display, window } from '@kit.ArkUI';
import { WpStore } from '../model/WpStore';
import { WpApi } from '../model/WpApi';
import { WpFont } from '../common/WpFont';
import { WpProxy } from '../common/WpProxy';
import { WpAuth } from '../common/WpAuth';

const DOMAIN: number = 0x0000;
const TAG: string = 'WikipediaAbility';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'Ability onCreate');
    AppStorage.setOrCreate('wpLang', 'zh');
    AppStorage.setOrCreate('wpTheme', 'system');
    AppStorage.setOrCreate('wpFontScale', 1.0);
    AppStorage.setOrCreate('wpShowImages', true);
    AppStorage.setOrCreate('wpMotionPreset', 'standard');
    AppStorage.setOrCreate('wpHaptic', 'standard');
    AppStorage.setOrCreate('wpMaterial', 'standard');
    AppStorage.setOrCreate('wpGlassStrength', 70);
    AppStorage.setOrCreate('wpSmartInvert', true);
    AppStorage.setOrCreate('wpHandOn', true);
    AppStorage.setOrCreate('wpBarStyle', 'glass');
    AppStorage.setOrCreate('wpWifiOnly', false);
    AppStorage.setOrCreate('wpImagesOn', true);
    AppStorage.setOrCreate('wpMatRev', 0);
    AppStorage.setOrCreate('wpSavedRev', 0);
    AppStorage.setOrCreate('wpHistoryRev', 0);
    AppStorage.setOrCreate('wpQueryRev', 0);
    AppStorage.setOrCreate('wpSearchFocusReq', 0);
    AppStorage.setOrCreate('wpSearchSeed', '');
    AppStorage.setOrCreate('wpDark', false);
    AppStorage.setOrCreate('wpTopInset', 0);
    AppStorage.setOrCreate('wpBottomInset', 0);
    AppStorage.setOrCreate('wpDeepLink', '');
    AppStorage.setOrCreate('wpRoute', '');
    AppStorage.setOrCreate('wpCurrentArticle', '');
    WpFont.init(this.context.config.fontSizeScale);
    this.consumeRoute(want);
    this.consumeContinuation(want, launchParam);
    this.consumeDeepLink(want);
  }

  /** 图标长按快捷方式：parameters.wpRoute = search / nearby / saved / notifications */
  private consumeRoute(want: Want): void {
    const params: Record<string, Object> | undefined = want.parameters;
    if (params === undefined) {
      return;
    }
    const route: Object | undefined = params['wpRoute'];
    if (route === undefined || typeof route !== 'string') {
      return;
    }
    const value: string = route as string;
    if (value.length === 0) {
      return;
    }
    hilog.info(DOMAIN, TAG, 'shortcut route: %{public}s', value);
    AppStorage.setOrCreate('wpRoute', value);
  }

  /**
   * 应用接续（C5）：对端拉起本应用前会问这里要数据，
   * 把手上正在读的条目塞进 wantParam，目标设备 onCreate 里接着打开。
   */
  onContinue(wantParam: Record<string, Object>): AbilityConstant.OnContinueResult {
    const cur: string = AppStorage.get<string>('wpCurrentArticle') ?? '';
    if (cur.length > 0) {
      wantParam['wpContinueArticle'] = cur;
      hilog.info(DOMAIN, TAG, 'onContinue carried %{public}s', cur);
    }
    return AbilityConstant.OnContinueResult.AGREE;
  }

  /** 被接续拉起：launchReason = CONTINUATION 时直接打开传过来的条目 */
  private consumeContinuation(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    if (launchParam.launchReason !== AbilityConstant.LaunchReason.CONTINUATION) {
      return;
    }
    const params: Record<string, Object> | undefined = want.parameters;
    if (params === undefined) {
      return;
    }
    const carried: Object | undefined = params['wpContinueArticle'];
    if (carried === undefined || typeof carried !== 'string') {
      return;
    }
    const raw: string = carried as string;
    if (raw.length === 0) {
      return;
    }
    hilog.info(DOMAIN, TAG, 'continued with %{public}s', raw);
    AppStorage.setOrCreate('wpDeepLink', raw);
  }

  /** wikipedia://article?title=Foo&lang=zh / wikipedia://wiki/Foo?lang=zh */
  private consumeDeepLink(want: Want): void {
    const uri: string | undefined = want.uri;
    if (uri === undefined || uri.length === 0) {
      return;
    }
    const prefix: string = 'wikipedia://';
    if (uri.indexOf(prefix) !== 0) {
      return;
    }
    let rest: string = uri.substring(prefix.length);
    let query: string = '';
    const qIndex: number = rest.indexOf('?');
    if (qIndex >= 0) {
      query = rest.substring(qIndex + 1);
      rest = rest.substring(0, qIndex);
    }
    let title: string = '';
    if (rest.indexOf('article') === 0) {
      rest = rest.substring(7);
    } else if (rest.indexOf('wiki') === 0) {
      rest = rest.substring(4);
    }
    if (rest.length > 0 && rest.indexOf('/') === 0) {
      rest = rest.substring(1);
    }
    title = rest;
    let lang: string = 'zh';
    const pairs: string[] = query.split('&');
    for (let i = 0; i < pairs.length; i++) {
      const eq: number = pairs[i].indexOf('=');
      if (eq <= 0) {
        continue;
      }
      const key: string = pairs[i].substring(0, eq);
      const value: string = decodeURIComponent(pairs[i].substring(eq + 1));
      if (key === 'title' && value.length > 0) {
        title = value;
      } else if (key === 'lang' && value.length > 0) {
        lang = value;
      }
    }
    if (title.length === 0) {
      return;
    }
    const cleanTitle: string = decodeURIComponent(title).replace(/_/g, ' ');
    hilog.info(DOMAIN, TAG, 'deep link article: %{public}s', cleanTitle);
    AppStorage.setOrCreate('wpDeepLink', lang + '|' + cleanTitle);
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.consumeContinuation(want, launchParam);
    this.consumeRoute(want);
    this.consumeDeepLink(want);
  }

  private syncDarkMode(): void {
    const isDark: boolean =
      this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    AppStorage.setOrCreate('wpDark', isDark);
    EntryAbility.applySystemBars(isDark);
  }

  /** 沉浸式系统栏：透明底 + 图标颜色跟随深浅色，避免深色下状态栏文字看不见 */
  private static mainWindow: window.Window | null = null;

  private static applySystemBars(dark: boolean): void {
    if (EntryAbility.mainWindow === null) {
      return;
    }
    try {
      EntryAbility.mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        statusBarContentColor: dark ? '#FFFFFFFF' : '#E6000000',
        navigationBarColor: '#00000000',
        navigationBarContentColor: dark ? '#FFFFFFFF' : '#66000000'
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'system bar style failed: %{public}s', JSON.stringify(err));
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, TAG, 'onWindowStageCreate');
    try {
      const mainWindow = windowStage.getMainWindowSync();
      EntryAbility.mainWindow = mainWindow;
      mainWindow.setWindowLayoutFullScreen(true);
      const density: number = display.getDefaultDisplaySync().densityPixels;
      const sysArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      AppStorage.setOrCreate('wpTopInset', sysArea.topRect.height / density);
      AppStorage.setOrCreate('wpBottomInset', navArea.bottomRect.height / density);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'immersive setup failed: %{public}s', JSON.stringify(err));
    }

    WpStore.init(this.context).then(() => {
      AppStorage.setOrCreate('wpLang', WpStore.lang);
      AppStorage.setOrCreate('wpTheme', WpStore.theme);
      AppStorage.setOrCreate('wpReaderTheme', WpStore.readerTheme);
      AppStorage.setOrCreate('wpVariant', WpStore.variant);
      AppStorage.setOrCreate('wpFontScale', WpStore.fontScale);
      AppStorage.setOrCreate('wpShowImages', WpStore.showImages);
      AppStorage.setOrCreate('wpImageDim', WpStore.imageDim);
      AppStorage.setOrCreate('wpEditorMono', WpStore.editorMono);
      AppStorage.setOrCreate('wpPreferOffline', WpStore.preferOffline);
      AppStorage.setOrCreate('wpExploreOrder', WpStore.exploreOrder);
      AppStorage.setOrCreate('wpExploreHidden', WpStore.exploreHidden);
      AppStorage.setOrCreate('wpMotionPreset', WpStore.motionPreset);
      AppStorage.setOrCreate('wpHaptic', WpStore.haptic);
      AppStorage.setOrCreate('wpMaterial', WpStore.material);
      AppStorage.setOrCreate('wpMatHeader', WpStore.matHeader);
      AppStorage.setOrCreate('wpMatBar', WpStore.matBar);
      AppStorage.setOrCreate('wpMatSheet', WpStore.matSheet);
      AppStorage.setOrCreate('wpMatDialog', WpStore.matDialog);
      AppStorage.setOrCreate('wpGlassStrength', WpStore.glassStrength);
      AppStorage.setOrCreate('wpSmartInvert', WpStore.smartInvert);
      AppStorage.setOrCreate('wpHandOn', WpStore.handOn);
      AppStorage.setOrCreate('wpBarStyle', WpStore.barStyle);
      AppStorage.setOrCreate('wpWifiOnly', WpStore.wifiOnlyImages);
      WpStore.refreshImages();
      AppStorage.setOrCreate('wpApiBase', WpStore.apiBase);
      AppStorage.setOrCreate('wpOnboarded', WpStore.onboarded);
      WpApi.overrideBase = WpStore.apiBase;
      WpStore.applyTheme(WpStore.theme);
      // 账号会话在启动时先读进内存：更多页、条目页的「监视」状态都靠它
      WpAuth.load();
      AppStorage.setOrCreate('wpAuthUser', WpAuth.user);
      this.syncDarkMode();
      windowStage.loadContent('pages/MainPage', (err) => {
        if (err.code) {
          hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
        }
      });
    });
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    WpFont.init(newConfig.fontSizeScale);
    const isDark: boolean =
      newConfig.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    AppStorage.setOrCreate('wpDark', isDark);
    EntryAbility.applySystemBars(isDark);
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, TAG, 'onWindowStageDestroy');
  }

  onForeground(): void {
    this.syncDarkMode();
    // 回前台时网络可能已经从移动数据切到 Wi‑Fi，「仅 Wi‑Fi」开关要重新结算
    WpStore.refreshImages();
    // setAppHttpProxy 是进程级的，进程被杀后要重新装一次代理，否则首屏全是加载失败
    if (WpStore.proxyEnable) {
      WpProxy.apply(true, WpStore.proxyHost, WpStore.proxyPort);
    }
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, 'onDestroy');
  }
}
