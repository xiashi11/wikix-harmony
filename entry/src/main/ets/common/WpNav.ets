import { WpArticleParam } from '../model/WpModels';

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

/** 全局页面栈持有者：所有页面通过它做二级页跳转 */
export class WpNav {
  static stack: NavPathStack | null = null;
  static pendingArticle: WpArticleParam | null = null;
  static pendingImage: WpImageParam | null = null;
  static pendingList: WpListParam | null = null;
  static pendingLangPicker: boolean = false;

  static bind(stack: NavPathStack): void {
    WpNav.stack = stack;
  }

  static openArticle(param: WpArticleParam): void {
    if (WpNav.stack === null) {
      return;
    }
    WpNav.pendingArticle = param;
    WpNav.stack.pushPathByName('article', null, true);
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
