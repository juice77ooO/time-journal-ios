# 工时手记 2.0

独立的 iOS 17+ 个人任务工时追踪 App。SwiftUI + SwiftData，纯本地离线，无账号、网络或第三方 SDK。工程不读取其他版本的数据。

## 打开与使用

用 Xcode 26.3 或兼容版本打开 `TimeJournal.xcodeproj`，选择 `TimeJournal` scheme 和 iOS 17+ 模拟器后运行。真机运行需在 Xcode 的 Signing & Capabilities 中选择自己的开发团队；应用标识为 `com.evanna.timejournal2`，如该标识不可用于你的团队，可在 target 设置中更换为你拥有的唯一标识。首页与应用图标使用同一羊毛毡小猫形象。

首次打开没有示例数据。点击「任务」右上角 `+`，填写任务名称和预计有效工时；开始后可暂停、继续或完成。完成成功会直接出现偏差和原因面板。复盘默认显示当天实际时间线，也可切到周汇总。任务详情可修正原始工作时段与完成时间。

本地数据库打开失败时，App 显示错误并停止写入，不会清空旧记录或自动创建空数据库冒充恢复成功。删除任务会在确认后删除关联时段和复盘。

## 开发验证

```sh
swift test --package-path Core
xcodebuild -project TimeJournal.xcodeproj -scheme TimeJournal -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project TimeJournal.xcodeproj -scheme TimeJournal -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO test
```

核心逻辑位于 `Core/Sources/TimeJournalCore/Models` 和 `Services`，可在 macOS 上运行独立磁盘持久化与业务测试。App 的页面与视图模型在 `App/Views`、`App/ViewModels`。`UITests` 默认使用独立内存数据；进程重启测试使用独立命名的磁盘测试库，均不接触正常使用的数据库。新增 Swift 文件后运行 `python3 Scripts/generate_project.py` 更新工程引用。设计与需求追踪见 `docs/plans/2026-10-28-time-journal.md`，实际验证见 `docs/verification/2026-11-01-acceptance.md`。

本项目尚未进行真实用户可用性测试；自动化测试和模拟器构建不能代替真机辅助功能、长期使用与真实体验验证。
