import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const WP_LOG_DOMAIN: number = 0x0101;
const WP_TAG: string = 'WpHttp';

/** 一次带体的响应：状态码 + 正文 + 服务端下发的 Set-Cookie 原文 */
export class WpResponse {
  code: number = 0;
  body: string = '';
  cookies: string[] = [];
}

/** 轻量 HTTP 封装：统一 UA、超时与错误吞并（返回空串表示失败） */
export class WpHttp {
  /** 语言变体 → Accept-Language：中文站点按简/繁偏好取变体，其余语言交给上游默认 */
  private static acceptLanguage(): string {
    const variant: string = AppStorage.get<string>('wpVariant') ?? 'zh-cn';
    return variant === 'zh-tw' ? 'zh-tw;q=0.9, zh;q=0.8, en;q=0.6' : 'zh-cn;q=0.9, zh;q=0.8, en;q=0.6';
  }

  private static async sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void) => {
      setTimeout(resolve, ms);
    });
  }

  /** 最近一次失败的 HTTP 状态码：429 表示被维基限流，上层据此给准确提示 */
  static lastStatus: number = 0;
  /** 最近一次异常详情（网络断开、证书、超时等） */
  static lastError: string = '';

  /**
   * 取文本。冷启动首个请求容易撞上「应用级代理还没装好」的空窗，
   * 这里统一做退避重试；遇到 429/503 走更长的指数退避，否则越点越被限流。
   */
  static async getText(url: string): Promise<string> {
    WpHttp.lastStatus = 0;
    let wait: number = 700;
    for (let attempt: number = 0; attempt < 3; attempt++) {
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
        WpHttp.lastStatus = resp.responseCode;
        hilog.warn(WP_LOG_DOMAIN, WP_TAG, 'HTTP %{public}d (try %{public}d) %{public}s',
          resp.responseCode, attempt + 1, url);
        // 429 是整段限流窗口，自己重试只会把限流拖长，直接返回让上层给出限流提示
        if (resp.responseCode === 429) {
          break;
        }
        // 服务端过载：拉长等待，别用 700ms 去撞第二次
        if (resp.responseCode === 503) {
          wait = attempt === 0 ? 2500 : 6000;
        }
      } catch (err) {
        hilog.error(WP_LOG_DOMAIN, WP_TAG, 'request failed (try %{public}d) %{public}s',
          attempt + 1, JSON.stringify(err));
      } finally {
        client.destroy();
      }
      if (attempt < 2) {
        await WpHttp.sleep(wait);
        if (wait < 2500) {
          wait = wait * 2;
        }
      }
    }
    return '';
  }

  /**
   * 通用请求（GET / POST）：登录与写操作必须带会话 Cookie，所以这里把 Set-Cookie 原样带回去，
   * 由 WpAuth 维护 cookie 罐。正文按字符串返回，失败给空串。
   */
  static async call(method: http.RequestMethod, url: string, headers: Record<string, string>,
    form: string): Promise<WpResponse> {
    const out: WpResponse = new WpResponse();
    WpHttp.lastStatus = 0;
    WpHttp.lastError = '';
    const client = http.createHttp();
    try {
      const h: Record<string, string> = {};
      h['User-Agent'] = 'WikipediaHarmony/1.0 (HarmonyOS ArkTS; contact: local-dev)';
      h['Accept-Language'] = WpHttp.acceptLanguage();
      const keys: string[] = Object.keys(headers);
      for (const k of keys) {
        h[k] = headers[k];
      }
      if (form.length > 0) {
        h['Content-Type'] = 'application/x-www-form-urlencoded';
      }
      const options: http.HttpRequestOptions = {
        method: method,
        header: h,
        extraData: form,
        connectTimeout: 15000,
        readTimeout: 30000,
        expectDataType: http.HttpDataType.STRING
      };
      const resp = await client.request(url, options);
      out.code = resp.responseCode;
      WpHttp.lastStatus = resp.responseCode;
      if (resp.result !== undefined && resp.result !== null) {
        out.body = resp.result as string;
      }
      out.cookies = WpHttp.readSetCookie(resp.header);
    } catch (err) {
      WpHttp.lastError = JSON.stringify(err);
      hilog.error(WP_LOG_DOMAIN, WP_TAG, 'call failed %{public}s', WpHttp.lastError);
    } finally {
      client.destroy();
    }
    return out;
  }

  /** 从响应头里扒出所有 Set-Cookie 原文（键名大小写不固定，值可能是字符串或数组） */
  private static readSetCookie(header: Object): string[] {
    const out: string[] = [];
    try {
      const txt: string = JSON.stringify(header);
      const obj: Record<string, Object> = JSON.parse(txt) as Record<string, Object>;
      const keys: string[] = Object.keys(obj);
      for (const k of keys) {
        if (k.toLowerCase() !== 'set-cookie') {
          continue;
        }
        const v: Object = obj[k];
        if (v instanceof Array) {
          const arr: string[] = v as string[];
          for (const one of arr) {
            out.push(one);
          }
        } else if (typeof v === 'string') {
          out.push(v as string);
        }
      }
    } catch (err) {
      return out;
    }
    return out;
  }

  /** 二进制下载（用于图片存相册）；可带会话 Cookie 等额外请求头 */
  static async getBuffer(url: string, extraHeaders: Record<string, string> = {}): Promise<ArrayBuffer | null> {
    const client = http.createHttp();
    try {
      const headers: Record<string, string> = {
        'User-Agent': 'WikipediaHarmony/1.0 (HarmonyOS ArkTS; contact: local-dev)'
      };
      const keys: string[] = Object.keys(extraHeaders);
      for (const k of keys) {
        headers[k] = extraHeaders[k];
      }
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
