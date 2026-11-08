# 任务列表播放按钮验收记录

## 实现与文件

- `App/Views/TaskListView.swift`：删除未结束任务行的“待开始 / 已暂停”文案与“待开始与已暂停”分组标题；保留预计工时、计划时间和状态筛选。未开始为薄荷绿实心圆播放按钮，已暂停为暖橙色圆环播放按钮；正在计时卡片和已结束任务的结果信息保持现有呈现。
- 圆环直接读取 `TimeMetrics` 累计有效工时，除以预计工时秒数，并限制在 0–100%。暂停期间闭合时段不增长，0% 仍显示轨道，超过预计显示满环。没有写入状态或修改预计工时，不触发自动完成。
- 按钮默认直径 64 pt，随动态字体放大至最多 88 pt；VoiceOver 保留“开始 / 继续”标签，继续按钮另读投入比例与含义。无障碍字号沿用纵向布局。
- `App/Views/JournalTheme.swift`：新增暖橙色进度和轨道色。
- `UITests/TimeJournalUITests.swift`：在原有完整路径中验证删除状态文字、按钮可达性、暂停比例语义、两种按钮同屏截图与对比度。
- `README.md`、`开发规范2.0.md`、设计计划及本文：记录确认范围和验证证据。

Core、状态流转、存储和计时服务无修改；开始和继续仍调用已有 `start` / `switchTo` 路径。

## 验证

- Core：14/14 通过（`swift test --package-path Core --scratch-path /private/tmp/timejournal-playback-core`）；日志 `/private/tmp/timejournal-playback-core.log`。
- iPhone 17 Pro / iOS 26.3.1 / 默认字号：7/7 UI 用例通过，包含创建、开始、暂停、继续、切换取消及确认、完成与复盘、重启恢复；新任务列表与暂停环的对比度审计通过。构建和 UI 结果包 `/private/tmp/timejournal-playback-ui.xcresult`；[摘要](task-playback/standard-summary.json)。
- iPhone 16e / iOS 26.3.1 / 无障碍中等字号：新任务与暂停任务同屏及任务切换专项 1/1 通过；用 `simctl ui … content_size` 核对为 `accessibility-medium`，检查截图无按钮遮挡。结果包 `/private/tmp/timejournal-playback-large.xcresult`；[摘要](task-playback/large-summary.json)。
- `git diff --check` 通过。此轮 UI test 构建通过；未另跑 Release 构建，首轮 Release 记录见前一份验收报告。

## 实际截图

- [默认字号：未开始与已暂停](task-playback/new-and-paused.png)
- [暂停进度环](task-playback/paused-ring.png)
- [小屏大字体：两种按钮](task-playback/large-new-and-paused.png)

截图使用测试任务及隔离数据库，没有用户真实记录。

## UX 自检与剩余风险

- 用户路径：开始、被打断后继续、切换确认和取消仍可完成；任务点击入口、计划信息与错误反馈保留，未增加操作步骤。
- 界面层级：任务名称优先、辅助信息精简；实心圆与空心环共同区分状态，不只依赖颜色。
- 已验证：Core 自动化、默认字号完整 UI 回归、相关对比度审计、小屏大字号交互和截图检查。
- 未验证：真实用户能否正确理解投入环；工时比例不等于任务完成度。真机、VoiceOver 实际朗读、iOS 17 和全部极端字号未验证。
- 上一轮大字号首页/日复盘自动对比度审计失败仍保留为待复核项。本轮只复测大字号任务按钮与切换路径，不宣称全部无障碍审计通过。

提交至 `codex/mint-ui-refresh` 并更新现有草稿 PR 等待检查，不合并至 main。
