# 小猫版灵动岛修复验收

最终版本为“小猫抱钟”图标的工时手记 2.0，构建号 **4**，工程为 `TimeJournal.xcodeproj`，应用标识为 `com.evanna.timejournal2`。

最终行为：开始任务后切到主屏幕或其他 App，显示紫色 ▶ 和自动更新的 `HH:mm` 有效工时；暂停后显示 ⏸ 并保留时长；继续后恢复 ▶；完成或放弃后立即移除。全部任务未开始时不显示。暂停时间不计入工时。

最终版本的 21 项核心测试通过，Release 图标专项测试 1 项通过。两台模拟器（iOS 26.1、26.3.1）已覆盖安装构建 4，并核对应用标识、构建号和验收包二进制哈希。真机尚未更新，本记录不代表真机验收通过。完整生命周期的跨分钟、暂停等待、结束与重启恢复验收沿用下述构建 2 的测试记录；构建 4 的后续改动为图标映射与状态读取修正。

锁屏卡片的任务名称、预计用时和状态文案尚未开发，本次提交仅包含既有的图标与计时布局。以下按构建保留修复和验收历史，图标映射以构建 4 为准。

## 构建 2：后台显示修复

此前验收的是另一个同名应用 `com.evanna.focusledger`，该结果不能用于小猫版。小猫版原代码在离开前台时主动清空并结束活动，且请求的是临时活动，因此无法满足“切出 App 后显示、任务结束时关闭”。

## 修复

- 改为标准实时活动。切出 App 保留活动，暂停/继续更新现有活动，完成、放弃和切换任务时清理对应活动。
- 从持久化工作时段生成计时起点，由系统动态文本自动按 `HH:mm` 更新。暂停时显示固定时长，不依赖 App 后台刷新。
- 保留 iOS 18+ 的计时功能范围，适用于 iOS 18.5。实时活动被系统禁用或请求失败时向用户反馈。
- 继续使用原应用标识和 `TimeJournal2` 本地数据库配置。自动化测试使用独立命名磁盘库。

## 模拟器验证

在 iPhone 17 Pro / iOS 26.1 使用实际任务列表入口，通过 SpringBoard 的系统元素与系统截图验收。

| 操作 | 实测结果 |
| --- | --- |
| 全部任务未开始时切出 | 没有本 App 的任务计时 |
| 点击开始并切到主屏幕 | 紫色线框暂停图标和 `00:00` 可见 |
| App 保持后台跨一分钟 | 时间变为 `00:01` |
| 切换到系统设置 | 计时继续可见 |
| 暂停后切出，并等待 61 秒 | 紫色开始图标，时长仍为 `00:01` |
| 继续后切出 | 暂停图标恢复，从已有时长接着累计 |
| 完成或放弃后切出 | 活动移除 |
| 切换任务，终止进程后重开 | 当前任务恢复，只有一条系统活动 |

核心测试通过 20 项，包含新增的系统计时起点和暂停间隔排除测试。Debug 两条灵动岛测试通过，Release 完整生命周期测试再次通过。另有 4 条任务与复盘回归通过。签名 iPhone Release 构建已成功。真机覆盖安装因锁屏未完成，按用户要求，本次先完成模拟器验收。

[计时中](dynamic-island-2026-11-23/kitten-island-running.png) · [跨分钟](dynamic-island-2026-11-23/kitten-island-next-minute.png) · [暂停](dynamic-island-2026-11-23/kitten-island-paused.png) · [结束](dynamic-island-2026-11-23/kitten-island-completed.png) · [重启恢复](dynamic-island-2026-11-23/kitten-island-restored.png)

UX 自检：开始、暂停、继续和结束沿用既有列表操作，状态图标与时长为岛内主要信息，空状态及请求失败有对应处理。上述路径已通过模拟器测试。真实用户测试、真机辅助功能朗读及最大动态字体仍待验证。

