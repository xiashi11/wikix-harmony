# WikiX

Wikipedia 的 HarmonyOS 原生客户端。界面、导航、列表、底栏全部由 ArkTS + ArkUI 声明式构建，不使用 WebView 承载页面骨架；材质与动效取鸿蒙系统的原生能力，不自绘玻璃、不模拟控件。

<p align="left">
  <img src="docs/logo/wikix-icon-light.svg" width="96" alt="WikiX icon">
</p>

> 非官方应用。与 Wikimedia Foundation 无隶属关系，名称与图标为本项目自有设计；条目内容来自 wikipedia.org，按 CC BY-SA 4.0 授权使用。

## 截图

| 探索（深色） | 条目页 | 更多 | 首启引导 |
| --- | --- | --- | --- |
| ![](docs/screenshots/01-explore-dark.png) | ![](docs/screenshots/02-article.png) | ![](docs/screenshots/03-more.png) | ![](docs/screenshots/04-onboarding.png) |

## 特性

**原生架构**

- 五页签主界面由系统 `Tabs` + `Navigation` 承载，二级页各自独立滚动、独立返回栈
- 图标全部使用 `SymbolGlyph($r('sys.symbol.*'))` 系统符号，与系统图标同源、同一套字重与对齐
- 颜色、圆角、间距、字号收敛为一套设计令牌（`base` / `dark` 两份 color.json），深浅色随系统切换
- 状态栏与导航栏全透明，安全区由 display 换算，逐页避让

**沉浸材质**

- 底栏是系统悬浮页签：`barFloatingStyle({ systemMaterial: ImmersiveMaterial })`，折射、边缘高光、阴影、沉降遮罩全由系统合成；左右 14vp 边距、64vp 高度
- 上滑收起、下滑浮现：`barHeight` 动画 + 隐藏时同时撤掉 `barFloatingStyle`，不留底板残影
- 二级页标题栏走 `scrollEffectOptions: { scrollEffectType: GRADUAL_BLUR }`，内容滚到栏下才渐显模糊
- 「界面材质」档位（轻薄 / 标准 / 厚重）映射到 `uiMaterial.ImmersiveMaterial` 的 THIN / REGULAR / ULTRA_THICK，改完即时生效并持久化

**阅读**

- 条目正文：脚注、表格、图集、信息框原生排版，简体优先（`variant=zh-cn`），可切繁简
- 目录浮层章节跳转、字号 80%–160%、五种阅读主题（跟随 / 浅色 / 棕褐 / 深色 / 纯黑）
- 条目内查找：命中词高亮、上下跳转、命中计数
- 图片查看器：翻页、双击与双指缩放、图注跟随、保存到相册
- 保存离线版本：正文以 JSON 快照落盘，断网时按原生排版回放
- 65 种内容语言切换，条目内可跳到同主题的其他语言版本

**系统集成**

- 系统分享面板（Share Kit）、安全控件 `SaveButton` 存图
- Deep link：`wikipedia://article?title=…&lang=…`
- 桌面卡片（2×4 / 4×4）展示每日精选，随系统深浅色
- 每日探索提醒：优先系统提醒代理，失败退化为 WorkScheduler + 本地通知
- 附近条目：系统定位 + geosearch，按距离排序
- 动效 / 触感 / 材质三套预置令牌，全部即时生效

**未实现**

- Wikimedia OAuth 登录与编辑。需要注册 OAuth 客户端与回调，条目编辑请在浏览器中进行。

## 环境

- HarmonyOS 6.0.0 (API 20) 及以上，`deviceTypes: ["phone"]`
- 包名 `org.wikipedia.harmony`，版本 1.0.0 (1000000)
- DevEco Studio 5.0 及以上；本项目在 API 26 SDK 上构建

## 构建

```powershell
# 工程根目录
hvigorw assembleHap --mode module -p product=default

# 或使用 DevEco Studio 的构建工具链
devecocli build
```

产物：`entry/build/default/outputs/default/entry-default-signed.hap`

仓库内 `build-profile.json5` 未内置 `signingConfigs`。真机安装需要用你自己的调试证书签名（DevEco Studio → File → Project Structure → Signing Configs → Automatically generate signature）；未签名 HAP 只能在模拟器安装。

```powershell
hdc install -r entry\build\default\outputs\default\entry-default-signed.hap
hdc shell aa start -a EntryAbility -b org.wikipedia.harmony
```

## 网络

应用直接调用 `*.wikipedia.org` 的 MediaWiki REST / Action API。若所在网络无法直连，可在「设置 → 外观与文字 → 高级 → 服务端点」填入自建反代地址，仓库内提供一份单文件实现：

```powershell
node tools/wiki-proxy.js 8123 127.0.0.1 7897   # 监听 8123，经本机 HTTP 代理出网
hdc rport tcp:8123 tcp:8123                     # 设备侧指回主机
```

代理路由：`/{lang}/api|w/...` → `https://{lang}.wikipedia.org/...`，`/img/{host}/{path}` → `https://{host}/{path}`。

## 目录

```
entry/src/main/ets
├── entryability/EntryAbility.ets   # 全屏布局、安全区、主题初始化
├── common/                         # Http、NavPathStack、HTML 构建、Web 桥、动效与触感令牌
├── model/                          # 数据模型、API、preferences 持久化、离线缓存
├── components/WpCommon.ets         # 通用区块、空态、骨架
├── pages/MainPage.ets              # Navigation + 五页签 + 悬浮底栏
└── view/                           # 探索 / 搜索 / 保存 / 历史 / 更多 / 条目 / 设置 / 语言 / 关于 / 图片
```

## 下载与上架材料

- 安装包：`dist/wikix-release/01-package/WikiX-1.0.0-unsigned.hap`（1.43 MB，**未签名**，仅模拟器可装）
- 完整材料包：`dist/WikiX-1.0.0-上架材料.zip`——图标（1024 / 圆角 / 512 / 216 / 透明前景 / SVG）、4 张真机截图、一句话与短/标准/长描述、包信息与权限清单、隐私说明、GPL 全文
- 说明：`dist/wikix-release/上架说明.md`（各渠道字段对照、签名流程）

## 许可

代码以 [GNU General Public License v3.0](LICENSE) 发布。

条目内容、图片来自 Wikipedia，由全球志愿者以 CC BY-SA 4.0 撰写与授权，著作权归原作者所有；本项目仅作为阅读客户端，不修改条目内容。「Wikipedia」「维基百科」为 Wikimedia Foundation 的商标，本项目为非官方第三方客户端，不使用其官方标识。
