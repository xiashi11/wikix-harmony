# WikiX 交接单（新对话从这里开始）

> 这份文件是给下一位接手的人（或 AI）看的。读完它，就不需要再去翻聊天记录。
> 方案正文在 `docs/harmony-visual-plan.md`（v3），本文件只记录**当前进度、口径、坑**。

## 1. 项目定位

- 工程根：`F:\Application\DevEco git`
- 包名：`org.wikipedia.harmony`，应用名 WikiX
- 目标：把官方 Wikipedia 客户端（iOS / Android 两个 GitHub 项目）的功能、操作逻辑、画面在 HarmonyOS 上复刻，再叠加鸿蒙原生的沉浸材质与空间动效。
- **硬规则（用户反复强调，违反会被退回）**：只用系统原生组件与沉浸材质，**禁止 Canvas 自绘玻璃条**；不要自行发挥，对标同类移植项目（Harmony X、YourPipe、Petrelgram、balabala、TiebaArk）的实际做法；图标一律用 `sys.symbol.*`，不许用 emoji；简繁中文必须真正分开，不许混排。

## 2. 构建与产物

版本号 **固定 1.2.0 / versionCode 1200000**（用户明确本轮不升）。`signingConfigs: []`，所以产物永远是未签名包 `entry-default-unsigned.hap`。

```powershell
# 构建（debug）
& "C:\Users\admin\AppData\Local\Huawei\DevEcoStudio26.0\deveco-code\v1\cache\bin\devecocli.cmd" build
# 构建（release）
& "C:\Users\admin\AppData\Local\Huawei\DevEcoStudio26.0\deveco-code\v1\cache\bin\devecocli.cmd" build --build-mode release
```

- 产物路径：`entry\build\default\outputs\default\entry-default-unsigned.hap`
- 归档位置：`dist\wikix-release\01-package\WikiX-1.2.0-unsigned.hap`
- 当前包：853,194 B，SHA-256 `D2041D89473921C071D61E30ED140EC2AC983B101F3C9DA4FA4100B670F7BCD7`（2026-12-14 release 构建，含沉浸光感强度、智感握姿、仅 Wi‑Fi、弹窗收口、Tabs index 修正）
- 交付方式：`present_files` 提交 hap 文件；截图/视频走 RichMediaCard

## 3. 模拟器与真机验证链

- hdc：`F:\Application\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe`
- 设备：模拟器 `Mate 90 Pro`，`127.0.0.1:5555`，HarmonyOS 7.0.0(26.0.1)，API 26
- UI 自动化：`devecocli ui click|layout|screenshot --device 127.0.0.1:5555`，坐标系 1280×2832

```powershell
& $hdc -t 127.0.0.1:5555 install -r "F:\Application\DevEco git\dist\wikix-release\01-package\WikiX-1.2.0-unsigned.hap"
& $hdc -t 127.0.0.1:5555 shell "aa force-stop org.wikipedia.harmony"
& $hdc -t 127.0.0.1:5555 shell "aa start -a EntryAbility -b org.wikipedia.harmony"
# 抓过渡中间帧（比 ui screenshot 快很多，每帧约 60ms）
& $hdc -t 127.0.0.1:5555 shell "snapshot_display -f /data/local/tmp/a0.jpeg"
& $hdc -t 127.0.0.1:5555 file recv /data/local/tmp/a0.jpeg "F:\Application\DevEco git\.shots\a0.jpeg"
```

- 网络：模拟器走宿主代理，映射失效就重做 `& $hdc -t 127.0.0.1:5555 rport tcp:7897 tcp:7897`（宿主 Clash 混合端口 7897，应用侧 `WpProxy.apply()` → `connection.setAppHttpProxy`）。首页出现「内容加载失败」基本都是这个映射掉了，不是代码问题。
- `hdc` 每次调用建议显式带 `-t 127.0.0.1:5555`，多设备时不带会歧义。

## 4. 已完成（都已模拟器实测）

- **首页**：双栏「社群 / 推荐给你」、每日精选特色卡（收藏 + 换一条悬浮钮）、历史上的今天、右上标签浮标（真实标签数）、语言胶囊下拉、浮岛胶囊底栏（内容从下方流过）。
- **简繁真正分开**：语言页简体/繁体两条独立入口；首页标题、摘要、副标题、推荐栏文案全部跟随 `variant`；API `converttitles` 失败时用 `WpHz` 本地繁→简兜底（约 250 组字对）。
- **材质与光感**：五档厚度（ULTRA_THIN / THIN / REGULAR / THICK / ULTRA_THICK），四档算力效果（EXQUISITE / GENTLE / SMOOTH / ADAPTIVE）自动按设备性能选；标题栏随滚动从透明到模糊（`ScrollEffectType.GRADUAL_BLUR` + `systemMaterial`）；色令牌大量迁到 `sys.color.*`。
- **主题四档**：跟随系统 / 浅色 / 深色 / 纯黑（`#000000`）。
- **标签页**：真状态显示、正文滚动位 `scrollTop` 随 `persistTabs` 落盘、右上 ＋/数字/⋮ 与官方一致。
- **搜索**：语音搜索接入 `WpVoice.ets`（`@hms.ai.speechRecognizer` + AudioCapturer 喂 PCM），麦克风按钮用 `sys.symbol.mic` / 录制态 `sys.symbol.square_fill`。
- **推荐交互**：✕ 不感兴趣持久化（`blockedSeeds`）、✓ 已读持久化（`readSeeds`，上限 60）。
- **活动页**：洞察卡（本周阅读 / 今日 / 常读语言）。
- **页签切换过渡**：见下节，这是最近修的一条。
- **沉浸光感强度（本轮新增）**：设置页 / 材质页都有 0–100 滑杆（步进 5，默认 70），`WpGlass.wpGlassStrength()` 统一读取，滑杆改值即时写 `AppStorage['wpGlassStrength']` 与 `wpMatRev`，材质、底栏 mask 的 alpha 一起重算；算力档由 `getGlobalMaterialLevel()` 实时显示为 `EXQUISITE·高算力 / GENTLE·中算力 / SMOOTH·低算力`，强度为 0 时自动关闭 `interactive` 与 `lightEffect`。
- **智感握姿（本轮接回）**：`FloatingTabBarStyle.adaptToHandedness`（since 26.0.0，系统原生，无需 DETECT_GESTURE），开关 `wpHandOn` 默认开；底栏与文章页工具条两处都接了。模拟器上实测底栏正常显示、不误伤。
- **仅 Wi‑Fi 加载图片（本轮新增）**：`WpNet.unmetered()` 读 `connection.getDefaultNetSync()` + `getNetCapabilitiesSync()`，BEARER_WIFI/BEARER_ETHERNET 视为不计流量；结算结果写 `AppStorage['wpImagesOn']`，正文与 HTML 图片都吃这一层；`onForeground()` 重算一次。
- **弹窗收口（本轮）**：服务端点 / 网络代理 / 新建列表 / 重命名 4 个 `CustomDialog` 由 `customStyle: true` 改为系统面板（去掉自绘底色与 20vp 圆角），列表管理面板由「自搭 `#66000000` 遮罩 + 手动 move 过渡 + 手写顶部圆角」改为系统半模态 `bindSheet(height: SheetSize.FIT_CONTENT, dragBar, showClose)`，空间形变与边缘流光交给系统。
- **二级页收起底栏（本轮改法）**：不再靠 `NavigationInterception.didShow`（**SDK 没有 didPop**），改为 9 个二级页各自 `.onShown(() => wpDetailOpen=true)` / `.onHidden(() => wpDetailOpen=false)`，pop 也能复位；已在模拟器验证「进设置页底栏收起、返回后底栏恢复」。
- **脏标签一次性清理（本轮）**：`WpStore.sweepStaleTabs()` 用 `tabsSwept` 门闩，首次启动删掉标题形如 `^\d{3,4}\s*年?$` 的历史遗留标签（如「1995年」）。

## 5. 最近一轮修的关键点（页签切换无动画）

现象：探索/保存/搜索/活动切换正常，唯独点「更多」直接蹦出来。

根因：`MainPage.ets` 里 `tabItem()` 的 onClick 先用 `animateTo` 改 `this.activeTab`，而 Tabs 构造写的是 `index: this.activeTab`。**直接改 `index` 切页签不产生动画**（SDK 文档明写），`changeIndex` 再来一次也没用——页面已经硬切过去了。

改法（现已落地，别再改回去）：
1. `Tabs({ index: this.bootTab, controller })`，`bootTab` 在 `aboutToAppear` 里取一次初值，此后永不变化。
2. 切换只走 `this.tabsController.changeIndex(index)`（**只有一个参数**，API 26 没有 `useAnimation` 参数，写两个会编译报错）。
3. `activeTab` 只作为底栏指示器状态。
4. `animationDuration(WpMotion.base)`（240ms，原为 160ms）。
5. 八个二级页 `systemTransition` 保持 `NavigationSystemTransitionType.SLIDE_RIGHT`，`WpImagePage` 保持 `FADE`——这些是用户认可的现状，**不要再统一改成 DEFAULT**。

## 5.1 本轮又修掉的两个坑（都很隐蔽）

**坑 A：`Tabs({ index })` 会在重建时把页签弹回 0。** 之前 `Tabs({ index: this.bootTab, controller })`，`bootTab` 恒为 0。当底栏因为「进入二级页」收起（`detailOpen` 变 true → `.barHeight(0)` + `.barFloatingStyle(undefined)`）触发 Tabs 重新布局时，`index` 参数被重新套用，页签从「更多」直接跳回「探索」，用户看到的是「点了外观与文字却回到首页」。**改法：Tabs 不再传 `index`，只用 `controller`；`bootTab` 只保留给 `WpNav.bind()` 绑定初始栈。** 验证方式：hilog 打点，若看到 `settingsShown` 之后紧跟 `tabChange 0`，就是这个坑。

**坑 B：`onShown/onHidden` 必须写在 `NavDestination` 上、且在 `.systemTransition(...)` 之后不影响顺序**；旧代码用 `NavigationInterception.didShow` 拦截 pop 永远不触发，导致 `wpDetailOpen` 一直是 true、底栏在二级页返回后彻底不回来。

```powershell
# 复现验证（一步都不能省）
& $hdc -t 127.0.0.1:5555 shell "uitest uiInput click 1057 2650"   # 更多
& $hdc -t 127.0.0.1:5555 shell "uitest uiInput click 551 1130"    # 外观与文字（坐标取 layout 矩形中心）
& $hdc -t 127.0.0.1:5555 shell "uitest dumpLayout -p /data/local/tmp/l.json"
```
`dumpLayout` 里看两处就能判定：`TabBar` 的 bounds 若是 `[0,2804][1280,2832]`（高 28px）说明已收起；若内容里还是首页文案说明页签被弹回。

## 6. 未闭环 / 待办

- **文章页 5 个手绘底部面板仍未收口**：目录 / 字号 / 相关条目 / 阅读列表 / 语言（`WpArticlePage` 里 `showToc/showFont/showRelated/showLists/showLangs`），还是自搭 `#66000000` 遮罩 + 线性 `TransitionEffect.move` + 手写顶部圆角。想做系统半模态，`bindSheet` 必须换成「单一 sheet + `@State sheetKind` 分发」，因为**同一组件多次 `bindSheet` 只有最后一个生效**；34 处读写点，改动面大，本轮评估后未动。
- **光感粒子 / 光晕引力**：系统无通用 API（只有 Slider 带粒子）；要么用 8–12 个 `Circle` + `animateTo` 组合，要么维持不做——需用户授权放宽「不自绘」。
- **`WpPressable` 仍是 linearGradient 手绘高光**，没换成系统材质 / `lightEffect`。
- **智能反色的强度联动未做可视化验证**（`colorInvert: true` 已生效，但「强度越高越容易反色」只写在文档里）。
- 语音搜索「识别文本 → 回填 → 自动检索」在模拟器无真实麦克风输入，**只能真机验证**。
- 原版 Android 麦克风在搜索框**内部**右侧；当前是框外独立圆钮（`Search` 组件无尾部插槽，要内嵌得换 `TextInput` 自绘）。等用户定。
- 推荐栏会出现「与 / 和」两种译名的同主题条目各一条，字符级去重合不掉。
- 历史上的今天点进去曾跳到标题栏年份而不是具体日期（前一轮修过，需回归验证）。
- **注意**：调试时清空过设备偏好文件（`wikipedia_store`），模拟器上的保存列表/端点/代理配置被重置；重装新包后需要重新在设置里打开「网络代理 127.0.0.1:7897」，否则首页会停在「内容加载失败」。

