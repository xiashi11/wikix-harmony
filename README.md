# WikiX

Wikipedia 的 HarmonyOS 原生客户端，使用 ArkTS 与 ArkUI 声明式开发。非官方项目。

![WikiX](docs/screenshots/explore.jpg)

## 功能

- 首页：社群 / 推荐给你、每日精选、新闻、历史上的今天、每日图片、随机条目
- 已保存：所有条目、收藏列表、发现推荐列表
- 阅读：原生正文排版、目录、字号与主题、条目内查找、图片查看器、离线保存、繁简切换、64 种语言
- 搜索：语音输入、建议、历史
- 活动：近 30 天阅读与保存统计、热门分类、浏览历史
- 其他：附近条目、阅读洞察、兴趣领域、桌面卡片、通知与提醒
- 账号：登录、阅读列表同步、编辑、讨论页、监视列表、我的贡献、用户页与用户讨论、修订历史
- 系统：沉浸材质与手势底栏、深色模式、深链、系统分享、代理设置

## 下载

安装包见 [Releases](https://github.com/xiashi11/wikix-harmony/releases/latest)。

发布包为未签名 release HAP，仅适合模拟器安装；真机需要自行在 DevEco Studio 中签名。

## 更新说明

各版本变更见 [CHANGELOG.md](CHANGELOG.md)。

## 构建

环境：DevEco Studio 5.0 及以上，HarmonyOS SDK API 26，手机设备。

```powershell
hvigorw assembleHap --mode module -p product=default -p buildMode=release
```

产物：`entry/build/default/outputs/default/entry-default-unsigned.hap`

## 网络

应用直接访问 `*.wikipedia.org`。无法直连时，可在「设置 → 外观与文字 → 高级」配置网络代理或服务端点。仓库内的 `tools/wiki-proxy.js` 提供单文件反代的示例：

```powershell
node tools/wiki-proxy.js 8123 127.0.0.1 7897
hdc rport tcp:8123 tcp:8123
```

## 目录

```
entry/src/main/ets/
├── entryability/  应用入口与安全区
├── common/        网络、代理、导航、动效与通用工具
├── model/         数据模型、API、本地存储
├── components/    通用组件
├── pages/         主页面与页签
├── view/          各功能页面
└── work/          后台任务
docs/              开发说明、图标与截图
tools/             本地代理脚本
```

## 许可

代码按 [GPL-3.0](LICENSE) 发布。条目内容来自 Wikipedia，按 CC BY-SA 4.0 授权；Wikipedia 是 Wikimedia Foundation 的商标，本项目与之无隶属关系。