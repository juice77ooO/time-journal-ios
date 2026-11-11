# 柔和紫主题（方案 B）验收记录

## 颜色 Token

颜色统一定义在 `App/Views/JournalTheme.swift`，不在组件中散落 RGB 值。

| Token | 色值 | 用途 |
| --- | --- | --- |
| accent | #7C5CFF | 主要操作、播放、进度与选择态 |
| softAccent | #EEE7FF | 次级控件底色、进度轨道 |
| backgroundTop | #F1EBFF | 渐变顶部 |
| backgroundMiddle | #F7F4FF | 渐变中部 |
| backgroundBottom | #FAFAFE | 渐变底部 |
| ink | #2B3951 | 核心信息 |
| muted | #728095 | 日期、预计时长等辅助信息 |
| subdued | #919CAA | 弱化语义预留；不用于任务核心信息 |
| surface / onAccent | #FFFFFF | 卡片与强调色按钮上的图标/文字 |
| divider | #E9E5F2 | 原生列表分割线 |

旧绿橙主题值已清理。独立错误和警告的系统红色保留。`Core`、ViewModels、时间格式化、投入比例计算、持久化及业务操作没有修改；20/17/15 pt 字阶、任务卡片和按钮尺寸与间距保留。

## 对比度取舍

用户明确选择“所有组件严格使用给定色值，并记录对比度限制”。以下是 sRGB 相对亮度计算，不能视为全部无障碍审计通过：

| 前景 / 背景 | 对比度 |
| --- | ---: |
| 主文字 / 白色 | 11.62:1 |
| 主文字 / 顶部渐变色 | 10.00:1 |
| 次级文字 / 白色 | 4.01:1 |
| 次级文字 / 顶部渐变色 | 3.45:1 |
| 弱化文字 / 白色 | 2.79:1 |
| 白色 / 主强调紫 | 4.35:1 |

小字号辅助文字未达到通常的 4.5:1 门槛，紫底上的小字号白色文字也有边界限制。没有引入加深变体、调整用户色值或豁免审计失败。

## 实现文件

| 文件 | 修改 |
| --- | --- |
| `App/Views/JournalTheme.swift` | 十个颜色 Token、三段渐变、共享按钮样式及控件绘制。分段背景绘制在原生 Picker 后；导航以原生项目和标签位置重绘颜色，遮罩旧绘制并保留原生点击、选中语义与安全区域。布局数据无法读取时保留原生绘制。 |
| `App/TimeJournalApp.swift` | 安装主题外观，向绘制层提供原生标签选择变化。 |
| `App/Views/TaskListView.swift`、`ReviewDashboardView.swift` | 分段颜色、任务页新增图标、播放按钮与进度环。 |
| `App/Views/ReviewEditorView.swift`、`TaskFormView.swift`、`SessionEditorView.swift` | 复盘选中前景及表单分割线使用 Token。 |
| `UITests/TimeJournalUITests.swift` | 分开运行功能与对比度审计，截图附原生布局坐标。 |

## 验证证据

- Core：14/14 通过，结果日志 `/private/tmp/timejournal-purple-core.log`。
- 默认字号完整 UI 回归：9 项中 6 项功能路径通过，3 项对比度审计失败（共 8 条 `Contrast nearly passed` 问题）。测试覆盖任务创建、开始、暂停、继续、切换确认及取消、完成、复盘、重启恢复、时段修正和分段浏览。[标准字号摘要](soft-purple/standard-summary.json)，结果包 `/private/tmp/timejournal-purple-delivery.xcresult`。
- iPhone 16e 无障碍中等字号：创建、计时、完成、复盘专项 1/1 通过；截图中纵向任务操作、原生分段和导航无遮挡。[大字号摘要](soft-purple/large-summary.json)，结果包 `/private/tmp/timejournal-purple-small.xcresult`。此轮包含最终的表单分割线样式。
- 最终导航绘制校准后：iPhone 17 Pro 两条受影响的计时/切换/复盘路径 2/2 通过，校验任务页与复盘页导航外观尺寸一致。[最终控件摘要](soft-purple/final-controls-summary.json)，结果包 `/private/tmp/timejournal-purple-geometry.xcresult`。本轮仅重跑受校准影响的路径；其余功能与对比度结论来自完整回归。
- 同设备同场景的[修改前布局数据](soft-purple/layout-before.txt)和[修改后布局数据](soft-purple/layout-after.txt)一致。分段控件 `362 × 31 pt`，底部导航区域 `402 × 83 pt`，两项点击区域均 `94 × 54 pt`，位置未变。
- 对比度审计与功能路径单独执行，避免颜色失败提前终止创建→计时→暂停→继续→完成→复盘等回归。没有跳过或改写审计结果。
- 运行环境：iPhone 17 Pro 与 iPhone 16e / iOS 26.3.1 模拟器 / 浅色模式。`git diff --check` 通过。

## 截图及 UX 自检

- [任务页：未开始与暂停环](soft-purple/task-list.png) · [正在计时](soft-purple/running.png) · [日复盘](soft-purple/daily-review.png) · [小屏大字体](soft-purple/large-task-list.png)。来自隔离测试数据。
- 用户路径：开始、继续、分段浏览与复盘入口仍可完成，底层原生选中语义和点击区域保留。
- 界面层级：渐变和白色卡片区分层次，深蓝灰承载核心信息，紫色集中于操作、进度与选中状态。对照本次方案 B 的色值表和组件描述检查，不声称与未提供的参考图做过像素比对。
- 未验证：真机、iOS 17 运行时、VoiceOver 实际朗读和真实用户可用性。各系统版本的原生标签栏绘制结构可能变化，定制层读取不到项目几何时回退原生外观；已确认的小字号对比度限制仍保留。