## 7. 关键文件

```
entry/src/main/ets/common/WpGlass.ets         沉浸材质核心：五档厚度 / 四档算力 / 光感强度 / mask 与标题栏材质
entry/src/main/ets/common/WpNet.ets           仅 Wi‑Fi 判定（getDefaultNetSync + getNetCapabilitiesSync）
entry/src/main/ets/common/WpProxy.ets         应用级 HTTP 代理（connection.setAppHttpProxy）
entry/src/main/ets/pages/MainPage.ets          五个页签 + 标题栏 + 浮岛底栏 + pageMap
entry/src/main/ets/common/WpNav.ets            页面跳转入口（openSettings 等）
entry/src/main/ets/common/WpMotion.ets         动效/触感令牌（preset: lite|standard|soft|low）
entry/src/main/ets/common/WpVoice.ets          语音搜索全链路
entry/src/main/ets/common/WpHz.ets             繁→简本地兜底字表
entry/src/main/ets/model/WpStore.ets           偏好、保存、历史、标签、推荐已读/屏蔽、主题
entry/src/main/ets/view/WpExploreTab.ets       首页（社群 / 推荐给你）
entry/src/main/ets/view/WpSearchTab.ets        搜索（含麦克风）
entry/src/main/ets/view/WpMoreTab.ets          更多（入口列表）
entry/src/main/ets/view/WpSettingsPage.ets     外观与文字（主题四档、动效、端点、代理）
entry/src/main/ets/view/WpLanguagePage.ets     内容语言
entry/src/main/ets/view/WpMaterialPage.ets     界面材质（五档 + 算力档）
entry/src/main/ets/view/WpTabsPage.ets         标签页网格
```

应用偏好文件（设备侧）：`/data/app/el2/100/base/org.wikipedia.harmony/haps/entry/preferences/wikipedia_store`

## 8. 坐标速查（1280×2832）

底栏：探索 `(170,2650)`、保存 `(400,2650)`、搜索 `(640,2650)`、活动 `(900,2650)`、更多 `(1057,2650)`
首页：标签浮标 `(802,235)`、语言胶囊 `(1030,235)`、社群 chip `[70,734,633,867]`、推荐给你 `[647,734,1210,867]`
更多页：外观与文字 `(551,1130)`；搜索页麦克风 `(1144,444)`

## 9. 踩过的坑（省时间用）

- 本机 **Bash 工具禁用**，全部用 PowerShell 工具；`&&` 只有 PS7 才支持。
- `devecocli run` 报 `crash_log` 往往是设备上旧崩溃日志，别当成新问题；可靠做法是 `hdc install -r` + `aa force-stop` + `aa start`。
- `devecocli ui screenshot` 偶发 `Screenshot was not created on device`，重试即可；PNG 常大于 5MiB，直接 `Read` 之前要先缩放。
- `ui click` 偶发点在父容器上（按钮矩形边界外），坐标取 `ui layout` 矩形的中心。
- 连按两次 `Back` 会退出应用，要重新 `aa start`。
- `WpStore.prefs.getSync(key, '')` 必须带默认值。
- `abilityAccessCtrl.PermissionRequestResult` 不是可导出成员。
- CoreSpeechKit 在 `sdk\default\hms\ets\api\`，不在 openharmony 侧——之前误判过「SDK 没有」，别再重复。
- 系统色/符号清单：`F:\Application\DevEco Studio\sdk\default\openharmony\toolchains\id_defined.json`（`sys.color.*` 4153 个符号名以此为准）。
- **`uitest uiInput click x y` 用设备像素**（1280×2832），但 `Read` 看到的截图被缩到 829×1834，从截图估坐标要乘以 1.544；坐标一律先 `dumpLayout` 取矩形中心。
- 频繁 `Read` 同一张 3MB 级截图容易 `tool call timeout`，重试一次即可；`.shots` 下的 jpeg 已经是缩过的。
- 清偏好做干净验证：`& $hdc ... shell "rm -f /data/app/el2/100/base/org.wikipedia.harmony/haps/entry/preferences/wikipedia_store"`（会重置保存列表/代理/语言，慎用）。
- 代理是否真生效，看 hilog `WpHttp request failed` 里的 `tryConnIp`：若是被污染的 IP（如 `31.13.x.x`）说明请求没走代理；`WpProxy: proxy on ...` 之后重新点「重新加载」才会用新配置。

## 10. 2026-12-14 第五轮：系统半模态收口 + 光感层实机打通

### 10.1 本轮改动（均已实机验证）

| 项 | 做法 | 证据 |
|---|---|---|
| 文章页五面板 | 五个 flag + 四段自绘遮罩（`#66000000` + `TransitionEffect.move`）全删，改**单一 `bindSheet` + `sheetKind` 分发**（toc/font/related/lists/langs）；`sheetHeight()` 按 kind 给 58%/62%/56%/56%/38%，`dragBar`/`showClose`/`preferType: BOTTOM`/`blurStyle COMPONENT_THICK`；`onDisappear` 复位 | `.shots/s5.jpeg`（目录）、`s6.jpeg`（字号）、`s8.jpeg`（相关条目）、`s33.jpeg`（release 包内目录） |
| 右上「更多」与条目「更多操作」 | 改系统 `bindMenu`（`Placement.BottomRight` + `enableArrow`），删 `#33000000` 手绘遮罩与自绘菜单卡 | `.shots/s7.jpeg` |
| 手写 ✕ | 5 个 sheet builder 头部 `Text('✕')` 删除（系统 sheet 自带关闭键），5 个 builder 的 `backgroundColor + borderRadius` 删除 | `s5/s6/s8` 中只剩系统 ✕ |
| WpAura 光感层 | 新建纯渲染组件（`@Prop px/py/alpha/burst`），冷蓝 (浅色) / 纯白 (深色) 双套径向光晕 + 8 粒子扩散；根节点 `hitTestBehavior(HitTestMode.None)` | `s19.jpeg` |
| 手势驱动 | MainPage 根 Stack 用 `parallelGesture(PanGesture)`，`fingerList[0].localX/localY`（已是 vp）驱动光心与粒子；`auraArmed` 门闩保证一次手势只爆一次 | `s19.jpeg`、`s29.jpeg`(可点) |
| 智能反色 | `WpGlass` 新增 `wpSmartInvert()` / `wpInvertState()`；`colorInvert = 开关 ∧ 强度>0 ∧ (ultraThin|thin)`；设置页新增 Toggle + 四态状态行 | `s30.jpeg` |
| WpPressable | 手绘 `linearGradient` 高光 → `systemMaterial(wpImmersiveMaterial())` 叠层 + 触点径向「按压点光源」，两层 `HitTestMode.None`，overlay 用 `visibility` 而非 `opacity` 防残留 | `s35.jpeg`（无残留白斑） |
| 边缘流光 | 新建 `WpEdgeFlow`：240vp 线性渐变光尾沿面板上边缘滑行（`translate` 900ms 走完）+ 整条边缘低透明度亮起再淡出，`overlay` 挂在 sheet 内容上（`Alignment.TopStart`），hitTest None | `.shots/f1.jpeg`（开阔亮）、`f2.jpeg`（1.2s 后自然熄灭） |
| 按压点光源坐标 | `WpPressable` 的 `lx/ly` 由 `event.touches[0].x/y`（物理像素）改为 `px2vp()`，光斑回到手指真实位置 | `.shots/s35.jpeg` 无残留 |
| 产物 | release 包 `dist/wikix-release/01-package/WikiX-1.2.0-unsigned.hap`，870,726 B，SHA-256 `E764936164BEB94FCCA1B542823EB238A9912A614391C3B61643F94AF0EC976A` | — |

### 10.2 三个致命坑（务必记住）

1. **`$$this.x` 在本工程/API 26 运行时崩**：编译通过，打开文章页即 `ReferenceError: $$this is not defined`（faultlog `jscrash-org.wikipedia.harmony-*.log`）。凡 `bindSheet`/`bindMenu` 的 isShow 一律用**普通布尔 + `onDisappear` 回调**复位。
2. **`onTouch` 挂全屏叠层或页面根会吞子节点点击**：`WpAura` 最初自带 `onTouch` + `Transparent`，结果「更多 → 外观与文字」点了没反应。最终改为**纯渲染组件**（`HitTestMode.None`）+ 页面根 `parallelGesture`，点击与光晕同时成立。
3. **`TouchObject.x/y` 是物理像素，布局是 vp**（本机 640×1416 vp / 1280×2832 px，密度 2）。若用 `event.touches[0].x/y` 直接 `translate`，光晕会落到屏幕外；`GestureEvent.fingerList[0].localX/localY` 本身就是 vp，优先用这个。

### 10.4 第六轮：满圈边缘流光 + 深色实拍确认（2026-12-14 晚）

| 项 | 做法 | 证据 |
|---|---|---|
| 满圈流光 | `WpEdgeFlow` 新增 `ring` 模式：上/右/下/左四条 3~4vp 渐变光条，按 `[0,1,2,3,0,1,2,3]` 顺序点亮（每条 230ms 步长、亮 110ms 灭 160ms，`animateTo` 淡入淡出），`runRing` 用 `runId` 做失效保护；根节点仍然 `hitTestBehavior(None)` | `.shots/q2.jpeg`（上边亮）、`q4.jpeg`（左边亮） |
| 挂载点选择 | 系统 bottom sheet 左右/下沿贴屏没有可见面，因此满圈改挂**悬浮胶囊工具条**：`bottomBar()` 的 `Tabs` 上 `.overlay(this.barRingEdge(), {align: TopStart, offset:{x:24,y:-1}})`，外框宽 `vpW-48`、高 54，与 `barFloatingStyle(barSideMargin:24, barHeight:54)` 严格对齐；触发条件是「工具条被标题块可见性重新唤出」（`onHeadVisible` 里 `!hide && this.barHide` → `pulseBarGlow()`，false→true→1600ms 后 false，让 `@Watch` 每次都能重跑） | `q2/q4` |
| 参考文献浮动卡 | `refCard()` 之前是死代码（`showRef` 只置位、没挂载）。本轮补挂到正文区 `Stack` 顶部（`translate y:96`、整体 `HitTestMode.Transparent` 防吞点击），并在卡片上 `overlay` 同款 `ring` 流光（四周都离开屏幕边缘，是唯一能真正跑满圈的面板）；卡头 ✕ 由字符改成 `sys.symbol.xmark` | 待真机点正文上标复验 |
| 深色实拍 | 主题切「深色」后打开目录半模态，面板上边缘流光为亮冷白蓝（`#B7D2FF`），遮罩与圆角正常 | `.shots/d1.jpeg`（深色设置页）、`d2.jpeg`（深色目录面板 + 上沿冷光） |
| 产物 | release 重出：`dist/wikix-release/01-package/WikiX-1.2.0-unsigned.hap`，**882,154 B，SHA-256 `3AAD7F1E3C9919E4A089676010EFCE0D795C47D6B17CFC5E73F81027E4BD649C`**（替换 870,726 B / `E7649361…`） | `z1`（首页）、`z3`（文章页胶囊）、`z4`（release 目录 + 上沿冷光） |

### 10.3 仍未做 / 已知边界

- 系统 bottom sheet 的左右/下沿仍贴屏不可见，流光只能勾上边缘；做过满圈的载体是**悬浮胶囊工具条**与**参考文献浮动卡**，不是 sheet 本体。要让 sheet 也满圈，需换自定义面板容器或等系统开放边缘光入口。
- **反色默认看不到**：默认材质 `standard`（偏厚）不反色，要切 `极薄/轻薄` 才生效（状态行已明示，属设计内行为）。
- `WpPressable` 点光源坐标已改 `px2vp`；`WpEdgeFlow` 已接 `wpGlassStrength`（强度 0 完全不发光、越低越淡）与 `wpDark`（深色换亮冷白蓝）。
- 智能反色状态文案只在页面渲染时算，切档后需重进设置页刷新。
- 参考文献卡只在 **Web 渲染路径**有触发点（`WpWebBridge.onRef`）；原生正文目前不上标点击，属于下一个要补的功能缺口。

