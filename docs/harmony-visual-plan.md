# 鸿蒙视觉层：下一轮工作方案（v3）

> 范围：WikiX（`org.wikipedia.harmony`，API 26）在「还原 Wikipedia iOS / Android」之上的鸿蒙原生化视觉与交互层。
> 原则：系统能力优先。玻璃、弹窗形变、边缘流光、按压光感、握姿全部走系统 API；只有系统确实没有的两项（全屏粒子、指针跟随光晕）才讨论装饰层自绘，且要先拿到授权。

---

## 一、先纠正我前两版的三处错误

| 之前说法 | 事实 | 影响 |
| --- | --- | --- |
| 算力只有三档，没有 ADAPTIVE | `hdsMaterial.MaterialLevel` 是 **EXQUISITE / GENTLE / SMOOTH / ADAPTIVE** 四档、可主动设置；`uiMaterial.MaterialLevel` 才是三档只读 | 双轨：HDS 组件设 ADAPTIVE，ArkUI 自建栏用五档 |
| 「社群 / 推荐给你」不做 | 这是 Wikipedia 新版 Home 的两栏：**Community**（编辑社区内容）与 **For You**（个性化推荐） | 两栏都能做 |
| Petrelgram / 贴吧 Ark / balabala 找不到仓库 | 三个都在 GitHub：`miramira8295/Petrelgram`、`Gmuyaa/TiebaArk`、`hyfdracula/balabala` | 已逐个读 README，结论见第二章 |

---

## 二、五个同类项目的实证

### 2.1 balabala（B 站，`hyfdracula/balabala`）——最该抄的一个

- 100% 鸿蒙原生（HarmonyOS NEXT **API 26** / ArkTS / ArkUI），GPL-3.0，v1.6.1，**零外部 ohpm 依赖**，数据全本机（可选 WebDAV 同步）。
- **光感材质做成分档**：「精美（高饱和原生 HDS 液态玻璃）/ 轻柔（柔和磨砂）/ 流畅（经典实色高帧）」三档；另有**设置底部的沉浸光感强度调节**、**顶层渐变模糊**、**搜索沉浸通透**、**播放页信息区按钮独立光感开关**。
- **弹簧动效体系**：「灵动 / 经典」双档零重启切换；首页条目入场动效（缩放展开 / 微亮落位 / 上浮 / 关闭）；**卡片四态一镜到底无缝形变**（长条 / 双列 / 三列 / 大封面）；**4 帧 GPU 快照深浅色溶解**（支持纯黑 OLED）。
- **悬浮顶栏 / 底栏**：均支持 4 档宽度、上滑自动隐藏、按钮布局互换；全局字体大小与界面缩放独立调节；三级线性马达触感（全局切换 / 点赞确认 / 长按充能）。
- **API 26 分层桌面图标**：`alternateIcons` + `bundleManager.setAlternateIcon`，5 前景 × 10 背景 = 50 款，免重启切换。
- 内核：`AVPlayer` + DASH/回环 MPD 快起播；`PiPWindow` 画中画；`AVSession` 播控中心；`onContinue` 应用接续；弹幕用 `TaskPool` 解 Protobuf 段 + `Canvas` + `DisplaySync` 60/120Hz。
- **可迁移**：三档材质 + 底部强度调节的组合（正好对上你要的「档位 + 可调强度」）；卡片四态一变形的做法（我们可用在 explore 卡 / 文章卡排布切换）；深色溶解（我们切主题时用）；分层图标（WikiX 可出 W 标的多配色变体）；悬浮底栏的「上滑自动隐藏」。

### 2.2 Harmony X（X / 推特，`com.haohaoai0.harmonyx`）

- 目标 API 26，兼容 23，权限含 `INTERNET` + `DETECT_GESTURE`。
- **`HdsTabs` 替代常规底栏**并绑自适应沉浸材质，开 `barOverlap` 悬浮；**`HdsNavigation` 做渐变模糊标题栏**，头像/品牌作为导航内容。
- **智感握姿发帖按钮**：全页面可拖动、监听握持手，不支持时保留上次侧别，避让安全区与底栏。
- **拖动点光源**：按压/拖动开 HDS 点光源照亮边框与内容，拖动时同步缩放。
- 全屏 EntryAbility + 监听系统避让区与导航条避让区。
- **可迁移**：握姿 + 点光源 + 全屏避让这三件套，是我们 V4 直接照搬的模板。

