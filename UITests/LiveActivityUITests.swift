import XCTest

final class LiveActivityUITests: XCTestCase {
    @MainActor private var app: XCUIApplication!
    @MainActor private var springboard: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }
    @MainActor private var elapsed: XCUIElement { springboard.descendants(matching: .any)["island-elapsed"] }
    @MainActor private var running: XCUIElement { springboard.descendants(matching: .any)["island-running"] }
    @MainActor private var paused: XCUIElement { springboard.descendants(matching: .any)["island-paused"] }
    @MainActor private var lockTitle: XCUIElement { springboard.descendants(matching: .any)["lock-task-title"] }
    @MainActor private var lockState: XCUIElement { springboard.descendants(matching: .any)["lock-state"] }
    @MainActor private var lockActual: XCUIElement { springboard.descendants(matching: .any)["lock-actual"] }
    @MainActor private var lockEstimate: XCUIElement { springboard.descendants(matching: .any)["lock-estimate"] }

    @MainActor private func launch() throws {
        continueAfterFailure = false
        guard #available(iOS 18.0, *) else { throw XCTSkip("系统动态分钟计时需要 iOS 18") }
        app = XCUIApplication()
        app.launchArguments = ["--timejournal-ui-test-persistent", UUID().uuidString,
                               "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        XCTAssertTrue(app.buttons["新建任务"].firstMatch.waitForExistence(timeout: 10))
    }

    @MainActor func testNormalLaunchUsesExistingStore() throws {
        continueAfterFailure = false
        guard #available(iOS 18.0, *) else { throw XCTSkip("系统动态分钟计时需要 iOS 18") }
        app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["新建任务"].firstMatch.waitForExistence(timeout: 10))
        let hasCurrentTask = app.buttons["current-task-title"].exists
        XCUIDevice.shared.press(.home)
        if hasCurrentTask {
            XCTAssertTrue(elapsed.waitForExistence(timeout: 10))
            capture("kitten-island-normal-store")
            showNotificationCenter()
            XCTAssertTrue(lockTitle.waitForExistence(timeout: 10))
            XCTAssertTrue(lockState.exists)
            XCTAssertTrue(lockActual.exists)
            XCTAssertTrue(lockEstimate.exists)
        } else {
            XCTAssertTrue(elapsed.waitForNonExistence(timeout: 8))
            showNotificationCenter()
            XCTAssertTrue(lockTitle.waitForNonExistence(timeout: 5))
        }
        activate()
    }

    @MainActor func testBackgroundIconsReflectTaskState() throws {
        try launch()
        create("图标状态验证")
        app.buttons["开始"].tap()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(running.waitForExistence(timeout: 10))
        XCTAssertEqual(running.label, "开始图标")
        XCTAssertFalse(paused.exists)
        capture("icons-running-home")
        XCUIApplication(bundleIdentifier: "com.apple.Preferences").launch()
        XCTAssertTrue(running.waitForExistence(timeout: 5))
        XCTAssertEqual(running.label, "开始图标")

        activate()
        app.buttons["暂停"].tap()
        XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(paused.waitForExistence(timeout: 10))
        XCTAssertEqual(paused.label, "暂停图标")
        XCTAssertFalse(running.exists)
        capture("icons-paused-home")
        XCUIApplication(bundleIdentifier: "com.apple.Preferences").launch()
        XCTAssertTrue(paused.waitForExistence(timeout: 5))
        XCTAssertEqual(paused.label, "暂停图标")
        capture("icons-paused-other-app")

        activate()
        app.buttons["继续"].tap()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(running.waitForExistence(timeout: 10))
        XCTAssertEqual(running.label, "开始图标")
        XCTAssertFalse(paused.exists)
        capture("icons-resumed-home")
        activate()
        finishCurrent()
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(elapsed.waitForNonExistence(timeout: 8))
    }

    @MainActor func testListStartPauseResumeCompleteAndAbandon() throws {
        try launch()
        create("灵动岛正常入口")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(elapsed.waitForNonExistence(timeout: 5))
        activate()
        app.buttons["开始"].tap()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(running.waitForExistence(timeout: 10))
        expectTime("00:00")
        capture("kitten-island-running")
        expectTime("00:01", timeout: 70)
        capture("kitten-island-next-minute")

        XCUIApplication(bundleIdentifier: "com.apple.Preferences").launch()
        XCTAssertTrue(running.waitForExistence(timeout: 5))
        activate()
        app.buttons["暂停"].tap()
        XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(paused.waitForExistence(timeout: 10))
        expectTime("00:01")
        capture("kitten-island-paused")
        // Wait through a minute while the app is suspended to verify pause exclusion.
        let deadline = Date().addingTimeInterval(61)
        while Date() < deadline { Thread.sleep(forTimeInterval: 1) }
        expectTime("00:01")

        activate()
        app.buttons["继续"].tap()
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(running.waitForExistence(timeout: 10))
        expectTime("00:01")
        activate()
        finishCurrent()
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(elapsed.waitForNonExistence(timeout: 8))
        capture("kitten-island-completed")

        activate()
        create("灵动岛放弃验证")
        app.buttons["开始"].tap()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(running.waitForExistence(timeout: 8))
        activate()
        app.buttons["current-task-title"].tap()
        XCTAssertTrue(app.navigationBars["任务详情"].waitForExistence(timeout: 5))
        for _ in 0..<8 where !app.buttons["放弃任务"].isHittable { app.swipeUp() }
        app.buttons["放弃任务"].tap()
        app.buttons["放弃并保留记录"].tap()
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(elapsed.waitForNonExistence(timeout: 8))
    }

    @MainActor func testSwitchAndProcessRestartKeepOneActivity() throws {
        try launch()
        create("灵动岛任务甲")
        app.buttons["开始"].tap()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
        create("灵动岛任务乙")
        app.buttons["开始"].tap()
        app.buttons["暂停当前任务并开始新任务"].tap()
        XCTAssertTrue(app.buttons["current-task-title"].label.contains("灵动岛任务乙"))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(running.waitForExistence(timeout: 10))
        XCTAssertEqual(springboard.descendants(matching: .any).matching(identifier: "island-elapsed").count, 1)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 10))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(running.waitForExistence(timeout: 10))
        XCTAssertEqual(springboard.descendants(matching: .any).matching(identifier: "island-elapsed").count, 1)
        capture("kitten-island-restored")
        activate()
        finishCurrent()
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(elapsed.waitForNonExistence(timeout: 8), "完成当前任务后不能重新显示旧暂停任务")
    }

    @MainActor func testLockScreenCardBShowsTaskEstimateAndRenames() throws {
        try launch()
        let name = "整理产品需求与交互方案，补充异常流程及验收标准"
        create(name, estimatedMinutes: "90")
        app.buttons["开始"].tap()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
        showNotificationCenter()
        expectLockCard(title: name, state: "计时中", time: "00:00", estimate: "01:30")
        capture("card-b-running-long-title")
        activate()
        app.buttons["暂停"].tap()
        XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
        app.buttons["current-task-title"].tap()
        app.buttons["编辑"].tap()
        let title = app.textFields["任务名称"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("（已更新）")
        app.buttons["收起键盘"].tap()
        let renamedTitle = try XCTUnwrap(title.value as? String)
        XCTAssertNotEqual(renamedTitle, name)
        XCTAssertTrue(renamedTitle.contains("已更新"))
        app.buttons["保存修改"].tap()
        XCTAssertTrue(app.navigationBars["任务详情"].waitForExistence(timeout: 5))
        app.buttons["关闭"].tap()
        XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
        showNotificationCenter()
        expectLockCard(title: renamedTitle, state: "已暂停", time: "00:00", estimate: "01:30")
        capture("card-b-paused-renamed")
        activate()
        finishCurrent()
        showNotificationCenter()
        XCTAssertTrue(lockTitle.waitForNonExistence(timeout: 8))
        XCTAssertFalse(lockActual.exists)
        capture("card-b-completed")
    }

    @MainActor func testLockScreenCardBCountsOnlyRunningTimeAndEndsOnAbandon() throws {
        try launch()
        create("锁屏计时验证", estimatedMinutes: "1")
        app.buttons["开始"].tap()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
        showNotificationCenter()
        expectLockCard(title: "锁屏计时验证", state: "计时中", time: "00:00", estimate: "00:01")
        expectLockTime("00:01", timeout: 70)
        capture("card-b-next-minute")
        activate()
        app.buttons["暂停"].tap()
        XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
        showNotificationCenter()
        expectLockCard(title: "锁屏计时验证", state: "已暂停", time: "00:01", estimate: "00:01")
        let deadline = Date().addingTimeInterval(61)
        while Date() < deadline { Thread.sleep(forTimeInterval: 1) }
        expectLockTime("00:01")
        capture("card-b-pause-frozen")
        activate()
        app.buttons["继续"].tap()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
        showNotificationCenter()
        expectLockCard(title: "锁屏计时验证", state: "计时中", time: "00:01", estimate: "00:01")
        expectLockTime("00:02", timeout: 70)
        XCTAssertTrue(lockState.label.contains("计时中"), "超出预计后仍按真实状态计时")
        capture("card-b-over-estimate")
        activate()
        app.buttons["current-task-title"].tap()
        XCTAssertTrue(app.navigationBars["任务详情"].waitForExistence(timeout: 5))
        for _ in 0..<8 where !app.buttons["放弃任务"].isHittable { app.swipeUp() }
        app.buttons["放弃任务"].tap()
        app.buttons["放弃并保留记录"].tap()
        showNotificationCenter()
        XCTAssertTrue(lockTitle.waitForNonExistence(timeout: 8))
        XCTAssertFalse(lockActual.exists)
        capture("card-b-abandoned")
    }

    @MainActor func testLockScreenCardFollowsSystemAppearance() throws {
        let original = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = original }
        XCUIDevice.shared.appearance = .light
        try launch()
        create("锁屏配色验证", estimatedMinutes: "45")
        app.buttons["开始"].tap()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
        showNotificationCenter()
        expectLockCard(title: "锁屏配色验证", state: "计时中", time: "00:00", estimate: "00:45")
        capture("card-colors-light")

        XCUIDevice.shared.appearance = .dark
        activate()
        showNotificationCenter()
        expectLockCard(title: "锁屏配色验证", state: "计时中", time: "00:00", estimate: "00:45")
        capture("card-colors-dark")
        activate()
        app.buttons["暂停"].tap()
        XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
        showNotificationCenter()
        expectLockCard(title: "锁屏配色验证", state: "已暂停", time: "00:00", estimate: "00:45")
        capture("card-colors-dark-paused")
    }

    // Run with the simulator's largest content size for the accessibility layout check.
    // Leave this isolated test activity available for the subsequent hardware-lock inspection.
    @MainActor func testLockScreenCardBLayoutWithLongTitle() throws {
        try launch()
        let name = "整理产品需求与交互方案，补充异常流程及验收标准"
        create(name, estimatedMinutes: "45")
        app.buttons["开始"].tap()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
        showNotificationCenter()
        expectLockCard(title: name, state: "计时中", time: "00:00", estimate: "00:45")
        let bounds = [lockTitle.frame, lockState.frame, lockActual.frame, lockEstimate.frame]
            .reduce(CGRect.null) { $0.union($1) }
        XCTAssertLessThanOrEqual(bounds.height, 160)
        XCTAssertGreaterThanOrEqual(bounds.minX, 0)
        XCTAssertLessThanOrEqual(bounds.maxX, springboard.frame.width)
        print("CARD_B_LAYOUT_BOUNDS: \(bounds)")
        capture("card-b-long-title-large-type")
    }

    // Preparation only: the host must still lock the device and inspect its real framebuffer.
    @MainActor func testPreparePausedCardForHardwareInspection() throws {
        try launch()
        create("方案B硬件锁屏暂停验证", estimatedMinutes: "45")
        app.buttons["开始"].tap()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
        app.buttons["暂停"].tap()
        XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(paused.waitForExistence(timeout: 10))
        expectTime("00:00")
        capture("card-b-before-hardware-lock-paused")
    }

    @MainActor private func showNotificationCenter() {
        XCUIDevice.shared.press(.home)
        let start = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.01))
        let end = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.65))
        start.press(forDuration: 0.1, thenDragTo: end)
        // iOS can show its first-use consent inside the activity card.
        let alwaysAllow = springboard.buttons["始终允许"]
        let allow = springboard.buttons["允许"]
        if alwaysAllow.waitForExistence(timeout: 1) {
            alwaysAllow.tap()
        } else if allow.exists {
            allow.tap()
        }
    }

    @MainActor private func expectLockCard(title: String, state: String, time: String, estimate: String) {
        XCTAssertTrue(lockTitle.waitForExistence(timeout: 10), springboard.debugDescription)
        XCTAssertEqual(lockTitle.label, title)
        XCTAssertTrue(lockState.label.contains(state))
        XCTAssertTrue(lockEstimate.label.contains("预计用时"))
        XCTAssertTrue(lockEstimate.label.contains(estimate))
        expectLockTime(time)
    }

    @MainActor private func expectLockTime(_ time: String, timeout: TimeInterval = 8) {
        expectation(for: NSPredicate(format: "exists == true AND label CONTAINS %@", time), evaluatedWith: lockActual)
        waitForExpectations(timeout: timeout)
    }

    @MainActor private func create(_ name: String, estimatedMinutes: String = "30") {
        app.buttons["新建任务"].firstMatch.tap()
        let title = app.textFields["任务名称"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText(name)
        let estimate = app.textFields["预计有效工时，分钟"]
        estimate.tap()
        estimate.typeText(estimatedMinutes)
        app.buttons["收起键盘"].tap()
        let save = app.buttons["保存任务"]
        for _ in 0..<6 {
            if save.exists && save.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(app.buttons["开始"].waitForExistence(timeout: 5))
    }

    @MainActor private func activate() {
        // Dismiss Notification Center before returning to the existing task list.
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
        expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: app.buttons["新建任务"].firstMatch)
        waitForExpectations(timeout: 5)
    }

    @MainActor private func finishCurrent() {
        let title = app.buttons["current-task-title"]
        let y = title.frame.midY / app.frame.height
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: y))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: y)))
        XCTAssertTrue(app.buttons["swipe-complete-task"].waitForExistence(timeout: 5))
        app.buttons["swipe-complete-task"].tap()
        XCTAssertTrue(app.buttons["跳过"].waitForExistence(timeout: 5))
        app.buttons["跳过"].tap()
    }

    @MainActor private func expectTime(_ time: String, timeout: TimeInterval = 8) {
        expectation(for: NSPredicate(format: "exists == true AND label == %@", time), evaluatedWith: elapsed)
        waitForExpectations(timeout: timeout)
    }

    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