### 10.5 第七轮：原生正文脚注打通 + 表格保留链接 + 实体解码（2026-12-15 凌晨）

| 项 | 做法 | 证据 |
|---|---|---|
| 脚注记号压平 | `<sup class="reference"><a href="…#cite_note-1"><span class="cite-bracket">[</span>1<span class="cite-bracket">]</span></a></sup>` 原本剥壳后变成 `[` `1` `]` 三段，既认不出记号也点不中。改为在 `WpWikiDoc.parse` 里整段合成为 `<a href="…">[1]</a>` 一段；没有 href 的 reference 上标其实是页码（`<sup class="reference nowrap">:xiii</sup>`），保留成小字文本，不再误删 | `.shots/z7/z8.jpeg` |
| 表格/信息框不再拍平 | 单元格原来拼成纯字符串（href 全丢）。改为逐片段 `push`（保留 href/bold/italic），单元格之间插 `U+0002` 分隔标记；`WpArticleBody` 新增 `isCellSep()` / `hasValueCell()`，`cellValue` 遇标记渲染「 · 」，`joinCells` 跳过标记 | `z8.jpeg`（「论文」行的 `[1]`/`[2]` 已是蓝色小号） |
| 实体解码外露 | `WpWikiDoc` 新增 `export function wpDecodeText()`；Explore 的每日图片说明、最多阅读标题、历史上的今天正文统一解码，`&nbsp;` 不再原样显示 | 首页说明由 `2,044&nbsp;ft)` 变为正常空格 |
| 参考文献卡改版 | 位置从标题栏下方（`translate y:96`，会盖住大标题）改到**底部悬浮工具条上方**（`alignContent(Alignment.Bottom)` + `padding bottom = bottomInset + 110`）；底色改半透明 + `backgroundBlurStyle(COMPONENT_ULTRA_THICK)` 做沉浸材质；卡头 ✕ 名从 `xmark`（`WpIcon` 无此映射，回落成房子）改成 `close` | `.shots/ze.jpeg` |
| 脚注触发验证 | 埋点实测 `onRefTap href=[#cite_note-JingShin-1] label=[[1]]`；卡片渲染另用临时 `showRef=true` 截图确认（截完已还原 false、埋点已删） | `.shots/zd/ze.jpeg` |
| 产物 | `dist/wikix-release/01-package/WikiX-1.2.0-unsigned.hap`，**889,102 B，SHA-256 `403E76C24B2031B714A6F0450204036CD244EC954634D7453FC2EAE2B2237FD0`**（替换 882,154 B / `3AAD7F1E…`） | — |

**踩坑**：`Span` 的可点区域就是字形本身（字号 0.72×13vp ≈ 18px 高），`uitest uiInput click` 要精确到行中心 ±6px 才命中；实机手指不存在这个问题，但自动化脚本必须按 `dumpLayout` 的行矩形算坐标，不能凭截图估。

'**本条废止上文 10.3 最后一条**：「原生正文目前不上标点击」——现在原生正文脚注上标可点，点开就是底部参考文献卡（实拍 `.shots/da.jpeg`，卡内已是真实文献：J. P. Hsu; G. Leung. JingShin Physics Symposium…）。

**本轮新踩两个坑**
- 参考文献能弹出但正文是空的：`<li id="cite&#95;note-JingShin-1">` 的 id 是**实体形式**，href 是 `#cite_note-JingShin-1`，两边字符串不相等，`refs` 查不到。解析时对 id 做 `decode()` 即通。回链残留「^ 1.0 1.1 …」由 `<span class="mw-cite-backlink">` 造成，整段删掉；`stripTags` 把标签换成空格会顶开中文标点，补两条正则收敛标点。
- 模拟器代理要用 `hdc rport tcp:7897 tcp:7897`（设备侧端口 → 宿主机）。用 `fport` 起的隧道看着 `fport ls` 有记录，但连接已死，表现就是「所有条目加载失败」；换 rport 立刻恢复。'


## 11. 与官方两端的差距（本轮产出）

新增 `docs/feature-gap.md`：按「已有 / 缺失 / 优先级」三段列 WikiX 对照 Wikipedia iOS 与 Android 的功能差。

一句话结论：**读的链路（探索→搜索→读→存→历史→附近）已基本对齐**，缺口集中在三层：

1. 账号与协作：登录 + 阅读列表同步（官方两端都有，WikiX 完全没有）、讨论页与回复、监视列表、编辑贡献。
2. 阅读交互细节：链接预览（点按预览、长按新标签）、目录左滑跟手抽屉、长按选词查 Wiktionary、图片调暗、画廊双击缩放、探索页卡片自定义排序。
3. 个性化与系统集成：兴趣选择式首页、Places 地图视图、多类型桌面卡片、Spotlight/接续、阅读洞察。

P0（下一轮建议先做）：链接预览 + 长按新标签、目录左滑、Wiktionary 释义、图片调暗 + 探索页自定义。

落实现时统一走系统件：预览卡/释义卡用 `bindSheet`，长按菜单用 `bindContextMenu`，地图用 `MapComponent`，卡片用 `form` —— 不手搓任何玻璃/阴影。

---

## 12. 第八轮：P0 五项落地 + 深色/纯黑对齐 + 跟手光团收口（2026-12-14）

### 12.1 深色与纯黑到底差在哪（先回答再动手）

查代码可见两者**本来就该不一样**，差别只落在正文阅读界面：

| 主题 | 页面底 `pageBg()` | 正文档底 `bgColor()` | 正文档面 `surfaceColor()` |
|---|---|---|---|
| 深色 dark | 系统 `sys.color.background_primary`（本机深色主题下实测就是 `#000000`） | `#101418` | `#161B22` |
| 纯黑 black | `#000000`（硬编码） | `#000000` | `#0C0C0C` |

结论要说得准确：**外壳（探索/设置这些页面）在这台机的深色主题下本来就是纯黑，logo 与纯黑看不出差别；真正的差别只在条目阅读界面**——深色是深灰底 `#101418` + 卡片 `#161B22`（保对比、防纯黑拖影），纯黑是真黑 `#000000` + `#0C0C0C`（OLED 省电、夜间最省眼）。纯黑还额外把 `AppStorage.wpBlack=true`，让阅读主题「跟随」落到 black。

真正的 bug 在 `WpArticlePage.resolvedTheme()`：`auto` 分支只看 `this.dark`，应用主题选「纯黑」时正文仍落到 `dark` 深灰，所以看起来「纯黑没变化」。修法：页面加 `@StorageProp('wpBlack') @Watch('onReadingChanged') appBlack`，`auto` 分支先判 `appBlack → 'black'`。切主题后正文立刻换真黑底。

### 12.2 跟手光团只在底栏一带（阅读区不再追手）

`MainPage.auraFollow()` 加区域门限：用 `px2vp(display.getDefaultDisplaySync().height) - (bottomInset + 128)` 算 `zoneTop`，`y < zoneTop` 直接 return。即手指在正文、卡片、设置项上滑动不会再有光斑追着跑；**底部悬浮胶囊导航条上的拖动、按压点光源、材质流光一律保留**（那条手势走的是 `WpPressable` 与 `barRingEdge`，与本门限无关）。

### 12.3 五项 P0（均已实机验证）

| 项 | 做法 | 证据 |
|---|---|---|
| 链接预览 + 新标签页 | `WpArticleBody.onLink` → `WpArticlePage.onInternalLink` → `openLinkPreview(title)`；新增 `sheetKind='link'` 的 `linkSheet()`（缩略图 + 标题 + `WpApi.summary` 摘要 + 「打开条目」/「新标签页」`WpStore.openTab`），高度 46%；不再点一下直接跳走 | `.shots/r8_04.jpeg` |
| 长按选词查 Wiktionary | 段落 `Text` 加 `.copyOption(CopyOptions.LocalDevice)` + `.editMenuOptions(defineMenu)`，`onCreateMenu` 追加「维基词典」，点击用 `range.start/end` 切片、剥标点后查词；面板 `defSheet()` 给释义 + 「在维基词典中打开」 | `.shots/r8_09.jpeg`（系统菜单四项 + 维基词典）、`r8_16.jpeg`（「德国」释义） |
| 目录左滑 | 文章根 `NavDestination.parallelGesture(PanGesture({direction:Left, distance:8}))`，`onActionEnd` 判 `起手 x > 0.55×屏宽` 且 `offsetX < -72` 才开目录 | `.shots/r8_35.jpeg`（代顿协议 → 目录面板） |
| 图片调暗 | **两条渲染路径都要压**：原生正文（`useNative`）figure 的 `Image` 加 `.opacity(dim && dark ? 0.62 : 1)`；Web 正文（表格/图集回落到 Web 时）在 `WpHtmlBuilder.article()` 里加 `img { filter: brightness(0.62) !important }`。设置页「阅读」卡片新增 Toggle，写 `imageDim` 偏好 + `wpImageDim`；点开大图（`WpImagePage`）不压 | `.shots/r8_37.jpeg`（深色设置页开关）、`r8_60.jpeg`（深色正文图已压暗） |
| 探索页内容自定义 | `WpStore` 增 `exploreOrder` / `exploreHidden`（`featured,news,onthisday,picture,mostread` 默认）；`WpExploreTab.sections()` 按序过滤、`ForEach` 渲染；设置页「探索页内容」区块给 ↑/↓ 与显隐开关，即时持久化 | `.shots/r8_28.jpeg`（新闻第1/精选第2）、`r8_34.jpeg`（关掉精选后首页直接从历史上的今天开始） |

### 12.4 顺带修掉的标题 bug

「历史上的今天」里带书名号的条目会拼出 `代顿协议》`（`headTitle()` 只剥开头 `《`），带 `》` 的标题请求必 404，表现为「条目加载失败」。修法：`headTitle()` 末尾循环剥 `》`/`」`/`"`。修完同一入口点开就是正常条目（`.shots/r8_41.jpeg`）。

### 12.5 本轮再记三个自动化坑

1. `uitest uiInput swipe` 起点落在 y≈2500（底栏/系统手势带）时**整条 Scroll 不动**，看着像"滚动卡死"；起点上移到 y≈1500 就正常。此前记的「设置页滚到某处卡住」多半就是这个。
2. 贴右缘（x>1240）起手左滑会被系统侧滑抢走（弹最近任务面板）；左滑手势判定必须避开边缘热区。
3. `uitest` 点 TabBar 偶发不生效（点「探索」多次无反应、点「更多」却生效），与点击坐标无关，改用 `aa force-stop` + 重启回到目标页更稳。

**图片调暗这次踩的坑（值得记）**：同一篇文章可能**整篇走 Web 渲染**（`uitest dumpLayout` 里只有一个 `Web` 节点，没有 `Image`），此时改原生 `WpArticleBody` 完全不生效——连写死 `.opacity(0.62)` 都不变。判断方法就一条：dump 出来是 `Web` 就走 CSS（`filter: brightness`），是 `Image` 才走 `.opacity`。两条路径现在都压了。

### 12.6 产物

`dist/wikix-release/01-package/WikiX-1.2.0-unsigned.hap`，**923,918 B，SHA-256 `7076F92B5D217BA4F52F0B699546F5E9BA1EDFEAA19DF33161776EF4966703D6`**（替换 889,102 B / `403E76C2…`）。release 包已装模拟器复验：浅色首页、每日精选回默认位置、底栏浮岛正常（`.shots/r8_50.jpeg`）。


---

## 13. 第九轮：长按链接 → 新标签页 / 复制链接（2026-12-14）

### 13.1 为什么不是"给 Span 挂长按"

`Span` 只有 `onClick`，没有长按事件；`Text` 上的 `copyOption` 会把长按变成系统文本选择。所以做不到"长按 Span 时直接回调"。

落地方案：**用选区反推长按落在哪个链接上**——

