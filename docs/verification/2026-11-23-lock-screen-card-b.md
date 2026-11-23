# 工时手记 2.0 · 锁屏 B「工时优先」

对象：小猫抱钟图标，`com.evanna.timejournal2`，构建 **5**。用户已明确选择 [HTML 原稿](../design/lock-screen-review/index.html) 的 B 方案并要求开发。

**结论：模拟器范围验收通过。** 已补齐真正设备锁屏的显示、运行更新和暂停保持证据；真机、VoiceOver 实机及长期常亮显示不在已通过范围内。

## 实现

- 原生深紫卡片，大号淡紫等宽实际用时；任务名称最多两行，右侧 ▶ 计时中 / ⏸ 已暂停，右下方显示预计用时。
- 实际与预计均显示 `HH:mm`（小时:分钟）。实际沿用持久化时段和系统动态时间文本，暂停不累计；预计直接使用原始预计分钟，不从计划起止推算。
- 改名更新现有实时活动。未开始无活动，完成或放弃立即移除；沿用已验收的单活动控制与错误反馈。
- 新的可选活动状态字段兼容构建 4 的内容。数据库模型不变；未新增账号、网络、服务端、SDK 或普通通知权限。
- 超长名称仅在活动载荷中生成最多 512 UTF-8 字节的 Unicode 完整字符摘要，原任务名称不修改；已用多字节表情和 JSON 转义字符检查总编码大小低于 [Apple 的 4 KB 限制](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities)。
- 有上限的动态字阶和自适应间距适配有限卡片高度；状态同时使用图标和文字，不依赖颜色。

## 已完成的自动化与系统验证

| 验证 | 结果 |
| --- | --- |
| Swift Testing 核心套件 | 23 项通过，覆盖新增名称、原始预计字段及缺失预计不推算 |
| iOS 模拟器实际共享源文件编解码/格式检查 | 旧 JSON、新字段往返、跨小时格式、缺失预计、Unicode 摘要与 4 KB 数据预算检查通过 |
| Release App + Widget 构建 | 成功，构建 5 |
| 系统通知中心中的原生实时活动 | 任务、状态、实际及预计四项可见，90 分钟正确显示 `01:30` |
| 改名、暂停、完成 | 专项用例通过，更新名称与移除状态正确 |
| 后台系统计时 | 从 `00:00` 自动进入 `00:01`，App 无需定时后台运行 |
| 暂停冻结 | 暂停后等待 61 秒，实际仍为 `00:01` |
| 继续与超预计 | 恢复累计到 `00:02`，预计 `00:01`，任务仍计时 |
| 放弃移除 | 原生卡片移除 |
| 灵动岛回归 | 主屏幕和其他 App 中运行 ▶、暂停 ⏸、继续恢复、结束移除，Release 专项通过 |
| 最大辅助功能字号 + 长任务名 | 系统设置为 `accessibility-extra-extra-extra-large`，四项信息在屏幕内，信息联合边界高度约 118 pt |
| iOS 26.1 兼容性 | 相同 Release 卡片的四项信息、暂停、改名及完成专项再次通过，实际运行 1 项 |
| 不带测试参数的正常启动 | 只读用例通过：从既有正常库加载，根据实际当前任务验证系统卡片或无活动状态，最后返回正常任务页 |
| 真正锁屏中的运行计时（iOS 26.3） | Device → Lock 后系统锁定状态为 1，两张截图间隔约 198 秒，实际从 `11:25` 增至 `11:28`，四项信息可见 |
| 真正锁屏中的暂停保持（iOS 26.1） | 用户执行 Device → Lock 后系统锁定状态为 1，两张截图间隔约 530 秒，实际始终 `09:46`，预计 `00:35` 与已暂停状态可见 |

核心日志：`/private/tmp/timejournal-lock-card-core.log`。共享状态检查：`zsh Scripts/check_live_activity_state.sh SIMULATOR_UDID`。

Release 结果包：`/private/tmp/TimeJournalLockCardQuick2.xcresult`、`/private/tmp/TimeJournalLockCardLifecycle.xcresult`、`/private/tmp/TimeJournalLockCardLargeTypeFinal.xcresult`、`/private/tmp/TimeJournalLockCard26Compatibility.xcresult`、`/private/tmp/TimeJournalLockCardNormalStore.xcresult`。分别实际运行 1、2、1、1、1 项并通过；不把修正测试输入步骤前的失败结果计为通过。

