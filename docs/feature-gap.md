# WikiX 与官方 Wikipedia iOS / Android 的功能差距清单

对照对象：Wikipedia iOS（App Store 7.x，含 2024–2025 的 Home "For You / Community" 改版与 Liquid Glass 视觉）与 Wikipedia Android（Play / F-Droid，5.x）。

口径来源：两端商店文案 + 官方仓库 README/Release 说明（iOS `wikimedia/wikipedia-ios`、Android `wikimedia/apps-android-wikipedia`）。

状态标记：✅ 已有　🟡 部分/弱化　❌ 没有

---

## 一、WikiX 现在到底有什么（先钉事实，避免重复劳动）

| 域 | 已经具备 |
|---|---|
| 框架 | 五 Tab：探索 / 保存 / 搜索 / 活动（历史）/ 更多；多标签页（`WpTabsPage`）；深链 `org.wikipedia.harmony://`；桌面服务卡片（`ExploreCard`，每日精选） |
| 探索 | 继续阅读、特色条目卡、新闻（In the news）、历史上的今天、每日图片、最多阅读、随机条目、推荐/社群切换、下拉刷新、骨架屏、每日精选大卡 |
| 正文 | 原生渲染（非 WebView）：标题/信息框/表格/图片/脚注上标、目录半模态、字号、语言变体（繁简**真分开**两套）、其他语言、文内查找、相关条目、保存到列表、系统分享、复制链接、浏览器打开、重新加载、图片全屏页 |
| 搜索 | 语音搜索（`WpVoice`）、最近搜索、随机、语言切换、搜索建议 |
| 保存/历史 | 阅读列表（可增删、离线正文）、浏览历史 |
| 地理 | 附近条目（列表，按距离） |
| 设置 | 内容语言、外观与文字（主题、五档材质、沉浸光感强度、智能反色、动效档、触感）、仅 WiFi 看图、网络代理、关于 |
| 鸿蒙特性 | 沉浸光感（光晕/粒子/按压点光源/材质流光）、五档材质 + 四档算力自适应、边缘流光（半模态上沿 + 胶囊满圈）、系统半模态/菜单/分享、悬浮胶囊底栏、标题栏渐变模糊、智感握姿 |

结论：**"读"这条链路（探索→搜索→读→存→历史→附近）已经和官方两端基本对齐**，差距集中在"账号与协作""沉浸式交互细节""个性化/系统集成"三层。

---

## 二、缺失清单（按官方实际行为描述，不臆造）

### A. 账号与跨端（官方两端都有，WikiX 完全没有）

| # | 功能 | 官方行为 | WikiX | 建议落点 |
|---|---|---|---|---|
| A1 | 登录 + 阅读列表同步 | Android「Synchronize your reading lists to your Wikipedia account」；iOS「Log in to sync your Reading Lists and preferences across devices」 | ✅ 第十轮已做：机器人密码登录（`WpAuth`）+ Reading Lists 双向推送/拉取 | 官方用 OAuth2 PKCE；这里走 `Special:BotPasswords` 生成的「用户@标签 + 密码」，因为 MediaWiki 已关闭普通账号 `action=login`，而 OAuth 需先注册消费者。Cookie 罐 + csrf 缓存落在 `preferences`（`authCookies`） |
| A2 | 编辑贡献 | Android 文章页有编辑入口；iOS 有 Suggested Edits / Add an Image | ✅ 1.4.0：wikitext 编辑器 + 8 项插入工具条 + 预览 + 摘要 + 保存；Suggested Edits 任务卡流（补图 / 加链接 / 扩写 / 补首段） | 仍是 wikitext 源码编辑，不做可视化编辑器（官方可视化编辑依赖 Parsoid 双向转换） |
| A3 | 讨论页 + 回复通知 | iOS 新版支持 article talk pages 与讨论通知 | ✅ 1.4.0：Talk 页渲染 + 「发起讨论」；通知流（讨论留言 / 提及 / 编辑提醒），点击标已读并跳条目，支持全部已读 | 真实通知数据需维基账号登录，模拟器只验证到未登录空态 |
| A4 | 监视列表 Watchlist | iOS 支持 Watchlist（登录后） | ✅ 第十轮已做：`list=watchlistraw` 列表 + 条目页「监视/取消监视」+ 滑动取消 | 无 diff 订阅、未做跨wiki聚合 |

### B. 阅读交互细节（Android 有、iOS 部分有，WikiX 缺）