1. 段落 `Text` 挂 `.onTextSelectionChange((s, e) => { selA = s; selB = e; })`，把选区记到组件字段；
2. `paraLinks(b)` 预先把段落每个带 `href` 的 `WpSeg` 换算成 `{start, end, href}` 字符区间（`WpLinkRange`）；
3. `editMenuOptions.onCreateMenu` 里用 `linkAt(links, selA, selB)` 判断选区是否**完全落在**某个链接区间：
   - 命中 → 菜单**整个换成**「在新标签页打开 / 复制链接」两项（对标 iOS 官方长按链接的上下文菜单）；
   - 未命中 → 走原逻辑（系统项 + 「维基词典」），查词能力不受影响；
4. `onMenuItemClick` 里 `wxNewTab` → `onNewTab(href)`、`wxCopyLink` → `onCopyLink(href)`，两个回调由 `WpArticlePage` 实现，复用 `linkTitleOf(href)`（与 `onInternalLink` 同一套 href→标题口径）。

### 13.2 必须延后执行（这个坑差点判死刑）

第一版在 `onMenuItemClick` 里**同步**调用 `WpStore.openTab()` + `showToast()`，点「在新标签页打开」后主线程卡死 6 秒，系统按 `THREAD_BLOCK_6S` 把进程杀掉（日志：`/data/log/faultlog/faultlogger/appfreeze-org.wikipedia.harmony-*.log`，`Reason:THREAD_BLOCK_6S`，当时 GC `maxPause 2800ms`、Rss 533MB）。表现是点完直接黑屏、进程消失。

修法：两个方法里把实际动作包进 `setTimeout(..., 120)`，让文本选择菜单先收起再干活。改完同一动作复测通过，进程稳定存活。

### 13.3 验证路径（照着做，别再用「维基百科」条目测）

**踩坑前提**：「维基百科」这个条目在本项目里**整篇走 Web 渲染**，长按任何文字都只是系统 Web 选择菜单（「复制 全选 翻译 搜索 问问小艺」），`onCreateMenu` 根本不会被调用——用它测会得出"功能没做出来"的错误结论。

正确的测法（用原生排版的「物理学家」条目）：

```powershell
$h="F:\Application\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe"
& $h -t 127.0.0.1:5555 shell "aa start -a EntryAbility -b org.wikipedia.harmony -U `"wikipedia://article?title=%E7%89%A9%E7%90%86%E5%AD%A6%E5%AE%B6&lang=zh`""
# 滚三屏到正文
1..3 | % { & $h -t 127.0.0.1:5555 shell "uitest uiInput swipe 400 2000 400 400 200"; Start-Sleep -Milliseconds 900 }
# 长按「狄拉克」所在的链接（同点拖 800ms）
& $h -t 127.0.0.1:5555 shell "uitest uiInput drag 745 1399 746 1400 800"
```

长按后菜单应是两项「在新标签页打开 / 复制链接」；点前者后进程不崩、`preferences` 里 `tabs` 数组最前面多出该条目（本次实测新增 `埃爾溫·薛丁格`，`openedAt` 对得上）。`hdc file recv` 拉偏好文件即可核对：

```powershell
& $h -t 127.0.0.1:5555 file recv "/data/app/el2/100/base/org.wikipedia.harmony/haps/entry/preferences/wikipedia_store" pref.xml
# 搜 <string key="tabs">
```

### 13.4 长按注入的可用手法

- `uitest uiInput drag x y x+1 y+1 800`（同点微拖 800ms）**可用**，是这一轮唯一稳定的长按注入。
- `uitest uiInput longClick x y` **无反应**；`uinput -T -g x y x y 1000 2000` **也无反应**（pressTime/totalTime 都够）。不要再试这两个。
- 长按坐标必须落在字身上，落在字缝里会失败；中文按 44px/字（1280 宽、字号 17vp）估中心点。
- 长按前页面必须停稳（惯性滚完 2s 以上），否则长按被当成"停止滚动"。

### 13.5 边界（真实存在，别当 bug 修）

- **只有原生排版的正文段落**有这套菜单：信息框表格、图注、以及整篇 `Web` 渲染的条目都没有。
- 长按链接时链接文字会被系统选中（蓝色高亮 + 两个手柄），这是 `copyOption` 的固有表现；iOS 官方没有这层高亮。
- 复制出去的是 `https://<lang>.wikipedia.org/wiki/<encodeURIComponent(title)>`，标题取自 href（繁体链接会得到繁体 URL，打开后会正常重定向）。

### 13.6 产物

- 版本号升到 **1.2.1 / versionCode 1210000**（`AppScope/app.json5`）。
- `dist/wikix-release/01-package/WikiX-1.2.1-unsigned.hap`，**928,338 B，SHA-256 `5D4B5EF7A305B9AD7C8C4439CD90E807103AECF5A8B3EC265701D8BADAD7DD55`**。
- 改动文件：`view/WpArticleBody.ets`（`WpLinkRange`、`paraLinks`、`linkAt`、`selA/selB`、`onTextSelectionChange`、菜单两分支、新增 `onNewTab`/`onCopyLink` 两个 prop）、`view/WpArticlePage.ets`（`linkTitleOf` 抽出、`openLinkInNewTab`、`copyLinkOf`、挂载处传参）。
- 证据：`.shots/s_03.jpeg`（长按链接出两项菜单）、`s_04.jpeg`（复制链接 toast）、`t_04.jpeg`（release 包同款菜单）。

## 14. 第十轮：目录跟手抽屉 + 探索页系统拖拽 + 账号四项（2026-12-14）

### 14.1 目录改真跟手抽屉（P0-1）

上一轮是「左滑 → 弹系统半模态目录」，面板本身不跟手。这轮改成**右侧常驻抽屉 + 跟手位移**：

- 状态：`drawerOn`（是否在屏）、`drawerX`（相对屏右缘的位移，0 = 完全展开）、`dragBase`（本次起手时的基准）、`drawDrag`（本次手势是否参与）。
- 根节点挂 `parallelGesture(PanGesture({ direction: PanDirection.Left, distance: 6 }))`：
  - `onActionStart`：收起态要求起手 x > `vpW * 0.48`（贴最右缘 40px 会被系统侧滑抢，这是硬边界，不是 bug），记录 `dragBase = drawerX`；
  - `onActionUpdate`：`drawerX = clamp(dragBase + offsetX, 0, drawerWidth())`，逐帧跟手；
  - `onActionEnd`：`snapDrawer(velocityX)`——位移过半、或速度 < -600 就开，否则回弹。
- 吸附动画用 `curves.springMotion(0.34, 0.86)`（开）/ `(0.32, 0.9)`（关），不是线性动画。
- 抽屉层：`.backgroundBlurStyle(BlurStyle.COMPONENT_THICK, { colorMode, adaptiveColor })` + 半透明底（深色 `#B8000000` / 浅色 `#B8FFFFFF`）+ 左侧圆角 26 + 阴影；遮罩 opacity 随 `drawerX` 线性变化，点一下 `dismissDrawer()`；抽屉内部再挂一个 `PanGesture(Right)` 支持右滑推回。
- `openSheet('toc')` 直接改成 `openDrawer()`，`articleSheet()` 里的 toc 分支整个删掉。
- 顶部标题行 padding 用 `56 + topInset + 14`——第一版只用 `56 + topInset`，结果「目录」标题被系统标题栏压住（`.shots/v2.jpeg`），加 14 才好（`.shots/v3.jpeg`）。

### 14.2 流光按口径收掉

用户口径是「当前版本的流光不要了」，但同时强调过「导航栏上的拖动效果不要取消」。落地为：

- 删掉半模态面板的 `.overlay(this.sheetEdge())` 与 `sheetEdge()`；
- 删掉参考文献卡的 `.overlay(this.refEdge())` 与 `refEdge()`；
- `WpEdgeFlow` 只保留给悬浮胶囊工具条的 `barRingEdge()`。

### 14.3 探索页改系统拖拽排序（P0-2）

设置页「探索页内容」原来是 `Column` + 上下箭头，这轮换成系统 `List`：

- `List` + `ForEach`（key 用条目 key），行高固定 64、`divider` 描边，右侧保留 Toggle + `WpIcon('dots')` 当抓手；
- `.onItemDragStart((e, i) => { dragFrom = i; return this.dragFloat(label); })`，`.onItemDrop((e, i, insert, ok) => moveExploreTo(dragFrom, insert))`；
- `moveExploreTo` 里 splice 换位，`to > from` 时 -1 校正，最后 `WpStore.setExploreOrder()` 落盘；
- 拖影用 `@Builder dragFloat(label)`：系统模糊材质 + 文本，不画边框。

**坑**：builder 一开始叫 `dragPreview`，编译报 `Property 'dragPreview' in type 'WpSettingsPage' is not assignable to the same property in base type 'CustomComponent'`——`CustomComponent` 基类已有同名成员。改名 `dragFloat` 即过。

### 14.4 账号四项（A1–A4）

**A1 登录 + 阅读列表同步**

- `common/WpHttp.ets` 扩了 `WpResponse { code, body, cookies }` 与 `static async call(method, url, headers, form)`；`form` 非空自动补 `Content-Type: application/x-www-form-urlencoded`；`readSetCookie()` 先 `JSON.stringify` 再 `JSON.parse`（直接遍历 header map 在 ArkTS 里拿不到键），键名忽略大小写，值兼容 string/数组。
- `common/WpAuth.ets`：`host`（跟随内容语言）、`user`、`account`、私有 cookie 罐、csrf 缓存；`load()/persist()/signOut()` 走 `WpStore.readRaw/writeRaw`；`apiGet/apiPost` 自动带 Cookie 并吃回 Set-Cookie。
- 登录链路：`GET action=query&meta=tokens&type=login` 拿 `logintoken` → `POST action=login(lgname/lgpassword/lgtoken)` → `userinfo` 复核。`field()` 用引号边界正则抠 JSON 字符串（token 里带 `+ \ %`，不能按 `,` 切）；`explain()` 把 WrongPass / NotExists / Throttled / NeedToken 翻成中文。
- **为什么不是 OAuth2 PKCE**：MediaWiki 已关闭普通账号 `action=login`，唯一「不用注册 OAuth 消费者又能长期调 API」的凭据是**机器人密码**（用户名写成 `用户@标签`，密码在 `Special:BotPasswords` 生成）。所以登录页就按这条路做，UI 上写明引导 + 一键跳转生成页。若要与官方完全一致走 OAuth，得先去 meta.wikimedia.org 注册消费者拿 client id，这轮做不了也无法代注册。
- 同步：`WpWiki.remoteLists/pushLists/pullLists` 打 ReadingLists 扩展（`action=readinglists&command=setup|list|create|add`）；`WpStore.mergeIntoSyncList(name, titles)` 并进同名本地列表（没有就建 `sync_<ts>`），跳过带冒号的命名空间标题并按 `isSaved` 去重。

**A2 编辑贡献**（`view/WpEditPage.ets`）

- `TextArea` 直接装 wikitext（`WpWiki.wikitext` 走 `WpHttp.getText` 直连语言站点，读操作不需要 cookie）+ 摘要输入 +「预览」+「保存修改」。
- 预览：`WpHttp.call('POST', ..., action=parse&text=<wikitext>)` 拿 HTML → `WpWikiDocParser.parse` → `bindSheet`（78% 高）里复用 `WpArticleBody`。实测图片、图注、表格都正常（`.shots/w9.jpeg`）。
- 保存：`action=edit&assert=user` + csrf；成功后 `AppStorage.setOrCreate('wpReloadRev', Date.now())` 让文章页 `@Watch` 重载，再 `WpNav.back()`。`explainCode()` 把 protectedpage / badtoken / notloggedin / blocked / abusefilter 翻成中文。

**A3 讨论页**（`view/WpTalkPage.ets`）

- `action=parse&page=Talk:<title>` → 同一套原生排版管线；空则显示「这个条目还没有讨论页」+ 首话题按钮。
- 底部胶囊「发起讨论」→ `bindSheet`（标题 + 正文 + 发布），提交走 `action=edit&section=new`，正文末尾由服务端把 `~~~~` 展开成用户名 + 时间（客户端不拼签名）。
- 正文里的内链按 `href` 反推标题，走 `WpNav.openArticle`。

**A4 监视列表**（`view/WpWatchlistPage.ets`）

