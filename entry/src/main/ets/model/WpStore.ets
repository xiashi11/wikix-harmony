import { preferences } from '@kit.ArkData';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WpHistoryEntry, WpInterest, WpLanguage, WpPageSize, WpReadLogEntry, WpRecOffset, WpRecState, WpSavedEntry, WpSavedList, WpSyncRow, WpTabEntry } from './WpModels';
import { WpProxy } from '../common/WpProxy';
import { WpNet } from '../common/WpNet';

const WP_STORE_TAG: string = 'WpStore';
const WP_STORE_NAME: string = 'wikipedia_store';
const WP_DEFAULT_LIST_ID: string = 'default';
const WP_BLOCKED_KEY: string = 'blockedSeeds';
const WP_READ_KEY: string = 'readSeeds';

/** 官方 Android 阅读列表导出格式（readingListsV1）：WikiX 与官方客户端可互相导入 */
interface WpExportPage {
  title: string;
  lang: string;
  ns: number;
}

interface WpExportList {
  name: string;
  description: string;
  pages: WpExportPage[];
}

interface WpExportContents {
  readingListsV1: WpExportList[];
}

/** 阅读列表导入结果 */
export class WpListImportResult {
  lists: number = 0;
  entries: number = 0;
  error: string = '';
}

/** 维基百科本地状态：语言 / 外观 / 阅读列表 / 历史 / 离线正文 / 标签页 */
export class WpStore {
  private static prefs: preferences.Preferences | null = null;
  private static ctx: common.Context | null = null;
  private static savedLists: WpSavedList[] = [];
  private static historyEntries: WpHistoryEntry[] = [];
  /** 阅读事件日志（不去重，按时间倒序，最多 500 条）：阅读洞察按天统计靠它 */
  private static readLog: WpReadLogEntry[] = [];
  /** 兴趣领域（逗号分隔 id）与「是否已经问过」标记 */
  static interestsCsv: string = '';
  private static interestsAskedFlag: boolean = false;
  private static savedOnboardedFlag: boolean = false;
  /** 官方 Discover 推荐阅读列表：开关、引导、来源、数量、频率、生成结果 */
  private static recEnabledFlag: boolean = true;
  private static recOnboardingShownFlag: boolean = false;
  private static recSourceValue: string = 'interests';
  private static recCountValue: number = 5;
  private static recFrequencyValue: string = 'weekly';
  private static recStateValue: WpRecState = { items: [], generatedAt: 0, isNew: false, expired: [] };
  private static recResetFlag: boolean = false;
  private static recOffsetsValue: WpRecOffset[] = [];
  private static recNotifyFlag: boolean = false;
  private static recNotifyIdValue: number = -1;
  /** 「推荐给你」里被用户隐藏的模块类型（persistent） */
  private static forYouHidden: string[] = [];
  /** 已保存条目字节数缓存（按 lang|title），用于列表行「N篇条目, X MB」 */
  private static pageSizes: Map<string, number> = new Map<string, number>();
  private static tabEntries: WpTabEntry[] = [];
  private static recentQueries: string[] = [];
  /** 「不感兴趣」种子：prefs 未就绪时的内存副本 */
  private static blockedCache: string[] = [];
  /** 「已读」种子：推荐栏正向反馈，已读的不再重复推 */
  private static readCache: string[] = [];
  /** 标签页上限，超出关最早的 */
  static readonly TAB_LIMIT: number = 16;
  /** 离线正文索引：不要求条目已收藏，独立持久化 */
  private static offlineItems: WpOfflineItem[] = [];

  static lang: string = 'zh';
  static theme: string = 'system';
  /** 阅读主题：auto / light / sepia / dark / black，仅作用于条目阅读界面 */
  static readerTheme: string = 'auto';
  /** 中文变体：zh-cn 简体 / zh-tw 繁體，其他语言忽略 */
  static variant: string = 'zh-cn';
  static fontScale: number = 1.0;
  static showImages: boolean = true;
  /** 动效预置：lite / standard / soft / low */
  static motionPreset: string = 'standard';
  /** 触感强度：off / light / standard / strong */
  static haptic: string = 'standard';
  /** 界面材质档位：thin / standard / thick */
  static material: string = 'standard';
  /** 分面材质：auto 跟随全局；header 标题栏 / bar 底部页签 / sheet 面板 / dialog 浮层 */
  static matHeader: string = 'auto';
  static matBar: string = 'auto';
  static matSheet: string = 'auto';
  static matDialog: string = 'auto';
  /** 沉浸光感强度 0–100：控制点光源、流光与按压反馈的强弱 */
  static glassStrength: number = 70;
  /** 智能反色：薄档材质下由系统按背景自动取反色（厚档不生效，避免文字发灰） */
  static smartInvert: boolean = true;
  /** 智感握姿：悬浮胶囊跟随握持手左右贴靠 */
  static handOn: boolean = true;
  /** 底部导航栏样式：glass 液态玻璃透镜气泡 / light 原始悬浮栏（系统点光源跟手） */
  static barStyle: string = 'glass';
  /** 仅 Wi‑Fi 加载图片 */
  static wifiOnlyImages: boolean = false;
  static dark: boolean = false;
  static apiBase: string = '';
  /** 应用级 HTTP 代理：受限网络/模拟器下把请求交给本机代理 */
  static proxyEnable: boolean = false;
  static proxyHost: string = '127.0.0.1';
  static proxyPort: number = 7897;
  /** 是否已完成首启引导 */
  static onboarded: boolean = false;
  /** 夜间图片调暗 */
  static imageDim: boolean = false;
  /** 源码编辑器等宽字体（对齐官方 Editing → Use monospace font） */
  static editorMono: boolean = false;
  /** 已保存离线的条目优先读本地快照，否则联网取最新并在失败时回退离线 */
  static preferOffline: boolean = false;
  /** 探索页分区顺序与隐藏项（csv，键见 WpExploreTab） */
  static exploreOrder: string = 'featured,news,onthisday,picture,mostread';
  static exploreHidden: string = '';

  static async init(ctx: common.Context): Promise<void> {
    WpStore.ctx = ctx;
    try {
      WpStore.prefs = await preferences.getPreferences(ctx, WP_STORE_NAME);
      WpStore.lang = await WpStore.readString('lang', 'zh');
      WpStore.theme = await WpStore.readString('theme', 'system');
      WpStore.readerTheme = await WpStore.readString('readerTheme', 'auto');
      WpStore.variant = await WpStore.readString('variant', 'zh-cn');
      WpStore.fontScale = await WpStore.readNumber('fontScale', 1.0);
      WpStore.showImages = await WpStore.readBoolean('showImages', true);
      WpStore.motionPreset = await WpStore.readString('motionPreset', 'standard');
      WpStore.haptic = await WpStore.readString('haptic', 'standard');
      WpStore.material = await WpStore.readString('material', 'standard');
      WpStore.matHeader = await WpStore.readString('matHeader', 'auto');
      WpStore.matBar = await WpStore.readString('matBar', 'auto');
      WpStore.matSheet = await WpStore.readString('matSheet', 'auto');
      WpStore.matDialog = await WpStore.readString('matDialog', 'auto');
      WpStore.glassStrength = await WpStore.readNumber('glassStrength', 70);
      WpStore.smartInvert = await WpStore.readBoolean('smartInvert', true);
      WpStore.handOn = await WpStore.readBoolean('handOn', true);
      WpStore.barStyle = await WpStore.readString('barStyle', 'glass');
      WpStore.wifiOnlyImages = await WpStore.readBoolean('wifiOnlyImages', false);
      WpStore.apiBase = await WpStore.readString('apiBase', '');
      WpStore.proxyEnable = await WpStore.readBoolean('proxyEnable', false);
      WpStore.proxyHost = await WpStore.readString('proxyHost', '127.0.0.1');
      WpStore.proxyPort = await WpStore.readNumber('proxyPort', 7897);
      WpStore.onboarded = await WpStore.readBoolean('onboarded', false);
      WpStore.imageDim = await WpStore.readBoolean('imageDim', false);
      WpStore.editorMono = await WpStore.readBoolean('editorMono', false);
      WpStore.preferOffline = await WpStore.readBoolean('preferOffline', false);
      WpStore.exploreOrder = await WpStore.readString('exploreOrder', 'featured,news,onthisday,picture,mostread');
      WpStore.exploreHidden = await WpStore.readString('exploreHidden', '');
      const listsRaw: string = await WpStore.readString('savedLists', '[]');
      const historyRaw: string = await WpStore.readString('history', '[]');
      const queryRaw: string = await WpStore.readString('queries', '[]');
      WpStore.savedLists = WpStore.parseLists(listsRaw);
      WpStore.historyEntries = WpStore.parseHistory(historyRaw);
      WpStore.readLog = WpStore.parseReadLog(await WpStore.readString('readLog', '[]'));
      WpStore.interestsCsv = await WpStore.readString('interests', '');
      WpStore.interestsAskedFlag = await WpStore.readBoolean('interestsAsked', false);
      WpStore.savedOnboardedFlag = await WpStore.readBoolean('savedOnboarded', false);
      WpStore.recEnabledFlag = await WpStore.readBoolean('recEnabled', true);
      WpStore.recOnboardingShownFlag = await WpStore.readBoolean('recOnboardingShown', false);
      WpStore.recSourceValue = await WpStore.readString('recSource', 'interests');
      WpStore.recCountValue = await WpStore.readNumber('recCount', 5);
      WpStore.recFrequencyValue = await WpStore.readString('recFrequency', 'weekly');
      WpStore.recStateValue = WpStore.parseRecState(await WpStore.readString('recState', ''));
      WpStore.recResetFlag = await WpStore.readBoolean('recReset', false);
      WpStore.recOffsetsValue = WpStore.parseRecOffsets(await WpStore.readString('recOffsets', '[]'));
      WpStore.recNotifyFlag = await WpStore.readBoolean('recNotify', false);
      WpStore.recNotifyIdValue = await WpStore.readNumber('recNotifyId', -1);
      const hiddenRaw: string = await WpStore.readString('forYouHidden', '');
      WpStore.forYouHidden = hiddenRaw.length > 0 ? hiddenRaw.split('\u0001') : [];
      WpStore.pageSizes = WpStore.parsePageSizes(await WpStore.readString('pageSizes', '[]'));
      WpStore.tabEntries = WpStore.parseTabs(await WpStore.readString('tabs', '[]'));
      WpStore.recentQueries = WpStore.parseQueries(queryRaw);
      const offlineRaw: string = await WpStore.readString('offlineIndex', '[]');
      WpStore.offlineItems = WpStore.parseOffline(offlineRaw);
      // 索引里的文件被系统清掉（清理缓存 / 重装保数据）时，同步剔除脏条目
      const alive: WpOfflineItem[] = [];
      for (const it of WpStore.offlineItems) {
        if (WpStore.readHtml(it.path).length > 0) {
          alive.push(it);
        }
      }
      WpStore.offlineItems = alive;
      WpStore.ensureDefaultList();
      await WpStore.sweepStaleTabs();
      WpStore.refreshImages();
      if (WpStore.proxyEnable) {
        await WpProxy.apply(true, WpStore.proxyHost, WpStore.proxyPort);
      }
    } catch (err) {
      hilog.error(0x0101, WP_STORE_TAG, 'init failed %{public}s', JSON.stringify(err));
    }
  }

