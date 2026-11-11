import XCTest

final class TimeJournalUITests: XCTestCase {
    // Keep visual audits separate so a contrast failure does not hide functional regressions.
    @MainActor private func taskForContrastAudit(paused: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments.append("--timejournal-ui-test")
        app.launch()
        XCTAssertTrue(app.buttons["新建任务"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["新建任务"].firstMatch.tap()
        let title = app.textFields["任务名称"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("主题对比度验证")
        app.textFields["预计有效工时，分钟"].tap()
        app.textFields["预计有效工时，分钟"].typeText("30")
        app.buttons["收起键盘"].tap()
        app.buttons["保存任务"].tap()
        XCTAssertTrue(app.buttons["开始"].waitForExistence(timeout: 5))
        if paused {
            app.buttons["开始"].tap()
            XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
            app.buttons["暂停"].tap()
            XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
        }
        return app
    }

    @MainActor func testNewTaskContrast() throws {
        let app = taskForContrastAudit(paused: false)
        try app.performAccessibilityAudit(for: .contrast)
    }

    @MainActor func testPausedTaskContrast() throws {
        let app = taskForContrastAudit(paused: true)
        try app.performAccessibilityAudit(for: .contrast)
    }

    @MainActor private func capture(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let layout = XCTAttachment(string: "tab: \(app.tabBars.firstMatch.exists ? app.tabBars.firstMatch.frame.debugDescription : "none")\n" +
            app.tabBars.buttons.allElementsBoundByIndex.map { "\($0.label): \($0.frame)" }.joined(separator: "\n") +
            "\nsegments: \(app.segmentedControls.firstMatch.exists ? app.segmentedControls.firstMatch.frame.debugDescription : "none")")
        layout.name = "\(name)-layout"
        layout.lifetime = .keepAlways
        add(layout)
    }

    @MainActor func testTaskSegmentsAndEditorNavigationWithoutSearch() throws {
        let app = XCUIApplication()
        app.launchArguments.append("--timejournal-ui-test")
        app.launch()
        XCTAssertTrue(app.buttons["新建任务"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["搜索所有任务"].exists)
        XCTAssertFalse(app.buttons["关闭搜索"].exists)
        XCTAssertFalse(app.textFields["搜索所有任务名称"].exists)
        capture("mint-empty-tasks", app: app)
        app.segmentedControls.buttons["已结束"].tap()
        XCTAssertTrue(app.staticTexts["还没有已结束的任务"].exists)
        app.segmentedControls.buttons["未结束"].tap()
        app.buttons["新建任务"].firstMatch.tap()
        let name = "整理项目方案与下一阶段开发计划"
        let title = app.textFields["任务名称"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText(name)
        app.textFields["预计有效工时，分钟"].tap()
        app.textFields["预计有效工时，分钟"].typeText("30")
        app.buttons["收起键盘"].tap()
        capture("mint-task-form", app: app)
        app.buttons["保存任务"].tap()
        XCTAssertTrue(app.buttons["开始"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["预计 30 分钟"].exists)
        XCTAssertFalse(app.staticTexts["待开始与已暂停"].exists)
        XCTAssertFalse(app.staticTexts["待开始 · 预计 30 分钟"].exists)
        capture("mint-task-list", app: app)
        XCTAssertFalse(app.images["doc.text.fill"].exists)
        app.staticTexts[name].tap()
        XCTAssertTrue(app.navigationBars["任务详情"].waitForExistence(timeout: 5))
        capture("mint-task-detail", app: app)
        app.buttons["编辑"].tap()
        XCTAssertTrue(app.navigationBars["编辑任务"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["任务名称"].value as? String, name)
        app.buttons["取消"].tap()
        app.buttons["关闭"].tap()
        app.buttons["开始"].tap()
        app.buttons["完成任务"].tap()
        XCTAssertTrue(app.buttons["跳过"].waitForExistence(timeout: 5))
        app.buttons["跳过"].tap()
        XCTAssertFalse(app.staticTexts[name].exists)
        app.segmentedControls.buttons["已结束"].tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["开始"].exists)
        app.staticTexts[name].tap()
        let correction = app.buttons["修正实际完成时间"]
        if !correction.isHittable { app.swipeUp() }
        correction.tap()
        XCTAssertTrue(app.navigationBars["修正完成时间"].waitForExistence(timeout: 5))
        capture("mint-finish-editor", app: app)
        app.buttons["取消"].tap()
        app.buttons["关闭"].tap()
    }

    @MainActor func testCreateRunCompleteAndReview() throws {
        let app = XCUIApplication()
        app.launchArguments.append("--timejournal-ui-test")
        app.launch()

        let newTask = app.buttons["新建任务"].firstMatch
        XCTAssertTrue(newTask.waitForExistence(timeout: 10))
        newTask.tap()
        let title = app.textFields["任务名称"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("模拟器路径验证")
        let estimate = app.textFields["预计有效工时，分钟"]
        estimate.tap()
        estimate.typeText("1")
        let dismissKeyboard = app.buttons["收起键盘"]
        XCTAssertTrue(dismissKeyboard.waitForExistence(timeout: 5))
        dismissKeyboard.tap()
        app.buttons["保存任务"].tap()

        let start = app.buttons["开始"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(app.staticTexts["正在计时"].waitForExistence(timeout: 5))
        let runningCapture = XCTAttachment(screenshot: app.screenshot())
        runningCapture.name = "running-card"
        runningCapture.lifetime = .keepAlways
        add(runningCapture)
        app.buttons["暂停"].tap()
        XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["已暂停 · 预计 1 分钟"].exists)
        XCTAssertTrue((app.buttons["继续"].value as? String)?.contains("已投入预计工时的") == true)
        capture("playback-paused-ring", app: app)
        app.buttons["继续"].tap()
        app.buttons["完成任务"].tap()

        XCTAssertTrue(app.staticTexts["任务已完成"].waitForExistence(timeout: 5))
        let completionCapture = XCTAttachment(screenshot: app.screenshot())
        completionCapture.name = "completion-review"
        completionCapture.lifetime = .keepAlways
        add(completionCapture)
        XCTAssertTrue(app.buttons["比预想简单"].waitForExistence(timeout: 5))
        app.buttons["比预想简单"].tap()
        XCTAssertTrue(app.staticTexts["已保存"].waitForExistence(timeout: 5))
        app.buttons["完成"].tap()

        let reviewTab = app.tabBars.buttons["复盘"]
        XCTAssertTrue(reviewTab.waitForExistence(timeout: 5))
        reviewTab.tap()
        XCTAssertTrue(app.staticTexts["实际时间线"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["当天完成的任务"].exists)
        capture("mint-daily-review", app: app)
        app.segmentedControls.buttons["周"].tap()
        XCTAssertTrue(app.staticTexts["本周已完成 1 项任务"].waitForExistence(timeout: 5))
        capture("mint-weekly-review", app: app)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "有标签的复盘样本 1／1")).firstMatch.exists)
    }

    @MainActor func testSkipThenFillFromDailyAndOpenOriginalSession() throws {
        let app = XCUIApplication()
        app.launchArguments.append("--timejournal-ui-test")
        app.launch()

        XCTAssertTrue(app.buttons["新建任务"].waitForExistence(timeout: 10))
        app.buttons["新建任务"].firstMatch.tap()
        let title = app.textFields["任务名称"]
        title.tap()
        title.typeText("每日补填验证")
        let estimate = app.textFields["预计有效工时，分钟"]
        estimate.tap()
        estimate.typeText("1")
        app.buttons["收起键盘"].tap()
        app.buttons["保存任务"].tap()
        app.buttons["开始"].tap()
        app.buttons["完成任务"].tap()
        XCTAssertTrue(app.buttons["跳过"].waitForExistence(timeout: 5))
        app.buttons["跳过"].tap()

        let reviewTab = app.tabBars.buttons["复盘"]
        XCTAssertTrue(reviewTab.waitForExistence(timeout: 5))
        reviewTab.tap()
        let originalSession = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "day-session-")).firstMatch
        XCTAssertTrue(originalSession.waitForExistence(timeout: 5))
        originalSession.tap()
        XCTAssertTrue(app.navigationBars["修正工作时段"].waitForExistence(timeout: 5))
        capture("mint-session-editor", app: app)
        app.buttons["关闭"].tap()

        let fillReason = app.buttons["补充原因"]
        XCTAssertTrue(fillReason.waitForExistence(timeout: 5))
        fillReason.tap()
        XCTAssertTrue(app.buttons["比预想简单"].waitForExistence(timeout: 5))
        app.buttons["比预想简单"].tap()
        XCTAssertTrue(app.staticTexts["已保存"].waitForExistence(timeout: 5))
        app.buttons["完成"].tap()
        XCTAssertTrue(app.staticTexts["已记录复盘"].waitForExistence(timeout: 5))
    }

    @MainActor func testNoteIsSavedWhenClosingCompletionPanel() throws {
        let app = XCUIApplication()
        app.launchArguments.append("--timejournal-ui-test")
        app.launch()
        app.buttons["新建任务"].firstMatch.tap()
        let title = app.textFields["任务名称"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("备注保存验证")
        let estimate = app.textFields["预计有效工时，分钟"]
        estimate.tap()
        estimate.typeText("1")
        app.buttons["收起键盘"].tap()
        app.buttons["保存任务"].tap()
        app.buttons["开始"].tap()
        app.buttons["完成任务"].tap()
        XCTAssertTrue(app.staticTexts["任务已完成"].waitForExistence(timeout: 5))
        app.buttons["备注（可选）"].tap()
        let note = app.textViews["复盘备注"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.tap()
        note.typeText("只写备注也应保存")
        app.buttons["closeReview"].tap()
        app.tabBars.buttons["复盘"].tap()
        app.buttons["查看复盘"].tap()
        XCTAssertTrue(app.textViews["复盘备注"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textViews["复盘备注"].value as? String == "只写备注也应保存")
        XCTAssertTrue(app.staticTexts["已保存"].exists)
    }

    @MainActor func testRunningTaskRestoresAfterBackgroundAndProcessRestart() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--timejournal-ui-test-persistent", UUID().uuidString]
        app.launch()
        app.buttons["新建任务"].firstMatch.tap()
        let title = app.textFields["任务名称"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("重启恢复验证")
        let estimate = app.textFields["预计有效工时，分钟"]
        estimate.tap()
        estimate.typeText("5")
        app.buttons["收起键盘"].tap()
        app.buttons["保存任务"].tap()
        app.buttons["开始"].tap()
        XCTAssertTrue(app.staticTexts["正在计时"].waitForExistence(timeout: 5))

        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.staticTexts["正在计时"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["正在计时"].waitForExistence(timeout: 5))
        app.buttons["暂停"].tap()
        XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
    }

    @MainActor func testSwitchConfirmationAndCancelPreserveOneRunningTask() throws {
        let app = XCUIApplication()
        app.launchArguments.append("--timejournal-ui-test")
        app.launch()

        func createTask(_ name: String) {
            app.buttons["新建任务"].firstMatch.tap()
            let title = app.textFields["任务名称"]
            XCTAssertTrue(title.waitForExistence(timeout: 5))
            title.tap()
            title.typeText(name)
            let estimate = app.textFields["预计有效工时，分钟"]
            estimate.tap()
            estimate.typeText("5")
            app.buttons["收起键盘"].tap()
            app.buttons["保存任务"].tap()
        }

        createTask("原任务")
        app.buttons["开始"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["正在计时"].waitForExistence(timeout: 5))
        createTask("新任务")

        app.buttons["暂停"].tap()
        XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["开始"].exists)
        capture("playback-new-and-paused", app: app)
        app.buttons["继续"].tap()

        app.buttons["开始"].firstMatch.tap()
        XCTAssertTrue(app.buttons["暂停当前任务并开始新任务"].waitForExistence(timeout: 5))
        app.buttons["取消"].tap()
        XCTAssertTrue(app.staticTexts["正在计时"].exists)
        XCTAssertTrue(app.buttons["原任务"].exists)

        app.buttons["开始"].firstMatch.tap()
        app.buttons["暂停当前任务并开始新任务"].tap()
        XCTAssertTrue(app.buttons["新任务"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", "正在计时")).count, 1)
    }

    @MainActor func testAccessibilityAuditForEmptyHomeAndDailyReview() throws {
        let app = XCUIApplication()
        app.launchArguments.append("--timejournal-ui-test")
        app.launch()
        try app.performAccessibilityAudit()
        app.tabBars.buttons["复盘"].tap()
        XCTAssertTrue(app.staticTexts["实际时间线"].waitForExistence(timeout: 5))
        // Inspect the lower empty state fully in the viewport, above the tab bar.
        app.swipeUp()
        capture("mint-empty-review-accessibility", app: app)
        try app.performAccessibilityAudit()
    }
}
