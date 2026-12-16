/**
 * 网络类型查询：只服务于「仅 Wi‑Fi 加载图片」这一个开关。
 * 用系统的同步查询接口，渲染路径上不 await，读不到就按「非 Wi‑Fi」处理（宁可省流量）。
 */
import { connection } from '@kit.NetworkKit';

export class WpNet {
  /** 默认网络是否为 Wi‑Fi / 以太网（都算不计流量的网络） */
  static unmetered(): boolean {
    try {
      const handle: connection.NetHandle = connection.getDefaultNetSync();
      if (handle === undefined || handle.netId === 0) {
        return false;
      }
      const caps: connection.NetCapabilities = connection.getNetCapabilitiesSync(handle);
      const bearers: connection.NetBearType[] = caps.bearerTypes;
      for (const bearer of bearers) {
        if (bearer === connection.NetBearType.BEARER_WIFI ||
          bearer === connection.NetBearType.BEARER_ETHERNET) {
          return true;
        }
      }
      return false;
    } catch (err) {
      return false;
    }
  }
}
