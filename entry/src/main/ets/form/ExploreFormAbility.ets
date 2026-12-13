import { formBindingData, FormExtensionAbility, formProvider } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';

const STORE_NAME: string = 'wikipedia_store';
const KEY_ID: string = 'ohos.extra.param.key.form_identity';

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

interface WpFeedLike {
  tfa?: WpFeedArticleLike;
  image?: WpFeedArticleLike;
  mostread?: WpFeedArticleLike;
  news?: WpFeedArticleLike[];
}

/**
 * 桌面卡片：每日精选。
 * 加卡时先返回占位数据，随后异步取当天 featured 流（特色条目 + 配图），
 * 用 updateForm 把图片与标题推给卡片；卡片每小时自动刷新一次。
 */
export default class ExploreFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const formId: string = want.parameters !== undefined && want.parameters[KEY_ID] !== undefined
      ? want.parameters[KEY_ID] as string : '';
    hilog.info(0x0101, 'WpForm', 'onAddForm %{public}s', formId);
    this.refresh(formId);
    return formBindingData.createFormBindingData({
      'headline': '每日精选',
      'body': '正在获取今天的条目…',
      'image': '',
      'hint': '轻点进入维基百科'
    });
  }

  onUpdateForm(formId: string): void {
    this.refresh(formId);
  }

  onFormEvent(formId: string, message: string): void {
    hilog.info(0x0101, 'WpForm', 'onFormEvent %{public}s %{public}s', formId, message);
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

  private async refresh(formId: string): Promise<void> {
    if (formId.length === 0) {
      return;
    }
    try {
      const base: string = await this.baseUrl();
      const now: Date = new Date();
      const mm: string = (now.getMonth() + 1).toString().padStart(2, '0');
      const dd: string = now.getDate().toString().padStart(2, '0');
      const url: string = base + '/api/rest_v1/feed/featured/' + now.getFullYear().toString() + '/' + mm + '/' + dd;
      const req: http.HttpRequest = http.createHttp();
      const res: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.GET,
        connectTimeout: 8000,
        readTimeout: 12000,
        header: { 'Accept': 'application/json' }
      });
      req.destroy();
      if (res.responseCode !== 200 || typeof res.result !== 'string') {
        hilog.warn(0x0101, 'WpForm', 'feed status %{public}d', res.responseCode);
        return;
      }
      const feed: WpFeedLike = JSON.parse(res.result as string) as WpFeedLike;
      const art: WpFeedArticleLike | undefined = feed.tfa !== undefined ? feed.tfa
        : (feed.image !== undefined ? feed.image : undefined);
      if (art === undefined) {
        return;
      }
      const rawTitle: string = art.normalizedtitle !== undefined ? art.normalizedtitle
        : (art.title !== undefined ? art.title : '每日精选');
      const thumb: string = art.thumbnail !== undefined && art.thumbnail.source !== undefined
        ? art.thumbnail.source : '';
      const body: string = art.extract !== undefined && art.extract.length > 0
        ? art.extract : (art.description !== undefined ? art.description : '特色条目、每日图片与历史上的今天');
      const data: Record<string, string> = {
        'headline': rawTitle,
        'body': body,
        'image': this.imageUrl(base, thumb),
        'hint': '轻点阅读完整条目'
      };
      await formProvider.updateForm(formId, formBindingData.createFormBindingData(data));
      hilog.info(0x0101, 'WpForm', 'card updated %{public}s', rawTitle);
    } catch (err) {
      hilog.warn(0x0101, 'WpForm', 'refresh failed %{public}s', JSON.stringify(err));
    }
  }
}