### 2.3 Petrelgram（Telegram，`miramira8295/Petrelgram`）

- Apache-2.0，306 star，1,204 commit；ArkTS/ArkUI + **TDLib**，通过 native N-API 桥接；`libtdjson.so` + `libtgcalls_ohos.so`（约 50MB 预编译进 `entry/libs/arm64-v8a`）。
- 目录分层：`tdkit`（TDLib 桥/客户端/鉴权）、`store`（不可变 store + 订阅）、`pages`、`services`（媒体流、直播后台任务、音频）、`util`、`cpp`（native bridge）。
- 功能面：多账号/文件夹/归档、富文本与相册/贴纸/自定义 emoji/回复转发反应/话题、tgcalls 端到端通话、群通话与直播、Topics & Stories、11 类全局搜索、资料页、隐私与存储设置、深色模式。
- **i18n 三条硬规则**（值得抄进我们的规范）：组件渲染一律 `$r('app.string.x')`，`str()` 返回构建期固定字符串会让切语言不生效；**模块级 `const` 不能存文案**（首次 import 就冻结语言）；**禁止用显示文本做分支判断**（`label.substring(0,2)`、`text.includes('Retry')` 换语言即崩）。
- **可迁移**：这条 i18n 规则正好解释并防止我们上次「换语言后标题栏胶囊仍显示中文」那类问题；另外它的「多账号 + 文件夹 + 归档」是 IM 的骨架，不属于我们范围，只借工程分层。

### 2.4 TiebaArk（贴吧，`Gmuyaa/TiebaArk`）

- Apache-2.0，目标 SDK 26，ArkTS/ArkUI，**全部代码 AI 编写、仍在开发中**（17 commit，诚实标注）。
- 功能表：推荐/关注/热榜/贴吧浏览与搜索；图文发帖、回复、点赞、收藏、关注、签到；图片浏览、视频播放与评论；个人主页、我的帖子与回复、浏览历史；点赞/回复/@/粉丝消息；**外观设置（字号、布局与动效）**；网页登录 + 手动 Cookie 登录，凭据走系统安全存储。
- 协议参考：`aiotieba`（端点、请求签名、数据结构）+ `tbclient.protobuf`（字段号）+ `TiebaLite`（功能组织与交互流程）。
- **可迁移**：重协议 + Cookie 登录的组合；「外观设置只放字号/布局/动效三项」这种克制的设置结构。

### 2.5 YourPipe（YouTube，`Ember5843/YourPipe`）

- GPL-3.0，`com.talon.yourpipe`，v0.7.2，API 22→23。上游 PipePipe 补丁 + yt-dlp/NewPipe 生态解析，自建 `ypstream` 协议，界面原生 ArkUI，接鸿蒙播放、小窗、应用流转。
- **可迁移**：协议层照搬、渲染层重写这一分工。

### 2.6 六条共性

1. **协议照搬、渲染重写**（YourPipe / balabala / TiebaArk / Petrelgram 都是这个分工）。
2. **HDS 优先**：底栏 `HdsTabs`、标题栏 `HdsNavigation`，天然拿到沉浸材质 + 渐变模糊 + 握姿。
3. **握姿是组件属性**，不是自己算；兜底保留上次侧别。
4. **全屏 + 避让区**是沉浸的前提。
5. **点光源是材质开关**（`interactive` / `lightEffect`），不画光斑。
6. **动效分档可切**（balabala 灵动/经典），把「性能档」做成用户可见的开关，而不是藏起来。

---

## 三、Wikipedia iOS / Android 还原清单

以 iOS 新版（Explore 已改名 Home）为主、Android 为辅；现状列是本工程当前状态。

