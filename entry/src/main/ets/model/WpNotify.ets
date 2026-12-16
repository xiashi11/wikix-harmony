import { WpAuth } from '../common/WpAuth';
import { WpStore } from './WpStore';

/** 一条通知（Echo 扩展的 meta=notifications，压平成界面要用的字段） */
export class WpNotifyItem {
  id: number = 0;
  /** 原始 type，如 edit-user-talk / mention / edit-page */
  type: string = '';
  /** 谁做的 */
  agent: string = '';
  /** 相关页面标题（可能为空） */
  title: string = '';
  /** 纯文本摘要，已去标签 */
  text: string = '';
  /** 毫秒时间戳 */
  ts: number = 0;
  read: boolean = false;

  constructor(id: number, type: string, agent: string, title: string, text: string, ts: number, read: boolean) {
    this.id = id;
    this.type = type;
    this.agent = agent;
    this.title = title;
    this.text = text;
    this.ts = ts;
    this.read = read;
  }

  /** 归成四类，界面按类给图标和动词 */
  kind(): string {
    if (this.type.indexOf('talk') >= 0) {
      return 'talk';
    }
    if (this.type.indexOf('mention') >= 0) {
      return 'mention';
    }
    if (this.type.indexOf('edit') >= 0 || this.type.indexOf('review') >= 0) {
      return 'edit';
    }
    return 'other';
  }

  /** 类别 → 一句人话 */
  verb(): string {
    const k: string = this.kind();
    if (k === 'talk') {
      return '在你的讨论页留言';
    }
    if (k === 'mention') {
      return '在讨论里提到了你';
    }
    if (k === 'edit') {
      return '改了页面';
    }
    return '有新通知';
  }
}

interface NAgent {
  name?: string | null;
}

interface NSummary {
  text?: string | null;
  html?: string | null;
}

interface NItem {
  id?: number | null;
  type?: string | null;
  title?: string | null;
  agent?: NAgent | null;
  summary?: NSummary | null;
  timestamp?: string | null;
  read?: boolean | null;
}

interface NList {
  list?: NItem[];
  rawcount?: number;
}

interface NQuery {
  notifications?: NList;
}

interface NEnvelope {
  query?: NQuery;
  error?: NError;
}

interface NError {
  code?: string;
  info?: string;
}

/**
 * 通知流（A3）。数据来自 MediaWiki 的 Echo 扩展，必须带登录会话的 cookie，
 * 所以统一走 WpAuth.apiGet（它自己维护 cookie 罐）。
 */
export class WpNotify {
  /** 去标签 + 解几个常见实体，摘要能直接当纯文本显示 */
  private static plain(html: string): string {
    let s: string = html.replace(/<[^>]*>/g, '');
    s = s.replace(/&quot;/g, '"').replace(/&#0?39;/g, '\'').replace(/&amp;/g, '&');
    s = s.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&nbsp;/g, ' ');
    s = s.replace(/\s+/g, ' ').trim();
    return s;
  }

  private static toItem(n: NItem): WpNotifyItem {
    // Echo 里没有标题的通知会回 "title": null，不当心就会在 targetTitle 里对 null 调 toLowerCase 闪退
    const id: number = typeof n.id === 'number' ? n.id : 0;
    const type: string = typeof n.type === 'string' ? n.type : '';
    const agent: string = n.agent !== undefined && n.agent !== null && typeof n.agent.name === 'string'
      ? n.agent.name : '';
    const title: string = typeof n.title === 'string' ? n.title : '';
    const summary: NSummary | null | undefined = n.summary;
    let text: string = '';
    if (summary !== undefined && summary !== null) {
      if (typeof summary.text === 'string') {
        text = WpNotify.plain(summary.text);
      } else if (typeof summary.html === 'string') {
        text = WpNotify.plain(summary.html);
      }
    }
    let ts: number = 0;
    if (typeof n.timestamp === 'string') {
      const t: number = Date.parse(n.timestamp);
      if (!isNaN(t)) {
        ts = t;
      }
    }
    const read: boolean = n.read === true;
    return new WpNotifyItem(id, type, agent, title, text, ts, read);
  }

