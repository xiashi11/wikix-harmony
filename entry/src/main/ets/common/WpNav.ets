import { WpArticleParam } from '../model/WpModels';
import { WpStore } from '../model/WpStore';

export class WpImageParam {
  url: string;
  caption: string;
  /** 与来源缩略图共享的 geometryTransition id，用于一镜到底放大；空串表示不做 */
  transitionId: string;
  /** 同组图片：条目里的所有配图，查看页里可以左右翻 */
  urls: string[];
  /** 当前图片在 urls 里的下标 */
  index: number;
  /** 与 urls 一一对应的图注，翻页时换文案 */
  captions: string[];

  constructor(url: string, caption: string, transitionId: string = '', urls: string[] = [],
    index: number = 0, captions: string[] = []) {
    this.url = url;
    this.caption = caption;
    this.transitionId = transitionId;
    this.urls = urls.length > 0 ? urls : [url];
    this.index = index >= 0 && index < this.urls.length ? index : 0;
    this.captions = captions;
  }
}

export class WpListParam {
  listId: string;

  constructor(listId: string) {
    this.listId = listId;
  }
}

/** 讨论页 / 编辑页的入参：都是「某语言下的某个条目」 */
export class WpPageParam {
  lang: string;
  title: string;
  /** 编辑页顶部的任务提示（建议编辑带过来的动作说明），空串表示普通编辑 */
  hint: string;
  /** 章节编辑：要改的章节标题，空串表示改整篇 */
  section: string;

  constructor(lang: string, title: string, hint: string = '', section: string = '') {
    this.lang = lang;
    this.title = title;
    this.hint = hint;
    this.section = section;
  }
}

/** 版本对比的入参：某条目的两个修订号 */
export class WpDiffParam {
  lang: string;
  title: string;
  fromRev: number;
  toRev: number;

  constructor(lang: string, title: string, fromRev: number, toRev: number) {
    this.lang = lang;
    this.title = title;
    this.fromRev = fromRev;
    this.toRev = toRev;
  }
}

/** 全局页面栈持有者：所有页面通过它做二级页跳转 */
export class WpNav {
  static stack: NavPathStack | null = null;
  static pendingArticle: WpArticleParam | null = null;
  static pendingImage: WpImageParam | null = null;
  static pendingList: WpListParam | null = null;
  /** 账号 / 讨论 / 编辑 / 监视列表 的入参 */
  static pendingTalk: WpPageParam | null = null;
  static pendingEdit: WpPageParam | null = null;
  /** 修订历史 / 版本对比 的入参 */
  static pendingRevisions: WpPageParam | null = null;
  static pendingDiff: WpDiffParam | null = null;
  static pendingLangPicker: boolean = false;
  /** 由 MainPage 绑定的"切到搜索页"回调，标签页的 ＋ 用它 */
  static goSearch: (() => void) | null = null;

  static requestSearch(): void {
    if (WpNav.goSearch !== null) {
      WpNav.goSearch();
    }
  }

  static bind(stack: NavPathStack): void {
    WpNav.stack = stack;
  }

  static openArticle(param: WpArticleParam): void {
    if (WpNav.stack === null) {
      return;
    }
    WpNav.pendingArticle = param;
    WpNav.stack.pushPathByName('article', null, true);
    WpStore.openTab(param.lang, param.title, param.description, param.thumb);
  }

  /** 切换标签：清掉当前栈回到根，再打开目标条目（等同浏览器切页，不堆栈） */
  static switchTab(param: WpArticleParam): void {
    if (WpNav.stack === null) {
      return;
    }
    WpNav.stack.clear();
    WpNav.pendingArticle = param;
    WpNav.stack.pushPathByName('article', null, true);
    WpStore.openTab(param.lang, param.title, param.description, param.thumb);
  }

