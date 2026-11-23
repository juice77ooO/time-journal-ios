# Lock Screen Card B Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. 本次在用户明确批准方案 B 后，按下列步骤连续实现与验证。

**Goal:** 在工时手记 2.0（小猫抱钟，`com.evanna.timejournal2`）实现已确认的 B「工时优先」原生锁屏实时活动。

**Architecture:** 复用已验收的 ActivityKit 生命周期和持久化时段计时。计时快照增加任务名称与原始预计分钟，随实时活动状态更新；Widget 扩展以独立 SwiftUI 视图呈现深紫卡片、大号实际用时、任务与状态、预计用时。沿用灵动岛图标与 `HH:mm` 行为，不引入网络或普通推送通知。

**Tech Stack:** Swift 6、SwiftUI、SwiftData、ActivityKit、WidgetKit、Swift Testing、XCTest；App iOS 17+，现有实时活动计时范围 iOS 18+。

---

## 已确认设计与 UX 判断标准

- 使用者：正在记录任务工时的个人用户；场景：锁屏后点亮屏幕。
- 目标：不解锁、不回 App，即可看清任务、计时状态、预计有效用时、实际有效用时。
- 视觉：以已批准的 `docs/design/lock-screen-review/index.html` B 为准，深紫底、淡紫大号实际用时；名称最多两行，状态文字配 ▶ / ⏸。
- 数据：预计用时来自原始预计分钟，不从计划起止推算；实际用时来自持久化时段，暂停不累计；任务改名同步显示。
- 状态：未开始不显示；运行、暂停、继续更新同一活动；完成或放弃立即移除。保持单运行任务及原有错误反馈。
- 可访问性：支持动态字体，在有限高度内调整间距与有上限的字阶，保留四项信息；状态同时用文字与图标表达。系统卡片位置、外部圆角由系统控制。
- 审查原型已获批准，不再请求设计许可；本次不修改旧版 FocusLedger、不删除用户记录、不改变数据库结构。

## Task 1: 扩展计时快照及测试

**Files:** `Core/Sources/TimeJournalCore/Services/TaskTimerSnapshot.swift`、`Core/Tests/TimeJournalCoreTests/JournalCoreTests.swift`。

1. 增加名称更新与预计分钟独立于计划日期的测试，先确认失败。
2. 快照携带 `title`、`estimatedMinutes`；非法/缺失计划防御性返回 nil，不推测。
3. 执行 `swift test --package-path Core --scratch-path /private/tmp/TimeJournalLockCardCore`，全部通过后继续。

## Task 2: 接入实时活动并实现 B 卡片

**Files:** `Shared/TaskTimerActivityAttributes.swift`、`App/Services/TaskTimerLiveActivity.swift`、`LiveActivity/TaskTimerWidget.swift`、新增 `LiveActivity/TaskTimerLockScreenView.swift`、`Scripts/generate_project.py`、`TimeJournal.xcodeproj/project.pbxproj`。

1. 状态增加可选名称与预计分钟，兼容更新前的活动状态；相同任务改名时更新现有活动。
   名称仅在活动载荷内生成保留完整 Unicode 字符的 512 UTF-8 字节摘要，为系统 4 KB 总数据限制留出余量；原始名称与数据库不变。
2. 提取无固定字号的系统计时文本，锁屏与灵动岛共享时间来源，锁屏用大号等宽数字。
3. 实现名称/状态首行、实际/预计次行，原生背景和系统操作前景色；提供稳定无障碍标识。
4. 构建号递增到 5，重新生成工程；Release 模拟器构建成功。

## Task 3: 真实系统视图验收

**Files:** `UITests/LiveActivityUITests.swift`、`docs/verification/2026-11-23-lock-screen-card-b.md`。

1. 使用独立 UUID 测试数据库，由真实任务入口新建并开始，检查系统实时活动卡片四项信息。
2. 验证后台跨分钟自动更新、暂停跨分钟不累计、继续、改名、完成/放弃移除；回归灵动岛 ▶ / ⏸。
3. 检查实际模拟器锁屏截图、长标题、大字体、超预计表现；明确区分通知中心与实际锁屏证据。
4. 核对安装包为 2.0、构建 5，覆盖更新不清空正常数据库。验收记录报告已验证与未验证项，HTML 和编译成功均不能替代系统验收。

## 完成条件

核心测试、Release 构建与相关系统 UI 流程通过；人工检查真实系统截图符合 B；将已验收的 2.0 安装包留在模拟器，正常启动读取既有数据库。真机与 VoiceOver 实机验证若未执行，明确列为限制，不宣称通过。
