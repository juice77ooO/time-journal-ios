# 全 App 薄荷绿视觉更新验收记录

需求确认：2026-11-07；验证与交付整理：2026-11-08。

后续修订：未结束列表的状态文字、分组标题与播放按钮已按用户新确认方案更新；当前样式及验证见 [2026-11-08 按钮验收记录](2026-11-08-task-playback.md)。本文保留首轮视觉更新的历史截图与结果。

## 仓库与范围

- 私有仓库：https://github.com/juice77ooO/time-journal-ios
- 原始 `main` 基线：`16aac32`；功能分支：`codex/mint-ui-refresh`。功能修改只在分支提交，通过草稿 PR 等待用户审阅；大字号自动审计仍有待复核项。
- 任务、日/周复盘、详情、任务编辑、完成复盘、时段编辑与完成时间编辑使用同一视觉规范；数据库无法打开的错误页面也沿用主题。
- 主标题 20 pt Bold；分组标题、任务名称 17 pt Semibold；辅助文字 15 pt Regular。以上为默认字号，通过 `@ScaledMetric` 跟随动态字体放大。
- 顶部 `#E1FCF1` 到底部 `#F7F9FC`；统一深绿强调色、浅色实心容器；去除自定义卡片的玻璃材质、阴影与描边。
- 移除名称搜索入口、输入框、相关状态和查询分支；移除任务行左侧状态装饰图标及底色。未结束/已结束切换、文字状态、未来任务可达性保留。
- 无障碍字号下，任务行与详情数值改为纵向排列，长名称完整换行；导航标题放在导航栏下方，避免原生固定高度截断。原生警告框、日期控件、分段控件和标签栏保留系统排版与交互。

## 修改文件

| 文件 | 修改内容 |
| --- | --- |
| `App/Views/JournalTheme.swift` | 集中动态字阶、渐变、实色容器、按钮和自适应导航标题；时间格式化逻辑不变 |
| `App/Views/TaskListView.swift` | 搜索与行图标删除；新主题、状态文字与大字号布局 |
| `App/ViewModels/TaskListViewModel.swift` | 删除名称匹配分支，保留任务状态筛选 |
| `App/Views/ReviewDashboardView.swift` | 日/周复盘字阶、容器、日期区域与分组标题 |
| `App/Views/ReviewEditorView.swift` | 完成结果、原因、备注样式；大字号结果纵排；关闭按钮增加稳定测试标识 |
| `App/Views/TaskDetailView.swift` | 详情与操作主题，大字号键值纵排 |
| `App/Views/TaskFormView.swift` | 任务表单、分组标题与辅助说明字阶和颜色 |
| `App/Views/SessionEditorView.swift` | 时段及完成时间表单统一主题 |
| `App/TimeJournalApp.swift` | 标签栏颜色和数据库错误页样式 |
| `UITests/TimeJournalUITests.swift` | 搜索移除、分段/详情回归、截图、按钮对比度；键盘收起与稳定定位；取消旧对比度豁免 |
| `README.md`、`开发规范2.0.md`、`docs/plans/2026-11-07-mint-ui-refresh.md` | 更新本次授权范围及实施说明，明确覆盖旧搜索和紫粉玻璃规范 |
| 本文与 `mint-ui/` | 验证结果和真实模拟器截图 |

`Core` 目录、数据模型、业务服务、计算公式、持久化配置及数据库标识未改变。没有添加网络、SDK、权限或数据库迁移。

## 验证

