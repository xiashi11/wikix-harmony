import { preferences } from '@kit.ArkData';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WpHistoryEntry, WpLanguage, WpSavedEntry, WpSavedList } from './WpModels';

const WP_STORE_TAG: string = 'WpStore';
const WP_STORE_NAME: string = 'wikipedia_store';
const WP_DEFAULT_LIST_ID: string = 'default';

/** 维基百科本地状态：语言 / 外观 / 阅读列表 / 历史 / 离线正文 */
export class WpStore {
  private static prefs: preferences.Preferences | null = null;
  private static ctx: common.Context | null = null;
  private static savedLists: WpSavedList[] = [];
  private static historyEntries: WpHistoryEntry[] = [];
  private static recentQueries: string[] = [];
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
  static dark: boolean = false;
  static apiBase: string = '';
  /** 是否已完成首启引导 */
  static onboarded: boolean = false;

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
      WpStore.apiBase = await WpStore.readString('apiBase', '');
      WpStore.onboarded = await WpStore.readBoolean('onboarded', false);
      const listsRaw: string = await WpStore.readString('savedLists', '[]');
      const historyRaw: string = await WpStore.readString('history', '[]');
      const queryRaw: string = await WpStore.readString('queries', '[]');
      WpStore.savedLists = WpStore.parseLists(listsRaw);
      WpStore.historyEntries = WpStore.parseHistory(historyRaw);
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

  private static parseLists(raw: string): WpSavedList[] {
    try {
      const list: WpSavedList[] = JSON.parse(raw) as WpSavedList[];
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

  static totalSaved(): number {
    let total: number = 0;
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      total += WpStore.savedLists[i].entries.length;
    }
    return total;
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
    const list: WpSavedList = {
      id: 'list_' + Date.now().toString(),
      name: name,
      createdAt: Date.now(),
      entries: []
    };
    WpStore.savedLists.push(list);
    await WpStore.persistLists();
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

  /** 归档到指定列表：先从其他列表移除，再放到目标列表首位 */
  static async saveToList(listId: string, lang: string, title: string,
    description: string, thumb: string): Promise<void> {
    const target: WpSavedList | null = WpStore.getList(listId);
    if (target === null) {
      return;
    }
    let offlinePath: string = '';
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      const entries: WpSavedEntry[] = WpStore.savedLists[i].entries;
      const kept: WpSavedEntry[] = [];
      for (let j = 0; j < entries.length; j++) {
        if (entries[j].title === title && entries[j].lang === lang) {
          offlinePath = entries[j].offlinePath;
        } else {
          kept.push(entries[j]);
        }
      }
      WpStore.savedLists[i].entries = kept;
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

  /** 条目当前所在列表 id（未保存返回空串） */
  static listIdOf(lang: string, title: string): string {
    for (let i = 0; i < WpStore.savedLists.length; i++) {
      const entries: WpSavedEntry[] = WpStore.savedLists[i].entries;
      for (let j = 0; j < entries.length; j++) {
        if (entries[j].title === title && entries[j].lang === lang) {
          return WpStore.savedLists[i].id;
        }
      }
    }
    return '';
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
    const kept: WpHistoryEntry[] = [];
    for (let i = 0; i < WpStore.historyEntries.length; i++) {
      const item: WpHistoryEntry = WpStore.historyEntries[i];
      if (!(item.title === title && item.lang === lang)) {
        kept.push(item);
      }
    }
    kept.unshift({
      title: title,
      lang: lang,
      description: description,
      thumb: thumb,
      viewedAt: Date.now()
    });
    WpStore.historyEntries = kept.length > 300 ? kept.slice(0, 300) : kept;
    await WpStore.persistHistory();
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
    if (WpStore.ctx === null) {
      return;
    }
    let colorMode: ConfigurationConstant.ColorMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    if (mode === 'light') {
      colorMode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    } else if (mode === 'dark') {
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

  static async setApiBase(base: string): Promise<void> {
    let normalized: string = base.trim();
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
}

/** 离线正文索引项：与阅读列表解耦，未收藏的条目也能离线回放 */
export class WpOfflineItem {
  lang: string = 'zh';
  title: string = '';
  path: string = '';
}