  static openNearby(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('nearby', null, true);
    }
  }

  static openSettings(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('settings', null, true);
    }
  }

  static openLanguage(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('language', null, true);
    }
  }

  static openAbout(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('about', null, true);
    }
  }

  /** 标签页（右上角方框浮标） */
  static openTabs(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('tabs', null, true);
    }
  }

  /** 兼容旧调用 */
  static openRecentTabs(): void {
    WpNav.openTabs();
  }

  /** 界面材质设置（独立二级页） */
  static openMaterial(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('material', null, true);
    }
  }

  static openImage(param: WpImageParam): void {
    if (WpNav.stack === null) {
      return;
    }
    WpNav.pendingImage = param;
    WpNav.stack.pushPathByName('image', null, true);
  }

  static openList(listId: string): void {
    if (WpNav.stack === null) {
      return;
    }
    WpNav.pendingList = new WpListParam(listId);
    WpNav.stack.pushPathByName('savedList', null, true);
  }

  static back(): void {
    if (WpNav.stack !== null && WpNav.stack.size() > 0) {
      WpNav.stack.pop(true);
    }
  }

  // ── 账号与协作 ──────────────────────────────────────────────
  static openLogin(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('login', null, true);
    }
  }

  static openWatchlist(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('watchlist', null, true);
    }
  }

  static openInsights(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('insights', null, true);
    }
  }

  static openNotifications(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('notifications', null, true);
    }
  }

  static openContributions(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('contributions', null, true);
    }
  }

  static openSuggested(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('suggested', null, true);
    }
  }

  static openInterests(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('interests', null, true);
    }
  }

  /** 发现（推荐阅读列表）：官方 Discover 卡与 For You 的 Discover 模块都进这里 */
  static openRecList(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('recList', null, true);
    }
  }

  /** 推荐阅读列表引导流程（来源选择 → 兴趣 → 生成） */
  static openRecOnboarding(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('recOnboarding', null, true);
    }
  }

  /** 引导流程完成后用发现页替换引导页，避免返回时又回到引导 */
  static replaceRecOnboardingWithList(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pop(true);
      WpNav.stack.pushPathByName('recList', null, true);
    }
  }

  /** 发现设置（独立二级页，对应官方 RecommendedReadingListSettingsActivity） */
  static openRecSettings(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('recSettings', null, true);
    }
  }

  /** 设置里的「发现是如何生成的」来源选择页 */
  static openRecSource(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('recSource', null, true);
    }
  }

  /** 设置里的兴趣领域选择页 */
  static openRecInterests(): void {
    if (WpNav.stack !== null) {
      WpNav.stack.pushPathByName('recInterests', null, true);
    }
  }

  static openTalk(lang: string, title: string): void {
    if (WpNav.stack === null) {
      return;
    }
    WpNav.pendingTalk = new WpPageParam(lang, title);
    WpNav.stack.pushPathByName('talk', null, true);
  }

  static openEdit(lang: string, title: string, hint: string = '', section: string = ''): void {
    if (WpNav.stack === null) {
      return;
    }
    WpNav.pendingEdit = new WpPageParam(lang, title, hint, section);
    WpNav.stack.pushPathByName('edit', null, true);
  }

  static openRevisions(lang: string, title: string): void {
    if (WpNav.stack === null) {
      return;
    }
    WpNav.pendingRevisions = new WpPageParam(lang, title);
    WpNav.stack.pushPathByName('revisions', null, true);
  }

  static openDiff(lang: string, title: string, fromRev: number, toRev: number): void {
    if (WpNav.stack === null) {
      return;
    }
    WpNav.pendingDiff = new WpDiffParam(lang, title, fromRev, toRev);
    WpNav.stack.pushPathByName('diff', null, true);
  }
}

/** 日期与数字格式化 */
export class WpFormat {
  static pad(value: number): string {
    return value < 10 ? '0' + value.toString() : value.toString();
  }

  static todayLabel(): string {
    const now: Date = new Date();
    const week: string[] = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];
    return now.getFullYear().toString() + '年' + (now.getMonth() + 1).toString() + '月' +
      now.getDate().toString() + '日 ' + week[now.getDay()];
  }

  static dayLabel(timestamp: number): string {
    const date: Date = new Date(timestamp);
    const now: Date = new Date();
    const sameDay: boolean = date.getFullYear() === now.getFullYear() &&
      date.getMonth() === now.getMonth() && date.getDate() === now.getDate();
    const yesterday: Date = new Date(now.getTime() - 86400000);
    const isYesterday: boolean = date.getFullYear() === yesterday.getFullYear() &&
      date.getMonth() === yesterday.getMonth() && date.getDate() === yesterday.getDate();
    if (sameDay) {
      return '今天';
    }
    if (isYesterday) {
      return '昨天';
    }
    return date.getFullYear().toString() + '年' + (date.getMonth() + 1).toString() + '月' +
      date.getDate().toString() + '日';
  }

  static timeLabel(timestamp: number): string {
    const date: Date = new Date(timestamp);
    return WpFormat.pad(date.getHours()) + ':' + WpFormat.pad(date.getMinutes());
  }

  static views(count: number): string {
    if (count >= 10000) {
      return (Math.round(count / 1000) / 10).toString() + ' 万';
    }
    return count.toString();
  }

  static sizeLabel(bytes: number): string {
    if (bytes <= 0) {
      return '0 B';
    }
    if (bytes < 1024) {
      return bytes.toString() + ' B';
    }
    if (bytes < 1024 * 1024) {
      return (Math.round(bytes / 1024 * 10) / 10).toString() + ' KB';
    }
    return (Math.round(bytes / 1024 / 1024 * 10) / 10).toString() + ' MB';
  }
}
