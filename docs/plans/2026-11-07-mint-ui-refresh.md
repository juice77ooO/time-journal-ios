# 全 App 薄荷绿视觉更新实施计划

**目标：** 全 App 使用 20 pt Bold 页面标题、17 pt Semibold 分组及任务名称、15 pt Regular 辅助信息；删除名称搜索和任务行左侧装饰图标。

**架构：** 在现有 JournalTheme 中集中颜色、动态字号与容器样式，各 SwiftUI 页面复用。保留 Models、Services、持久化和操作回调；ViewModel 只移除名称查询分支。

**技术栈：** Swift 6、SwiftUI、SwiftData，iOS 17+，纯本地。

## 已确认范围与优先级

- 用户：记录个人工作时间、查看偏差并复盘的个人用户。
- 场景：创建计划、工作中开始/暂停/切换、完成后记录原因、查看日周投入或修正历史时段。
- 成功标准：同样的入口可完成原有任务，计时状态、原始数据、保存结果与错误反馈均保留。
- P0：任务名称、状态、工时、开始/暂停/继续/完成；P1：计划、偏差、原因和日期；P2：装饰小猫。
- 最新用户授权覆盖旧规范中“保留搜索”和“锁定紫粉玻璃样式”的条款，其他业务规则继续有效。
- 页面顶部 #E1FCF1 到底部 #F7F9FC，低对比度实色容器，无卡片描边、模糊和阴影；文字与按钮保持可读对比度。
- iOS 系统警告框、日期控件和底部标签遵循原生排版；App 自有页面标题、正文和弹窗内容统一字阶，字号随动态字体缩放。

## 实施顺序

1. 保存现有代码为 main（16aac32），创建私有仓库及 codex/mint-ui-refresh 分支。
2. 更新 App/Views/JournalTheme.swift：字阶、颜色、弱边界容器、按钮及统一导航标题。
3. 更新 App/TimeJournalApp.swift 与全部 App/Views 页面：统一字体、背景、表单与导航；大字号下优先保证信息和操作可达。
4. 更新 TaskListView.swift、TaskListViewModel.swift：删除搜索入口、状态和查询逻辑，移除行图标，保留未结束/已结束分段。
5. 更新 UITests/TimeJournalUITests.swift：回归搜索移除后分段与详情入口，保留核心路径测试，采集真实运行截图。
6. 运行核心测试、模拟器 UI 测试与 Release 构建；检查标准/无障碍字号截图，记录失败与环境限制。
7. 编写 docs/verification/2026-11-07-mint-ui-refresh.md，更新 README；提交、推送、创建 PR，等待用户审阅，不合并。

## 验证命令

- `swift test --package-path Core --scratch-path /private/tmp/timejournal-mint-core`
- `xcodebuild -project TimeJournal.xcodeproj -scheme TimeJournal -destination 'platform=iOS Simulator,id=801E3639-E885-4745-93C0-1CA1F128A141' -derivedDataPath /private/tmp/timejournal-mint-build CODE_SIGNING_ALLOWED=NO test`
- `xcodebuild -project TimeJournal.xcodeproj -scheme TimeJournal -configuration Release -destination 'generic/platform=iOS' -derivedDataPath /private/tmp/timejournal-mint-release CODE_SIGNING_ALLOWED=NO build`

自动化与截图检查不等同真实用户测试；未运行的真机、VoiceOver 和 iOS 17 检查明确记录。