末尾新增了超长名称的活动载荷摘要，生命周期、计时文本与卡片布局代码未再修改。最终二进制在 `/private/tmp/TimeJournalLockCardFinal2.xcresult` 再次运行字段、暂停、名称更新和完成移除专项，实际 1 项通过；共享状态检查也重新通过。改名测试使用输入后的真实名称对照，避免依赖硬件键盘全选快捷键。

## 真正锁屏补验

- iOS 26.3：通过 Simulator 的 Device → Lock 及 Sleep/Wake 操作，分别读取 `com.apple.springboard.lockstate`，两次均为 1。实际帧缓冲截图的实际用时从 `11:25` 变为 `11:28`，预计 `00:02`、计时中状态和任务名称持续可见。
- iOS 26.1：用户确认操作锁屏后，核对当前实际启动设备为 iOS 26.1。两次查询锁定状态均为 1，约 530 秒内 `09:46` 没有增加，预计 `00:35` 和已暂停状态保持。未更改该既有任务的状态。
- 截图直接由 `simctl io ... screenshot` 读取设备帧缓冲并人工核对，没有将通知中心、HTML 或静态代码检查代替真正锁屏。时间间隔按截图文件时间记录，见 [原始核对数据](lock-screen-card-b-2026-11-23/hardware-lock-verification.json)。
- iOS 26.1 截图下方保留的「始终允许」区域是系统实时活动确认，不是卡片新增的产品按钮。
- 另有独立库暂停样本准备用例 `/private/tmp/TimeJournalLockCardHardwarePausedPreparation.xcresult`，实际 1 项通过。它仅用于准备，不计为真正锁屏通过证据；真正锁屏结论以上述锁定状态与截图为准。

## 安装与数据保护

iOS 26.1 与 iOS 26.3 两台 iPhone 17 Pro 模拟器均已安装最终构建 5。安装后的应用标识、构建号、二进制哈希相符（SHA-256 前缀 `c118e46b6fec09c2`），与最终专项验收包一致，见 [安装核对记录](lock-screen-card-b-2026-11-23/installation.json)。正常 `TimeJournal2` 数据库及 WAL/SHM 三个文件，在最终覆盖安装前后哈希一致；测试任务存放在独立命名库中。

最大字号检查后已恢复模拟器原有 `large` 字体设置。自动化检查结束后两台 App 均以不带测试参数的方式正常启动，读取既有 `TimeJournal2` 库；硬件锁屏补测若需创建任务，将继续使用独立测试库。

## 截图

以下是实际系统截图，不是 HTML 原型：

- [后台进入下一分钟](lock-screen-card-b-2026-11-23/card-b-next-minute.png)
- [暂停超过一分钟仍保持时长](lock-screen-card-b-2026-11-23/card-b-pause-frozen.png)
- [超出预计后继续计时](lock-screen-card-b-2026-11-23/card-b-over-estimate.png)
- [改名后的暂停卡片](lock-screen-card-b-2026-11-23/card-b-paused-renamed.png)
- [最大辅助功能字号与长标题](lock-screen-card-b-2026-11-23/card-b-long-title-large-type.png)
- [iOS 26.1 原生卡片](lock-screen-card-b-2026-11-23/card-b-running-long-title-ios26-1.png)
- [完成后移除](lock-screen-card-b-2026-11-23/card-b-completed.png)
- [放弃后移除](lock-screen-card-b-2026-11-23/card-b-abandoned.png)
- [真正锁屏：运行开始对照](lock-screen-card-b-2026-11-23/hardware-running-before-ios26-3.png)
- [真正锁屏：运行自动更新后](lock-screen-card-b-2026-11-23/hardware-running-after-ios26-3.png)
- [真正锁屏：暂停开始对照](lock-screen-card-b-2026-11-23/hardware-paused-before-ios26-1.png)
- [真正锁屏：暂停保持后](lock-screen-card-b-2026-11-23/hardware-paused-after-ios26-1.png)

## UX 自检及剩余验证

- 用户路径：开始、暂停、继续、改名及结束沿用原有入口；卡片四项信息直接可见，无新增产品内操作。
- 界面层级：实际用时为首要视觉内容，名称与状态明确，预计用时作为对照；长标题不挤占数字。
- 已验证：上述核心、共享状态、Release 构建、真实系统通知中心、大字体布局及真正设备锁屏的运行/暂停检查。四项信息均可直接读取，暂停不累计，结束操作有自动化移除证据。iOS 的首次「允许」及再次「始终允许」提示由系统控制。
- 尚未验证：真机、VoiceOver 实机朗读、真实用户阅读速度与长时间常亮显示。当前不宣称以上项目验收通过。
