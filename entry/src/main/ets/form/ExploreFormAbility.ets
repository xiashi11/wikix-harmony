import { formBindingData, FormExtensionAbility, formProvider } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { http, connection } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WpHz } from '../common/WpHz';

const STORE_NAME: string = 'wikipedia_store';
const KEY_ID: string = 'ohos.extra.param.key.form_identity';
const KEY_NAME: string = 'ohos.extra.param.key.form_name';
/** formId → 卡片种类，onUpdateForm 只给 formId，靠这张表还原是哪张卡 */
const KEY_TYPES: string = 'formTypes';

const TYPE_EXPLORE: string = 'explore_card';
const TYPE_OTD: string = 'onthisday_card';
const TYPE_RANDOM: string = 'random_card';
const TYPE_CHALLENGE: string = 'challenge_card';

interface WpThumbLike {
  source?: string;
}

interface WpFeedArticleLike {
  title?: string;
  displaytitle?: string;
  description?: string;
  extract?: string;
  normalizedtitle?: string;
  thumbnail?: WpThumbLike;
  originalimage?: WpThumbLike;
}

interface WpOtdLike {
  year?: number;
  text?: string;
}

interface WpFeedLike {
  tfa?: WpFeedArticleLike;
  image?: WpFeedArticleLike;
  mostread?: WpFeedArticleLike;
  news?: WpFeedArticleLike[];
  onthisday?: WpOtdLike[];
  /** /feed/onthisday/selected/MM/DD 的返回字段 */
  selected?: WpOtdLike[];
}

interface WpSummaryLike {
  title?: string;
  displaytitle?: string;
  description?: string;
  extract?: string;
  thumbnail?: WpThumbLike;
}

interface WpReadLogLike {
  title?: string;
  lang?: string;
  ts?: number;
  seconds?: number;
  chars?: number;
}

/**
 * 桌面卡片：每日精选 / 历史上的今天 / 随机条目 / 阅读挑战。
 * 加卡先返回占位，随后异步取数据 updateForm；formId→种类 存在 preferences 里，
 * 刷新时才知道该给哪张卡喂什么。
 */