  private static async readString(key: string, fallback: string): Promise<string> {
    if (WpStore.prefs === null) {
      return fallback;
    }
    const value = await WpStore.prefs.get(key, fallback);
    return value as string;
  }

  private static async readNumber(key: string, fallback: number): Promise<number> {
    if (WpStore.prefs === null) {
      return fallback;
    }
    const value = await WpStore.prefs.get(key, fallback);
    return value as number;
  }

  private static async readBoolean(key: string, fallback: boolean): Promise<boolean> {
    if (WpStore.prefs === null) {
      return fallback;
    }
    const value = await WpStore.prefs.get(key, fallback);
    return value as boolean;
  }

  /** 账号态（登录 cookie、用户名、同步时间戳）用的原样存取：不在 init 里预读，用到再取 */
  static readRaw(key: string, fallback: string): string {
    if (WpStore.prefs === null) {
      return fallback;
    }
    const value: preferences.ValueType = WpStore.prefs.getSync(key, fallback);
    return value as string;
  }

  /** 同步读一个字符串（供构建期/首帧直接用，如上次同步时间） */
  static readStringSync(key: string, fallback: string): string {
    if (WpStore.prefs === null) {
      return fallback;
    }
    try {
      const value: preferences.ValueType = WpStore.prefs.getSync(key, fallback);
      return value as string;
    } catch (err) {
      return fallback;
    }
  }

  static async writeRaw(key: string, value: string): Promise<void> {
    if (WpStore.prefs === null) {
      return;
    }
    await WpStore.prefs.put(key, value);
    await WpStore.prefs.flush();
  }

  private static parseLists(raw: string): WpSavedList[] {
    try {
      const list: WpSavedList[] = JSON.parse(raw) as WpSavedList[];
      // 旧版同步用 Date.now() 当 id，同一毫秒建的多个列表 id 会撞车，
      // 撞车的 id 会让 ForEach 的 key 重复、列表只渲染一部分，这里就地修正。
      const seen: Set<string> = new Set<string>();
      for (let i = 0; i < list.length; i++) {
        const one: WpSavedList = list[i];
        if (one.id === undefined || one.id.length === 0 || seen.has(one.id)) {
          one.id = 'list_' + Date.now().toString() + '_' + i.toString();
        }
        seen.add(one.id);
        if (one.entries === undefined) {
          one.entries = [];
        }
      }
      return list;
    } catch (err) {
      return [];
    }
  }

  private static parseHistory(raw: string): WpHistoryEntry[] {
    try {
      const list: WpHistoryEntry[] = JSON.parse(raw) as WpHistoryEntry[];
      return list;
    } catch (err) {
      return [];
    }
  }

  private static parseReadLog(raw: string): WpReadLogEntry[] {
    try {
      const list: WpReadLogEntry[] = JSON.parse(raw) as WpReadLogEntry[];
      const out: WpReadLogEntry[] = [];
      for (const it of list) {
        if (it !== null && it.title !== undefined && it.title.length > 0) {
          out.push(it);
        }
      }
      return out;
    } catch (err) {
      return [];
    }
  }

  private static parseTabs(raw: string): WpTabEntry[] {
    try {
      const list: WpTabEntry[] = JSON.parse(raw) as WpTabEntry[];
      const out: WpTabEntry[] = [];
      for (const it of list) {
        if (it !== null && it.title !== undefined && it.title.length > 0) {
          out.push(it);
        }
      }
      return out;
    } catch (err) {
      return [];
    }
  }

  private static parseQueries(raw: string): string[] {
    try {
      const list: string[] = JSON.parse(raw) as string[];
      return list;
    } catch (err) {
      return [];
    }
  }

  private static parseOffline(raw: string): WpOfflineItem[] {
    try {
      const list: WpOfflineItem[] = JSON.parse(raw) as WpOfflineItem[];
      const out: WpOfflineItem[] = [];
      for (const it of list) {
        if (it !== null && it.path !== undefined && it.path.length > 0) {
          out.push(it);
        }
      }
      return out;
    } catch (err) {
      return [];
    }
  }

  private static async persistOffline(): Promise<void> {
    if (WpStore.prefs === null) {
      return;
    }
    await WpStore.prefs.put('offlineIndex', JSON.stringify(WpStore.offlineItems));
    await WpStore.prefs.flush();
    AppStorage.setOrCreate('wpOfflineRev', Date.now());
  }

  private static async persistLists(): Promise<void> {    if (WpStore.prefs === null) {
      return;
    }
    await WpStore.prefs.put('savedLists', JSON.stringify(WpStore.savedLists));
    await WpStore.prefs.flush();
    AppStorage.setOrCreate('wpSavedRev', Date.now());
  }

  private static async persistHistory(): Promise<void> {
    if (WpStore.prefs === null) {
      return;
    }
    await WpStore.prefs.put('history', JSON.stringify(WpStore.historyEntries));
    await WpStore.prefs.flush();
    AppStorage.setOrCreate('wpHistoryRev', Date.now());
  }

  private static async persistReadLog(): Promise<void> {
    if (WpStore.prefs === null) {
      return;
    }
    await WpStore.prefs.put('readLog', JSON.stringify(WpStore.readLog));
    await WpStore.prefs.flush();
  }

  private static async persistTabs(): Promise<void> {    if (WpStore.prefs === null) {
      return;
    }
    await WpStore.prefs.put('tabs', JSON.stringify(WpStore.tabEntries));
    await WpStore.prefs.flush();
    AppStorage.setOrCreate('wpTabsRev', Date.now());
  }

  // ---------- 标签页 ----------

  /**
   * 一次性清理修复前留下的假标签：历史上的今日曾把「1995年」当条目开标签。
   * 用偏好门闩只跑一次，避免以后误删用户真的打开的年份条目。
   */
  private static async sweepStaleTabs(): Promise<void> {
    if (WpStore.prefs === null) {
      return;
    }
    const done: boolean = await WpStore.readBoolean('tabsSwept', false);
    if (done) {
      return;
    }
    const kept: WpTabEntry[] = [];
    for (const it of WpStore.tabEntries) {
      const bareYear: boolean = /^\d{3,4}\s*年?$/.test(it.title.trim());
      if (!bareYear) {
        kept.push(it);
      }
    }
    const removed: number = WpStore.tabEntries.length - kept.length;
    WpStore.tabEntries = kept;
    await WpStore.prefs.put('tabsSwept', true);
    if (removed > 0) {
      await WpStore.persistTabs();
      hilog.info(0x0101, WP_STORE_TAG, 'swept %{public}d stale tabs', removed);
    } else {
      await WpStore.prefs.flush();
    }
  }

