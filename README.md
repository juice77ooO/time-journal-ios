# 工时手记 2.0

私有源码仓库：[time-journal-ios](https://github.com/juice77ooO/time-journal-ios)。当前采用方案 B「柔和紫」主题：`#F1EBFF` → `#F7F4FF` → `#FAFAFE` 纵向渐变、白色卡片、深蓝灰文字与 `#7C5CFF` 强调色。主题覆盖任务、日/周复盘、详情和编辑弹窗，保持动态字体的 20/17/15 pt 字阶及现有布局。任务按「未结束／已结束」浏览，名称搜索及任务行左侧装饰图标已移除。主题 Token 与原生控件配色集中在 `App/Views/JournalTheme.swift`。

当前实施范围见 [柔和紫计划](docs/plans/2026-11-11-soft-purple-theme.md)，验证与对比度取舍见 [柔和紫验收记录](docs/verification/2026-11-11-soft-purple.md)。分段选择器和底部导航采用定制配色绘制，保留原生标签、点击、无障碍及布局。历史视觉记录见 [首轮验收](docs/verification/2026-11-07-mint-ui-refresh.md)；原生系统警告框与日期选择控件保留系统排版。

2026-11-08 任务列表进一步精简，移除对应状态文案与分组标题；2026-11-11 将播放按钮同步为紫底白色图标、进度环同步为浅紫轨道和紫色弧线。圆环表示累计有效工时 / 预计有效工时，达到预计时长只显示满环，不自动完成。历史设计见 [按钮更新验收记录](docs/verification/2026-11-08-task-playback.md)，当前主题范围及对比度取舍见 [方案 B 实施计划](docs/plans/2026-11-11-soft-purple-theme.md)。

独立的 iOS 17+ 个人任务工时追踪 App。SwiftUI + SwiftData，纯本地离线，无账号、网络或第三方 SDK。工程不读取其他版本的数据。

## 打开与使用

用 Xcode 26.3 或兼容版本打开 `TimeJournal.xcodeproj`，选择 `TimeJournal` scheme 和 iOS 17+ 模拟器后运行。真机运行需在 Xcode 的 Signing & Capabilities 中选择自己的开发团队；应用标识为 `com.evanna.timejournal2`，如该标识不可用于你的团队，可在 target 设置中更换为你拥有的唯一标识。首页与应用图标使用同一羊毛毡小猫形象。

首次打开没有示例数据。点击「任务」右上角 `+`，填写任务名称和预计有效工时；开始后可暂停、继续或完成。完成成功会直接出现偏差和原因面板。复盘日视图展示整体执行、任务完成与可点选的耗时柱图，偏差明细与完成状态 Tab 通过模块入口打开。周视图展示每日已完成／未完成双柱、累计完成量、每日投入与偏差率双轴折线。周柱图仅展示数量；点击折线节点可在节点上方查看当天总时长与整体时间偏差率。时段与完成时间仍从任务详情修正。2.1 验证范围及限制见 docs/verification/2026-11-20-review-2.1.md。

灵动岛计时适用于 iOS 18+ 且支持灵动岛的 iPhone。开始任务后切到主屏幕或其他 App，显示主题紫色 ▶ 图标和自动更新的 `HH:mm` 有效工时。暂停后显示 ⏸ 并保留时长，继续后接着计时，完成或放弃后关闭。验收对象为小猫图标的 `com.evanna.timejournal2`；验证范围见 [灵动岛验收记录](docs/verification/2026-11-23-dynamic-island-fix.md)。

锁屏实时活动采用已确认的 B「工时优先」布局：大号实际用时，同时显示任务名称、计时/暂停状态及预计用时。浅色模式白底黑字，深色模式黑底白字，实际用时标签与数字使用主题紫色。按用户确认的方式由 App 同步系统模式，后台切换模式后返回 App 更新。时间均为 `HH:mm`，实际用时不计暂停，名称修改同步更新。复用本地实时活动，不发送普通推送通知；首次出现时可由 iOS 显示实时活动授权提示。最新验证见 [配色验收](docs/verification/2026-11-23-lock-screen-system-colors.md)，历史布局与生命周期见 [锁屏卡片记录](docs/verification/2026-11-23-lock-screen-card-b.md)。

本地数据库打开失败时，App 显示错误并停止写入，不会清空旧记录或自动创建空数据库冒充恢复成功。删除任务会在确认后删除关联时段和复盘。

## 开发验证

```sh
swift test --package-path Core
xcodebuild -project TimeJournal.xcodeproj -scheme TimeJournal -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project TimeJournal.xcodeproj -scheme TimeJournal -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO test
# 在已启动的 iPhone 模拟器中验证实际共享活动状态的兼容解码和格式：
zsh Scripts/check_live_activity_state.sh SIMULATOR_UDID
```

核心逻辑位于 `Core/Sources/TimeJournalCore/Models` 和 `Services`，可在 macOS 上运行独立磁盘持久化与业务测试。App 的页面与视图模型在 `App/Views`、`App/ViewModels`。`UITests` 默认使用独立内存数据；进程重启测试使用独立命名的磁盘测试库，均不接触正常使用的数据库。新增 Swift 文件后运行 `python3 Scripts/generate_project.py` 更新工程引用。设计与需求追踪见 `docs/plans/2026-10-28-time-journal.md`，实际验证见 `docs/verification/2026-11-01-acceptance.md`。

本项目尚未进行真实用户可用性测试；自动化测试和模拟器构建不能代替真机辅助功能、长期使用与真实体验验证。
