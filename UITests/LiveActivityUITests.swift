import XCTest

final class LiveActivityUITests: XCTestCase {
    @MainActor private var app: XCUIApplication!
    @MainActor private var springboard: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }
    @MainActor private var elapsed: XCUIElement { springboard.descendants(matching: .any)["island-elapsed"] }
    @MainActor private var running: XCUIElement { springboard.descendants(matching: .any)["island-running"] }
    @MainActor private var paused: XCUIElement { springboard.descendants(matching: .any)["island-paused"] }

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
        } else {
            XCTAssertTrue(elapsed.waitForNonExistence(timeout: 8))
        }
        app.activate()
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

    @MainActor private func create(_ name: String) {
        app.buttons["新建任务"].firstMatch.tap()
        let title = app.textFields["任务名称"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText(name)
        let estimate = app.textFields["预计有效工时，分钟"]
        estimate.tap()
        estimate.typeText("30")
        app.buttons["收起键盘"].tap()
        app.buttons["保存任务"].tap()
        XCTAssertTrue(app.buttons["开始"].waitForExistence(timeout: 5))
    }

    @MainActor private func activate() {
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