  static getTabs(): WpTabEntry[] {
    return WpStore.tabEntries;
  }

  static tabCount(): number {
    const count: number = WpStore.tabEntries.length;
    return count > 0 ? count : 1;
  }

  /** 当前激活标签：lang|title，空串表示没有 */
  static activeTabKey(): string {
    const value: string | undefined = AppStorage.get<string>('wpTabActive');
    return value === undefined ? '' : value;
  }

  static tabKeyOf(lang: string, title: string): string {
    return lang + '|' + title;
  }

  /** 打开条目：已有同名标签就切过去，没有就新开在最前 */
  static async openTab(lang: string, title: string, description: string, thumb: string): Promise<void> {
    const key: string = WpStore.tabKeyOf(lang, title);
    for (let i = 0; i < WpStore.tabEntries.length; i++) {
      if (WpStore.tabKeyOf(WpStore.tabEntries[i].lang, WpStore.tabEntries[i].title) === key) {
        WpStore.tabEntries[i].description = description;
        if (thumb.length > 0) {
          WpStore.tabEntries[i].thumb = thumb;
        }
        AppStorage.setOrCreate('wpTabActive', key);
        await WpStore.persistTabs();
        return;
      }
    }
    const entry: WpTabEntry = {
      title: title,
      lang: lang,
      description: description,
      thumb: thumb,
      openedAt: Date.now()
    };
    WpStore.tabEntries.unshift(entry);
    while (WpStore.tabEntries.length > WpStore.TAB_LIMIT) {
      WpStore.tabEntries.pop();
    }
    AppStorage.setOrCreate('wpTabActive', key);
    await WpStore.persistTabs();
  }

  static async closeTab(lang: string, title: string): Promise<void> {
    const kept: WpTabEntry[] = [];
    for (let i = 0; i < WpStore.tabEntries.length; i++) {
      const item: WpTabEntry = WpStore.tabEntries[i];
      if (!(item.lang === lang && item.title === title)) {
        kept.push(item);
      }
    }
    WpStore.tabEntries = kept;
    if (WpStore.activeTabKey() === WpStore.tabKeyOf(lang, title)) {
      const next: string = kept.length > 0 ? WpStore.tabKeyOf(kept[0].lang, kept[0].title) : '';
      AppStorage.setOrCreate('wpTabActive', next);
    }
    await WpStore.persistTabs();
  }

  static async clearTabs(): Promise<void> {
    WpStore.tabEntries = [];
    AppStorage.setOrCreate('wpTabActive', '');
    await WpStore.persistTabs();
  }

  /** 标签上次的滚动位置；切回同一标签时用它接着看 */
  static tabScrollOf(lang: string, title: string): number {
    const key: string = WpStore.tabKeyOf(lang, title);
    for (let i = 0; i < WpStore.tabEntries.length; i++) {
      const t: WpTabEntry = WpStore.tabEntries[i];
      if (WpStore.tabKeyOf(t.lang, t.title) === key) {
        return t.scrollTop === undefined ? 0 : t.scrollTop;
      }
    }
    return 0;
  }

  static setTabScroll(lang: string, title: string, top: number): void {
    const key: string = WpStore.tabKeyOf(lang, title);
    for (let i = 0; i < WpStore.tabEntries.length; i++) {
      const t: WpTabEntry = WpStore.tabEntries[i];
      if (WpStore.tabKeyOf(t.lang, t.title) === key) {
        t.scrollTop = top < 0 ? 0 : top;
        return;
      }
    }
  }

  /** 推荐栏里「不感兴趣」的条目：只影响推荐种子，不动浏览历史 */
  static blockedSeeds(): string[] {
    if (WpStore.prefs === null) {
      return WpStore.blockedCache;
    }
    const raw: string | undefined = WpStore.prefs.getSync(WP_BLOCKED_KEY, '') as string | undefined;
    if (raw === undefined || raw === null || raw.length === 0) {
      return WpStore.blockedCache;
    }
    const parts: string[] = raw.split('\u0001');
    WpStore.blockedCache = parts;
    return parts;
  }

  // ---------- 兴趣领域（探索页「推荐给你」的种子来源） ----------

  /** 八个领域，每个给 3 个经典条目当种子；种子按当前内容语言做本地化后取 related */
  static interestCatalog(): WpInterest[] {
    const list: WpInterest[] = [
      { id: 'history', label: '历史', seeds: ['明朝', '丝绸之路', '罗马帝国'] },
      { id: 'science', label: '科学', seeds: ['物理学', 'DNA', '量子力学'] },
      { id: 'tech', label: '技术', seeds: ['互联网', '蒸汽机', '半导体'] },
      { id: 'art', label: '艺术', seeds: ['文艺复兴', '油画', '路德维希·范·贝多芬'] },
      { id: 'geo', label: '地理', seeds: ['长江', '喜马拉雅山脉', '撒哈拉沙漠'] },
      { id: 'people', label: '人物', seeds: ['阿尔伯特·爱因斯坦', '李白', '玛丽·居里'] },
      { id: 'nature', label: '自然', seeds: ['大熊猫', '珊瑚礁', '亚马孙雨林'] },
      { id: 'sport', label: '体育', seeds: ['奥林匹克运动会', '足球', '马拉松'] }
    ];
    return list;
  }

  static interests(): string[] {
    if (WpStore.interestsCsv.length === 0) {
      return [];
    }
    return WpStore.interestsCsv.split(',');
  }

  static async setInterests(ids: string[]): Promise<void> {
    WpStore.interestsCsv = ids.join(',');
    AppStorage.setOrCreate('wpInterests', WpStore.interestsCsv);
    if (WpStore.prefs === null) {
      return;
    }
    try {
      await WpStore.prefs.put('interests', WpStore.interestsCsv);
      await WpStore.prefs.flush();
    } catch (err) {
      hilog.error(0x0101, WP_STORE_TAG, 'setInterests failed');
    }
  }

  /** 按勾选的领域取种子，最多 3 个（每个领域出一个） */
  static interestSeeds(): string[] {
    const picked: string[] = WpStore.interests();
    const out: string[] = [];
    const cat: WpInterest[] = WpStore.interestCatalog();
    for (let i = 0; i < picked.length && out.length < 3; i++) {
      for (let j = 0; j < cat.length; j++) {
        if (cat[j].id === picked[i] && cat[j].seeds.length > 0) {
          out.push(cat[j].seeds[0]);
          break;
        }
      }
    }
    return out;
  }

  static interestsAsked(): boolean {
    return WpStore.interestsAskedFlag;
  }

  static async markInterestsAsked(): Promise<void> {
    WpStore.interestsAskedFlag = true;
    if (WpStore.prefs === null) {
      return;
    }
    try {
      await WpStore.prefs.put('interestsAsked', true);
      await WpStore.prefs.flush();
    } catch (err) {
      hilog.error(0x0101, WP_STORE_TAG, 'markInterestsAsked failed');
    }
  }

  /** 已保存页「探索专为您挑选的条目」引导卡是否已被关掉 */
  static savedOnboarded(): boolean {
    return WpStore.savedOnboardedFlag;
  }

  static async markSavedOnboarded(): Promise<void> {
    WpStore.savedOnboardedFlag = true;
    if (WpStore.prefs === null) {
      return;
    }
    try {
      await WpStore.prefs.put('savedOnboarded', true);
      await WpStore.prefs.flush();
    } catch (err) {
      hilog.error(0x0101, WP_STORE_TAG, 'markSavedOnboarded failed');
    }
  }

  private static parseRecState(raw: string): WpRecState {
    try {
      if (raw.length === 0) {
        return { items: [], generatedAt: 0, isNew: false, expired: [] };
      }
      const st: WpRecState = JSON.parse(raw) as WpRecState;
      if (st.items === undefined) {
        st.items = [];
      }
      if (st.expired === undefined) {
        st.expired = [];
      }
      return st;
    } catch (err) {
      return { items: [], generatedAt: 0, isNew: false, expired: [] };
    }
  }

  private static parseRecOffsets(raw: string): WpRecOffset[] {
    try {
      const list: WpRecOffset[] = JSON.parse(raw) as WpRecOffset[];
      const out: WpRecOffset[] = [];
      for (let i = 0; i < list.length; i++) {
        if (list[i] !== null && list[i].title !== undefined && list[i].title.length > 0) {
          out.push({ title: list[i].title, offset: Math.max(0, list[i].offset ?? 0) });
        }
      }
      return out;
    } catch (err) {
      return [];
    }
  }

