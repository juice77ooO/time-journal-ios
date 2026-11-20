import XCTest

final class TimeJournalUITests: XCTestCase {
    @MainActor private func taskRow(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(identifier: "task-row-details")
            .matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    }

    @MainActor private func revealCompletion(on card: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        let complete = app.buttons["swipe-complete-task"]
        XCTAssertFalse(complete.exists)
        swipeCard(at: card, in: app)
        XCTAssertTrue(complete.waitForExistence(timeout: 5))
        XCTAssertTrue(complete.isHittable)
        XCTAssertTrue(card.isHittable)
        XCTAssertGreaterThanOrEqual(card.frame.minX, app.frame.minX)
        XCTAssertFalse(app.staticTexts["任务已完成"].exists)
        return complete
    }

    @MainActor private func swipeCard(at title: XCUIElement, in app: XCUIApplication, left: Bool = true) {
        // The title's accessibility frame can be too narrow for a swipe on a short name.
        let y = (title.frame.midY - app.frame.minY) / app.frame.height
        let leading = app.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: y))
        let trailing = app.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: y))
        let start = left ? trailing : leading
        let end = left ? leading : trailing
        start.press(forDuration: 0.05, thenDragTo: end)
    }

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
        revealCompletion(on: app.buttons["current-task-title"], in: app).tap()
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
        let taskName = "整理下一阶段的项目方案与所有待评审的交付内容"

        let newTask = app.buttons["新建任务"].firstMatch
        XCTAssertTrue(newTask.waitForExistence(timeout: 10))
        newTask.tap()
        let title = app.textFields["任务名称"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText(taskName)
        let estimate = app.textFields["预计有效工时，分钟"]
        estimate.tap()
        estimate.typeText("15")
        let dismissKeyboard = app.buttons["收起键盘"]
        XCTAssertTrue(dismissKeyboard.waitForExistence(timeout: 5))
        dismissKeyboard.tap()
        app.buttons["保存任务"].tap()

        let start = app.buttons["开始"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        let selector = app.segmentedControls.firstMatch
        let originalSelectorFrame = selector.frame
        let row = taskRow(taskName, in: app)
        let currentTitle = app.buttons["current-task-title"]
        XCTAssertTrue(row.exists)
        XCTAssertFalse(currentTitle.exists)

        func checkCurrentTaskInBothSegments() {
            XCTAssertEqual(currentTitle.label, taskName)
            XCTAssertFalse(row.exists)
            selector.buttons["已结束"].tap()
            XCTAssertEqual(currentTitle.label, taskName)
            XCTAssertFalse(row.exists)
            selector.buttons["未结束"].tap()
            XCTAssertEqual(currentTitle.label, taskName)
            XCTAssertFalse(row.exists)
        }

        start.tap()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["正在计时"].exists)
        XCTAssertFalse(row.exists)
        XCTAssertFalse(start.exists)
        let activeSelectorFrame = selector.frame
        XCTAssertGreaterThan(activeSelectorFrame.minY, originalSelectorFrame.minY)
        let playback = app.buttons["current-task-playback"]
        let originalPlaybackFrame = playback.frame
        XCTAssertTrue(playback.isHittable)
        XCTAssertFalse(app.buttons["完成任务"].exists)
        XCTAssertFalse(app.buttons["swipe-complete-task"].exists)
        let timer = app.staticTexts["current-task-timer"]
        XCTAssertFalse(app.staticTexts["current-task-state"].exists)
        XCTAssertEqual(currentTitle.label, taskName)
        XCTAssertGreaterThan(currentTitle.frame.width, timer.frame.width)
        XCTAssertGreaterThanOrEqual(currentTitle.frame.minY, timer.frame.maxY)
        XCTAssertTrue(timer.label.range(of: #"^\d{2,}:\d{2}:\d{2}$"#, options: .regularExpression) != nil)
        let runningTime = timer.label
        let tick = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", runningTime), object: timer)
        XCTAssertEqual(XCTWaiter.wait(for: [tick], timeout: 4), .completed)
        XCTAssertGreaterThan(timer.label, runningTime)
        checkCurrentTaskInBothSegments()
        capture("current-task-running", app: app)
        playback.tap()
        XCTAssertEqual(playback.label, "继续")
        XCTAssertFalse(app.staticTexts["已暂停"].exists)
        XCTAssertFalse(app.staticTexts["任务暂时停止计时"].exists)
        XCTAssertEqual(playback.frame, originalPlaybackFrame)
        XCTAssertEqual(selector.frame, activeSelectorFrame)
        checkCurrentTaskInBothSegments()
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "继续")).count, 1)
        let pausedTime = timer.label
        let pausedTick = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", pausedTime), object: timer)
        XCTAssertEqual(XCTWaiter.wait(for: [pausedTick], timeout: 1.25), .timedOut)
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "已投入")).firstMatch.exists)
        capture("current-task-paused", app: app)
        playback.tap()
        XCTAssertEqual(playback.label, "暂停")
        XCTAssertFalse(row.exists)
        let resumedTick = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", pausedTime), object: timer)
        XCTAssertEqual(XCTWaiter.wait(for: [resumedTick], timeout: 4), .completed)
        XCTAssertGreaterThan(timer.label, pausedTime)
        checkCurrentTaskInBothSegments()
        capture("current-task-resumed", app: app)
        let complete = revealCompletion(on: currentTitle, in: app)
        XCTAssertEqual(playback.label, "暂停")
        capture("current-task-swipe-completion", app: app)
        swipeCard(at: currentTitle, in: app, left: false)
        XCTAssertFalse(complete.exists)
        revealCompletion(on: currentTitle, in: app).tap()

        XCTAssertTrue(app.staticTexts["任务已完成"].waitForExistence(timeout: 5))
        let completionCapture = XCTAttachment(screenshot: app.screenshot())
        completionCapture.name = "completion-review"
        completionCapture.lifetime = .keepAlways
        add(completionCapture)
        XCTAssertTrue(app.buttons["比预想简单"].waitForExistence(timeout: 5))
        app.buttons["比预想简单"].tap()
        XCTAssertTrue(app.staticTexts["已保存"].waitForExistence(timeout: 5))
        app.buttons["完成"].tap()
        XCTAssertFalse(timer.exists)
        XCTAssertFalse(currentTitle.exists)
        XCTAssertFalse(row.exists)
        XCTAssertEqual(selector.frame, originalSelectorFrame)
        capture("current-task-cleared", app: app)
        selector.buttons["已结束"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertFalse(currentTitle.exists)
        selector.buttons["未结束"].tap()
        XCTAssertFalse(row.exists)

        let reviewTab = app.tabBars.buttons["复盘"]
        XCTAssertTrue(reviewTab.waitForExistence(timeout: 5))
        reviewTab.tap()
        let heading = app.navigationBars.staticTexts.matching(identifier: "复盘").firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        XCTAssertEqual(heading.frame.midX, app.frame.midX, accuracy: 5)
        XCTAssertTrue(app.staticTexts["整体执行情况"].exists)
        XCTAssertTrue(app.staticTexts["任务完成情况"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["dailyDistributionChart"].exists)
        XCTAssertFalse(app.buttons["今日时间线"].exists)
        capture("review21-daily", app: app)
        app.buttons["任务完成情况"].tap()
        XCTAssertTrue(app.buttons["已完成 1"].waitForExistence(timeout: 5))
        app.buttons["未完成 0"].tap()
        XCTAssertTrue(app.staticTexts["这段时间没有未完成任务"].waitForExistence(timeout: 5))
        app.buttons["已完成 1"].tap()
        app.buttons["关闭"].tap()
        app.buttons["reviewPeriodWeek"].tap()
        XCTAssertTrue(app.staticTexts["任务分析"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["本周累计完成"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["weeklyTaskChart"].exists)
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["时间分析"].exists)
        XCTAssertTrue(app.staticTexts["weeklyInvestment"].exists)
        capture("review21-weekly", app: app)
        app.buttons["reviewPeriodToday"].tap()
        app.buttons["任务偏差明细"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "比预想简单")).firstMatch.waitForExistence(timeout: 5))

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
        estimate.typeText("10")
        app.buttons["收起键盘"].tap()
        app.buttons["保存任务"].tap()
        app.buttons["开始"].tap()
        revealCompletion(on: app.buttons["current-task-title"], in: app).tap()
        XCTAssertTrue(app.buttons["跳过"].waitForExistence(timeout: 5))
        app.buttons["跳过"].tap()

        let reviewTab = app.tabBars.buttons["复盘"]
        XCTAssertTrue(reviewTab.waitForExistence(timeout: 5))
        reviewTab.tap()
        app.buttons["任务偏差明细"].tap()
        app.buttons["任务详情"].tap()
        XCTAssertTrue(app.navigationBars["任务详情"].waitForExistence(timeout: 5))
        capture("review21-task-detail", app: app)
        app.navigationBars["任务详情"].buttons["关闭"].tap()

        let fillReason = app.buttons["补充原因"]
        XCTAssertTrue(fillReason.waitForExistence(timeout: 5))
        fillReason.tap()
        XCTAssertTrue(app.buttons["比预想简单"].waitForExistence(timeout: 5))
        app.buttons["比预想简单"].tap()
        XCTAssertTrue(app.staticTexts["已保存"].waitForExistence(timeout: 5))
        app.buttons["完成"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "比预想简单")).firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor func testDailyReviewHidesReasonEntryWithinTolerance() throws {
        let app = XCUIApplication()
        app.launchArguments.append("--timejournal-ui-test")
        app.launch()

        let newTask = app.buttons["新建任务"].firstMatch
        XCTAssertTrue(newTask.waitForExistence(timeout: 10))
        newTask.tap()
        let title = app.textFields["任务名称"]
        title.tap()
        title.typeText("容差内任务")
        let estimate = app.textFields["预计有效工时，分钟"]
        estimate.tap()
        estimate.typeText("5")
        app.buttons["收起键盘"].tap()
        app.buttons["保存任务"].tap()
        app.buttons["开始"].tap()
        revealCompletion(on: app.buttons["current-task-title"], in: app).tap()
        XCTAssertTrue(app.staticTexts["可选的文字说明"].waitForExistence(timeout: 5))
        app.buttons["跳过"].tap()

        app.tabBars.buttons["复盘"].tap()
        app.buttons["任务偏差明细"].tap()
        XCTAssertTrue(app.staticTexts["容差内任务"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["补充原因"].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", "%")).firstMatch.exists)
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
        estimate.typeText("5")
        app.buttons["收起键盘"].tap()
        app.buttons["保存任务"].tap()
        app.buttons["开始"].tap()
        revealCompletion(on: app.buttons["current-task-title"], in: app).tap()
        XCTAssertTrue(app.staticTexts["任务已完成"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["可选的文字说明"].exists)
        XCTAssertFalse(app.buttons["比预想简单"].exists)
        app.buttons["备注（可选）"].tap()
        let note = app.textViews["复盘备注"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.tap()
        note.typeText("只写备注也应保存")
        app.buttons["closeReview"].tap()
        app.tabBars.buttons["复盘"].tap()
        app.buttons["任务偏差明细"].tap()
        XCTAssertTrue(app.buttons["修改备注"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["补充原因"].exists)
        app.buttons["修改备注"].tap()
        XCTAssertTrue(app.textViews["复盘备注"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textViews["复盘备注"].value as? String == "只写备注也应保存")
        XCTAssertTrue(app.staticTexts["已保存"].exists)
    }

    @MainActor func testCurrentTaskRestoresWithoutDuplicatesAfterBackgroundAndProcessRestart() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--timejournal-ui-test-persistent", UUID().uuidString]
        app.launch()
        let name = "重启恢复验证"
        let row = taskRow(name, in: app)
        let currentTitle = app.buttons["current-task-title"]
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
        app.buttons["开始"].tap()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))

        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
        XCTAssertEqual(currentTitle.label, name)
        XCTAssertFalse(row.exists)
        app.buttons["暂停"].tap()
        XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
        let timer = app.staticTexts["current-task-timer"]
        let pausedTime = timer.label
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
        XCTAssertEqual(currentTitle.label, name)
        XCTAssertFalse(row.exists)
        XCTAssertEqual(timer.label, pausedTime)
        app.buttons["继续"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
        XCTAssertEqual(currentTitle.label, name)
        XCTAssertFalse(row.exists)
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
        XCTAssertTrue(app.buttons["暂停"].waitForExistence(timeout: 5))
        createTask("新任务")

        app.buttons["暂停"].tap()
        XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["开始"].exists)
        XCTAssertTrue(taskRow("新任务", in: app).exists)
        XCTAssertFalse(taskRow("原任务", in: app).exists)
        capture("playback-new-and-paused", app: app)
        app.buttons["继续"].tap()

        app.buttons["开始"].firstMatch.tap()
        XCTAssertTrue(app.buttons["暂停当前任务并开始新任务"].waitForExistence(timeout: 5))
        app.buttons["取消"].tap()
        XCTAssertTrue(app.buttons["暂停"].exists)
        XCTAssertEqual(app.buttons["current-task-title"].label, "原任务")

        app.buttons["开始"].firstMatch.tap()
        app.buttons["暂停当前任务并开始新任务"].tap()
        XCTAssertEqual(app.buttons["current-task-title"].label, "新任务")
        XCTAssertTrue(app.buttons["继续"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "暂停")).count, 1)
        XCTAssertFalse(taskRow("新任务", in: app).exists)
        XCTAssertTrue(taskRow("原任务", in: app).exists)

        app.buttons["current-task-playback"].tap()
        XCTAssertEqual(app.buttons["current-task-playback"].label, "继续")
        XCTAssertFalse(taskRow("新任务", in: app).exists)
        XCTAssertTrue(taskRow("原任务", in: app).exists)
        revealCompletion(on: app.buttons["current-task-title"], in: app).tap()
        XCTAssertTrue(app.buttons["跳过"].waitForExistence(timeout: 5))
        app.buttons["跳过"].tap()
        XCTAssertFalse(app.buttons["current-task-title"].exists)
        let pausedRow = taskRow("原任务", in: app)
        XCTAssertTrue(pausedRow.exists)
        XCTAssertTrue(app.buttons["继续"].exists)
        let complete = revealCompletion(on: pausedRow, in: app)
        XCTAssertTrue(app.buttons["继续"].exists)
        capture("paused-row-swipe-completion", app: app)
        complete.tap()
        XCTAssertTrue(app.buttons["跳过"].waitForExistence(timeout: 5))
        app.buttons["跳过"].tap()
        XCTAssertFalse(pausedRow.exists)
        app.segmentedControls.buttons["已结束"].tap()
        XCTAssertTrue(pausedRow.exists)
        swipeCard(at: pausedRow, in: app)
        XCTAssertFalse(app.buttons["swipe-complete-task"].exists)
    }

    @MainActor func testAccessibilityAuditForEmptyHomeAndDailyReview() throws {
        let app = XCUIApplication()
        app.launchArguments.append("--timejournal-ui-test")
        app.launch()
        try app.performAccessibilityAudit()
        app.tabBars.buttons["复盘"].tap()
        XCTAssertTrue(app.staticTexts["暂无工作时段"].waitForExistence(timeout: 5))
        capture("mint-empty-review-accessibility", app: app)
        try app.performAccessibilityAudit()
    }
    @MainActor func testReview21EmptyWeekAndNavigation() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--timejournal-ui-test", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["复盘"].waitForExistence(timeout: 10))
        let tabFrame = app.tabBars.firstMatch.frame
        app.tabBars.buttons["复盘"].tap()
        XCTAssertTrue(app.staticTexts["暂无工作时段"].waitForExistence(timeout: 5))
        app.buttons["reviewPeriodWeek"].tap()
        XCTAssertTrue(app.staticTexts["任务分析"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["本周暂无任务记录"].exists)
        XCTAssertFalse(app.staticTexts["本周累计完成"].exists)
        XCTAssertFalse(app.staticTexts["本周未完成"].exists)
        capture("review21-large-empty", app: app)
        app.buttons["上一周"].tap()
        XCTAssertTrue(app.staticTexts["本周暂无任务记录"].exists)
        app.buttons["下一周"].tap()
        app.buttons["reviewPeriodToday"].tap()
        XCTAssertTrue(app.buttons["任务偏差明细"].waitForExistence(timeout: 5))
        app.tabBars.buttons["任务"].tap()
        XCTAssertTrue(app.buttons["新建任务"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.tabBars.firstMatch.frame, tabFrame)
    }

    @MainActor func testWeeklyChartHasPassiveBarsAndNodeTooltips() throws {
        let app = taskForContrastAudit(paused: false)
        app.buttons["开始"].tap()
        revealCompletion(on: app.buttons["current-task-title"], in: app).tap()
        XCTAssertTrue(app.buttons["跳过"].waitForExistence(timeout: 5))
        app.buttons["跳过"].tap()
        app.tabBars.buttons["复盘"].tap()
        app.buttons["reviewPeriodWeek"].tap()
        XCTAssertTrue(app.staticTexts["任务分析"].waitForExistence(timeout: 5))
        let tooltip = app.descendants(matching: .any)["weeklyTimeTooltip"]
        XCTAssertFalse(tooltip.exists)
        XCTAssertFalse(app.descendants(matching: .any)["weeklyTimeReading"].exists)
        let bars = app.descendants(matching: .any)["weeklyTaskChart"]
        XCTAssertTrue(bars.exists)
        bars.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)).tap()
        XCTAssertFalse(tooltip.exists)
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "已完成任务实际耗时")).firstMatch.exists)

        app.swipeUp()
        let weekday = Calendar.current.component(.weekday, from: .now)
        let durationNode = app.buttons["weekly-node-duration-\(weekday)"]
        XCTAssertTrue(durationNode.waitForExistence(timeout: 5))
        durationNode.tap()
        XCTAssertTrue(tooltip.waitForExistence(timeout: 5))
        let currentReading = tooltip.label
        XCTAssertTrue(currentReading.contains("总时长"))
        XCTAssertTrue(currentReading.contains("整体时间偏差率"))
        XCTAssertLessThan(tooltip.frame.maxY, durationNode.frame.midY)
        XCTAssertGreaterThanOrEqual(tooltip.frame.minX, app.frame.minX)
        XCTAssertLessThanOrEqual(tooltip.frame.maxX, app.frame.maxX)
        capture("weekly-tooltip-current", app: app)

        let mondayNode = app.buttons["weekly-node-duration-2"]
        mondayNode.tap()
        XCTAssertTrue(tooltip.exists)
        if weekday != 2 {
            XCTAssertNotEqual(tooltip.label, currentReading)
            XCTAssertTrue(tooltip.label.contains("0 分钟"))
        }
        let rateNode = app.buttons["weekly-node-rate-\(weekday)"]
        rateNode.tap()
        XCTAssertEqual(tooltip.label, currentReading)
        capture("weekly-tooltip-rate", app: app)
        app.buttons["上一周"].tap()
        XCTAssertFalse(tooltip.exists)
        app.buttons["reviewPeriodToday"].tap()
        XCTAssertTrue(app.staticTexts["整体执行情况"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["任务完成情况"].exists)
    }

}