- 未登录：引导卡 + 「去登录」；已登录：`list=watchlistraw&wrlimit&wrnamespace=0|1` 拉列表，`List` + `.swipeAction({ end: swipeRemove(title) })` 系统滑动取消，点行开条目，右上刷新。
- 条目页 `moreMenu` 顶部三项「讨论页 / 编辑本页 / 监视此条目（或取消监视）」；`toggleWatch()` 未登录先 toast + 跳登录页；`aboutToAppear` 里已登录则 `WpWiki.isWatched` 回填 `watched`。

### 14.5 顺手修掉的两个显示问题

- `WpArticleBody` 的文章头（大标题 + 描述 + 分隔线）原来无条件渲染，讨论页传空串时仍占掉约 60vp 高度，正文被顶下去一大截。改成 `if (this.title.length > 0)` 整块跳过；同时 `headerPad` 传 0 表示「本页已自行让出标题栏」，body 内不再叠加 spacer。
- 账号页顶部占位从 `56 + topInset` 减到 0，卡片位置从 603px 上移到 480px（`.shots/w6.jpeg`）。**残留**：`NavDestination` 自定义标题 + 普通 `Scroll` 内容时，系统仍会留约 38vp 的顶安全区，页面顶部看着比条目页松一点，属于平台行为，没有继续硬掰。

### 14.6 实机验证到哪一步

已验证（截图）：

- 目录跟手抽屉：`.shots/v1.jpeg`（正文）、`v2.jpeg`（第一版标题被压）、`v3.jpeg`（修正版，目录 + 关闭键可见）；
- 更多页「账号」区块：`.shots/w1.jpeg`；
- 账号页未登录态：`.shots/w6.jpeg`；
- 讨论页：`.shots/w7.jpeg`（「物理学家」的 Talk 页，评级表格渲染正常）；
- 编辑页 + 预览：`.shots/w8.jpeg`（wikitext 全文）、`w9.jpeg`（预览里图片与图注都在）；
- 监视列表未登录态：`.shots/w10.jpeg`；
- 探索页内容列表形态（Toggle + 抓手 + 位次）：`.shots/w17.jpeg`；
- 重定向条目：`.shots/w19.jpeg`（「泰戈尔」→「罗宾德拉纳特·泰戈尔」，上一轮那个「条目加载失败」已随 `redirects=1` 一起消失）。

**没验的**：真实登录、编辑保存、发起讨论、监视/取消监视、阅读列表推拉——本机没有维基账号凭据，全部写路径只过了编译与 UI 走查。拖拽排序也没能机验：`uitest uiInput drag` 是线性移动，满足不了「长按 500ms 再拖」的判定，只能靠代码审查（系统 `List` 标准 API + 稳定 key + 落盘）。

### 14.7 产物

- 版本号升到 **1.3.0 / versionCode 1300000**（`AppScope/app.json5`），更多页与关于页的版本串同步改成 1.3.0。
- `dist/wikix-release/01-package/WikiX-1.3.0-unsigned.hap`，**1,053,794 B，SHA-256 `32251E77731A29C14747C0C6431E132F59DAC054E823221ECF27A0275E2CA73B`**（release 构建，未签名；比 1.2.1 多约 125KB，主要是四个新页面 + 账号模块）。
- release 包装机后实机启动正常，`.shots/w20.jpeg` 里版本串已是「版本 1.3.0」。
- 新增文件：`common/WpAuth.ets`、`model/WpWiki.ets`、`view/WpLoginPage.ets`、`view/WpTalkPage.ets`、`view/WpEditPage.ets`、`view/WpWatchlistPage.ets`。
- 改动文件：`view/WpArticlePage.ets`（抽屉、去流光、菜单三项）、`view/WpSettingsPage.ets`（系统拖拽）、`view/WpArticleBody.ets`（空标题跳过 + headerPad 语义）、`common/WpHttp.ets`（`WpResponse`/`call`/`readSetCookie`）、`common/WpNav.ets`（四个 open + `WpPageParam`）、`model/WpStore.ets`（`readRaw`/`writeRaw`/`mergeIntoSyncList`）、`pages/MainPage.ets`（四个路由）、`view/WpMoreTab.ets`（账号区块）、`entryability/EntryAbility.ets`（启动 `WpAuth.load()`）。

## 15. 第十轮补丁：导航栏点不动 + 光效按口径砍掉（2026-12-14）

### 15.1 导航栏点不动的真因

`MainPage` 根节点上挂了一条全屏的 `parallelGesture(PanGesture({ direction: PanDirection.All, distance: 1 }))`，用来给光感层采集触点。`parallelGesture` 名义上是并行，但 `distance: 1` 几乎在按下瞬间就成立，底部页签的点击（按下→抬起之间稍有位移）经常被它判成拖动，于是页签"点了没反应"。

处理：这层手势整条删掉，连带 `WpAura` 光感层、`auraX/auraY/auraA/auraBurst/auraArmed` 状态、`auraFollow()/auraFade()` 全部移除，`common/WpAura.ets` 文件删除。改完实测：探索/保存/搜索/活动/更多五个页签逐个点击都正常切换，底栏高亮 pill 跟着走（`.shots/x4.jpeg`、`x5.jpeg`）；更多页行点击正常（`y1.jpeg` 点「内容语言」进入语言页）；探索页卡片点击正常开条目（`y2.jpeg`）。

### 15.2 大团光晕与边缘流光全清

用户口径：「大团的光晕全都删掉，只保留导航栏内滑动跟随的小范围高光；边缘流光也都删掉」。

- 全屏光晕 + 八个扩散粒子（`WpAura`）：整个删除。
- 悬浮胶囊工具条的整圈流光（`barRingEdge()` + `WpEdgeFlow` + `barGlow` + `pulseBarGlow()`）：删除，`common/WpEdgeFlow.ets` 文件删除；`onHeadVisible` 里那圈"浮出时跑一圈"的触发一并去掉。
- `WpPressable` 里手搓的 90vp 径向按压光斑：删除（`lx/ly`、`onTouch` 的 Move 分支一起删），按压反馈只留系统 `systemMaterial` 的形变 + 材质内点光源——这才是"小范围高光"，且随系统算力自动降级。
- 更多页行内的 135° 线性渐变高光（`rowHighlight()` overlay）：删除，行按压只留 `interactive_pressed` 底色 + 0.99 缩放。

保留下来的"光"只有系统材质自己合成的部分：底栏与标题栏的 `systemMaterial(lightEffect)`——它自带随触点的点光源，范围就在胶囊内部，不会拖出光团。

### 15.3 验证

- 深色下在「物理学家」正文区来回滑动：全程干净，没有光斑跟着手指（`.shots/x7.jpeg`、`x8.jpeg`）。
- 悬浮工具条回到屏内：只有材质本身的高光，没有沿边跑的光（`.shots/x9.jpeg`）。

### 15.4 产物

- 版本 **1.3.1 / versionCode 1310000**。
- `dist/wikix-release/01-package/WikiX-1.3.1-unsigned.hap`，**1,023,738 B，SHA-256 `A86FA6EF7965176B4322BA0CB32533F3DBB8287CE346C4477EEBD9225BD3CA57`**。
- 删除文件：`common/WpAura.ets`、`common/WpEdgeFlow.ets`。
- 改动文件：`pages/MainPage.ets`（去全屏手势/光感层/相关状态与 import）、`view/WpArticlePage.ets`（去 `barRingEdge`/`barGlow`/`pulseBarGlow`/`WpEdgeFlow` import）、`common/WpPressable.ets`（去径向光斑）、`view/WpMoreTab.ets`（去行渐变高光）、`AppScope/app.json5` 与两处版本串。

## 16. 1.3.2：文字可读性 + 标签页按钮语义（2026-12-14）

### 16.1 文字"没跟随背景"的真因：阈值卡在 tertiary 上

截图里「动效与材质」卡的说明行（175ms/300ms/400ms 那行、触感那行）在浅色下几乎看不见。查代码发现它们不是写死颜色，而是 `sys.color.font_tertiary` + 11px/12px 小字——tertiary 在系统浅色下只有约 20% 的黑，11px 叠上去对比度直接不够；同一张卡里 `font_secondary` 的「界面材质」标题就正常。所以不是"颜色不跟随主题"，是"层级挑太低 + 字号太小"。

修法：全项目扫一遍 `font_tertiary`，`fontSize <= 12` 的一律提到 `font_secondary`（18 个文件，共 60 余处），`13px` 的辅助文字（主页引导「跳过」、更多页「跟进他人修改」、搜索/活动页计数等 12 处）一并提到 secondary。`sectionTitle` 那类 13px 区块标题保留 tertiary，层级还需要它。

> 这条以后新增页面照此执行：**说明文字最小 12px，且最低只能用到 `font_secondary`**；`font_tertiary` 只给 13px 以上的区块标题和纯装饰。

### 16.2 品牌蓝底上不能再用品牌蓝字

「主题」四段、「动效」「触感」分段控件的选中态是 `comp_background_emphasize`（品牌蓝底），但文字色写的是 `app.color.wp_brand`（品牌蓝）——蓝底蓝字，选中项几乎看不出字（截图里「跟随系统」「标准」都是这个毛病）。两处 builder（`themeOption`、`prefChip`）的选中态文字改为 `Color.White`。

### 16.3 白色输入框放在白色页面里没有边界

账号页两个 `TextInput` 用 `comp_background_list_card`（浅色下就是 #FFFFFF），页面底也是白，输入框完全没有边界。改成 `comp_background_tertiary`（浅色浅灰 / 深色更亮于卡片），编辑页的 `TextArea` 与摘要 `TextInput` 同样处理；账号页的两张信息卡（「登录后可以做什么」「机器人密码」提示）也改用 tertiary 底，做出官方那种浅灰信息卡的层次。`fieldLabel` 加上 `margin({ top: 16, bottom: 6 })`，标签不再贴着上一张卡。

### 16.4 标签页右上角的图标语义

`WpTabsPage` 右上角那个按钮实际动作是 `closeAll()`（关闭全部标签），图标却是三横线 `dots`——和别处「更多/选项」撞语义。改成 `trash`（`sys.symbol.trash`），颜色降到 `font_secondary`，并补 `accessibilityText('关闭全部标签')`。同一页每张卡片右上角的关闭原本是文本字符 `Text('✕')`，违反「图标一律 sys.symbol」的硬规则，改成 `WpIcon('close')`（`sys.symbol.xmark`，13vp）。

### 16.5 验证

- 浅色外观页：说明文字全部可读，选中 chip 白字蓝底（`.shots/z8.jpeg`）。
- 深色外观页：同一批文字自动变亮，层级不乱（`.shots/z9.jpeg`）。
- 标签页：右上角垃圾桶、卡片右上角细线 ×（`.shots/z7.jpeg`）。
- 账号页：信息卡浅灰底、输入框有边界、标签间距正常（`.shots/zd.jpeg`）；更多页版本串 1.3.2（`.shots/ze.jpeg`）。

### 16.6 产物

- 版本 **1.3.2 / versionCode 1320000**。
- `dist/wikix-release/01-package/WikiX-1.3.2-unsigned.hap`，**1,024,378 B，SHA-256 `7A9767FC6C619DD148E16B419AB0B5CDF122D6518F142CAB14E6E26644D8391A`**。
- 改动文件：`view/WpTabsPage.ets`、`view/WpSettingsPage.ets`、`view/WpLoginPage.ets`、`view/WpEditPage.ets`、`view/WpMoreTab.ets`、`view/WpAboutPage.ets`、`pages/MainPage.ets`、`view/WpExploreTab.ets`、`view/WpSearchTab.ets`、`view/WpTalkPage.ets`、`view/WpWatchlistPage.ets`、`AppScope/app.json5`。
## 17. 1.3.3：C2 地图视图 / C3 四张卡片 / C1 兴趣领域 / C6 阅读洞察（2026-12-14）

用户圈出 feature-gap 里「还没做的功能」清单中的 C2 / C3 / C1 / C6 四项，要求先做这四项。四项均已落地，1.3.3 出包。

### 17.1 C6 阅读洞察（`view/WpInsightsPage.ets`）