- 核心测试：`swift test --package-path Core --scratch-path /private/tmp/timejournal-mint-core`，14 项通过，覆盖时间计算、状态切换、计划锁定、数据重开、失败回滚、修正及级联删除。日志 `/private/tmp/timejournal-mint-core.log`。
- iPhone 17 Pro / iOS 26.3.1 / 默认字号：7 项 UI 用例通过，结果包 `/private/tmp/timejournal-mint-delivery.xcresult`，摘要保存于 [标准字号测试摘要](mint-ui-standard-summary.json)。覆盖创建→开始→暂停→继续→完成→原因→日周复盘、备注保存、后续补填及原始时段入口、前后台及进程重启恢复、切换确认与取消、移除搜索后的状态筛选及编辑路径。
- iPhone 16e / iOS 26.3.1 / 无障碍中等字号：创建→计时→完成→复盘路径通过（`/private/tmp/timejournal-mint-accessibility.xcresult`）。最终大字号布局的专项测试 **1 项通过、1 项失败**：长标题分段、详情、任务编辑与完成时间修正通过；首页/日复盘自动审计报告 `Contrast failed`。结果包 `/private/tmp/timejournal-mint-accessible-layout.xcresult`，原始结果见 [大字号测试摘要](mint-ui-accessibility-summary.json)。不能宣称全部无障碍检查通过。
- Release 设备目标无签名构建通过：`xcodebuild -project TimeJournal.xcodeproj -scheme TimeJournal -configuration Release -destination 'generic/platform=iOS' -derivedDataPath /private/tmp/timejournal-mint-release CODE_SIGNING_ALLOWED=NO build`。表单调整后日志 `/private/tmp/timejournal-mint-release-delivery.log`；最终将大字号标题移到滚动容器外后，同一命令再次通过。
- `git diff --check` 通过；`Core` 与 main 无差异。
- 配色计算：辅助文字对薄荷绿背景约 5.39:1，主按钮白字对深绿约 7.19:1。计算与模拟器审计不替代真机显示和用户体验验证。

### 验证中发现并处理的问题

- 导航栏固定高度限制自定义大字号标题，现改为无障碍字号下使用滚动容器外的独立标题区域，滚动内容裁剪在自己的视口内。标准字号的 7 项完整回归在最终大字号专用布局调整前通过；最后一轮仅复测受影响的大字号路径。
- “开始”按钮曾继承正文深色，已显式使用白字，并增加有任务列表的对比度审计。
- 两个测试在键盘遮挡保存区域时未创建任务，现通过已有“收起键盘”操作完成表单；保存逻辑不变。
- 备注自动保存会将“收起”改名为“完成”，测试现使用稳定的关闭按钮标识，仍验证关闭时持久化。
- 小屏大字号下，日复盘自动审计曾受底部标签栏渐隐区域影响；滚动后中间版本通过了审计。最终为解决标题与滚动内容重叠，改用独立标题及裁剪视口后，自动审计仍报告文字对比度告警。截图中深色文字可见，配色理论对比度符合预期，但当前没有足够证据把所有告警归为工具误报。测试没有添加豁免，保留失败结果并在草稿 PR 中明确标注，需结合真机辅助功能进一步复核。

## 截图

截图来自隔离的 UI 测试数据，不包含真实用户任务。

| 任务与表单 | 复盘与修正 |
| --- | --- |
| [任务列表](mint-ui/mint-task-list.png) | [日复盘](mint-ui/mint-daily-review.png) |
| [正在计时](mint-ui/running-card.png) | [周复盘](mint-ui/mint-weekly-review.png) |
| [任务详情](mint-ui/mint-task-detail.png) | [完成与原因](mint-ui/completion-review.png) |
| [任务表单](mint-ui/mint-task-form.png) | [工作时段修正](mint-ui/mint-session-editor.png) |
| [空任务页](mint-ui/mint-empty-tasks.png) | [完成时间修正](mint-ui/mint-finish-editor.png) |

大字号截图：[任务列表](mint-ui/large-mint-task-list.png)、[表单](mint-ui/large-mint-task-form.png)、[详情](mint-ui/large-mint-task-detail.png)、[日复盘完整可见区域](mint-ui/large-mint-empty-review-accessibility.png)。

## UX 自检与限制

- 用户路径：计时、创建、任务切换、完成后复盘、后续补填、查看及修正原始时段的入口和保存反馈保留；只删除明确要求移除的搜索。
- 界面层级：以页面标题、分组、任务名称与辅助文字建立字阶；运行状态保持优先呈现，弱化容器装饰；操作状态不只依赖颜色。
- 已验证：核心自动化、模拟器交互、标准和无障碍字号截图、标准字号限定页面的无障碍审计、Release 构建；最终大字号审计未通过。
- 未验证：真机锁屏、VoiceOver 实际朗读、iOS 17 运行时、iPad/横屏、所有极端字号及真实用户可用性。本次测试不能代表这些环境通过。
- 大字号需要更多滚动；移除搜索后，大量任务的查找成本可能增加。这是已确认功能范围带来的取舍，未新增替代搜索。
- 保留现有浅色模式；系统标签栏、原生警告框与日期选择器的材质及字体可能随 iOS 版本变化。未签名安装、未发布，也不直接合并至 main。