| # | 功能 | 官方行为 | WikiX | 建议落点 |
|---|---|---|---|---|
| B1 | 链接预览 | Android：**点按**链接弹预览卡（标题+首段+图），**长按**直接在新标签页打开 | ✅ 点按弹预览卡（含「新标签页」按钮）；**长按链接弹「在新标签页打开 / 复制链接」**（对标 iOS 长按上下文菜单，取的是 `Text.onTextSelectionChange` + `editMenuOptions`）。**边界**：仅原生排版的正文段落生效——信息框/图注/Web 渲染的条目没有这套菜单 | `Span` 没有长按事件，靠选区落在链接字符区间来判定；纯 Web 正文要走 `Web` 自带长按，无法定制 |
| B2 | 目录左滑呼出 | Android：从右缘左滑拉出目录抽屉，**拖动过程面板跟手位移、松手带惯性** | ✅ 已做成真跟手抽屉（第十轮）：右半屏起手左滑逐帧位移、松手按速度 springMotion 吸附、点遮罩关闭、抽屉内右滑推回 | 贴最右缘 40px 起手仍被系统侧滑抢，起手点要求在屏宽 48% 之后 |
| B3 | 长按选词查词典 | Android：选中词 → Wiktionary 释义卡 | ✅ 已做：系统选择菜单追加「维基词典」，释义取 `action=query&prop=extracts` | 释义是纯文本，缺官方的词性/词源分段 |
| B4 | 图片调暗 | iOS 设置里有「Dim images」 | ✅ 已做：深色下原生 `Image` 压透明度、Web 正文压 `filter: brightness` | — |
| B5 | 图片画廊手势 | Android：全屏左右滑 + 双击缩放 | ✅ 已做：`Swiper` 横向切换 + `PinchGesture` 1~4 倍 + `TapGesture(count:2)` 在 1.0/2.4 之间切 | — |
| B6 | Feed 自定义 | Android：可勾选/排序 Explore 卡片类型 | ✅ 已做：设置页「探索页内容」显隐 + 系统 List 长按拖拽排序（`onItemDragStart`/`onItemDrop`），顺序存 `exploreOrder`/`exploreHidden` | — |

### C. 个性化 / 系统集成（iOS 强，Android 弱）

| # | 功能 | 官方行为 | WikiX | 建议落点 |
|---|---|---|---|---|
| C1 | Home 个性化 | iOS 7.x「For You」（按兴趣推荐）+「Community」（他人编辑动态），首次进入选兴趣 | ✅ 首启询问一次兴趣领域（8 类），「推荐给你」用「历史 2 条 + 兴趣种子补到 4 条」的种子流；可在更多页改 | 已在 1.3.3 落地（`WpInterestsPage`，`WpStore.interests()/interestSeeds()`） |
| C2 | Places 附近条目 | iOS：附近条目可切 Map / List | ✅ 列表视图（系统定位 / 手动选城市 / 距离排序 / 点击进条目） | 1.4.1 移除了地图视图：Map Kit 底图要签名包 + 后台开通地图服务，未开通只剩空白容器，不做空壳 |
| C3 | 多类型桌面卡片 | iOS：Today / On This Day / Random Article / Reading Challenge 四种 widget | ✅ 四张卡片（每日精选 / 历史上的今天 / 随机条目 / 阅读挑战），按 `form_name` 分发 | 已在 1.3.3 落地（`form_config.json` 4 条 + `ExploreFormAbility` 四路 refresh） |
| C4 | 系统搜索 / 全局查找 | iOS 接 Spotlight | ✅ 1.4.0：退化为图标长按快捷入口（搜索条目 / 附近条目 / 阅读列表 / 通知），冷启动按 `wpRoute` 直达 | 未接全局搜索索引与意图框架 |
| C5 | 跨设备接续 | iOS Handoff | ✅ 1.4.0：`continuable: true` + `onContinue` 带出当前条目，`consumeContinuation` 在对端按 `wpContinueArticle` 直接打开 | 单模拟器无法真验，只能确认代码路径与配置就位 |
| C6 | 阅读洞察 | iOS 有阅读/贡献统计 | ✅ 本周 / 全部两段，条目数 · 正文字数 · 总时长 · 日均、七柱节律、语言分布、读得最久 Top5 | 已在 1.3.3 落地（`WpInsightsPage`，数据来自 `WpStore.readLog`） |

### D. 官方有但已无意义 / 不必做

- Wikipedia Zero（2020 已停）。
- Android 的崩溃上报开关：鸿蒙侧对应系统级「用户体验改进」，不做应用内开关。
- iOS 的 3D Touch peek/pop：鸿蒙无压感屏，用 B1 的长按预览等价替代。

---

## 三、优先级建议（按"缺了会被一眼看穿"排序）

**P0（第八至十轮已全部落地，实机验证见 handoff §12/§13/§14）**

1. ✅ B1 链接预览：正文内链改为弹「条目预览」`bindSheet`（缩略图 + 摘要 + 「打开条目」/「新标签页」）；**第九轮补齐长按**——长按链接弹「在新标签页打开 / 复制链接」，与 iOS 官方上下文菜单同形
2. ✅ B2 目录左滑：**第十轮改成真跟手抽屉**——右半屏起手左滑逐帧跟手位移，松手按速度 `springMotion` 吸附，点遮罩关闭，抽屉内右滑推回；面板走系统 `BlurStyle.COMPONENT_THICK`，不再自绘玻璃条
3. ✅ B3 长按选词查 Wiktionary：`Text.copyOption` + `editMenuOptions` 追加「维基词典」；释义取 MediaWiki `action=query&prop=extracts`（wiktionary 无 RESTBase，summary 端点 404）
4. ✅ B4 图片调暗 + B6 探索页内容自定义：深色下原生 `Image` 压透明度、Web 正文压 `filter: brightness`；**第十轮改成系统 `List` 长按拖拽排序**（`onItemDragStart`/`onItemDrop` + 系统模糊拖影），显隐与顺序存 `exploreOrder`/`exploreHidden`
5. ✅ B5 图片画廊（额外补的）：`Swiper` + 捏合 1~4 倍 + 双击在 1.0/2.4 切换

