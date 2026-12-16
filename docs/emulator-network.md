# 模拟器网络：让 WikiX 在模拟器里拿到维基数据

## 现象

模拟器能 ping 通 `8.8.8.8`，但 `zh.wikipedia.org` 被解析到 `31.13.88.26`（Facebook 段的污染地址），
HTTPS 请求直接失败，首页显示「内容加载失败 / 请检查网络连接后重试」。

## 通道

宿主机代理监听 `127.0.0.1:7897`（Clash 混合端口，HTTP 与 CONNECT 都可用）。
实测宿主机侧通过该代理访问维基 API 返回 200。

## 步骤

1. 电脑端把代理端口映射进模拟器（设备 7897 → 主机 7897）：

```powershell
hdc -t 127.0.0.1:5555 rport tcp:7897 tcp:7897
```

模拟器断开重连、或 hdc 服务重启后映射会失效，需要重做。重复执行会报
`[Fail]TCP Port listen failed at 7897`，说明映射还在（设备端已有监听），可直接进行下一步。

2. 应用内设置：更多 → 外观与文字 → 下拉到「高级」→「网络代理」→ 打开开关，
   主机 `127.0.0.1`、端口 `7897`，保存。

3. 同对话框点「测试连接」，直接发一次
   `https://zh.wikipedia.org/w/api.php?action=query&meta=siteinfo&format=json`，
   显示 `HTTP 200 · xxx ms` 即通路成立；失败时显示系统错误码。

## 实现要点

- `WpProxy.apply()` 调用 `connection.setAppHttpProxy()`，是**进程级应用代理**，
  只影响本应用经 `@ohos.net.http` 发出的请求，不改系统全局网络设置。
- 域名交给代理解析，因此绕开本机 DNS 污染，也绕开按 SNI 的阻断。
- 配置持久化在 `wikipedia_store`（`proxyEnable` / `proxyHost` / `proxyPort`），
  `WpStore.init()` 启动时自动重放一次。
- 覆盖范围：本应用所有 `http.createHttp()` 请求（API 取数、正文、图片）。
  WebView 内部请求与系统下载不在此列。

## 何时需要关掉

真机在正常网络下访问维基时，建议在设置里关闭代理，否则所有请求都会尝试连本机 7897。

## 模拟器断网/连不上的排查（2026-12-16 补充）

- 模拟器实际出网走 `eth0`（10.0.2.15，网关 10.0.2.2）；`wlan0` 的 RX/TX 为 0 是正常现象，不代表断网。
- 热启动快照可能带坏网络状态：把 `F:\Application\Emulator\Mate 90 Pro\config.ini` 的 `isHotBoot=true` 改为 `false` 后完全重启模拟器；`hdc shell "ping -c 2 10.0.2.2"` 通即可。
- `hdc rport tcp:7897 tcp:7897` 在 hdc 服务重启/安装新包后可能只剩设备端监听但上游管道已失效（应用日志报连接 127.0.0.1:7897 失败，osErr 111/2300999）。依次执行 `hdc kill` → `hdc tconn 127.0.0.1:5555` → `hdc rport tcp:7897 tcp:7897`，再启动应用即可恢复。
- 维基接口 429 限流时不要连续重试单条接口；`WpHttp` 遇到 429 直接返回，`loadForYou` 批量失败时跳过逐条补请求，等限流窗口过后刷新即可。
