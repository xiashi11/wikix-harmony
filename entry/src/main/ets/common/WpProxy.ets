import { connection } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const WP_PROXY_TAG: string = 'WpProxy';
const WP_PROXY_DEFAULT_HOST: string = '127.0.0.1';
const WP_PROXY_DEFAULT_PORT: number = 7897;

/**
 * 应用级 HTTP 代理：只影响本进程内 @ohos.net.http 发出的请求，不动系统全局设置。
 * 域名交给代理解析，因此可绕开本机 DNS 污染；模拟器里配合
 * `hdc rport tcp:7897 tcp:7897` 把宿主机代理端口映射进设备。
 */
export class WpProxy {
  static readonly defaultHost: string = WP_PROXY_DEFAULT_HOST;
  static readonly defaultPort: number = WP_PROXY_DEFAULT_PORT;

  static async apply(enable: boolean, host: string, port: number): Promise<boolean> {
    try {
      let cfg: connection.HttpProxy;
      if (enable) {
        const h: string = host.trim().length > 0 ? host.trim() : WP_PROXY_DEFAULT_HOST;
        const p: number = port > 0 ? port : WP_PROXY_DEFAULT_PORT;
        cfg = { host: h, port: p, exclusionList: [] };
        await connection.setAppHttpProxy(cfg);
        hilog.info(0x0101, WP_PROXY_TAG, 'proxy on %{public}s:%{public}d', h, p);
      } else {
        cfg = { host: '', port: 0, exclusionList: [] };
        await connection.setAppHttpProxy(cfg);
        hilog.info(0x0101, WP_PROXY_TAG, 'proxy off');
      }
      return true;
    } catch (err) {
      hilog.error(0x0101, WP_PROXY_TAG, 'apply failed %{public}s', JSON.stringify(err));
      return false;
    }
  }
}
