# 开发说明

## 环境

- HarmonyOS SDK API 26，DevEco Studio 5.0+
- 包名 `org.wikipedia.harmony`
- 设备类型 `phone`

## 构建

```powershell
hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=release
```

产物位于 `entry/build/default/outputs/default/entry-default-unsigned.hap`。

## 模拟器

```powershell
hdc list targets
hdc -t 127.0.0.1:5555 install -r entry/build/default/outputs/default/entry-default-unsigned.hap
hdc -t 127.0.0.1:5555 shell aa start -a EntryAbility -b org.wikipedia.harmony
```

## 网络

模拟器实际出网走 `eth0`，`wlan0` 计数为 0 不代表断网。应用内「设置 → 外观与文字 → 高级」支持网络代理和服务端点。

如果设备内需要使用宿主机代理（示例端口 7897）：

```powershell
hdc kill
hdc tconn 127.0.0.1:5555
hdc -t 127.0.0.1:5555 rport tcp:7897 tcp:7897
```

`hdc` 服务重启或重新安装应用后需要重新建立 `rport`。若模拟器热启动后网络异常，可在配置中关闭热启动并冷启动模拟器。

## 接口限流

Wikipedia API 返回 429 时不要连续重试。应用会直接返回限流状态，批量接口失败时不会逐条补请求，稍后刷新即可。