- 数据：`WpHistoryEntry` 加可选 `chars`、`seconds`；`WpStore` 新增 `readLog`（最近 500 条，不去重）与 `addReadTime(lang, title, seconds, chars)`；`addHistory` 改成保留同名条目的 `chars/seconds` 再累加。
- 计时：`WpArticlePage` 记 `readStart`，`renderHtml()` 时算正文字数（正则去标签、去空白），`onHidden` / `aboutToDisappear` 结算，<3 秒不计。
- 页面：本周 / 全部两段 chip，大数「N 条」，三宫格（正文字数 / 总时长 / 日均，日均按「真有阅读的天数」平均），「本周节律」七柱（`Column` 高度比例，不用 Canvas），「阅读语言」用系统 `Progress`，读得最久 Top5 可点进条目。
- 入口：更多页「阅读」区、历史页洞察卡都进这一页。
- 坑：分段控件被 STACK 标题栏压住（首版内容与标题重叠），加 `Column().width('100%').height(topInset + 56)` 占位后正常。

### 17.2 C3 四张桌面卡片

- `form_config.json` 1 条 → 4 条：`explore_card`（默认）/ `onthisday_card` / `random_card` / `challenge_card`，各 2*4 与 4*4 两档；`string.json` 补 6 条名称与描述。
- 新增 `form/pages/OnThisDayCard.ets`、`RandomCard.ets`、`ChallengeCard.ets`；四张卡都有 `postCardAction` router 跳转。
- `ExploreFormAbility` 重写为按 `form_name`（`ohos.extra.param.key.form_name`）分发，`formId → 种类` 映射落在 prefs 的 `formTypes`，因为 `onUpdateForm` 只给 formId。
- 数据源：每日精选走 `feed/featured`、OTD 走 `feed/onthisday/selected/MM/DD`（空则回落 featured.onthisday）、随机走 `page/random/summary`、阅读挑战读 prefs `readLog` 统计本周不重复条目（目标 15）。
- 兜底：新增 `showOffline()`，网络取不到时把卡片从「正在获取…」改成「这会儿取不到条目，稍后自动重试」，不让它一直转。
- 坑：三个卡片页顶层 `let cardStorage` 撞名（`Cannot redeclare block-scoped variable`）；ArkTS 不允许 `delete map[key]`，改用 `Object.keys` 重建；数组下标取值按 `T | undefined` 处理。

### 17.3 C1 兴趣领域（`view/WpInterestsPage.ets`）

- `WpStore` 加 `interestCatalog()`（历史 / 科学 / 技术 / 艺术 / 地理 / 人物 / 自然 / 体育，各带 3 个种子条目）、`interests()`、`setInterests()`、`interestSeeds()`、`interestsAsked()`、`markInterestsAsked()`。
- 首启（未设置且没问过）进入探索页时 `setTimeout(600)` 后自动打开该页，只问一次；更多页「兴趣领域」随时可改。
- 「推荐给你」的种子流 = 历史取 2 条 + 兴趣种子补到 4 条（去重、跳过屏蔽）。
- 样式修正：chip 未选中原本用 `comp_background_list_card`，浅色下与页面同白，看起来是"一排光秃秃的字"；改 `comp_background_tertiary`，文字 `font_primary`。内容改 `constraintSize({minHeight:'100%'}) + justifyContent(Start)`，不再垂直居中；说明文字加 `lineHeight(18)` 与间距。

### 17.4 C2 地图视图（`view/WpNearbyPage.ets` 重写）

- **结论：Map Kit 在未签名 HAP 上"容器可用、瓦片不可用"**。`MapComponent` 的 `mapCallback` 正常回调、`addMarker` 的系统 Marker 能画出来（红色气泡、`花瓣地图` 水印），但底图为空白米色——瓦片要签名包 + 开发者后台开通地图服务。所以地图视图保留，同时加检测：注册 `mapLoad`，6 秒未触发则顶部贴一条提示「底图没有加载出来…点位与下方列表不受影响」，并给「看列表」的出口。
- 参数签名以 SDK 为准：`MarkerOptions` 在 `mapCommon` 不在 `map`；`MapComponent({ mapOptions, mapCallback })` 的 controller 由回调给出。
- 数据：`WpQueryPage` 加 `coordinates`、新增 `WpCoord`；`WpGeoItem` 加 `lat/lon`（`nearby()` 从 `coordinates[0]` 取）。**geosearch 的 `dist` 在部分站点不返回**（实测全 0），补 `WpApi.distanceMeters()` 用大圆距离自己算，`<100 米` 显示「不足 100 米」。
- 手动地点：模拟器/关闭系统定位时会 `3301100`，加「选择地点」sheet（14 个城市），定位不可用时也能看。这同时对应官方 Nearby 页的「更换地点」。
- 布局坑：**NavDestination 的 `title` 区域不接点击**（把「更换地点」放标题栏里点了没反应），改放内容层顶部条；`bindSheet` 也要挂在页面根节点而不是 title builder 上。`width('100%')` + `margin` 会撑出屏外（提示条文字顶到边），改成外层 `padding`。

### 17.5 验证

- 附近条目列表：北京 1.4 / 2.4 / 2.9 / 3.6 / 4 公里排序正确（`.shots/nd.jpeg`）。
- 地图视图：系统 Marker + 底部横滑条目条 + 顶部底图提示（`.shots/ne.jpeg`）。
- 地点选择 sheet：14 城 chip（`.shots/n9.jpeg`）。
- 兴趣领域：未选 / 选中三领域蓝底白字（`.shots/ng.jpeg`、`.shots/nh.jpeg`）。
- 卡片：长按图标 → 卡片 → 每日精选预览 → 添加至桌面成功（`.shots/nk.jpeg`、`.shots/nl.jpeg`）；`hilog` 里四张卡 `onAddForm` 全部注册，阅读挑战卡实时更新（`challenge card updated n=1`）。

### 17.6 产物

- 版本 **1.3.3 / versionCode 1330000**。
- `dist/wikix-release/01-package/WikiX-1.3.3-unsigned.hap`，**1,152,014 B，SHA-256 `B029B5A666AB329C9958AA56CBBEB3AEAC2C61CD3FE9B233133B33F13B773B22`**。
- 新增文件：`view/WpInsightsPage.ets`、`view/WpInterestsPage.ets`、`form/pages/OnThisDayCard.ets`、`form/pages/RandomCard.ets`、`form/pages/ChallengeCard.ets`。
- 改动文件：`view/WpNearbyPage.ets`（重写）、`form/ExploreFormAbility.ets`（四路分发 + 兜底）、`resources/base/profile/form_config.json`、`resources/base/element/string.json`、`model/WpModels.ets`、`model/WpStore.ets`、`model/WpApi.ets`、`view/WpArticlePage.ets`、`view/WpExploreTab.ets`、`view/WpMoreTab.ets`、`view/WpHistoryTab.ets`、`common/WpNav.ets`、`pages/MainPage.ets`、`AppScope/app.json5`。

### 17.7 已知遗留

- 地图底图瓦片：需 AGC 注册 + 签名证书 + 开通地图服务，否则只有点位没有底图（当前状态）。
- C3 四张卡只验证了「每日精选」的添加流程与 `challenge` 的实时数据；OTD / 随机两张因为模拟器 DNS 把 wikipedia 解析到被污染地址，网络请求超时，只验证到"注册成功 + 兜底文案"。
- 兴趣页首启弹窗只弹一次（`interestsAsked`），要复现需清 prefs 或重装。

---

## 18. 1.4.0：A3 通知流 / A2 工具条 + 建议编辑 / C4 快捷方式 / C5 接续

四项都按「先能用系统件就用系统件」的原则落地，没有新造视觉层。

### 18.1 A3 通知流（`model/WpNotify.ets` + `view/WpNotificationsPage.ets`）

- 拉取：`action=query&meta=notifications&notifprop=id|type|title|agent|summary|timestamp|read&notifunreadfirst=1`，带登录 cookie 罐（`WpAuth.apiGet`），摘要做 HTML 去标签 + 解实体。
- 归类：`kind()` 把 type 分成 talk / mention / edit / other，`verb()` 出中文动词；`User talk:` / `讨论:` 前缀用 `isTalkTitle()` / `targetTitle()` 剥出条目名，点击标已读并跳条目。
- 已读：`markAllRead()` 走 `action=echomarkread&all=1`，`markRead(id)` 走 `list=id`，都带 csrf。
- 页面：未登录空态（去登录）、loading、`Refresh` + List，每行类型图标圆底 + 「谁 + 动词」+ 摘要两行 + 时间 + 未读蓝点；顶栏右侧「全部已读 / 刷新」二态。
- 接线：`WpNav.openNotifications()`、`MainPage.pageMap` 加 `notifications`、更多页账号区加「通知」行；`WpIcon` 新增 `bell` → `sys.symbol.bell`（此前用 `character` 会渲染成字母 A）。

### 18.2 A2 编辑工具条 + Suggested Edits（`view/WpEditPage.ets`、`view/WpSuggestedPage.ets`）

- 工具条 8 项：粗体 / 斜体 / 内链 / 外链 / 引用 / 二级标题 / 列表 / 签名。有选区就包住选中文字，没选区插模板并把光标放中间；标题和列表落到当前行行首。
- 建议编辑：`generator=random&grnnamespace=0&grnlimit=12&prop=info|pageimages|extracts` 拉随机条目，本地判据分类——`length < 2500` → 扩写、无缩略图 → 补图、extract < 80 → 补首段、其余 → 加链接。任务卡给「去编辑」「先看看」，顶栏「换一批」。
- **踩坑（重要）**：`@Builder` 只传一个参数才按引用传递，多参数按值传；把 `() => void` 回调当第二参数传进 `@Builder`，编译通过但 `onClick` 静默不触发。改成只传一个 `cmd: string`，在 `applyTool(cmd)` 里分派，问题消失。
- `TextArea` 的 `text` 改成 `$$this.text` 双向绑定，工具条改文本后界面才会跟着刷新。

### 18.3 C4 长按快捷方式（`resources/base/profile/shortcuts_config.json`）

- 4 条 shortcut：`wp_search` / `wp_nearby` / `wp_saved` / `wp_notify`，各带 `wpRoute` 参数；`module.json5` 的 EntryAbility 加 metadata `ohos.ability.shortcuts`。
- `EntryAbility.consumeRoute(want)` 读 `wpRoute` 写 AppStorage，`MainPage.onRoute()` 消费：切 tab → `WpNav.bind()` → push 页面。
- **踩坑**：`onRoute()` 在 `aboutToAppear` 里同步执行 `changeIndex` / `pushPathByName` 无效，因为 Tabs 与 NavPathStack 还没挂好。改成两级 `setTimeout`（360ms 切 tab，再 260ms 推页面）后冷启动直达正常。
- **踩坑**：shortcut 的 `icon` 用 `$media:startIcon` 会渲染成纯白圆（那张图主体偏白、裁圆后只剩白底）。先换 `$media:wikix_mark` 顶上，随后改为按功能区分：`ic_wp_short_search` / `ic_wp_short_nearby` / `ic_wp_short_saved` / `ic_wp_short_notify`（4 个 96×96 SVG，白圆底 + `#3366CC` 线框，放大镜 / 定位针 / 书签 / 铃铛），与系统菜单里「卡片 / 卸载」的图标粗细一致。
- 注：shortcut 的 `icon` 只能引用 **media 资源**，不能写 `sys.symbol.*`，所以这 4 个图标是 SVG 矢量文件，不是 `WpIcon` 那套系统符号。

### 18.4 C5 跨设备接续

- `module.json5` EntryAbility 加 `continuable: true`；`WpArticlePage.aboutToAppear` 把 `lang|title` 写 AppStorage `wpCurrentArticle`。
- `onContinue(wantParam)` 写入 `wpContinueArticle` 并返回 `AGREE`；`consumeContinuation(want, launchParam)` 在 `launchReason === CONTINUATION` 时把该值写 `wpDeepLink` 直接打开条目。
- 单模拟器没法真验，只能确认配置与代码路径就位。

### 18.5 验证