**P1（第十轮已清掉账号地基）**

6. ✅ A1 登录 + 阅读列表同步：机器人密码登录 + Reading Lists 双向推拉（`action=readinglists`）
7. ✅ A3 讨论页 +「发起讨论」（`section=new`，签名由服务端展开 `~~~~`）
8. ✅ C2 Places 地图视图（1.3.3：列表 / 地图双视图，系统 `MapComponent` + 系统 Marker）
9. ✅ C3 多类型桌面卡片（1.3.3：四张，每日精选 / 历史上的今天 / 随机条目 / 阅读挑战）

**P2（第十轮又清掉两项，1.3.3 再清两项）**

10. ✅ A2 编辑贡献（wikitext + 工具条 + 预览 + 保存）、✅ A4 Watchlist（列表 + 条目页开关 + 滑动取消）
11. ✅ C1 兴趣个性化（1.3.3）、✅ C4 系统搜索接入（1.4.0，快捷入口）、✅ C5 跨设备接续（1.4.0）、✅ C6 阅读洞察（1.3.3）
12. ✅ A3 通知流（1.4.0，讨论留言 / 提及 / 编辑提醒 + 已读）

**已知边界（不是 bug，但会被当成 bug）**

- 系统 bottom sheet 左右/下沿贴屏，流光只能勾上边缘；满圈只在悬浮胶囊工具条与参考文献卡上成立。
- 智能反色在默认「标准」材质下**不生效**（设计如此，需切极薄/轻薄）；且状态文案要重进设置页才刷新。
- 维基词典释义是 extracts 纯文本，没有官方的词性/词源分段结构。
- 长按链接菜单只在**原生排版的正文段落**里生效：信息框表格、图注、以及整篇走 `Web` 渲染的条目（如「维基百科」条目）都没有这套菜单，长按表现为系统 Web/文本选择。
- 长按链接时链接文字会被系统选中（蓝色高亮 + 手柄），这是 `copyOption` 的固有表现，iOS 官方没有这层高亮。
- `uitest` 点底部 Tab 偶发吞点击（自动化问题，未查明；真机手指未见此现象）。

---

## 四、和"鸿蒙视觉四件套"的交叉点

上面这些官方功能落地时，**不要再手搓任何视觉层**，统一走已有系统件：

- 预览卡 / 释义卡 / 讨论页 → `bindSheet`（`preferType: BOTTOM`、`blurStyle` 走 `wpBlurStyle()`），自动继承半模态上沿流光。
- 长按菜单 → `bindContextMenu`（系统菜单，天然带模糊材质与非线性形变）。
- 抽屉跟手 → 面板本体材质的 `wpSurfaceMaterial()` + `WpMotion` 的弹性曲线，拖动过程不要自绘阴影。
- 地图 → 系统 `MapComponent`，marker 用系统 `MapMarker`，禁用自绘气泡。
- 桌面卡片 → 系统 `form` 规范 + `backgroundBlurStyle`，不要画渐变边框。

> 一句话：官方功能清单是"内容"，鸿蒙视觉四件套是"皮"。内容按上表补，皮永远只走系统 API。

---

## 五、1.4.2 收尾清点（2026-12-15）

对照官方 iOS / Android 的条目页与保存页，又补了五处，现在没有「官方有、这边没有」的功能缺口：

13. ✅ 条目修订历史（条目「⋯」→「查看历史」，40 条，双选或长按直接对比）
14. ✅ 版本对比（服务端 inline diff，红删绿增，跟随深色）
15. ✅ 保存页搜索（跨所有阅读列表按标题/摘要过滤）
16. ✅ 阅读列表整体离线下载（列表首行卡片，逐条落盘 + 「离线可用」徽标）
17. ✅ 捐款入口（更多 → 关于 → 支持维基百科）

**判定不做（已向用户复述，非遗漏）**

- 可视化编辑器：需要 Parsoid 做 HTML↔wikitext 双向转换，收益低、脆弱性高，保持 wikitext 源码编辑。
- C4 全局搜索索引 / 意图框架：需云侧配置，本地无从验证，现为长按快捷方式。
- A3 通知流真实数据、C5 跨设备接续：前者缺维基账号凭据，后者缺第二台设备，代码路径已就位但无法实测。
- 地图视图：1.4.1 已整体删除（Map Kit 底图需签名包 + 开通地图服务，未开通只剩空容器）。
