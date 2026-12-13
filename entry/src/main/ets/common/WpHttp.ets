import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const WP_LOG_DOMAIN: number = 0x0101;
const WP_TAG: string = 'WpHttp';

/** 轻量 HTTP 封装：统一 UA、超时与错误吞并（返回空串表示失败） */
export class WpHttp {
  /** 语言变体 → Accept-Language：中文站点按简/繁偏好取变体，其余语言交给上游默认 */
  private static acceptLanguage(): string {
    const variant: string = AppStorage.get<string>('wpVariant') ?? 'zh-cn';
    return variant === 'zh-tw' ? 'zh-tw;q=0.9, zh;q=0.8, en;q=0.6' : 'zh-cn;q=0.9, zh;q=0.8, en;q=0.6';
  }

  static async getText(url: string): Promise<string> {
    const client = http.createHttp();
    try {
      const headers: Record<string, string> = {
        'User-Agent': 'WikipediaHarmony/1.0 (HarmonyOS ArkTS; contact: local-dev)',
        'Accept-Language': WpHttp.acceptLanguage()
      };
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        header: headers,
        connectTimeout: 15000,
        readTimeout: 30000,
        expectDataType: http.HttpDataType.STRING
      };
      const resp = await client.request(url, options);
      if (resp.responseCode >= 200 && resp.responseCode < 300) {
        return resp.result as string;
      }
      hilog.warn(WP_LOG_DOMAIN, WP_TAG, 'HTTP %{public}d for %{public}s', resp.responseCode, url);
      return '';
    } catch (err) {
      hilog.error(WP_LOG_DOMAIN, WP_TAG, 'request failed %{public}s', JSON.stringify(err));
      return '';
    } finally {
      client.destroy();
    }
  }

  /** 二进制下载（用于图片存相册） */
  static async getBuffer(url: string): Promise<ArrayBuffer | null> {
    const client = http.createHttp();
    try {
      const headers: Record<string, string> = {
        'User-Agent': 'WikipediaHarmony/1.0 (HarmonyOS ArkTS; contact: local-dev)'
      };
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        header: headers,
        connectTimeout: 15000,
        readTimeout: 60000,
        expectDataType: http.HttpDataType.ARRAY_BUFFER
      };
      const resp = await client.request(url, options);
      if (resp.responseCode >= 200 && resp.responseCode < 300) {
        return resp.result as ArrayBuffer;
      }
      hilog.warn(WP_LOG_DOMAIN, WP_TAG, 'HTTP %{public}d for %{public}s', resp.responseCode, url);
      return null;
    } catch (err) {
      hilog.error(WP_LOG_DOMAIN, WP_TAG, 'buffer failed %{public}s', JSON.stringify(err));
      return null;
    } finally {
      client.destroy();
    }
  }
}