  /** 拉最近通知；未登录或失败返回空数组 */
  static async list(limit: number): Promise<WpNotifyItem[]> {
    if (!WpAuth.signedIn()) {
      return [];
    }
    const params: string = 'action=query&format=json&formatversion=2&meta=notifications' +
      '&notiflimit=' + limit.toString() +
      '&notifprop=id%7Ctype%7Ctitle%7Cagent%7Csummary%7Ctimestamp%7Cread' +
      '&notifunreadfirst=1';
    const raw: string = await WpAuth.apiGet(params);
    if (raw.length === 0) {
      return [];
    }
    try {
      const env: NEnvelope = JSON.parse(raw) as NEnvelope;
      const list: NItem[] | undefined = env.query?.notifications?.list;
      if (list === undefined) {
        return [];
      }
      const out: WpNotifyItem[] = [];
      for (let i = 0; i < list.length; i++) {
        const one: NItem | undefined = list[i];
        if (one === undefined) {
          continue;
        }
        out.push(WpNotify.toItem(one));
      }
      return out;
    } catch (err) {
      return [];
    }
  }

  /** 未读数：直接按列表算，避免再引一个 groupcount 字段 */
  static async unreadCount(): Promise<number> {
    const items: WpNotifyItem[] = await WpNotify.list(50);
    let n: number = 0;
    for (let i = 0; i < items.length; i++) {
      if (!items[i].read) {
        n++;
      }
    }
    return n;
  }

  /** 全部标为已读 */
  static async markAllRead(): Promise<boolean> {
    if (!WpAuth.signedIn()) {
      return false;
    }
    const token: string = await WpAuth.csrf();
    if (token.length === 0) {
      return false;
    }
    const raw: string = await WpAuth.apiPost('action=echomarkread&format=json&formatversion=2&all=1&token=' +
      encodeURIComponent(token));
    return raw.indexOf('"error"') < 0 && raw.length > 0;
  }

  /** 单条标为已读 */
  static async markRead(id: number): Promise<boolean> {
    if (!WpAuth.signedIn() || id === 0) {
      return false;
    }
    const token: string = await WpAuth.csrf();
    if (token.length === 0) {
      return false;
    }
    const raw: string = await WpAuth.apiPost('action=echomarkread&format=json&formatversion=2&list=' +
      id.toString() + '&token=' + encodeURIComponent(token));
    return raw.indexOf('"error"') < 0 && raw.length > 0;
  }

  /** 通知里带的标题可能是 User talk:Foo，判断它是不是讨论页 */
  static isTalkTitle(title: string | null | undefined): boolean {
    if (title === undefined || title === null || title.length === 0) {
      return false;
    }
    const lower: string = title.toLowerCase();
    return lower.indexOf('talk:') >= 0 || lower.indexOf('讨论:') >= 0;
  }

  /** 通知标题 → 打开的条目名：讨论页去掉命名空间前缀 */
  static targetTitle(title: string | null | undefined): string {
    if (title === undefined || title === null || title.length === 0) {
      return '';
    }
    const lower: string = title.toLowerCase();
    let cut: number = lower.indexOf('talk:');
    if (cut >= 0) {
      return title.substring(cut + 5).trim();
    }
    cut = title.indexOf('讨论:');
    if (cut >= 0) {
      return title.substring(cut + 3).trim();
    }
    return title;
  }

  static lang(): string {
    return WpStore.lang;
  }

  /** 通知里的「谁」：Echo 有时把系统动作记成英文伪账号名，界面上要落回中文 */
  static agentLabel(name: string): string {
    const n: string = name.trim();
    if (n.length === 0) {
      return '维基百科';
    }
    const lower: string = n.toLowerCase();
    if (lower === 'new user message' || lower === 'mediawiki message delivery' ||
      lower === 'mediawiki default' || lower === 'mediawiki') {
      return '维基百科';
    }
    return n;
  }
}