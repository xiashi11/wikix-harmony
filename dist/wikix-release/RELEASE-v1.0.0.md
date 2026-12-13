Wikipedia 的 HarmonyOS 原生客户端。ArkTS + ArkUI 全声明式构建，系统原生组件与沉浸材质，深浅色随系统。

> 非官方应用，与 Wikimedia Foundation 无隶属关系。条目内容来自 wikipedia.org，按 CC BY-SA 4.0 授权。

| 探索（深色） | 条目页 |
| --- | --- |
| ![探索](https://raw.githubusercontent.com/xiashi11/wikix-harmony/main/docs/screenshots/01-explore-dark.png) | ![条目](https://raw.githubusercontent.com/xiashi11/wikix-harmony/main/docs/screenshots/02-article.png) |

| 更多 | 首启引导 |
| --- | --- |
| ![更多](https://raw.githubusercontent.com/xiashi11/wikix-harmony/main/docs/screenshots/03-more.png) | ![引导](https://raw.githubusercontent.com/xiashi11/wikix-harmony/main/docs/screenshots/04-onboarding.png) |

## 这一版有什么

**原生界面**

- 五页签主界面由系统 `Tabs` + `Navigation` 承载，二级页独立滚动、独立返回栈
- 底栏是系统悬浮页签：`barFloatingStyle` + `ImmersiveMaterial`，折射、边缘高光、阴影与沉降遮罩由系统合成；上滑收起、下滑浮现
- 图标全部取自 `SymbolGlyph` 系统符号库，与系统图标同一套字重与对齐
- 设置里的「界面材质」三档直连 `ImmersiveMaterial` 的 THIN / REGULAR / ULTRA_THICK，全局即时生效
- 深浅色随系统，状态栏与导航栏全透明，安全区逐页避让

**阅读**

- 条目正文原生排版：脚注、表格、图集、信息框
- 简体优先，可切繁简；65 种内容语言，条目内可跳同主题其他语言版本
- 目录浮层跳章节、字号 80%–160%、五种阅读主题
- 条目内查找（命中高亮 + 跳转 + 计数）
- 图片查看器：翻页、双击与双指缩放、保存到相册（系统安全控件）
- 离线条目：正文快照落盘，断网按原生排版回放

**系统集成**

- 系统分享面板、`wikipedia://article?title=…&lang=…` 深链
- 桌面卡片（2×4 / 4×4）每日精选
- 每日探索提醒：系统提醒代理，失败退到 WorkScheduler + 本地通知
- 附近条目：系统定位 + geosearch 按距离排序

**没做的**

Wikimedia OAuth 登录与条目编辑。编辑请在浏览器中进行。

## 安装

⚠️ 本包**未签名**（`entry-default-unsigned.hap`，1,498,427 字节，SHA-256 `48670A3724E82C444B08FAFF40E45A747A7D3C9C79CFABC25F74BF6ABB1FAD50`）。HarmonyOS 校验签名，**真机装不上，仅模拟器可用**。

真机装法：clone 仓库后用 DevEco Studio 打开，`File → Project Structure → Signing Configs` 勾选自动生成签名（需登录华为账号），再 `Build → Build Hap(s)`，得到 `entry-default-signed.hap`：

```powershell
hdc install -r entry\build\default\outputs\default\entry-default-signed.hap
hdc shell aa start -a EntryAbility -b org.wikipedia.harmony
```

## 环境

- HarmonyOS 6.0.0（API 20）及以上，手机
- 包名 `org.wikipedia.harmony` · 版本 1.0.0（1000000）
- 权限仅：网络、网络状态、振动、代理提醒、定位（使用中，仅用于附近条目）
- 国内网络直连 wikipedia.org 可能不通，可在「设置 → 外观与文字 → 高级 → 服务端点」填自建反代；仓库内 `tools/wiki-proxy.js` 是一份单文件实现

## 许可

代码 GPL-3.0。条目与图片由全球志愿者以 CC BY-SA 4.0 授权，著作权归原作者所有；本应用仅作阅读客户端，不修改内容。「Wikipedia」「维基百科」为 Wikimedia Foundation 的商标。

完整上架材料（图标 1024/圆角/多尺寸/透明前景、4 张截图、描述文案、隐私说明）见仓库 `dist/` 目录。