| 模块 | 官方行为 | 我们现状 | 下一轮 |
| --- | --- | --- | --- |
| Home 顶栏 | WIKIPEDIA 字标；右上角方框数字 = **已开标签数**；语言胶囊 | 字标不做（你定的）；浮标已做、语义=标签数；语言胶囊已下拉 | 保持 |
| Home 子栏 | **Community**（featured / top read / in the news / on this day / picture of the day）与 **For You**（兴趣 + 阅读史推荐，首启选兴趣） | 单一混合 feed | 拆两栏；For You 用本地历史 + 兴趣重排 |
| 文章标签 | 多标签、浏览器式切换、可关闭 | 标签栈 + 每篇正文滚动位（持久化 `scrollTop`） | 已做 |
| Search | 顶部搜索、语音、emoji、条目内搜索（高亮 + 上下跳 + 计数） | 搜索 + 条目内查找 + **语音搜索**（CoreSpeechKit 离线识别 + AudioCapturer 喂 PCM） | 已做 |
| Places / Nearby | 地图 + 附近条目 | 有列表（`geoLocationManager`） | 补地图视图 |
| Saved | 多阅读列表/文件夹、离线图文、登录后跨设备同步 | 默认列表 + 离线 + 收藏 | 多列表已有；同步需登录 |
| History / Activity | 阅读历史可清空；新版「活动」含阅读/贡献洞察 | 历史分组 + 清空 + 顶部横滑最近 | 补洞察区块 |
| Settings | Light/Dark/**Black**、字号、语言、图片开关、仅 Wi-Fi、清缓存 | 主题（跟随/浅色/深色/**纯黑**）/字号/语言/图片/离线/材质/触感 | 纯黑已做；仅 Wi-Fi 待补 |
| 文章页 | 目录、字号、语言、保存、分享、图片、相关条目、编辑入口、信息框 | 除编辑外都有 | 编辑需 OAuth，暂缓 |
| Widgets / Insights | 桌面小组件、洞察 | 无 | 独立增量 |
| Onboarding | 首启选兴趣与语言 | 有引导页 | 加兴趣选择喂 For You |

功能面已覆盖八成；缺口都是公开接口可做的。

---

## 四、四组诉求 → 系统能力

### 4.1 沉浸光感

| 诉求 | 系统实现 | 备注 |
| --- | --- | --- |
| 通透毛玻璃、内容隐约可见 | 材质层滤镜（`systemMaterial`） | 高/中算力走滤镜，低算力退化底色+边框 |
| 智能反色 | `ImmersiveOptions.colorInvert` | **只对 `sys.color.*` 生效**；硬编码色不触发，必须先把令牌迁到 sys.color |
| 光随指动 / 点光源 / 材质流光 | `ImmersiveOptions.lightEffect` | 高/中算力，一个开关 |
| 按压弹性 | `interactive` + spring 动画 | 材质形变 + 组件缩放 |
| 标题栏滑动渐变模糊 | `scrollEffectOptions: GRADUAL_BLUR` / `HdsNavigation` | 已上线 ArkUI 版 |

**生效范围（架构约束）**：`systemMaterial` 只在 ① Navigation/NavDestination 标题栏 ② `barPosition=End` 的 Tabs 生效；弹窗族、Slider/Toggle/Select 全页面生效；其他位置设置**不生效**。所以没有「整页玻璃卡片」，卡片层只能 `backgroundBlurStyle`。

### 4.2 空间动效

AlertDialog / CustomDialog / ActionSheet / 菜单由系统自动合成非线性形变与边缘流光，零代码。结论：**把自绘面板全换成系统弹窗族**，不写贝塞尔。

### 4.3 空间化载体

- 悬浮胶囊：`Tabs` + `barOverlap` + `barFloatingStyle` + `ExpandSafeArea`（现有），或迁 `HdsTabs`。
- 智感握姿：`HdsTabs.barFloatingStyle.adaptToHandedness` 零代码；或 `@kit.MultimodalAwarenessKit` 的 `motion.on('holdingHandChanged')`（左/右/双手/未握持），需 `DETECT_GESTURE`，模拟器不支持。官方设计规范：只让「高频且单手难触达」的组件跟手；贴边组件从屏外绕行，底部组件屏内平移；不移动用户正按着的目标。

### 4.4 五档 + 四档

| 轨道 | API | 档位 | 用在哪 |
| --- | --- | --- | --- |
| ArkUI | `uiMaterial.ImmersiveMaterial` + `ImmersiveStyle` | 五档 ULTRA_THIN…ULTRA_THICK；等级三档只读 | 自建 NavDestination 标题栏、底部 Tabs |
| HDS | `hdsMaterial.MaterialLevel` + `SystemMaterialParams` | 四档 EXQUISITE / GENTLE / SMOOTH / **ADAPTIVE** | 若迁 HdsTabs / HdsNavigation |

HDS 没有对应五档厚薄，所以「五档 + 四档」不能同时落在同一组件，只能双轨各取所长。系统「沉浸光感强度」是用户在系统设置里的全局项；应用侧的强度调节做成设置页滑杆（balabala 就是这么放的），不假装能改系统档。

### 4.5 光感粒子、光晕引力

系统只给 Slider 粒子动画，**没有通用粒子组件，也没有指针引力 API**。三条路径：

1. **系统内（默认）**：粒子只在 Slider（字号、阅读进度）；「光晕」用 `lightEffect` 触摸光感 + 按钮缩放牵引。
2. **组件组合（可接受）**：8–12 个小 `Circle` 叠 `Stack`，`animateTo` 做位移/淡出/聚散，不动玻璃、不画位图。用于开屏、悬浮钮、下拉刷新三处。
3. **Canvas 自绘（需授权）**：真正的指针吸附粒子只能在 Canvas 做，违反「不手搓」底线，不默认做。

---

## 五、阶段

**V0 探针（0.5 天）** 诊断页打点：`isImmersiveMaterialSupported()`、`getGlobalMaterialLevel()`、`getMaterialInfo().state/type`、hdsMaterial 可用性、`motion` 支持性；标题栏/底栏/弹窗/卡片四个位置放样张真机核对。

**V1 双轨材质 + 令牌迁移（2 天）** 三档升五档；`app.color.*` → `sys.color.*`（否则反色不触发）；`interactive`/`lightEffect`/`applyShadow`/`materialColor` 变设置项；照 balabala 做三档「精美/轻柔/流畅」预设 + 设置页强度滑杆。

**V2 交互光感（1 天）** 统一按压（材质形变 + spring 缩放 + 三级马达）；Slider 接粒子；点光源只在高/中算力出现。

**V3 动效收口（1 天）** 自绘面板全换系统弹窗族；删 `WpGlassPlate` 死代码；卡片排布切换做「一镜到底」形变。

**V4 载体（2–3 天｜握姿已取消）** 用户拍板不做智感握姿与 `motion.on('holdingHandChanged')`。保留：浮标/浮钮避让安全区与底栏、悬浮胶囊底栏让位；HdsTabs 迁移仅按 ADAPTIVE 材质评估，不再作为握姿前置。

**V5 还原收口** Home 双栏 + 兴趣引导、语音搜索、Black 主题、活动洞察、标签真状态保留、分层桌面图标。
（已完成：Home 双栏「社群 / 推荐给你」+ 基于本机阅读历史的为你推荐；`app.color.* → sys.color.*` 色令牌迁移 13 项（文字/背景/分割线/卡片/芯片/骨架/按压态），品牌蓝 `wp_brand` 保留；`ImmersiveOptions.colorInvert: true` 已在沉浸材质上打开，材料上的文字随明暗自动反色。中文简/繁已在语言页拆成「中文（简体）zh-cn」「中文（繁體）zh-tw」两行，首页标题/摘要/副标题随变体转换。合规项：推荐卡「不感兴趣」写进 `blockedSeeds` 反哺种子；活动页加本周/今日/常读语言洞察卡；标签页保留每篇的正文滚动位，切回接着看。语音搜索已接上：CoreSpeechKit 的离线识别（`@hms.ai.speechRecognizer` createEngine → setListener → startListening → writeAudio → finish）配 AudioCapturer 采 16k 单声道 PCM 实时喂引擎，识别文本直接落进搜索框并自动检索，麦克风权限 reason 走 `mic_reason`；模拟器实测权限弹窗与录制态正常。Black 主题落成设置页第四档「纯黑」：强制深色语义 + 页面底色压到 `#000000`（`pageBg()` 收口 9 处一级页/NavDestination），卡片仍走系统 `list_card` 形成浮层感，`wpTheme=black` 已持久化。兴趣引导补正向反馈：推荐卡加「✓ 已读」写 `readSeeds`（上限 60），`loadForYou` 的种子与候选都跳过已读；负向「✕ 不感兴趣」写 `blockedSeeds`。简繁另加本地兜底表 `WpHz`（台湾译名 API 无简体映射时按字转换），清醒界面不再挂繁体字形。分层桌面图标已有 `background/foreground + layered_image.json`。）

---

## 六、验收

1. 真机 API 26 截图：标题栏透明→模糊、底栏悬浮、弹窗形变、边缘流光、反色各一。
2. 降级矩阵：不支持材质设备、低算力、深色、系统关闭沉浸光感，界面不破相。
3. 性能：常驻材质下列表滚动掉帧 ≤5%；不做全屏模糊。
4. 红线：无自绘玻璃位图；无自绘弹窗面板；粒子若做，仅限批准范围。
5. i18n：按 Petrelgram 三规则跑一遍（`$r` 优先、const 不存文案、不用显示文本分支）。

---

## 七、暂缓（条件未到，不是不做）

| 项 | 卡点 |
| --- | --- |
| 跨设备阅读列表同步 | Wikipedia 登录与同步接口 |
| 文章编辑入口 | 编辑权限 + OAuth |
| 桌面小组件 / 洞察 | 独立增量 |
| 全屏粒子 / 指针光晕 | 需授权放宽「不自绘」 |

---

## 八、执行进展（v4，2026-12-14）

把 v1–v4 里能在**纯系统组件**范围内落地的部分做完，并在模拟器逐项验证。下面按「做完了 / 没做 / 为什么」三类记。

### 8.1 已落地（模拟器实测通过）

| 诉求 | 落地方式（全是系统能力） | 验证证据 |
| --- | --- | --- |
| 沉浸光感强度 | 设置页「沉浸光感」+ 材质页各一条 0–100 滑杆（默认 70，步进 5）→ `AppStorage['wpGlassStrength']`、`wpMatRev` → `WpGlass` 统一换算：mask/材质 alpha、`applyShadow`、`interactive`、`lightEffect` 四档联动 | `.shots/t8.jpeg`：滑杆、右标「标准」、算力说明「EXQUISITE · 高算力：全量光效（点光源 + 材质流光 + 投影）」都在位 |
| 算力自适应 | `getGlobalMaterialLevel()` 实时显示 `EXQUISITE/GENTLE/SMOOTH`（原来写死文案）；`SMOOTH` 自动关 `applyShadow` 与 `lightEffect`，异常回落 `GENTLE` | 同上截图 |
| 智感握姿 | 系统 `FloatingTabBarStyle.adaptToHandedness`（26.0.0），底栏与文章页工具条两处接入，开关 `wpHandOn` | `.shots/t9.jpeg`：底栏胶囊正常；开关见 `.shots/t8.jpeg` |
| 标题栏渐变模糊 | `ScrollEffectType.GRADUAL_BLUR` + `systemMaterial`，首页滚动后标题区呈真实模糊带、内容透出 | `.shots/t16.jpeg` |
| 悬浮胶囊载体 | 系统 `barFloatingStyle`（`barSideMargin 14`、`maskHeight 56`、系统 `systemMaterial`），内容从胶囊下方流过 | `.shots/t11.jpeg`、`t15.jpeg` |
| 二级页收起底栏 | 9 个页面 `onShown/onHidden` 上报 `wpDetailOpen`，pop 也能复位（旧 `didShow` 拦截方案已删） | `.shots/t7.jpeg`（设置页无底栏）、`t9.jpeg`（返回后底栏恢复） |
| 模态收口 | 4 个 `CustomDialog` 改系统面板；阅读列表管理改 `bindSheet` 半模态（`FIT_CONTENT` + `dragBar` + `showClose`） | `.shots/t10.jpeg`、`t13.jpeg`：系统面板 + 深度压暗 + 弹性形变 |
| 仅 Wi‑Fi 加载图片 | `WpNet.unmetered()` + `AppStorage['wpImagesOn']` 结算，正文/HTML 图片统一走这一层 | `.shots/t8.jpeg` 开关在位；结算逻辑在 `WpStore.refreshImages()` |

### 8.2 没做，及原因

1. **文章页 5 个底部面板**（目录/字号/相关条目/阅读列表/语言）：`bindSheet` 同一组件多次绑定只认最后一个，必须重构成「单一 sheet + sheetKind 分发」，涉及 34 处读写点，本轮评估为高风险改动，留给下一轮单独做。
2. **光感粒子 / 光晕引力**：系统仅在 Slider 内建粒子，通用粒子只能 Canvas 自绘，触红线；等用户授权或换组件组合方案（8–12 个 Circle + `animateTo`）。
3. **hdsMaterial / HdsTabs / HdsNavigation**：本机 SDK 里**不存在**这些符号（v1 的判断有误），4.4 里「可迁 HDS」的路径作废。
4. **智能反色的强度联动**：`colorInvert: true` 已常开，但「强度越高越反色」没有系统参数可调，只能应用侧做颜色令牌切换，未做。

### 8.3 新发现的系统行为（写进代码注释，别再踩）

- `Tabs({ index })` 会在底栏收起触发重排时把页签弹回 `index` 值 → 页签必须只用 `controller.changeIndex`，`index` 不要传。
- `NavigationInterception` 只有 `willShow/didShow/modeChange`，**没有 didPop**，页面级显隐只能用 `NavDestination.onShown/onHidden`。
- `connection.setAppHttpProxy` 生效后，**已失败的请求不会自动重试**，要用户点「重新加载」才走代理。
### 8.4 第五轮追加（系统半模态 + 光感层落地）

| 目标 | 落地方式 | 证据 |
|---|---|---|
| 文章页面板全部系统半模态 | 单一 `bindSheet` + `sheetKind` 分发，五个自绘遮罩清零；系统圆角、系统关闭键、系统暗色遮罩、系统形变 | `s5/s6/s8.jpeg` |
| 菜单系统化 | `bindMenu`（`Placement.BottomRight` + 箭头），删手绘卡片与遮罩 | `s7.jpeg` |
| 光随指动 | `PanGesture` 并行手势 → 光心跟随，`localX/localY` 即 vp | `s19.jpeg` |
| 光晕引力 | 冷蓝/纯白径向渐变随触点迁移，`animateTo(WpMotion.base, soft)` | `s19.jpeg` |
| 光感粒子 | 8 个径向小圆沿 8 方向扩散，`460ms EaseOut`，一次手势一次爆 | `s19.jpeg` |
| 按压点光源 | `WpPressable` 触点径向光斑 + `systemMaterial` 叠层 | `s35.jpeg`（无残留） |
| 智能反色分档 | `开关 ∧ 强度>0 ∧ 薄档`，设置页四态文案 | `s30.jpeg` |
| 边缘流光（半模态） | `WpEdgeFlow` 光尾模式：渐变光尾沿面板上边缘滑行 900ms（`translate`）+ 边缘底光亮起再熄灭，`overlay` 挂在系统半模态内容，hitTest None；深色下换成 `#B7D2FF` | `f1.jpeg`（游走中）、`f2.jpeg`（熄灭后无静态边框）、`d2.jpeg`（深色） |
| 边缘流光（满圈） | 同一组件的 `ring` 模式：上/右/下/左四条渐变光条按序点亮（230ms 步长、亮 110 / 灭 160，`animateTo` 淡入淡出），挂在**悬浮胶囊工具条**（`bottomBar` 的 `Tabs.overlay`，`vpW-48 × 54` 与 `barSideMargin:24` 对齐，胶囊重新浮出时触发一轮）与**参考文献浮动卡** | `q2.jpeg`（上边）、`q4.jpeg`（左边） |

硬约束仍成立：零 Canvas、零手绘玻璃条、零 emoji，图标全 `sys.symbol.*`。系统 bottom sheet 左右/下沿贴屏没有可见面，所以「满圈」落在自有浮层上，而不是 sheet 本体。