  private static parsePageSizes(raw: string): Map<string, number> {
    const map: Map<string, number> = new Map<string, number>();
    try {
      const list: WpPageSize[] = JSON.parse(raw) as WpPageSize[];
      for (let i = 0; i < list.length; i++) {
        if (list[i] !== null && list[i].k !== undefined) {
          map.set(list[i].k, list[i].v);
        }
      }
    } catch (err) {
    }
    return map;
  }

  private static async persistRec(): Promise<void> {
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('recState', JSON.stringify(WpStore.recStateValue));
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpRecRev', Date.now());
  }

  private static async putBool(key: string, value: boolean): Promise<void> {
    if (WpStore.prefs === null) {
      return;
    }
    await WpStore.prefs.put(key, value);
    await WpStore.prefs.flush();
  }

  /** Discover 推荐阅读列表是否开启 */
  static recEnabled(): boolean {
    return WpStore.recEnabledFlag;
  }

  static async setRecEnabled(enabled: boolean): Promise<void> {
    WpStore.recEnabledFlag = enabled;
    AppStorage.setOrCreate('wpRecRev', Date.now());
    if (enabled && WpStore.recStateValue.items.length === 0) {
      // 官方：重新打开时若还没有推荐页，重新走一次引导
      WpStore.recOnboardingShownFlag = false;
      await WpStore.putBool('recOnboardingShown', false);
    }
    if (!enabled && WpStore.recNotifyFlag) {
      await WpStore.setRecNotify(false);
    }
    await WpStore.putBool('recEnabled', enabled);
  }

  static recOnboardingShown(): boolean {
    return WpStore.recOnboardingShownFlag;
  }

  static async markRecOnboardingShown(): Promise<void> {
    WpStore.recOnboardingShownFlag = true;
    await WpStore.putBool('recOnboardingShown', true);
  }

  static recSource(): string {
    return WpStore.recSourceValue;
  }