多个系统活动同时存在时，iOS 可能只给本 App 显示一个图标。本次清理了另一同名测试 App 的遗留活动后，确认了小猫版单独显示时的完整图标和时间布局。

修复后的 Release 构建号 2 已覆盖安装并正常启动于 iOS 26.1 与 iOS 26.3.1 两台模拟器。安装包的标识、构建号与二进制哈希均已核对。模拟器更新会重定位数据容器，第二台设备更新前后的正常数据库与 WAL 文件哈希一致。

[Release 计时截图](dynamic-island-2026-11-23/release-kitten-island-next-minute.png) · [Release 暂停截图](dynamic-island-2026-11-23/release-kitten-island-paused.png)

最终补测 Release 不带任何测试启动参数、读取模拟器已有的 `TimeJournal2` 数据库。正常启动并切出后的活动检查通过，用例不创建或修改任务记录。测试后重新正常启动了两台模拟器上的小猫版，并再次验证安装包与验收过的 Release 二进制一致。

## 图标状态确认（构建号 3）

图形映射沿用计时中显示 `pause.circle`、暂停时显示 `play.circle`。无障碍名称同步为“暂停图标／开始图标”，状态值为“计时中／已暂停”。

Release 专项测试实际运行 1 项并通过，覆盖返回主屏幕、切换到系统设置、暂停和继续。计时中显示紫色暂停图标，暂停时显示紫色开始图标，继续后恢复暂停图标，结束后移除。构建号 3 已安装并正常启动在两台模拟器，更新前后正常数据库文件哈希一致。

[计时中](dynamic-island-2026-11-23/icons-running-home.png) · [暂停](dynamic-island-2026-11-23/icons-paused-home.png) · [其他 App 中暂停](dynamic-island-2026-11-23/icons-paused-other-app.png) · [继续后](dynamic-island-2026-11-23/icons-resumed-home.png)

## 构建 3 的图标状态确认

灵动岛左侧按任务本身的状态映射：计时中为暂停图标，已暂停为开始图标，继续后恢复暂停图标。状态不再依赖时段查询是否已刷新。新增过渡状态核心用例后，21 项核心测试通过。

Release 模拟器用例已验证主屏幕与系统设置中的图标，并检查相反图标不存在。计时、暂停和继续截图已人工核对。构建 3 的安装包标识为 `com.evanna.timejournal2`，安装后二进制哈希与验收包一致。本次仍以模拟器为验收范围。

[计时中的暂停图标](dynamic-island-2026-11-23/icons-build-3/icons-running-home.png) · [已暂停的开始图标](dynamic-island-2026-11-23/icons-build-3/icons-paused-home.png) · [切到其他 App 的开始图标](dynamic-island-2026-11-23/icons-build-3/icons-paused-other-app.png) · [继续后的暂停图标](dynamic-island-2026-11-23/icons-build-3/icons-resumed-home.png)

## 构建 4 的图标映射调整

按最新要求，计时中显示紫色 `play.circle`（▶），暂停时显示紫色 `pause.circle`（⏸），继续后恢复 ▶。无障碍图标名称同步调整，状态值仍分别表示“计时中”和“已暂停”。

Release 专项测试 1 项通过，覆盖主屏幕、切换到系统设置、暂停、继续与结束。系统截图已人工核对。构建 4 已覆盖安装并正常启动在两台模拟器，正常数据库文件哈希在更新前后保持一致。真机尚未更新，VoiceOver 实机朗读未验证。

[计时中 ▶](dynamic-island-2026-11-23/icons-build-4/icons-running-home.png) · [暂停 ⏸](dynamic-island-2026-11-23/icons-build-4/icons-paused-home.png) · [其他 App 中暂停](dynamic-island-2026-11-23/icons-build-4/icons-paused-other-app.png) · [继续后 ▶](dynamic-island-2026-11-23/icons-build-4/icons-resumed-home.png)