- 建议编辑任务卡：随机条目正确分类为补图 / 加链接 / 扩写（`.shots/o2.jpeg`）。
- 通知页未登录空态（`.shots/o4.jpeg`、`.shots/o11.jpeg`）。
- 长按菜单四条快捷方式 + 品牌图标（`.shots/o13.jpeg`）；带参冷启动直达附近条目（`.shots/o10.jpeg`）、搜索（`.shots/o12.jpeg`）、通知（`.shots/o11.jpeg`）。
- 编辑工具条插入：点「粗体」后末尾出现 `'''粗体文字'''`（`.shots/f5.jpeg`）。

### 18.6 产物

- 版本 **1.4.0 / versionCode 1400000**（`AppScope/app.json5`、`WpMoreTab`、`WpAboutPage` 三处已同步）。
- `dist/wikix-release/01-package/WikiX-1.4.0-unsigned.hap`，**1,214,320 B，SHA-256 `23C021D04636FD67BB01AF0ADB13147AA45A30333FE7073B4619EBEF7F5E53A1`**（含四个功能快捷方式图标）。
- 新增文件：`model/WpNotify.ets`、`view/WpNotificationsPage.ets`、`view/WpSuggestedPage.ets`、`resources/base/profile/shortcuts_config.json`、`resources/base/media/ic_wp_short_*.svg`。

### 18.7 遗留

- 通知流真实数据、`echomarkread` 的两个参数都未实测（无维基账号凭据）。
- C5 未做真机跨设备验证。
- 可视化编辑器（Parsoid 双向转换）没做，仍是 wikitext 源码编辑。

---

## 19. 1.4.1：移除「附近条目」的地图视图

结论先行：**不再做地图视图**，把它整个删掉，不留空壳。

- 原因：Map Kit 的底图瓦片要签名包 + 在 AGC/开发者中心开通地图服务，未开通时 `MapComponent` 只有一个空容器（能画 marker、能点，底图空白米色）。这条路要么依赖账号与签名链路，要么就是个永远缺一块的页面，不如收掉。
- 删掉的东西：顶栏的「列表 / 地图」切换器（`modeChip`）、`MapComponent` + `mapCallback` + `mapLoad` 检测、`pinMarkers()`、地图底部横滑卡片 `mapStrip()`、失败提示条 `mapNotice()`、`@kit.MapKit` 的三个 import，以及 `viewMode` / `mapOptions` / `mapOptionsReady` / `mapErr` / `mapHint` / `mapLoaded` / `focusIndex` / `mapCtrl` 全部状态。
- 保留：Location Kit 定位与权限流程、手动选城市 sheet（14 城）、geosearch 列表、距离标签、空态文案、「更换地点」条。`WpNearbyPage.ets` 从 525 行降到约 330 行。
- 验证：顶栏不再有切换器（`.shots/nc.jpeg`）；手动选北京后列表正常出图与距离（`.shots/ne2.jpeg`）。
- 版本 **1.4.1 / versionCode 1401000**；`dist/wikix-release/01-package/WikiX-1.4.1-unsigned.hap`，**1,199,892 B，SHA-256 `1B219C69A2DF6F9A06F2C38CC4252AB0ED5C2F6380FA3D337008FAD2796AEC92`**。
- §17.4 与 §18 里关于地图的描述至此作废，只作历史记录。

---

## 20. 1.4.2：修订历史、版本对比、保存页搜索、批量离线、捐款入口

对照官方 iOS/Android 客户端又过了一轮，补齐五处。

### 20.1 修订历史

- 新页 `view/WpRevisionsPage.ets`，数据 `WpApi.revisions(lang,title,40)`（`action=query&prop=revisions&rvprop=ids|timestamp|user|comment|size|flags&rvlimit=40&rvdir=older&redirects=1`）。
- 行结构：左侧圆形选择圈 → 时间（日期 + 时分）→ 可选「小」徽标 → 右侧字节差（正绿负红）→ 第二行「用户 · 摘要」。
- 交互：点行选中（最多两条，第三条顶掉最早的）；长按 = 与上一条版本直接对比；选满两条后底部浮出材质胶囊操作条，点「对比」跳对比页。
- 入口：条目页右上「⋯」菜单 →「查看历史」。

### 20.2 版本对比

- 新页 `view/WpDiffPage.ets`，数据 `WpApi.compare(lang,fromRev,toRev)`（`action=compare&formatversion=2`），渲染服务端返回的 inline diff HTML。
- **坑**：`WebviewController.loadData()` 首帧抛 `17100001`（控制器未关联），挪进 `onControllerAttached` 也还是空白页。改用 `Web({src:''})` + `loadUrl('data:text/html;charset=utf-8,' + encodeURIComponent(html))` 才正常出图。
- CSS 内联在 `WpDiffPage.CSS`，带 `prefers-color-scheme: dark`，`Web` 设 `.darkMode(WebDarkMode.Auto)`；顶部有红/绿图例与 `#from → #to`。

### 20.3 保存页搜索

- `view/WpSavedTab.ets` 加系统 `Search` 组件（40 高、tertiary 底、圆角 20），跨所有阅读列表按标题/摘要小写包含匹配，有词时平铺结果行，无命中给空态文案。

### 20.4 批量离线

- `view/WpSavedListPage.ets`：列表首行加一张「下载全部离线」卡片（图标 + 标题 + 副标题 + 右侧「开始」），已全下完时标题变「全部已离线」，下载中变「正在离线 i/n」。
- `downloadAll()` 逐条 `WpApi.parse` → 写快照 JSON 到 `WpStore.offlineDir()` → `markOffline`，完成 refresh + toast；已离线条目显示绿色「离线可用」徽标。
- **坑 1**：`bindSheet` 半模态内容区的 `.onClick` 在 uitest 注入下不响应，原来放在半模态里的「全部下载离线」行点不动。
- **坑 2**：`NavDestination` 的 `title` 区域同样不接点击，把入口挪到顶栏文字按钮也没用。最终改成列表内实体卡片，点击正常。

### 20.5 捐款入口

- `view/WpMoreTab.ets`「关于」区新增「支持维基百科（前往官方捐款页）」，走 `common.UIAbilityContext.startAbility({action:'ohos.want.action.viewData', uri:'https://donate.wikimedia.org/'})`。

### 20.6 顺手修的两个 bug

- 保存页计数不刷新：`@StorageLink('wpSavedRev')` 补 `@Watch` → `refresh()`。
- 保存页条目少时卡片垂直居中：`Scroll` 默认 `align` 是 Center，加 `.align(Alignment.Top)`。

### 20.7 验证与产物

- 历史页 / 对比页 / 保存页搜索 / 批量离线（`.shots/h4.jpeg`、`h9.jpeg`、`s4.jpeg`、`p1.jpeg`、`p2.jpeg`）。
- 版本 **1.4.2 / versionCode 1402000**（三处已同步）。
- `dist/wikix-release/01-package/WikiX-1.4.2-unsigned.hap`，**1,261,460 B，SHA-256 `4860C34649649A7A50A09EEFC27F1E8472C499C0A220001D95717123A6D304E0`**。

### 20.8 明确不做

- 可视化编辑器：要 Parsoid 双向 HTML↔wikitext 转换，成本与脆弱度都不划算，维持 wikitext 源码编辑。
- C4 全局搜索索引 / 意图框架接入：需云侧配置，本地无法验证，现只做长按快捷方式。
- A3 通知流真实数据、C5 接续：前者需维基账号凭据，后者需两台设备。
- 修：更多页标题区在浅滚动时被卡片穿透（标题与副标题糊成一片）。根因是 `WpMoreTab` 外层多套了一层 `Column`，Scroll 不是页面根，系统 `GRADUAL_BLUR` 感知不到滚动；同时首屏只让位 8vp，内容一滚就进标题区。改法：Scroll 提到根节点、水平内边距移进内容列、首屏顶距 `topInset + 88`。验证 `.shots/r3.jpeg`（首屏）与 `r6.jpeg`（滚 200vp 后标题区干净）。包重出，**1,261,144 B，SHA-256 `9F62008F41EFFBA3E7D75D5BE0C3F86B063DC1ED40C62F70434ECE52DAD85165`**（覆盖前一个 1.4.2 包）。

## 21. 1.4.3：真机首轮实测 + 版本对比修正

### 21.1 真机装包链路（已跑通，以后照这个走）

- 真机 `SGT-AL10`（Mate 80 Pro Max），`hdc` 串号 `192.168.3.229:36533`，系统 `OpenHarmony-7.0.0.130`，屏幕 1320×2848，截图与设备 1:1。
- 未签名包**装不上**：`hdc install` 报 `code:9568320 error: no signature file`。
- CLI 自动签名走不通：`devecocli auth status` = `Not logged in`；`devecocli signature generate --type debug` 要求先 `devecocli auth login`；`auth login --no-prompt` 又被指回 DevEco Code GUI。
- 实际可行路径：用 **HoKit** 对未签名 hap 一键重签（环境检查 5/5 通过），目标设备要选**真机**，选 emulator 会因模拟器上已装同包名旧包报 `code:9568332 install sign info inconsistent`。签出的包再用 `hdc install` 装真机即可。
- 真机锁屏时 `aa start` 报 `Error Code:10106102 The device screen is locked`，先 `uitest uiInput swipe 660 2400 660 1200 300` 上滑解锁再启动。
- 截图：`hdc -t <串号> shell "snapshot_display -f /data/local/tmp/x.jpeg"`（只认 `.jpeg`）+ `file recv`。

### 21.2 真机已验项（1.4.2 签名包）

引导页、探索首页、条目页、目录抽屉、条目「⋯」14 项菜单、wikitext 编辑页、修订历史（40 条 / 字节差 / 小徽标）、双选对比底栏、版本对比页、系统图片查看页（系统控件「AI处理 / 网格 / 下载」）。截图 `.shots/t2.jpeg`–`t19.jpeg`。

- 真机全局是衬线字体，状态栏时间也是衬线 —— 系统字体被换成衬线主题，应用正确跟随，不是缺陷。
- 版本对比出现**每行重复两遍**（`第56行：第56行：`）+ 右侧横向溢出。

### 21.3 本次修正

- `model/WpApi.ets` `compare()` 请求补 `&difftype=inline`：原来取的是默认 table 两列 diff，两列都被渲染成正文，所以一行出现两次。
- `view/WpDiffPage.ets` CSS：`table-layout` 由 `fixed` 改 `auto`，`td.diff-lineno` 固定 `width:1% + nowrap`，正文列 `overflow-wrap:anywhere`，横向溢出随之消掉。
- 更多页标题穿透在真机深度滚动时仍可见（`.shots/t6.jpeg`），判定为系统 `GRADUAL_BLUR` 在栏底部渐变的正常表现，未再改结构。

### 21.4 产物

- 版本 **1.4.3 / versionCode 1403000**（`AppScope/app.json5`、`WpAboutPage`、`WpMoreTab` 三处已同步）。
- `dist/wikix-release/01-package/WikiX-1.4.3-unsigned.hap`，**1,261,268 B，SHA-256 `E70B70AEE1A5CB8674BF06042CA81B8D0B8FB32A5C02441B946B2F6B22273880`**（未签名，需 HoKit 重签后装真机）。

## 22. 1.4.3 补齐：登录改 clientlogin、首页搜索框落地、版本对比去重

### 22.1 登录：从机器人密码改成主账号密码（clientlogin）

- 官方文档明说 `action=login` 只该配 Special:BotPasswords 用，拿主账号密码走它已 deprecated 且「可能无预警失败」；主账号要安全登录只能用 `action=clientlogin`。
- `common/WpAuth.ets` 新增 `signInClient(user, pass)` / `signInOath(code)` / `finishClientLogin(form)`：取 `type=login` token → POST `action=clientlogin&username&password&logintoken&loginreturnurl` → 读 `clientlogin.status`。
  - `PASS` → whoami 复核 → 落 cookie 与偏好。
  - `UI` → 返回 `NEED_OATH`，登录页弹「两步验证码」输入框，再走 `signInOath`（带 `OATHToken` + `logincontinue=1`）。
  - `FAIL` → 直接显示服务器下发的 `message`（中文维基会给中文文案）。