  static async setRecSource(source: string): Promise<void> {
    const changed: boolean = source !== WpStore.recSourceValue;
    WpStore.recSourceValue = source;
    if (changed) {
      await WpStore.clearRecOffsets();
      await WpStore.markRecReset();
    }
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('recSource', source);
      await WpStore.prefs.flush();
    }
  }

  static recCount(): number {
    return WpStore.recCountValue;
  }

  static async setRecCount(count: number): Promise<void> {
    const c: number = Math.max(1, Math.min(20, Math.round(count)));
    if (c !== WpStore.recCountValue) {
      WpStore.recCountValue = c;
      await WpStore.markRecReset();
    }
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('recCount', c);
      await WpStore.prefs.flush();
    }
  }

  static recFrequency(): string {
    return WpStore.recFrequencyValue;
  }

  static async setRecFrequency(freq: string): Promise<void> {
    WpStore.recFrequencyValue = freq;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('recFrequency', freq);
      await WpStore.prefs.flush();
    }
  }

  static getRecState(): WpRecState {
    return WpStore.recStateValue;
  }

  static async setRecState(items: WpSavedEntry[], isNew: boolean, expired: WpSavedEntry[] = []): Promise<void> {
    WpStore.recStateValue = { items: items, generatedAt: Date.now(), isNew: isNew, expired: expired };
    await WpStore.persistRec();
  }

  static async markRecSeen(): Promise<void> {
    if (!WpStore.recStateValue.isNew) {
      return;
    }
    WpStore.recStateValue.isNew = false;
    await WpStore.persistRec();
  }

  /** 官方 Prefs.resetRecommendedReadingList：设置项变更后，退出设置时重算 */
  static recResetPending(): boolean {
    return WpStore.recResetFlag;
  }

  static async markRecReset(): Promise<void> {
    WpStore.recResetFlag = true;
    await WpStore.putBool('recReset', true);
    AppStorage.setOrCreate('wpRecRev', Date.now());
  }

  static async clearRecReset(): Promise<void> {
    WpStore.recResetFlag = false;
    await WpStore.putBool('recReset', false);
  }

  static recOffsets(): WpRecOffset[] {
    const out: WpRecOffset[] = [];
    for (let i = 0; i < WpStore.recOffsetsValue.length; i++) {
      const o: WpRecOffset = WpStore.recOffsetsValue[i];
      out.push({ title: o.title, offset: o.offset });
    }
    return out;
  }

  static async setRecOffsets(list: WpRecOffset[]): Promise<void> {
    WpStore.recOffsetsValue = list;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('recOffsets', JSON.stringify(list));
      await WpStore.prefs.flush();
    }
  }

  static async clearRecOffsets(): Promise<void> {
    await WpStore.setRecOffsets([]);
  }

  static recNotify(): boolean {
    return WpStore.recNotifyFlag;
  }

  static async setRecNotify(enabled: boolean): Promise<void> {
    WpStore.recNotifyFlag = enabled;
    await WpStore.putBool('recNotify', enabled);
  }

  static recNotifyId(): number {
    return WpStore.recNotifyIdValue;
  }

  static async setRecNotifyId(id: number): Promise<void> {
    WpStore.recNotifyIdValue = id;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('recNotifyId', id);
      await WpStore.prefs.flush();
    }
  }

  /** 按更新频率判断是否该重新生成（daily / weekly / monthly） */
  static recDue(now: number): boolean {
    const st: WpRecState = WpStore.recStateValue;
    if (!WpStore.recEnabledFlag || st.items.length === 0 || st.generatedAt <= 0) {
      return false;
    }
    let span: number = 7 * 86400000;
    if (WpStore.recFrequencyValue === 'daily') {
      span = 86400000;
    } else if (WpStore.recFrequencyValue === 'monthly') {
      span = 30 * 86400000;
    }
    return now - st.generatedAt >= span;
  }

  static forYouHiddenModules(): string[] {
    return WpStore.forYouHidden;
  }

  static async hideForYouModule(key: string): Promise<void> {
    if (key.length === 0 || WpStore.forYouHidden.indexOf(key) >= 0) {
      return;
    }
    WpStore.forYouHidden.push(key);
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('forYouHidden', WpStore.forYouHidden.join('\u0001'));
      await WpStore.prefs.flush();
    }
  }

  static pageSizeOf(lang: string, title: string): number {
    const v: number | undefined = WpStore.pageSizes.get(lang + '|' + title);
    return v === undefined ? 0 : v;
  }

  static async cachePageSizes(lang: string, pairs: WpPageSize[]): Promise<void> {
    if (pairs.length === 0) {
      return;
    }
    for (let i = 0; i < pairs.length; i++) {
      WpStore.pageSizes.set(lang + '|' + pairs[i].k, pairs[i].v);
    }
    if (WpStore.pageSizes.size > 600) {
      // 只留最近写入的 600 条
      const keys: string[] = Array.from(WpStore.pageSizes.keys());
      for (let i = 0; i < keys.length - 600; i++) {
        WpStore.pageSizes.delete(keys[i]);
      }
    }
    const out: WpPageSize[] = [];
    WpStore.pageSizes.forEach((v: number, k: string) => {
      out.push({ k: k, v: v } as WpPageSize);
    });
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('pageSizes', JSON.stringify(out));
      await WpStore.prefs.flush();
    }
  }

  static async blockSeed(title: string): Promise<void> {
    if (title.length === 0) {
      return;
    }
    const list: string[] = WpStore.blockedSeeds().slice();
    if (list.indexOf(title) >= 0) {
      return;
    }
    list.unshift(title);
    while (list.length > 40) {
      list.pop();
    }
    WpStore.blockedCache = list;
    if (WpStore.prefs !== null) {
      try {
        await WpStore.prefs.put(WP_BLOCKED_KEY, list.join('\u0001'));
        await WpStore.prefs.flush();
      } catch (err) {
        hilog.error(0x0101, WP_STORE_TAG, 'blockSeed persist failed');
      }
    }
  }

  /** 正向反馈「已读」：持久化到 readSeeds，推荐时据此跳过 */
  static readSeeds(): string[] {
    if (WpStore.prefs === null) {
      return WpStore.readCache;
    }
    const raw: string | undefined = WpStore.prefs.getSync(WP_READ_KEY, '') as string | undefined;
    if (raw === undefined || raw === null || raw.length === 0) {
      return WpStore.readCache;
    }
    const parts: string[] = raw.split('\u0001');
    WpStore.readCache = parts;
    return parts;
  }

  static async markReadSeed(title: string): Promise<void> {
    if (title.length === 0) {
      return;
    }
    const list: string[] = WpStore.readSeeds().slice();
    if (list.indexOf(title) >= 0) {
      return;
    }
    list.unshift(title);
    while (list.length > 60) {
      list.pop();
    }
    WpStore.readCache = list;
    if (WpStore.prefs !== null) {
      try {
        await WpStore.prefs.put(WP_READ_KEY, list.join('\u0001'));
        await WpStore.prefs.flush();
      } catch (err) {
        hilog.error(0x0101, WP_STORE_TAG, 'markReadSeed persist failed');
      }
    }
  }

  /** 从账号拉回的列表并进本地同名列表（没有就新建），返回新增条目数 */
  static mergeIntoSyncList(name: string, rows: WpSyncRow[]): number {
    const listName: string = name.trim().length > 0 ? name.trim() : '账号同步';
    let found: WpSavedList | null = null;
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      if (WpStore.savedLists[i].name === listName) {
        found = WpStore.savedLists[i];
        break;
      }
    }
    if (found === null) {
      const made: WpSavedList = {
        id: 'sync_' + Date.now().toString() + '_' + Math.floor(Math.random() * 100000).toString(),
        name: listName,
        createdAt: Date.now(),
        entries: []
      };
      WpStore.savedLists.push(made);
      found = made;
    }
    const list: WpSavedList = found as WpSavedList;
    let added: number = 0;
    for (const row of rows) {
      const title: string = row.title.trim();
      if (title.length === 0) {
        continue;
      }
      // 只在同一个列表内去重：账号里同一条可以同时属于多个列表，跨列表去重会把列表搞残
      let dup: boolean = false;
      for (const it of list.entries) {
        if (it.lang === row.lang && it.title === title) {
          dup = true;
          break;
        }
      }
      if (dup) {
        continue;
      }
      const entry: WpSavedEntry = {
        title: title,
        lang: row.lang,
        description: '',
        thumb: '',
        savedAt: Date.now(),
        offlinePath: ''
      };
      list.entries.push(entry);
      added = added + 1;
    }
    if (added > 0) {
      WpStore.persistLists();
    }
    return added;
  }

  /** 早期版本把账号的 default 列表按英文名拉了下来，统一并回「默认列表」，别在界面上留两个 */
  static foldListAliases(): void {
    let strayIdx: number = -1;
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      if (WpStore.savedLists[i].name === 'default') {
        strayIdx = i;
        break;
      }
    }
    if (strayIdx < 0) {
      return;
    }
    let dest: WpSavedList | null = null;
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      if (WpStore.savedLists[i].name === '默认列表') {
        dest = WpStore.savedLists[i];
        break;
      }
    }
    if (dest === null) {
      WpStore.savedLists[strayIdx].name = '默认列表';
      WpStore.persistLists();
      return;
    }
    const keep: WpSavedList = dest as WpSavedList;
    for (const e of WpStore.savedLists[strayIdx].entries) {
      let dup: boolean = false;
      for (const it of keep.entries) {
        if (it.lang === e.lang && it.title === e.title) {
          dup = true;
          break;
        }
      }
      if (!dup) {
        keep.entries.push(e);
      }
    }
    WpStore.savedLists.splice(strayIdx, 1);
    WpStore.persistLists();
  }

  static ensureDefaultList(): void {
    let found: boolean = false;
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      if (WpStore.savedLists[i].id === WP_DEFAULT_LIST_ID) {
        found = true;
        break;
      }
    }
    if (!found) {
      const list: WpSavedList = {
        id: WP_DEFAULT_LIST_ID,
        name: '默认列表',
        createdAt: Date.now(),
        entries: []
      };
      WpStore.savedLists.unshift(list);
    }
  }

  // ---------- 阅读列表 ----------

  static getLists(): WpSavedList[] {
    return WpStore.savedLists;
  }

  static getList(listId: string): WpSavedList | null {
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      if (WpStore.savedLists[i].id === listId) {
        return WpStore.savedLists[i];
      }
    }
    return null;
  }

  /** 导出为官方 Android readingListsV1 JSON；listIds 为空时导出全部列表 */
  static exportListsJson(listIds: string[]): string {
    const lists: WpExportList[] = [];
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      const list: WpSavedList = WpStore.savedLists[i];
      if (listIds.length > 0 && listIds.indexOf(list.id) < 0) {
        continue;
      }
      const pages: WpExportPage[] = [];
      for (let j = 0; j < list.entries.length; j++) {
        const e: WpSavedEntry = list.entries[j];
        if (e.title.length === 0) {
          continue;
        }
        pages.push({ title: e.title, lang: e.lang, ns: 0 });
      }
      lists.push({ name: list.name, description: '', pages: pages });
    }
    const out: WpExportContents = { readingListsV1: lists };
    return JSON.stringify(out);
  }

  /**
   * 导入官方 Android readingListsV1 JSON（兼容 WikiX 导出）。
   * 同名列表合并去重，不存在的列表新建；条目只保留 lang/title，正文按需联网读取。
   */
  static async importListsJson(raw: string): Promise<WpListImportResult> {
    const result: WpListImportResult = new WpListImportResult();
    const text: string = raw.trim();
    if (text.length === 0) {
      result.error = '文件是空的';
      return result;
    }
    let env: Record<string, Object>;
    try {
      env = JSON.parse(text) as Record<string, Object>;
    } catch (err) {
      result.error = '不是有效的 JSON 文件';
      return result;
    }
    const box: Object | undefined = env['readingListsV1'] !== undefined ? env['readingListsV1'] : env['lists'];
    if (box === undefined || box === null || !Array.isArray(box)) {
      result.error = '没有找到 readingListsV1 阅读列表数据';
      return result;
    }
    const arr: Object[] = box as Object[];
    WpStore.foldListAliases();
    let changed: boolean = false;
    for (let i = 0; i < arr.length; i++) {
      const one: Record<string, Object> = arr[i] as Record<string, Object>;
      const nameObj: Object | undefined = one['name'];
      let name: string = nameObj !== undefined && nameObj !== null ? nameObj as string : '';
      name = name.trim();
      if (name.length === 0) {
        name = '导入列表 ' + (i + 1).toString();
      }
      let target: WpSavedList | null = null;
      for (let k = 0; k < WpStore.savedLists.length; k++) {
        if (WpStore.savedLists[k].name === name) {
          target = WpStore.savedLists[k];
          break;
        }
      }
      if (target === null) {
        target = {
          id: 'list_' + Date.now().toString() + '_' + Math.floor(Math.random() * 100000).toString() + '_' + i.toString(),
          name: name,
          createdAt: Date.now(),
          entries: []
        };
        WpStore.savedLists.push(target);
        result.lists = result.lists + 1;
        changed = true;
      }
      const pagesObj: Object | undefined = one['pages'];
      if (pagesObj === undefined || pagesObj === null || !Array.isArray(pagesObj)) {
        continue;
      }
      const pages: Object[] = pagesObj as Object[];
      for (let p = 0; p < pages.length; p++) {
        const pg: Record<string, Object> = pages[p] as Record<string, Object>;
        const tObj: Object | undefined = pg['title'];
        const lObj: Object | undefined = pg['lang'];
        let title: string = tObj !== undefined && tObj !== null ? tObj as string : '';
        title = title.trim();
        let lang: string = lObj !== undefined && lObj !== null ? lObj as string : 'zh';
        lang = lang.trim().length > 0 ? lang.trim() : 'zh';
        if (title.length === 0) {
          continue;
        }
        let dup: boolean = false;
        for (let q = 0; q < target.entries.length; q++) {
          if (target.entries[q].title === title && target.entries[q].lang === lang) {
            dup = true;
            break;
          }
        }
        if (dup) {
          continue;
        }
        target.entries.push({
          title: title,
          lang: lang,
          description: '',
          thumb: '',
          savedAt: Date.now(),
          offlinePath: WpStore.offlinePathOf(lang, title)
        });
        result.entries = result.entries + 1;
        changed = true;
      }
    }
    if (changed) {
      await WpStore.persistLists();
    }
    return result;
  }

  static totalSaved(): number {
    const keys: string[] = [];
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      const entries: WpSavedEntry[] = WpStore.savedLists[i].entries;
      for (let j = 0; j < entries.length; j++) {
        const k: string = entries[j].lang + '|' + entries[j].title;
        if (keys.indexOf(k) < 0) {
          keys.push(k);
        }
      }
    }
    return keys.length;
  }

  static isSaved(lang: string, title: string): boolean {
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      const entries: WpSavedEntry[] = WpStore.savedLists[i].entries;
      for (let j = 0; j < entries.length; j++) {
        if (entries[j].title === title && entries[j].lang === lang) {
          return true;
        }
      }
    }
    return false;
  }

  static async createList(name: string): Promise<void> {
    await WpStore.createListWithEntries(name, []);
  }

  /** 新建阅读列表并直接写入条目（Discover 的「保存到阅读列表」预览对话框用） */
  static async createListWithEntries(name: string, entries: WpSavedEntry[]): Promise<WpSavedList> {
    const list: WpSavedList = {
      id: 'list_' + Date.now().toString() + '_' + Math.floor(Math.random() * 100000).toString(),
      name: name,
      createdAt: Date.now(),
      entries: []
    };
    for (let i = 0; i < entries.length; i++) {
      const e: WpSavedEntry = entries[i];
      list.entries.push({
        lang: e.lang,
        title: e.title,
        description: e.description,
        thumb: e.thumb,
        savedAt: Date.now(),
        offlinePath: ''
      });
    }
    WpStore.savedLists.push(list);
    await WpStore.persistLists();
    return list;
  }

  static async deleteList(listId: string): Promise<void> {
    if (listId === WP_DEFAULT_LIST_ID) {
      return;
    }
    const kept: WpSavedList[] = [];
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      if (WpStore.savedLists[i].id !== listId) {
        kept.push(WpStore.savedLists[i]);
      }
    }
    WpStore.savedLists = kept;
    await WpStore.persistLists();
  }

  static async saveToDefault(lang: string, title: string, description: string, thumb: string): Promise<void> {
    if (WpStore.isSaved(lang, title)) {
      return;
    }
    await WpStore.saveToList(WP_DEFAULT_LIST_ID, lang, title, description, thumb);
  }

  /** 重命名列表（默认列表可改名，不可删除） */
  static async renameList(listId: string, name: string): Promise<void> {
    const list: WpSavedList | null = WpStore.getList(listId);
    if (list === null || name.trim().length === 0) {
      return;
    }
    list.name = name.trim();
    await WpStore.persistLists();
  }

  /** 加入指定列表；同一条目可同时属于多个列表 */
  static async saveToList(listId: string, lang: string, title: string,
    description: string, thumb: string): Promise<void> {
    const target: WpSavedList | null = WpStore.getList(listId);
    if (target === null) {
      return;
    }
    for (let i = 0; i < target.entries.length; i++) {
      if (target.entries[i].title === title && target.entries[i].lang === lang) {
        return;
      }
    }
    let offlinePath: string = WpStore.offlinePathOf(lang, title);
    if (offlinePath.length === 0) {
      for (let i = 0; i < WpStore.savedLists.length && offlinePath.length === 0; i++) {
        const entries: WpSavedEntry[] = WpStore.savedLists[i].entries;
        for (let j = 0; j < entries.length; j++) {
          if (entries[j].title === title && entries[j].lang === lang && entries[j].offlinePath.length > 0) {
            offlinePath = entries[j].offlinePath;
            break;
          }
        }
      }
    }
    const entry: WpSavedEntry = {
      title: title,
      lang: lang,
      description: description,
      thumb: thumb,
      savedAt: Date.now(),
      offlinePath: offlinePath
    };
    target.entries.unshift(entry);
    await WpStore.persistLists();
  }

  /** 条目所在的全部列表 id（未保存返回空数组） */
  static listIdsOf(lang: string, title: string): string[] {
    const ids: string[] = [];
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      const entries: WpSavedEntry[] = WpStore.savedLists[i].entries;
      for (let j = 0; j < entries.length; j++) {
        if (entries[j].title === title && entries[j].lang === lang) {
          ids.push(WpStore.savedLists[i].id);
          break;
        }
      }
    }
    return ids;
  }

  /** 条目当前所在列表 id（未保存返回空串） */
  static listIdOf(lang: string, title: string): string {
    const ids: string[] = WpStore.listIdsOf(lang, title);
    return ids.length > 0 ? ids[0] : '';
  }

  static isInList(listId: string, lang: string, title: string): boolean {
    const list: WpSavedList | null = WpStore.getList(listId);
    if (list === null) {
      return false;
    }
    for (let i = 0; i < list.entries.length; i++) {
      if (list.entries[i].title === title && list.entries[i].lang === lang) {
        return true;
      }
    }
    return false;
  }

  static async removeFromList(listId: string, lang: string, title: string): Promise<void> {
    const list: WpSavedList | null = WpStore.getList(listId);
    if (list === null) {
      return;
    }
    const kept: WpSavedEntry[] = [];
    for (let i = 0; i < list.entries.length; i++) {
      const e: WpSavedEntry = list.entries[i];
      if (!(e.title === title && e.lang === lang)) {
        kept.push(e);
      }
    }
    list.entries = kept;
    await WpStore.persistLists();
  }

  static async removeEntry(lang: string, title: string): Promise<void> {
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      const list: WpSavedList = WpStore.savedLists[i];
      const kept: WpSavedEntry[] = [];
      for (let j = 0; j < list.entries.length; j++) {
        if (!(list.entries[j].title === title && list.entries[j].lang === lang)) {
          kept.push(list.entries[j]);
        }
      }
      list.entries = kept;
    }
    await WpStore.persistLists();
  }

  static markOffline(lang: string, title: string, path: string): void {
    // 记进独立索引：没收藏的条目也要能离线回放
    let hit: boolean = false;
    for (const it of WpStore.offlineItems) {
      if (it.lang === lang && it.title === title) {
        it.path = path;
        hit = true;
      }
    }
    if (!hit) {
      WpStore.offlineItems.unshift({ lang: lang, title: title, path: path });
    }
    WpStore.persistOffline();
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      const entries: WpSavedEntry[] = WpStore.savedLists[i].entries;
      for (let j = 0; j < entries.length; j++) {
        if (entries[j].title === title && entries[j].lang === lang) {
          entries[j].offlinePath = path;
        }
      }
    }
    WpStore.persistLists();
  }

  // ---------- 浏览历史 ----------

  static getHistory(): WpHistoryEntry[] {
    return WpStore.historyEntries;
  }

  static async addHistory(lang: string, title: string, description: string, thumb: string): Promise<void> {
    let prevChars: number = 0;
    let prevSeconds: number = 0;
    const kept: WpHistoryEntry[] = [];
    for (let i = 0; i < WpStore.historyEntries.length; i++) {
      const item: WpHistoryEntry = WpStore.historyEntries[i];
      if (!(item.title === title && item.lang === lang)) {
        kept.push(item);
      } else {
        prevChars = item.chars !== undefined ? item.chars : 0;
        prevSeconds = item.seconds !== undefined ? item.seconds : 0;
      }
    }
    kept.unshift({
      title: title,
      lang: lang,
      description: description,
      thumb: thumb,
      viewedAt: Date.now(),
      chars: prevChars,
      seconds: prevSeconds
    });
    WpStore.historyEntries = kept.length > 300 ? kept.slice(0, 300) : kept;
    await WpStore.persistHistory();
  }

  /**
   * 结算一次阅读：把停留时长与正文字数记到对应历史条目上。
   * 同一条目反复阅读是累加的（阅读洞察要看总量，不是最后一次）。
   */
  static async addReadTime(lang: string, title: string, seconds: number, chars: number): Promise<void> {
    if (title.length === 0 || (seconds <= 0 && chars <= 0)) {
      return;
    }
    // 1) 写事件日志（按天统计用）
    const entry: WpReadLogEntry = {
      title: title,
      lang: lang,
      ts: Date.now(),
      seconds: seconds > 0 ? seconds : 0,
      chars: chars
    };
    const logs: WpReadLogEntry[] = [entry];
    for (const it of WpStore.readLog) {
      logs.push(it);
    }
    WpStore.readLog = logs.length > 500 ? logs.slice(0, 500) : logs;
    await WpStore.persistReadLog();
    // 2) 累计到历史条目上（历史页要显示"读过多久"）
    let hit: boolean = false;
    for (let i = 0; i < WpStore.historyEntries.length; i++) {
      const e: WpHistoryEntry = WpStore.historyEntries[i];
      if (e.lang === lang && e.title === title) {
        const s0: number = e.seconds !== undefined ? e.seconds : 0;
        const c0: number = e.chars !== undefined ? e.chars : 0;
        e.seconds = s0 + (seconds > 0 ? seconds : 0);
        e.chars = c0 > 0 ? c0 : chars;
        hit = true;
        break;
      }
    }
    if (!hit) {
      return;
    }
    await WpStore.persistHistory();
  }

  static getReadLog(): WpReadLogEntry[] {
    return WpStore.readLog;
  }

  static async clearReadLog(): Promise<void> {
    WpStore.readLog = [];
    await WpStore.persistReadLog();
  }

  static async clearHistory(): Promise<void> {
    WpStore.historyEntries = [];
    await WpStore.persistHistory();
  }

  /** 删除单条历史（按标题 + 语言 + 浏览时间定位，避免误删同名条目） */
  static async removeHistory(lang: string, title: string, viewedAt: number): Promise<void> {
    const kept: WpHistoryEntry[] = [];
    for (let i = 0; i < WpStore.historyEntries.length; i++) {
      const e: WpHistoryEntry = WpStore.historyEntries[i];
      if (!(e.lang === lang && e.title === title && e.viewedAt === viewedAt)) {
        kept.push(e);
      }
    }
    WpStore.historyEntries = kept;
    await WpStore.persistHistory();
  }

  static getRecentQueries(): string[] {
    return WpStore.recentQueries;
  }

  static async addQuery(query: string): Promise<void> {
    if (query.trim().length === 0) {
      return;
    }
    const kept: string[] = [query];
    for (let i = 0; i < WpStore.recentQueries.length; i++) {
      if (WpStore.recentQueries[i] !== query && kept.length < 10) {
        kept.push(WpStore.recentQueries[i]);
      }
    }
    WpStore.recentQueries = kept;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('queries', JSON.stringify(kept));
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpQueryRev', Date.now());
  }

  static async clearQueries(): Promise<void> {
    WpStore.recentQueries = [];
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('queries', '[]');
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpQueryRev', Date.now());
  }

  // ---------- 设置 ----------

  static async setLang(lang: string): Promise<void> {
    WpStore.lang = lang;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('lang', lang);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpLang', lang);
  }

  static applyTheme(mode: string): void {
    WpStore.theme = mode;
    // 纯黑（OLED）主题：强制深色语义，同时开一个开关让页面底色压到 #000000
    AppStorage.setOrCreate('wpBlack', mode === 'black');
    if (WpStore.ctx === null) {
      return;
    }
    let colorMode: ConfigurationConstant.ColorMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    if (mode === 'light') {
      colorMode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    } else if (mode === 'dark' || mode === 'black') {
      colorMode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
    try {
      WpStore.ctx.getApplicationContext().setColorMode(colorMode);
    } catch (err) {
      hilog.error(0x0101, WP_STORE_TAG, 'setColorMode failed');
    }
  }

  static async setTheme(mode: string): Promise<void> {
    WpStore.applyTheme(mode);
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('theme', mode);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpTheme', mode);
  }

  static async setReaderTheme(mode: string): Promise<void> {
    WpStore.readerTheme = mode;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('readerTheme', mode);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpReaderTheme', mode);
  }

  /** 标记首启引导已完成（只在本地记录，可随清除数据重置） */
  static async markOnboarded(): Promise<void> {
    WpStore.onboarded = true;
    AppStorage.setOrCreate('wpOnboarded', true);
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('onboarded', true);
      await WpStore.prefs.flush();
    }
  }

  static async setVariant(variant: string): Promise<void> {    WpStore.variant = variant;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('variant', variant);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpVariant', variant);
  }

  static async setFontScale(scale: number): Promise<void> {    WpStore.fontScale = scale;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('fontScale', scale);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpFontScale', scale);
  }

  static async setShowImages(show: boolean): Promise<void> {
    WpStore.showImages = show;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('showImages', show);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpShowImages', show);
    WpStore.refreshImages();
  }

  /** 图片调暗：夜间阅读时给正文配图压一层黑，与官方 App 的 Dim images 同义 */
  static async setImageDim(on: boolean): Promise<void> {
    WpStore.imageDim = on;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('imageDim', on);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpImageDim', on);
  }

  /** 源码编辑器等宽字体 */
  static async setEditorMono(on: boolean): Promise<void> {
    WpStore.editorMono = on;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('editorMono', on);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpEditorMono', on);
  }

  /** 优先使用离线内容 */
  static async setPreferOffline(on: boolean): Promise<void> {
    WpStore.preferOffline = on;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('preferOffline', on);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpPreferOffline', on);
  }

  /** 探索页分区顺序（csv）：用户在设置里调序后，首页按这个顺序排 */
  static async setExploreOrder(order: string): Promise<void> {
    WpStore.exploreOrder = order;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('exploreOrder', order);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpExploreOrder', order);
  }

  /** 探索页隐藏分区（csv）：关掉的分区不再出现在首页 */
  static async setExploreHidden(hidden: string): Promise<void> {
    WpStore.exploreHidden = hidden;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('exploreHidden', hidden);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpExploreHidden', hidden);
  }

  /** 动效预置切换：立即生效，所有页面下一次动画就换手感 */
  static async setMotionPreset(preset: string): Promise<void> {
    WpStore.motionPreset = preset;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('motionPreset', preset);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpMotionPreset', preset);
  }

  static async setHaptic(level: string): Promise<void> {
    WpStore.haptic = level;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('haptic', level);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpHaptic', level);
  }

  static async setMaterial(level: string): Promise<void> {
    WpStore.material = level;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('material', level);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpMaterial', level);
  }

  /** 分面材质：surface = header / bar / sheet / dialog，level = auto / thin / standard / thick */
  static async setSurfaceMaterial(surface: string, level: string): Promise<void> {    let key: string = 'matHeader';
    let storage: string = 'wpMatHeader';
    if (surface === 'bar') {
      WpStore.matBar = level;
      key = 'matBar';
      storage = 'wpMatBar';
    } else if (surface === 'sheet') {
      WpStore.matSheet = level;
      key = 'matSheet';
      storage = 'wpMatSheet';
    } else if (surface === 'dialog') {
      WpStore.matDialog = level;
      key = 'matDialog';
      storage = 'wpMatDialog';
    } else {
      WpStore.matHeader = level;
    }
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put(key, level);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate(storage, level);
  }

  /** 沉浸光感强度：写偏好并立刻刷新所有材质面（标题栏/底栏下一次重绘就换强度） */
  static async setGlassStrength(strength: number): Promise<void> {
    const v: number = Math.max(0, Math.min(100, Math.round(strength)));
    WpStore.glassStrength = v;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('glassStrength', v);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpGlassStrength', v);
    AppStorage.setOrCreate('wpMatRev', Date.now());
  }

  /** 智能反色：只写状态，材质面下一次重绘时按「薄档 + 强度」重新算 colorInvert */
  static async setSmartInvert(on: boolean): Promise<void> {
    WpStore.smartInvert = on;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('smartInvert', on);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpSmartInvert', on);
    AppStorage.setOrCreate('wpMatRev', Date.now());
  }

  static async setHandOn(on: boolean): Promise<void> {    WpStore.handOn = on;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('handOn', on);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpHandOn', on);
  }

  /** 底部导航栏样式：glass 液态玻璃透镜气泡 / light 原始悬浮栏（系统点光源跟手） */
  static async setBarStyle(style: string): Promise<void> {
    const v: string = style === 'light' ? 'light' : 'glass';
    WpStore.barStyle = v;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('barStyle', v);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpBarStyle', v);
  }

  /** 仅 Wi‑Fi 加载图片：只改「图片能不能出」，不动用户自己的图片总开关 */
  static async setWifiOnlyImages(on: boolean): Promise<void> {
    WpStore.wifiOnlyImages = on;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('wifiOnlyImages', on);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpWifiOnly', on);
    WpStore.refreshImages();
  }

  /** 结算图片的实际可用状态：总开关 ∧ （未开仅 Wi‑Fi ∨ 当前在不计流量网络） */
  static imagesAllowed(): boolean {
    if (!WpStore.showImages) {
      return false;
    }
    if (!WpStore.wifiOnlyImages) {
      return true;
    }
    return WpNet.unmetered();
  }

  /** 把结算结果写进 AppStorage，正文与 HTML 构建只认 wpImagesOn */
  static refreshImages(): void {
    AppStorage.setOrCreate('wpImagesOn', WpStore.imagesAllowed());
  }

  /** 应用级代理：写入偏好并立刻对当前进程生效 */
  static async setProxy(enable: boolean, host: string, port: number): Promise<boolean> {
    const h: string = host.trim().length > 0 ? host.trim() : '127.0.0.1';
    const p: number = port > 0 ? port : 7897;
    WpStore.proxyEnable = enable;
    WpStore.proxyHost = h;
    WpStore.proxyPort = p;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('proxyEnable', enable);
      await WpStore.prefs.put('proxyHost', h);
      await WpStore.prefs.put('proxyPort', p);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpProxyEnable', enable);
    AppStorage.setOrCreate('wpProxyHost', h);
    AppStorage.setOrCreate('wpProxyPort', p);
    return await WpProxy.apply(enable, h, p);
  }

  static async setApiBase(base: string): Promise<void> {    let normalized: string = base.trim();
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    WpStore.apiBase = normalized;
    if (WpStore.prefs !== null) {
      await WpStore.prefs.put('apiBase', normalized);
      await WpStore.prefs.flush();
    }
    AppStorage.setOrCreate('wpApiBase', normalized);
  }

  // ---------- 离线正文 ----------

  static offlineDir(): string {
    if (WpStore.ctx === null) {
      return '';
    }
    const dir: string = WpStore.ctx.filesDir + '/offline';
    try {
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir);
      }
    } catch (err) {
      hilog.error(0x0101, WP_STORE_TAG, 'mkdir offline failed');
    }
    return dir;
  }

  static cacheDir(): string {
    if (WpStore.ctx === null) {
      return '';
    }
    return WpStore.ctx.cacheDir;
  }

  static safeFileName(lang: string, title: string): string {
    let hash: number = 0;
    for (let i = 0; i < title.length; i++) {
      hash = (hash * 31 + title.charCodeAt(i)) % 1000000007;
    }
    return lang + '_' + hash.toString() + '.html';
  }

  static writeHtml(dir: string, name: string, html: string): string {
    if (dir.length === 0) {
      return '';
    }
    const path: string = dir + '/' + name;
    try {
      const file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, html);
      fs.closeSync(file);
      return path;
    } catch (err) {
      hilog.error(0x0101, WP_STORE_TAG, 'write html failed %{public}s', JSON.stringify(err));
      return '';
    }
  }

  static readHtml(path: string): string {
    try {
      if (path.length === 0 || !fs.accessSync(path)) {
        return '';
      }
      return fs.readTextSync(path);
    } catch (err) {
      return '';
    }
  }

  static async clearOffline(): Promise<void> {
    const dir: string = WpStore.offlineDir();
    try {
      if (dir.length > 0 && fs.accessSync(dir)) {
        fs.rmdirSync(dir);
      }
    } catch (err) {
      hilog.error(0x0101, WP_STORE_TAG, 'clear offline failed');
    }
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      const entries: WpSavedEntry[] = WpStore.savedLists[i].entries;
      for (let j = 0; j < entries.length; j++) {
        entries[j].offlinePath = '';
      }
    }
    WpStore.offlineItems = [];
    await WpStore.persistOffline();
    await WpStore.persistLists();
  }

  /** 已离线条目的本地文件路径（空串表示没有） */
  static offlinePathOf(lang: string, title: string): string {
    for (const it of WpStore.offlineItems) {
      if (it.lang === lang && it.title === title && WpStore.readHtml(it.path).length > 0) {
        return it.path;
      }
    }
    return '';
  }

  /** 删除单篇离线正文（文件 + 索引 + 阅读列表里的挂载） */
  static async removeOffline(lang: string, title: string): Promise<void> {
    const kept: WpOfflineItem[] = [];
    for (const it of WpStore.offlineItems) {
      if (it.lang === lang && it.title === title) {
        try {
          if (fs.accessSync(it.path)) {
            fs.unlinkSync(it.path);
          }
        } catch (err) {
          hilog.error(0x0101, WP_STORE_TAG, 'unlink offline failed');
        }
      } else {
        kept.push(it);
      }
    }
    WpStore.offlineItems = kept;
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      const entries: WpSavedEntry[] = WpStore.savedLists[i].entries;
      for (let j = 0; j < entries.length; j++) {
        if (entries[j].lang === lang && entries[j].title === title) {
          entries[j].offlinePath = '';
        }
      }
    }
    await WpStore.persistOffline();
    await WpStore.persistLists();
  }

  /** 离线正文总条数：索引与实际挂载到阅读列表的都算，同一篇只计一次 */
  static offlineCount(): number {
    const seen: string[] = [];
    let count: number = 0;
    for (const it of WpStore.offlineItems) {
      const key: string = it.lang + '|' + it.title;
      if (seen.indexOf(key) < 0) {
        seen.push(key);
        count++;
      }
    }
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      const entries: WpSavedEntry[] = WpStore.savedLists[i].entries;
      for (let j = 0; j < entries.length; j++) {
        if (entries[j].offlinePath.length > 0) {
          const key: string = entries[j].lang + '|' + entries[j].title;
          if (seen.indexOf(key) < 0) {
            seen.push(key);
            count++;
          }
        }
      }
    }
    return count;
  }

  // ---------- 语言目录 ----------

  static languages(): WpLanguage[] {
    return [
      new WpLanguage('zh', '中文', 'Chinese'),
      new WpLanguage('en', 'English', 'English'),
      new WpLanguage('ja', '日本語', 'Japanese'),
      new WpLanguage('ko', '한국어', 'Korean'),
      new WpLanguage('fr', 'Français', 'French'),
      new WpLanguage('de', 'Deutsch', 'German'),
      new WpLanguage('es', 'Español', 'Spanish'),
      new WpLanguage('ru', 'Русский', 'Russian'),
      new WpLanguage('pt', 'Português', 'Portuguese'),
      new WpLanguage('it', 'Italiano', 'Italian'),
      new WpLanguage('ar', 'العربية', 'Arabic'),
      new WpLanguage('fa', 'فارسی', 'Persian'),
      new WpLanguage('pl', 'Polski', 'Polish'),
      new WpLanguage('nl', 'Nederlands', 'Dutch'),
      new WpLanguage('id', 'Bahasa Indonesia', 'Indonesian'),
      new WpLanguage('tr', 'Türkçe', 'Turkish'),
      new WpLanguage('vi', 'Tiếng Việt', 'Vietnamese'),
      new WpLanguage('th', 'ไทย', 'Thai'),
      new WpLanguage('uk', 'Українська', 'Ukrainian'),
      new WpLanguage('he', 'עברית', 'Hebrew'),
      new WpLanguage('sv', 'Svenska', 'Swedish'),
      new WpLanguage('cs', 'Čeština', 'Czech'),
      new WpLanguage('hu', 'Magyar', 'Hungarian'),
      new WpLanguage('fi', 'Suomi', 'Finnish'),
      new WpLanguage('da', 'Dansk', 'Danish'),
      new WpLanguage('no', 'Norsk Bokmål', 'Norwegian'),
      new WpLanguage('ro', 'Română', 'Romanian'),
      new WpLanguage('el', 'Ελληνικά', 'Greek'),
      new WpLanguage('hi', 'हिन्दी', 'Hindi'),
      new WpLanguage('bn', 'বাংলা', 'Bengali'),
      new WpLanguage('ms', 'Bahasa Melayu', 'Malay'),
      new WpLanguage('ta', 'தமிழ்', 'Tamil'),
      new WpLanguage('sw', 'Kiswahili', 'Swahili'),
      new WpLanguage('sr', 'Српски', 'Serbian'),
      new WpLanguage('hr', 'Hrvatski', 'Croatian'),
      new WpLanguage('bg', 'Български', 'Bulgarian'),
      new WpLanguage('sk', 'Slovenčina', 'Slovak'),
      new WpLanguage('ca', 'Català', 'Catalan'),
      new WpLanguage('et', 'Eesti', 'Estonian'),
      new WpLanguage('lt', 'Lietuvių', 'Lithuanian'),
      new WpLanguage('lv', 'Latviešu', 'Latvian'),
      new WpLanguage('sl', 'Slovenščina', 'Slovenian'),
      new WpLanguage('ka', 'ქართული', 'Georgian'),
      new WpLanguage('hy', 'Հայերեն', 'Armenian'),
      new WpLanguage('az', 'Azərbaycanca', 'Azerbaijani'),
      new WpLanguage('kk', 'Қазақша', 'Kazakh'),
      new WpLanguage('uz', 'Oʻzbekcha', 'Uzbek'),
      new WpLanguage('ur', 'اردو', 'Urdu'),
      new WpLanguage('ne', 'नेपाली', 'Nepali'),
      new WpLanguage('si', 'සිංහල', 'Sinhala'),
      new WpLanguage('km', 'ខ្មែរ', 'Khmer'),
      new WpLanguage('lo', 'ລາວ', 'Lao'),
      new WpLanguage('my', 'မြန်မာ', 'Burmese'),
      new WpLanguage('am', 'አማርኛ', 'Amharic'),
      new WpLanguage('af', 'Afrikaans', 'Afrikaans'),
      new WpLanguage('sq', 'Shqip', 'Albanian'),
      new WpLanguage('mk', 'Македонски', 'Macedonian'),
      new WpLanguage('be', 'Беларуская', 'Belarusian'),
      new WpLanguage('eo', 'Esperanto', 'Esperanto'),
      new WpLanguage('eu', 'Euskara', 'Basque'),
      new WpLanguage('gl', 'Galego', 'Galician'),
      new WpLanguage('cy', 'Cymraeg', 'Welsh'),
      new WpLanguage('ga', 'Gaeilge', 'Irish'),
      new WpLanguage('is', 'Íslenska', 'Icelandic')
    ];
  }

  static langName(code: string): string {
    const list: WpLanguage[] = WpStore.languages();
    for (let i = 0; i < list.length; i++) {
      if (list[i].code === code) {
        return list[i].autonym;
      }
    }
    return code;
  }

  /** 界面上的语言标签：中文标出简体/繁體，其余语言用本地名 */
  static langLabel(code: string): string {
    if (code === 'zh') {
      return WpStore.variant === 'zh-tw' ? '中文 · 繁體' : '中文 · 简体';
    }
    return WpStore.langName(code);
  }
}

/** 离线正文索引项：与阅读列表解耦，未收藏的条目也能离线回放 */
export class WpOfflineItem {
  lang: string = 'zh';
  title: string = '';
  path: string = '';
}