export default class ExploreFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const formId: string = want.parameters !== undefined && want.parameters[KEY_ID] !== undefined
      ? want.parameters[KEY_ID] as string : '';
    const name: string = want.parameters !== undefined && want.parameters[KEY_NAME] !== undefined
      ? want.parameters[KEY_NAME] as string : TYPE_EXPLORE;
    hilog.info(0x0101, 'WpForm', 'onAddForm %{public}s type=%{public}s', formId, name);
    this.remember(formId, name);
    this.refresh(formId, name);
    if (name === TYPE_OTD) {
      return formBindingData.createFormBindingData({
        'headline': '历史上的今天',
        'line1': '',
        'line2': '',
        'line3': '',
        'empty': '正在获取今天的事件…'
      });
    }
    if (name === TYPE_RANDOM) {
      return formBindingData.createFormBindingData({
        'headline': '随机条目',
        'body': '正在抽一条…',
        'image': '',
        'hint': '轻点阅读'
      });
    }
    if (name === TYPE_CHALLENGE) {
      return formBindingData.createFormBindingData({
        'count': '0',
        'goal': '15',
        'line': '本周还没开始读',
        'percent': 0
      });
    }
    return formBindingData.createFormBindingData({
      'headline': '每日精选',
      'body': '正在获取今天的条目…',
      'image': '',
      'hint': '轻点进入维基百科'
    });
  }

  onUpdateForm(formId: string): void {
    this.typeOf(formId).then((t: string) => {
      this.refresh(formId, t);
    });
  }

  onRemoveForm(formId: string): void {
    this.forget(formId);
  }

  onFormEvent(formId: string, message: string): void {
    hilog.info(0x0101, 'WpForm', 'onFormEvent %{public}s %{public}s', formId, message);
  }

  private async remember(formId: string, name: string): Promise<void> {
    if (formId.length === 0) {
      return;
    }
    try {
      const prefs: preferences.Preferences = await preferences.getPreferences(this.context, STORE_NAME);
      const raw: string = await prefs.get(KEY_TYPES, '{}') as string;
      const map: Record<string, string> = JSON.parse(raw) as Record<string, string>;
      map[formId] = name;
      await prefs.put(KEY_TYPES, JSON.stringify(map));
      await prefs.flush();
    } catch (err) {
      hilog.warn(0x0101, 'WpForm', 'remember failed');
    }
  }

  private async forget(formId: string): Promise<void> {
    try {
      const prefs: preferences.Preferences = await preferences.getPreferences(this.context, STORE_NAME);
      const raw: string = await prefs.get(KEY_TYPES, '{}') as string;
      const map: Record<string, string> = JSON.parse(raw) as Record<string, string>;
      const next: Record<string, string> = {};
      const keys: string[] = Object.keys(map);
      for (let i = 0; i < keys.length; i++) {
        if (keys[i] !== formId) {
          next[keys[i]] = map[keys[i]];
        }
      }
      await prefs.put(KEY_TYPES, JSON.stringify(next));
      await prefs.flush();
    } catch (err) {
      hilog.warn(0x0101, 'WpForm', 'forget failed');
    }
  }

  private async typeOf(formId: string): Promise<string> {
    try {
      const prefs: preferences.Preferences = await preferences.getPreferences(this.context, STORE_NAME);
      const raw: string = await prefs.get(KEY_TYPES, '{}') as string;
      const map: Record<string, string> = JSON.parse(raw) as Record<string, string>;
      const t: string = map[formId];
      return t !== undefined ? t : TYPE_EXPLORE;
    } catch (err) {
      return TYPE_EXPLORE;
    }
  }

  private async baseUrl(): Promise<string> {
    try {
      const prefs: preferences.Preferences = await preferences.getPreferences(this.context, STORE_NAME);
      const base: string = await prefs.get('apiBase', '') as string;
      if (base.length > 0) {
        return base;
      }
    } catch (err) {
      hilog.warn(0x0101, 'WpForm', 'prefs failed %{public}s', JSON.stringify(err));
    }
    return 'https://zh.wikipedia.org';
  }

  private imageUrl(base: string, url: string): string {
    if (url.length === 0) {
      return '';
    }
    if (base.startsWith('http://') || base.startsWith('https://')) {
      if (base.startsWith('https://zh.wikipedia.org')) {
        return url;
      }
      const idx: number = url.indexOf('://');
      const rest: string = idx > 0 ? url.substring(idx + 3) : url;
      return base + '/img/' + rest;
    }
    return url;
  }

  /** 卡片跑在独立进程里，主进程设过的应用级代理不会跟过来，这里照着 prefs 再设一遍 */
  private async applyProxy(): Promise<void> {
    try {
      const prefs: preferences.Preferences = await preferences.getPreferences(this.context, STORE_NAME);
      const on: boolean = await prefs.get('proxyEnable', false) as boolean;
      if (!on) {
        return;
      }
      const host: string = await prefs.get('proxyHost', '127.0.0.1') as string;
      const port: number = await prefs.get('proxyPort', 7897) as number;
      const cfg: connection.HttpProxy = {
        host: host.length > 0 ? host : '127.0.0.1',
        port: port > 0 ? port : 7897,
        exclusionList: []
      };
      await connection.setAppHttpProxy(cfg);
    } catch (err) {
      hilog.warn(0x0101, 'WpForm', 'proxy failed %{public}s', JSON.stringify(err));
    }
  }

  private async fetchJson(url: string): Promise<string> {
    await this.applyProxy();
    const req: http.HttpRequest = http.createHttp();
    try {
      const res: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.GET,
        connectTimeout: 8000,
        readTimeout: 12000,
        header: { 'Accept': 'application/json' }
      });
      if (res.responseCode !== 200 || typeof res.result !== 'string') {
        hilog.warn(0x0101, 'WpForm', 'status %{public}d %{public}s', res.responseCode, url);
        return '';
      }
      return res.result as string;
    } catch (err) {
      hilog.warn(0x0101, 'WpForm', 'fetch failed %{public}s', JSON.stringify(err));
      return '';
    } finally {
      req.destroy();
    }
  }

  private async refresh(formId: string, type: string): Promise<void> {
    if (formId.length === 0) {
      return;
    }
    if (type === TYPE_OTD) {
      await this.refreshOtd(formId);
      return;
    }
    if (type === TYPE_RANDOM) {
      await this.refreshRandom(formId);
      return;
    }
    if (type === TYPE_CHALLENGE) {
      await this.refreshChallenge(formId);
      return;
    }
    await this.refreshExplore(formId);
  }

  /** 取不到数据时的兜底文案：卡片不能一直停在「正在获取…」 */
  private async showOffline(formId: string, type: string): Promise<void> {
    let data: Record<string, Object> = {
      'headline': '每日精选',
      'body': '这会儿取不到条目，稍后自动重试',
      'image': '',
      'hint': '轻点进入维基百科'
    };
    if (type === TYPE_OTD) {
      data = {
        'headline': '历史上的今天',
        'line1': '',
        'line2': '',
        'line3': '',
        'empty': '这会儿取不到事件，稍后自动重试'
      };
    } else if (type === TYPE_RANDOM) {
      data = {
        'headline': '随机条目',
        'body': '这会儿抽不到条目，稍后自动重试',
        'image': '',
        'hint': '轻点重试'
      };
    }
    try {
      await formProvider.updateForm(formId, formBindingData.createFormBindingData(data));
    } catch (err) {
      hilog.warn(0x0101, 'WpForm', 'showOffline failed');
    }
  }

  /** 每日精选：当天 featured 流里的特色条目 + 配图 */
  private async refreshExplore(formId: string): Promise<void> {
    try {
      const base: string = await this.baseUrl();
      const now: Date = new Date();
      const mm: string = (now.getMonth() + 1).toString().padStart(2, '0');
      const dd: string = now.getDate().toString().padStart(2, '0');
      const url: string = base + '/api/rest_v1/feed/featured/' + now.getFullYear().toString() + '/' + mm + '/' + dd;
      const raw: string = await this.fetchJson(url);
      if (raw.length === 0) {
        await this.showOffline(formId, TYPE_EXPLORE);
        return;
      }
      const feed: WpFeedLike = JSON.parse(raw) as WpFeedLike;
      const art: WpFeedArticleLike | undefined = feed.tfa !== undefined ? feed.tfa
        : (feed.image !== undefined ? feed.image : undefined);
      if (art === undefined) {
        await this.showOffline(formId, TYPE_EXPLORE);
        return;
      }
      const rawTitle: string = art.normalizedtitle !== undefined ? art.normalizedtitle
        : (art.title !== undefined ? art.title : '每日精选');
      const thumb: string = art.thumbnail !== undefined && art.thumbnail.source !== undefined
        ? art.thumbnail.source : '';
      const body: string = art.extract !== undefined && art.extract.length > 0
        ? art.extract : (art.description !== undefined ? art.description : '特色条目、每日图片与历史上的今天');
      const data: Record<string, string> = {
        'headline': WpHz.toSimplified(rawTitle),
        'body': WpHz.toSimplified(body),
        'image': this.imageUrl(base, thumb),
        'hint': '轻点阅读完整条目'
      };
      await formProvider.updateForm(formId, formBindingData.createFormBindingData(data));
      hilog.info(0x0101, 'WpForm', 'explore card updated %{public}s', rawTitle);
    } catch (err) {
      hilog.warn(0x0101, 'WpForm', 'refreshExplore failed');
    }
  }

  /** 历史上的今天：featured 流里的 onthisday，取前三条拼成「年 · 事件」 */
  private async refreshOtd(formId: string): Promise<void> {
    try {
      const base: string = await this.baseUrl();
      const now: Date = new Date();
      const mm: string = (now.getMonth() + 1).toString().padStart(2, '0');
      const dd: string = now.getDate().toString().padStart(2, '0');
      const url: string = base + '/api/rest_v1/feed/onthisday/selected/' + mm + '/' + dd;
      const raw: string = await this.fetchJson(url);
      let lines: string[] = [];
      if (raw.length > 0) {
        const feed: WpFeedLike = JSON.parse(raw) as WpFeedLike;
        const list: WpOtdLike[] | undefined = feed.selected !== undefined ? feed.selected : feed.onthisday;
        if (list !== undefined) {
          for (let i = 0; i < list.length && lines.length < 3; i++) {
            const item: WpOtdLike | undefined = list[i];
            if (item === undefined) {
              continue;
            }
            const y: string = item.year !== undefined ? item.year.toString() : '';
            const t: string = item.text !== undefined ? item.text : '';
            if (t.length > 0) {
              lines.push(y.length > 0 ? y + ' 年 · ' + t : t);
            }
          }
        }
      }
      if (lines.length === 0) {
        // 兜底：走整份 featured 流
        const url2: string = base + '/api/rest_v1/feed/featured/' +
          now.getFullYear().toString() + '/' + mm + '/' + dd;
        const raw2: string = await this.fetchJson(url2);
        if (raw2.length > 0) {
          const f2: WpFeedLike = JSON.parse(raw2) as WpFeedLike;
          const l2: WpOtdLike[] | undefined = f2.onthisday;
          if (l2 !== undefined) {
            for (let i = 0; i < l2.length && lines.length < 3; i++) {
              const item2: WpOtdLike | undefined = l2[i];
              if (item2 === undefined) {
                continue;
              }
              const y: string = item2.year !== undefined ? item2.year.toString() : '';
              const t: string = item2.text !== undefined ? item2.text : '';
              if (t.length > 0) {
                lines.push(y.length > 0 ? y + ' 年 · ' + t : t);
              }
            }
          }
        }
      }
      const data: Record<string, string> = {
        'headline': '历史上的今天 · ' + (now.getMonth() + 1).toString() + '月' + now.getDate().toString() + '日',
        'line1': lines.length > 0 ? lines[0] : '',
        'line2': lines.length > 1 ? lines[1] : '',
        'line3': lines.length > 2 ? lines[2] : '',
        'empty': '今天没有取到事件，稍后自动重试'
      };
      await formProvider.updateForm(formId, formBindingData.createFormBindingData(data));
      hilog.info(0x0101, 'WpForm', 'otd card updated n=%{public}d', lines.length);
    } catch (err) {
      hilog.warn(0x0101, 'WpForm', 'refreshOtd failed');
    }
  }

  /** 随机条目：每次刷新换一条 */
  private async refreshRandom(formId: string): Promise<void> {
    try {
      const base: string = await this.baseUrl();
      const raw: string = await this.fetchJson(base + '/api/rest_v1/page/random/summary');
      if (raw.length === 0) {
        await this.showOffline(formId, TYPE_RANDOM);
        return;
      }
      const s: WpSummaryLike = JSON.parse(raw) as WpSummaryLike;
      const title: string = s.title !== undefined ? s.title : '随机条目';
      const thumb: string = s.thumbnail !== undefined && s.thumbnail.source !== undefined
        ? s.thumbnail.source : '';
      const body: string = s.extract !== undefined && s.extract.length > 0
        ? s.extract : (s.description !== undefined ? s.description : '');
      const data: Record<string, string> = {
        'headline': WpHz.toSimplified(title),
        'body': WpHz.toSimplified(body),
        'image': this.imageUrl(base, thumb),
        'hint': '轻点阅读完整条目'
      };
      await formProvider.updateForm(formId, formBindingData.createFormBindingData(data));
      hilog.info(0x0101, 'WpForm', 'random card updated %{public}s', title);
    } catch (err) {
      hilog.warn(0x0101, 'WpForm', 'refreshRandom failed');
    }
  }

  /** 阅读挑战：本机 readLog 里本周的不重复条目数 / 每周目标 15 条 */
  private async refreshChallenge(formId: string): Promise<void> {
    try {
      const prefs: preferences.Preferences = await preferences.getPreferences(this.context, STORE_NAME);
      const raw: string = await prefs.get('readLog', '[]') as string;
      const logs: WpReadLogLike[] = JSON.parse(raw) as WpReadLogLike[];
      const now: Date = new Date();
      const today0: number = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
      const dow: number = (now.getDay() + 6) % 7;
      const weekStart: number = today0 - dow * 86400000;
      const seen: Record<string, number> = {};
      let count: number = 0;
      for (let i = 0; i < logs.length; i++) {
        const it: WpReadLogLike = logs[i];
        const ts: number = it.ts !== undefined ? it.ts : 0;
        const title: string = it.title !== undefined ? it.title : '';
        if (ts >= weekStart && title.length > 0 && seen[title] === undefined) {
          seen[title] = 1;
          count++;
        }
      }
      const goal: number = 15;
      const percent: number = Math.min(100, Math.round(count * 100 / goal));
      let line: string = '本周还没开始读，随便点一条吧';
      if (count > 0 && count < goal) {
        line = '再读 ' + (goal - count).toString() + ' 条就达成';
      } else if (count >= goal) {
        line = '已达成，本周目标完成';
      }
      const data: Record<string, Object> = {
        'count': count.toString(),
        'goal': goal.toString(),
        'line': line,
        'percent': percent
      };
      await formProvider.updateForm(formId, formBindingData.createFormBindingData(data));
      hilog.info(0x0101, 'WpForm', 'challenge card updated n=%{public}d', count);
    } catch (err) {
      hilog.warn(0x0101, 'WpForm', 'refreshChallenge failed');
    }
  }
}