- **关键坑（这次才挖出来）**：`field()` 用正则从 JSON 里抠 `logintoken` 时没还原 `\` 的 JSON 转义，token 里原本一个反斜杠变成两个，发出去必然 `badtoken: Invalid CSRF token`。修法是在 `field()` 里把 `\\\\`→`\`、`\\"`→`"`、`\\/`→`/` 还原。**这个 bug 同样让之前的机器人密码登录一直是坏的**，A1 的登录链路这次才算真正打通。
- 登录页 `view/WpLoginPage.ets` 顶部加「账号密码 / 机器人密码」分段切换，默认账号密码；字段占位符、按钮文案、底部说明随模式变化；需要两步验证时多出「两步验证码」输入与「验证并登录」按钮。
- 验证：用假账号走 clientlogin，服务器回 `status:FAIL, message:"您输入的用户名或密码错误。请重试。"`，界面原样显示（`.shots/l6/l7.json` 的控件树）。真实账号的正确/2FA 分支留给用户自己验。

### 22.2 首页搜索框：从空壳变成真搜索

- 原来 `WpExploreTab.searchEntry()` 是 Row 伪装的搜索条，`onOpenSearch` 传进 MainPage 后是默认空函数，点了没有任何反应。
- 改法：`searchEntry()` 换成系统 `Search` 组件（保留 44 高、tertiary 底、圆角 22 的外观），原地就能打字；回车/点「搜索」→ `onSubmitSearch(q)` → MainPage `AppStorage.setOrCreate('wpSearchSeed', q)` + `tabsController.changeIndex(2)` → `WpSearchTab` 收到 seed 直接 `submitSearch()`。
- 坑：Tab 是懒构建的，`@StorageLink` 的 `@Watch` 在组件首次挂载时不触发，所以 `aboutToAppear` 里也要读一次 seed。
- 另一条死路（已放弃）：想用 `getFocusController().requestFocus()` 把光标打进搜索框，实测内部 key `__SearchField__wpSearchInput` 报 150003，容器 id 请求返回成功但焦点只在 Search 外壳、键盘不弹；换 key 重建 + `defaultFocus` 在 Tabs 里也不生效。最终改成「首页就地输入」绕开这件事。
- 验证：首页输入「猫」→ 回车 → 搜索页出结果（猫 / 猫科 / macOS / 龙猫 / 猎豹，带缩略图），`.shots/f6.jpeg`。

### 22.3 版本对比：每行重复两遍

- 根因：`action=compare` 默认返回两列 table diff（左删右增），我们当成单列正文渲染，于是每行出现两次、右侧还横向溢出。
- 修法：`WpApi.compare()` 请求补 `&difftype=inline`；`WpDiffPage` 的 CSS 从 `table-layout:fixed` 改 `auto`，`td.diff-lineno` 收成 `width:1% + nowrap`，正文列 `overflow-wrap:anywhere`。
- 验证：`.shots/g6.jpeg`，「第35行：」后面只跟一份内容，无横向溢出。

### 22.4 条目图片（排查结论：功能正常）

- 模拟器实测「猫」「2002年大西洋飓风季时间轴」两条：首图、信息框图、段落中间图都正常显示（`.shots/g2.jpeg`、`e7.jpeg`）。
- 观察到的真实问题是**首帧空白**：条目页从点击到出内容要 8–14 秒，期间只有标题和底栏。若要优化应查 `WpApi.parse` 的响应耗时与首屏骨架，属于性能项，不是图片链路断了。

### 22.5 产物

- 版本 **1.4.3 / versionCode 1403000**。
- `dist/wikix-release/01-package/WikiX-1.4.3-unsigned.hap`，**1,270,316 B，SHA-256 `101C9B2B2BD8AEFD47E1729C452A7AF9BEA100A58ABE63770D3F5FB7240998AD`**（未签名，真机需 HoKit 重签；模拟器可 `hdc install -r` 直接装）。

## 23. 1.4.4：条目首图兜底 + displaytitle 去标签

用户真机报的两处：搜索列表有缩略图、点进去条目没图；某条目标题显示成一串 `<span lang="zh-Hans-CN" …>`。

### 23.1 根因

- **标题显示 HTML**：`loadContent()` 里 `parse` 成功那条分支有 `replace(/<[^>]*>/g,'')`，但 `parse` 失败退回 `/page/summary` 的分支直接用了 `summary.displaytitle`，而它是带 `<span>` 的 HTML 片段。真机上该条目正好走了兜底分支，于是标签原样显示。
- **点进去没图**：原生渲染的图片只来自 `action=parse` 正文里的 `<figure>`。信息框型条目（如「七年战争」）正文里一张 `figure` 都没有，缩略图只存在于 `summary.thumbnail`，所以条目页成了纯文字。

### 23.2 改法（`view/WpArticlePage.ets`）

- 新增 `plainText(raw)`：去标签 + 还原 `&amp; &lt; &gt; &quot; &#39; &nbsp;`，两分支统一走它；兜底分支拿不到有效标题时回落到入参 `title`。
- 新增 `@State heroImage` 与 `heroOf(summary)`：取 `summary.thumbnail.source`，没有才用 `originalimage.source`。**不要自己把 320px 改成 800px** —— 实测拼出来的 `800px-` 地址在图片镜像上 404，页面会留一块空白占位，直接用 thumbnail 原地址就能出图。
- 新增 `sameFile(a, b)` + `shouldShowHero(doc, hero)`：正文第一张 `figure` 与首图是同一个文件（按去掉 `NNNpx-` 前缀后的文件名比）时不重复插，否则在 `doc.blocks` 头部 `unshift` 一个 `figure` 块。Web 渲染分支同样在正文前拼 `<figure><img>`。

### 23.3 验证（模拟器，1.4.4）

- 「七年战争」：标题、副标题之后出现四格油画首图，再往下才是信息框（`.shots/n2.jpeg`）。
- 正文自带图不受影响：「2002年大西洋飓风季时间轴」段落图与图注照旧（`.shots/n3.jpeg`）。
- `parse` 失败兜底分支在模拟器上不好复现（网络正常时都走 parse），标题清洗逻辑两分支共用，按代码保证。

### 23.4 产物

- 版本 **1.4.4 / versionCode 1404000**。
- `dist/wikix-release/01-package/WikiX-1.4.4-unsigned.hap`，**1,272,796 B，SHA-256 `162557514FD57BC7C0D4F2A2655F4692452A62B3F15483E1C1723CE9944CFE9F`**。

### 23.5 追加：标题清洗要按「转义过的 HTML」处理

- 第一版修完没生效，原因：`displaytitle` 有时是**已转义**的 HTML（`&lt;span …&gt;`）。先剥标签再解实体的顺序会把标签当普通文字留下来。
- 现改为 `unescape → 剥标签 → 再 unescape`，并在 `renderHtml()` 入口再洗一次 `displayTitle`（幂等），保证无论走哪条加载路径都不会把 `<span class="mw-page-title-main">` 画到屏幕上。如果清洗结果里仍残留 `<`，直接退回入参 `title`。
- 另加：`parse` 失败后自己再重试 2 次（间隔 0.9s / 1.8s），仍失败才拿 summary 兜底，并在摘要末尾提示「正文这次没能完整加载，点右上「⋯」里的「重新加载」再试一次」，避免让人以为条目就这么短。
- 验证：模拟器 1.4.4 打开「2002年大西洋飓风季时间轴」，大标题正常两行、首图与图注、脚注与内链齐全（`.shots/q4.jpeg`）。
- 最终包：`WikiX-1.4.4-unsigned.hap`，**1,273,912 B，SHA-256 `739E0AEDF76B8537475B40C2C24193D48D1C105AC0AA1CF58B83DCAB2FB567C4`**。
- **真机提醒**：真机上装的仍是 1.4.2 签名包（hdc 已断连），这两个修复都要 1.4.4 重签后才看得到。

## §24 1.4.5 活动页顶部块改为随列表滚动

问题：`WpHistoryTab` 的「最近浏览」标题行 + 洞察统计卡 + 横滑卡片区原本都在 `List` 之外作为固定表头，列表上滑时这一整块不动，占掉小半屏。

改法：把三块并进 `List` 的第一个 `ListItem`（`recentTitleRow()` / `insightCard()` / `recentStrip()` 三个 builder），整页一个滚动流，头部随内容一起滚走；页面顶部内缩从 builder 内部 `padding(top: topInset + 58)` 上移到外层 `Column.padding`，保证 `List` 可视区从标题栏下方开始。

同时 `.sticky(StickyStyle.Header)` 改为 `None`：吸顶会让分组头盖住"半条"条目（截图 v1 里「七年战争」标题被「今天」盖掉），官方活动页也不吸顶。

结论（回答"能否调系统的滑动隐藏工具"）：ArkUI 没有现成的"滚动折叠表头"组件；`NavDestination` 的 title 折叠只作用于导航标题栏，不作用于页面内自定义块。原生正解就是把头部并入滚动容器，已有 `WpScroll.track` 保留不动。

验证（模拟器 127.0.0.1:5555）：`.shots/v2.jpeg` 上滑后头部滚走、首行完整无遮挡；`.shots/v3.jpeg` 下滑回顶头部复位、清除按钮可用。

## §25 1.4.6 双击回顶 + 收藏图标真实切换

三项改动：

1. **双击底栏页签回顶**：`MainPage.tabItem` 的 onClick 里，点在当前页签时记时间戳，400ms 内再点同一页签就发 `wpTopTickTab` / `wpTopTick` 两个 AppStorage 键；五个页签各自 `@StorageProp('wpTopTick') @Watch('onTopTick')`，只认自己的序号（探索 0 / 保存 1 / 搜索 2 / 活动 3 / 更多 4），命中就 `scroller.scrollEdge(Edge.Top)`。为此给五个页面都补了 `Scroller` 并绑到各自的 Scroll/List 上（保存页命中列表与列表视图各一个，用 try/catch 兜住未绑定的那个）。
   - 单击当前页签不做任何切换，避免误触打断阅读；原来的 `changeIndex(index)` 同页调用一并去掉。

2. **条目页双击标题栏回顶**：`WpArticlePage` 标题栏中间那段 Column 上自己判双击（不用 TapGesture，避免和左侧返回键抢手势），命中调 `scrollTop()`：原生排版走 `bodyScroller.scrollEdge(Edge.Top)`，网页排版走 `controller.runJavaScript('window.scrollTo(...)')`。
   - 坑：一开始用 `scrollTo({yOffset:0})` + `WpHaptic`，测试时页面被弹回主界面，换成 `scrollEdge` + try/catch 后稳定。

3. **收藏图标不切换（真 bug）**：根因不止一处。
   - `WpIcon` 的 `bookmark` 与 `bookmarkLine` 原本都映射 `sys.symbol.bookmark`，两个名字同一个图标，只能靠颜色区分。系统里有 `sys.symbol.bookmark_fill`，已加 `bookmarkFill` 映射。
   - 更深一层：`WpIcon` 的 `iconName` 是普通成员，父组件状态变化时图标不刷新（试过改 `@Prop`，反而出现图标变空、回退成 house 兜底的情况，已回退）。最终在条目页三处改成 `if (saved) SymbolGlyph(bookmark_fill) else SymbolGlyph(bookmark)` 直接内联，靠分支切换重建节点。
   - 底栏那一项还有一层：`Tabs` 的 `tabBar` 只在构建时生成一次，`saved` 变化不会重建。改成 Tabs 只负责系统的浮岛材质与等分宽度（五个 tabBar 全给空 builder + `hitTestBehavior(None)`），真正的五个工具项用一层 `Row` 叠在上面，点击由 Row 自己的 onClick 派发（原来外层 Column 按"四项等分"派发是错的，五项里「保存」永远点不到，已一并删除那段派发逻辑）。
   - 调用处用 `if (this.saved) { this.bottomBar() } else { this.bottomBar() }` 让底栏整体跟着状态重建。

验证（模拟器 127.0.0.1:5555）：
- `.shots/w1.jpeg` 探索页上滑后双击页签回到顶部。
- `.shots/z5.jpeg` 泰戈尔条目滚到中段后双击标题栏回到首屏（大标题+首图）。
- `.shots/z8.jpeg` 底栏点「保存」→ 顶部与底栏同时变蓝色实心 `bookmark_fill` + 「已保存」。
- `.shots/z9.jpeg` 再点一次 → 两处同时回到描边书签 + 「保存」。
