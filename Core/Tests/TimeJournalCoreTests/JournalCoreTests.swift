import Foundation
import SwiftData
import Testing
@testable import TimeJournalCore

private enum TestStorage {
    @MainActor static func memory() throws -> (ModelContainer, TaskService) {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: TaskRecord.self, WorkSession.self, TaskReview.self, configurations: configuration)
        container.mainContext.autosaveEnabled = false
        return (container, TaskService(context: container.mainContext))
    }
}

@Test @MainActor func createValidateAndReopenDisk() throws {
    let base = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("timejournal-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    let url = base.appendingPathComponent("Journal.store")
    let id: UUID
    do {
        let config = ModelConfiguration(url: url)
        let container = try ModelContainer(for: TaskRecord.self, WorkSession.self, TaskReview.self, configurations: config)
        container.mainContext.autosaveEnabled = false
        let service = TaskService(context: container.mainContext)
        #expect(throws: JournalError.emptyTitle) { try service.create(title: "   ", estimatedMinutes: 60) }
        #expect(throws: JournalError.invalidEstimate) { try service.create(title: "写作", estimatedMinutes: 0) }
        let start = Date(timeIntervalSince1970: 1_000_000)
        #expect(throws: JournalError.invalidPlan) {
            try service.create(title: "写作", estimatedMinutes: 60, plannedStartAt: start, plannedFinishAt: start)
        }
        let task = try service.create(title: "  写作  ", estimatedMinutes: 60, at: start)
        id = task.id
        #expect(task.title == "写作")
        try service.start(task, at: start)
        try service.pause(task, at: start.addingTimeInterval(1800))
        try service.complete(task, at: start.addingTimeInterval(1900))
        try service.saveReview(for: task, reasonCodes: ["simpler"], note: "资料可复用", at: start.addingTimeInterval(2000))
    }
    do {
        let config = ModelConfiguration(url: url)
        let container = try ModelContainer(for: TaskRecord.self, WorkSession.self, TaskReview.self, configurations: config)
        let service = TaskService(context: container.mainContext)
        let tasks = try service.allTasks()
        #expect(tasks.count == 1)
        #expect(tasks.first?.id == id)
        #expect(try service.allSessions().count == 1)
        let task = try #require(tasks.first)
        let sessions = try service.allSessions()
        #expect(task.status == .completed)
        #expect(task.actualFinishAt == Date(timeIntervalSince1970: 1_001_900))
        #expect(TimeMetrics.forTask(task, sessions: sessions).actualWorkSeconds == 1800)
        #expect(try service.allReviews().first?.reasonCodes == ["simpler"])
        #expect(try service.allReviews().first?.note == "资料可复用")
    }
}

@Test @MainActor func timerStateAndMetrics() throws {
    let (container, service) = try TestStorage.memory()
    defer { withExtendedLifetime(container) {} }
    let t = Date(timeIntervalSince1970: 1_000_000)
    let task = try service.create(title: "整理", estimatedMinutes: 60,
                                  plannedStartAt: t.addingTimeInterval(-1800),
                                  plannedFinishAt: t.addingTimeInterval(7200), at: t)
    try service.start(task, at: t)
    try service.start(task, at: t.addingTimeInterval(3))
    #expect(try service.sessions(for: task).count == 1)
    #expect(throws: JournalError.planLocked) {
        try service.update(task, title: "整理", estimatedMinutes: 90,
                           plannedStartAt: task.plannedStartAt, plannedFinishAt: task.plannedFinishAt)
    }
    try service.pause(task, at: t.addingTimeInterval(1200))
    try service.pause(task, at: t.addingTimeInterval(1200))
    try service.start(task, at: t.addingTimeInterval(1800))
    try service.complete(task, at: t.addingTimeInterval(3600))
    #expect(try service.sessions(for: task).count == 2)
    let metrics = TimeMetrics.forTask(task, sessions: try service.allSessions())
    #expect(metrics.actualWorkSeconds == 3000)
    #expect(metrics.effortDeviationSeconds == -600)
    #expect(metrics.effortDeviationRate == -1.0 / 6.0)
    #expect(metrics.startDeviationSeconds == 1800)
    #expect(metrics.finishDeviationSeconds == -3600)
    #expect(throws: JournalError.invalidState) { try service.start(task, at: t.addingTimeInterval(3601)) }
}

@Test @MainActor func switchAndFailureRollBack() throws {
    let (container, service) = try TestStorage.memory()
    let t = Date(timeIntervalSince1970: 1_000_000)
    let first = try service.create(title: "甲", estimatedMinutes: 10, at: t)
    let second = try service.create(title: "乙", estimatedMinutes: 10, at: t)
    try service.start(first, at: t)
    #expect(throws: JournalError.anotherTaskRunning) { try service.start(second, at: t.addingTimeInterval(5)) }
    let failing = TaskService(context: container.mainContext, persistOverride: { throw TestFailure.failed })
    #expect(throws: TestFailure.failed) { try failing.switchTo(second, at: t.addingTimeInterval(20)) }
    let reloaded = try service.allTasks()
    #expect(reloaded.first(where: { $0.id == first.id })?.status == .running)
    #expect(reloaded.first(where: { $0.id == second.id })?.status == .notStarted)
    #expect(try service.allSessions().count == 1)
    let currentFirst = try #require(reloaded.first(where: { $0.id == first.id }))
    let currentSecond = try #require(reloaded.first(where: { $0.id == second.id }))
    try service.switchTo(currentSecond, at: t.addingTimeInterval(30))
    #expect(currentFirst.status == .paused)
    #expect(currentSecond.status == .running)
    #expect(try service.allSessions().filter { $0.endedAt == nil }.count == 1)
}

@Test @MainActor func sessionCorrectionAndCascade() throws {
    let (container, service) = try TestStorage.memory()
    defer { withExtendedLifetime(container) {} }
    let t = Date(timeIntervalSince1970: 1_000_000)
    let first = try service.create(title: "甲", estimatedMinutes: 30, at: t)
    let second = try service.create(title: "乙", estimatedMinutes: 30, at: t)
    try service.start(first, at: t)
    try service.pause(first, at: t.addingTimeInterval(600))
    let later = try service.addSession(to: first, start: t.addingTimeInterval(1200), end: t.addingTimeInterval(1800), at: t.addingTimeInterval(4000))
    #expect(throws: JournalError.invalidInterval) {
        try service.addSession(to: first, start: t.addingTimeInterval(2200), end: t.addingTimeInterval(2000), at: t.addingTimeInterval(4000))
    }
    #expect(throws: JournalError.futureInterval) {
        try service.addSession(to: first, start: t.addingTimeInterval(3500), end: t.addingTimeInterval(4500), at: t.addingTimeInterval(4000))
    }
    #expect(throws: JournalError.overlappingInterval) {
        try service.addSession(to: second, start: t.addingTimeInterval(1500), end: t.addingTimeInterval(2100), at: t.addingTimeInterval(4000))
    }
    try service.updateSession(later, task: first, start: t.addingTimeInterval(1000), end: t.addingTimeInterval(1900), at: t.addingTimeInterval(4000))
    #expect(TimeMetrics.forTask(first, sessions: try service.allSessions()).actualWorkSeconds == 1500)
    try service.complete(first, at: t.addingTimeInterval(2100))
    #expect(throws: JournalError.beforeLastSession) {
        try service.updateFinish(first, to: t.addingTimeInterval(1800), at: t.addingTimeInterval(4000))
    }
    try service.saveReview(for: first, reasonCodes: ["rework"], note: "", at: t.addingTimeInterval(2200))
    try service.delete(first)
    #expect(try service.allTasks().count == 1)
    #expect(try service.allSessions().isEmpty)
    #expect(try service.allReviews().isEmpty)
}

@Test @MainActor func dailySlicingAndWeeklySamples() throws {
    let (container, service) = try TestStorage.memory()
    defer { withExtendedLifetime(container) {} }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    calendar.firstWeekday = 2
    let day = calendar.date(from: DateComponents(year: 2026, month: 10, day: 26, hour: 23, minute: 30))!
    let first = try service.create(title: "跨日", estimatedMinutes: 30, at: day.addingTimeInterval(-4000))
    let second = try service.create(title: "只在昨日工作", estimatedMinutes: 30, at: day.addingTimeInterval(-4000))
    try service.start(second, at: day.addingTimeInterval(-3600))
    try service.pause(second, at: day.addingTimeInterval(-1800))
    try service.start(first, at: day)
    try service.pause(first, at: day.addingTimeInterval(3600))
    try service.complete(first, at: day.addingTimeInterval(3700))
    try service.saveReview(for: first, reasonCodes: ["complexity", "interrupted"], note: "", at: day.addingTimeInterval(3800))
    try service.complete(second, at: day.addingTimeInterval(4000))
    let tasks = try service.allTasks()
    let sessions = try service.allSessions()
    let reviews = try service.allReviews()
    let yesterday = ReviewStatistics.day(containing: day, tasks: tasks, sessions: sessions, now: day.addingTimeInterval(5000), calendar: calendar)
    let today = ReviewStatistics.day(containing: day.addingTimeInterval(3600), tasks: tasks, sessions: sessions, now: day.addingTimeInterval(5000), calendar: calendar)
    #expect(yesterday.investedSeconds == 3600)
    #expect(today.investedSeconds == 1800)
    #expect(today.completedTasks.count == 2)
    #expect(today.slices.filter { $0.taskID == first.id }.count == 1)
    let week = ReviewStatistics.week(containing: day.addingTimeInterval(3600), tasks: tasks, sessions: sessions, reviews: reviews, calendar: calendar)
    #expect(week.count == 2)
    #expect(week.estimatedSeconds == 3600)
    #expect(week.actualSeconds == 5400)
    #expect(week.deviationRate == 0.5)
    #expect(week.reviewSampleCount == 1)
    #expect(week.reasonFrequencies.count == 2)
}

private enum TestFailure: Error { case failed }

@Test @MainActor func reviewSaveFailureAndEmptyMeaning() throws {
    let (container, service) = try TestStorage.memory()
    defer { withExtendedLifetime(container) {} }
    let t = Date(timeIntervalSince1970: 1_000_000)
    let task = try service.create(title: "复盘", estimatedMinutes: 10, at: t)
    try service.start(task, at: t)
    try service.complete(task, at: t.addingTimeInterval(900))
    #expect(try service.review(for: task) == nil)
    try service.saveReview(for: task, reasonCodes: ["complexity", "interrupted"], note: "有新需求", at: t.addingTimeInterval(1000))
    #expect(try service.review(for: task)?.reasonCodes.count == 2)
    let failing = TaskService(context: container.mainContext, persistOverride: { throw TestFailure.failed })
    #expect(throws: TestFailure.failed) {
        try failing.saveReview(for: task, reasonCodes: ["rework"], note: "未保存草稿", at: t.addingTimeInterval(1100))
    }
    let loadedTask = try #require(service.allTasks().first)
    let saved = try #require(try service.review(for: loadedTask))
    #expect(saved.reasonCodes == ["complexity", "interrupted"])
    #expect(saved.note == "有新需求")
    #expect(task.status == .completed)
    try service.saveReview(for: task, reasonCodes: [], note: "文字说明", at: t.addingTimeInterval(1200))
    #expect(try service.review(for: loadedTask)?.isRecorded == true)
    #expect(try service.review(for: loadedTask)?.reasonCodes.isEmpty == true)
    try service.saveReview(for: loadedTask, reasonCodes: [], note: "  ", at: t.addingTimeInterval(1300))
    #expect(try service.review(for: loadedTask) == nil)
}

@Test @MainActor func completionDateMovesWeekWithoutMovingWork() throws {
    let (container, service) = try TestStorage.memory()
    defer { withExtendedLifetime(container) {} }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let t = calendar.date(from: DateComponents(year: 2026, month: 10, day: 27, hour: 10))!
    let task = try service.create(title: "跨周完成", estimatedMinutes: 60, at: t)
    try service.start(task, at: t)
    try service.pause(task, at: t.addingTimeInterval(3600))
    try service.complete(task, at: t.addingTimeInterval(3700))
    let nextWeek = calendar.date(byAdding: .day, value: 7, to: t)!
    let old = ReviewStatistics.week(containing: t, tasks: try service.allTasks(), sessions: try service.allSessions(), reviews: [], calendar: calendar)
    #expect(old.count == 1)
    try service.updateFinish(task, to: nextWeek, at: nextWeek.addingTimeInterval(3600))
    let oldAfter = ReviewStatistics.week(containing: t, tasks: try service.allTasks(), sessions: try service.allSessions(), reviews: [], calendar: calendar)
    let new = ReviewStatistics.week(containing: nextWeek, tasks: try service.allTasks(), sessions: try service.allSessions(), reviews: [], calendar: calendar)
    let workDay = ReviewStatistics.day(containing: t, tasks: try service.allTasks(), sessions: try service.allSessions(), calendar: calendar)
    #expect(oldAfter.count == 0)
    #expect(oldAfter.deviationRate == nil)
    #expect(new.count == 1)
    #expect(new.actualSeconds == 3600)
    #expect(workDay.investedSeconds == 3600)
    #expect(workDay.completedTasks.isEmpty)
}

@Test @MainActor func activeAndAbandonedWorkOnlyCountsInDay() throws {
    let (container, service) = try TestStorage.memory()
    defer { withExtendedLifetime(container) {} }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let t = calendar.date(from: DateComponents(year: 2026, month: 10, day: 28, hour: 10))!
    let active = try service.create(title: "进行中", estimatedMinutes: 20, at: t)
    try service.start(active, at: t)
    let snapshot = ReviewStatistics.day(containing: t, tasks: try service.allTasks(), sessions: try service.allSessions(), now: t.addingTimeInterval(1500), calendar: calendar)
    #expect(snapshot.investedSeconds == 1500)
    #expect(snapshot.slices.first?.isRunning == true)
    #expect(TimeMetrics.forTask(active, sessions: try service.allSessions(), now: t.addingTimeInterval(1500)).effortDeviationSeconds == nil)
    try service.abandon(active, at: t.addingTimeInterval(1500))
    let week = ReviewStatistics.week(containing: t, tasks: try service.allTasks(), sessions: try service.allSessions(), reviews: [], calendar: calendar)
    #expect(week.count == 0)
    #expect(week.actualSeconds == 0)
    let day = ReviewStatistics.day(containing: t, tasks: try service.allTasks(), sessions: try service.allSessions(), calendar: calendar)
    #expect(day.investedSeconds == 1500)
}

@Test @MainActor func completionRollbackAndTerminalActions() throws {
    let (container, service) = try TestStorage.memory()
    let t = Date(timeIntervalSince1970: 1_000_000)
    let task = try service.create(title: "事务", estimatedMinutes: 10, at: t)
    #expect(throws: JournalError.invalidState) { try service.complete(task, at: t) }
    try service.start(task, at: t)
    let failing = TaskService(context: container.mainContext, persistOverride: { throw TestFailure.failed })
    #expect(throws: TestFailure.failed) { try failing.complete(task, at: t.addingTimeInterval(60)) }
    let restored = try #require(service.allTasks().first)
    #expect(restored.status == .running)
    #expect(restored.actualFinishAt == nil)
    #expect(try service.allSessions().count == 1)
    #expect(try service.allSessions().first?.endedAt == nil)
    #expect(try service.review(for: restored) == nil)
    #expect(try service.complete(restored, at: t.addingTimeInterval(120)))
    #expect(try service.complete(restored, at: t.addingTimeInterval(130)) == false)
    #expect(try service.allSessions().count == 1)
    #expect(throws: JournalError.invalidState) { try service.start(restored, at: t.addingTimeInterval(140)) }

    let abandoned = try service.create(title: "放弃", estimatedMinutes: 10, at: t)
    try service.abandon(abandoned, at: t.addingTimeInterval(150))
    try service.abandon(abandoned, at: t.addingTimeInterval(160))
    #expect(throws: JournalError.invalidState) { try service.start(abandoned, at: t.addingTimeInterval(170)) }
}

@Test @MainActor func weightedWeekAndReviewAfterCorrection() throws {
    let (container, service) = try TestStorage.memory()
    defer { withExtendedLifetime(container) {} }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let t = calendar.date(from: DateComponents(year: 2026, month: 10, day: 26, hour: 10))!
    let first = try service.create(title: "甲", estimatedMinutes: 60, at: t)
    #expect(TimeMetrics.forTask(first, sessions: []).startDeviationSeconds == nil)
    #expect(TimeMetrics.forTask(first, sessions: []).finishDeviationSeconds == nil)
    try service.start(first, at: t)
    try service.complete(first, at: t.addingTimeInterval(5400))
    let second = try service.create(title: "乙", estimatedMinutes: 120, at: t)
    try service.start(second, at: t.addingTimeInterval(5400))
    try service.complete(second, at: t.addingTimeInterval(9000))
    try service.saveReview(for: second, reasonCodes: ["simpler"], note: "按原计划完成", at: t.addingTimeInterval(9100))
    var week = ReviewStatistics.week(containing: t, tasks: try service.allTasks(),
                                     sessions: try service.allSessions(), reviews: try service.allReviews(), calendar: calendar)
    #expect(week.count == 2)
    #expect(week.estimatedSeconds == 10_800)
    #expect(week.actualSeconds == 9_000)
    #expect(week.deviationRate == -1.0 / 6.0)
    #expect(week.reviewSampleCount == 1)
    #expect(week.reasonFrequencies.first?.count == 1)

    let secondSession = try #require(service.sessions(for: second).first)
    try service.updateFinish(second, to: t.addingTimeInterval(14_000), at: t.addingTimeInterval(14_001))
    try service.updateSession(secondSession, task: second, start: t.addingTimeInterval(5400),
                              end: t.addingTimeInterval(13_200), at: t.addingTimeInterval(14_001))
    week = ReviewStatistics.week(containing: t, tasks: try service.allTasks(),
                                 sessions: try service.allSessions(), reviews: try service.allReviews(), calendar: calendar)
    #expect(week.actualSeconds == 13_200)
    #expect(week.deviationRate == 2.0 / 9.0)
    #expect(week.underestimatedCount == 2)
    #expect(try service.review(for: second)?.reasonCodes == ["simpler"])
}

@Test @MainActor func daylightSavingDayUsesCalendarBoundaries() throws {
    let (container, service) = try TestStorage.memory()
    defer { withExtendedLifetime(container) {} }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    func date(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }
    let task = try service.create(title: "夏令时跨日", estimatedMinutes: 60, at: date(7, 22, 0))
    try service.start(task, at: date(7, 23, 30))
    try service.pause(task, at: date(8, 0, 30))
    try service.start(task, at: date(8, 23, 30))
    try service.complete(task, at: date(9, 0, 30))
    let tasks = try service.allTasks()
    let sessions = try service.allSessions()
    let before = ReviewStatistics.day(containing: date(7, 12, 0), tasks: tasks, sessions: sessions, calendar: calendar)
    let shortDay = ReviewStatistics.day(containing: date(8, 12, 0), tasks: tasks, sessions: sessions, calendar: calendar)
    let after = ReviewStatistics.day(containing: date(9, 12, 0), tasks: tasks, sessions: sessions, calendar: calendar)
    #expect(shortDay.end.timeIntervalSince(shortDay.start) == 23 * 3600)
    #expect(before.investedSeconds == 1800)
    #expect(shortDay.investedSeconds == 3600)
    #expect(after.investedSeconds == 1800)
    #expect(after.completedTasks.count == 1)
    #expect(TimeMetrics.forTask(task, sessions: sessions).actualWorkSeconds == 7200)
}

@Test @MainActor func clockRegressionAndOpenSessionConflicts() throws {
    let (container, service) = try TestStorage.memory()
    defer { withExtendedLifetime(container) {} }
    let t = Date(timeIntervalSince1970: 1_000_000)
    let first = try service.create(title: "甲", estimatedMinutes: 10, at: t)
    let second = try service.create(title: "乙", estimatedMinutes: 10, at: t)
    try service.start(first, at: t)
    #expect(throws: JournalError.clockMovedBackwards) {
        try service.pause(first, at: t.addingTimeInterval(-1))
    }
    #expect(first.status == .running)
    #expect(try service.sessions(for: first).first?.endedAt == nil)
    try service.pause(first, at: t.addingTimeInterval(60))
    let only = try #require(service.sessions(for: first).first)
    #expect(throws: JournalError.invalidState) { try service.deleteSession(only, task: first) }
    #expect(throws: JournalError.clockMovedBackwards) {
        try service.start(second, at: t.addingTimeInterval(30))
    }
    try service.start(second, at: t.addingTimeInterval(61))
    #expect(throws: JournalError.overlappingInterval) {
        try service.addSession(to: first, start: t.addingTimeInterval(62),
                               end: t.addingTimeInterval(63), at: t.addingTimeInterval(64))
    }
    #expect(try service.sessions(for: first).count == 1)
    #expect(try service.allSessions().filter { $0.endedAt == nil }.count == 1)
}

@Test @MainActor func plannedAndActualDeviationsUseIndependentFacts() throws {
    let (container, service) = try TestStorage.memory()
    defer { withExtendedLifetime(container) {} }
    let plannedStart = Date(timeIntervalSince1970: 1_000_000)
    let task = try service.create(title: "估时", estimatedMinutes: 60,
                                  plannedStartAt: plannedStart,
                                  plannedFinishAt: plannedStart.addingTimeInterval(7200), at: plannedStart)
    try service.start(task, at: plannedStart.addingTimeInterval(1800))
    try service.pause(task, at: plannedStart.addingTimeInterval(7200))
    try service.complete(task, at: plannedStart.addingTimeInterval(9000))
    let metrics = TimeMetrics.forTask(task, sessions: try service.allSessions())
    #expect(metrics.actualWorkSeconds == 5400)
    #expect(metrics.startDeviationSeconds == 1800)
    #expect(metrics.effortDeviationSeconds == 1800)
    #expect(metrics.effortDeviationRate == 0.5)
    #expect(metrics.finishDeviationSeconds == 1800)
    #expect(metrics.nonWorkSeconds == 1800)
}

@Test @MainActor func exactMidnightCorrectionDeletionAndZeroWorkCompletionDay() throws {
    let (container, service) = try TestStorage.memory()
    defer { withExtendedLifetime(container) {} }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    func date(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour, minute: minute))!
    }
    let task = try service.create(title: "跨日修正", estimatedMinutes: 60, at: date(26, 23, 0))
    try service.start(task, at: date(26, 23, 30))
    try service.pause(task, at: date(27, 0, 0))
    var yesterday = ReviewStatistics.day(containing: date(26, 12, 0), tasks: try service.allTasks(),
                                         sessions: try service.allSessions(), calendar: calendar)
    var today = ReviewStatistics.day(containing: date(27, 12, 0), tasks: try service.allTasks(),
                                     sessions: try service.allSessions(), calendar: calendar)
    #expect(yesterday.investedSeconds == 1800)
    #expect(today.investedSeconds == 0)
    let added = try service.addSession(to: task, start: date(27, 0, 15), end: date(27, 0, 45), at: date(27, 1, 0))
    let original = try #require(service.sessions(for: task).first { $0.id != added.id })
    try service.updateSession(original, task: task, start: date(26, 23, 30), end: date(27, 0, 15), at: date(27, 1, 0))
    yesterday = ReviewStatistics.day(containing: date(26, 12, 0), tasks: try service.allTasks(),
                                     sessions: try service.allSessions(), calendar: calendar)
    today = ReviewStatistics.day(containing: date(27, 12, 0), tasks: try service.allTasks(),
                                 sessions: try service.allSessions(), calendar: calendar)
    #expect(yesterday.investedSeconds == 1800)
    #expect(today.investedSeconds == 2700)
    try service.deleteSession(added, task: task)
    today = ReviewStatistics.day(containing: date(27, 12, 0), tasks: try service.allTasks(),
                                 sessions: try service.allSessions(), calendar: calendar)
    #expect(today.investedSeconds == 900)
    #expect(TimeMetrics.forTask(task, sessions: try service.allSessions()).actualWorkSeconds == 2700)

    try service.complete(task, at: date(28, 9, 0))
    let completedDay = ReviewStatistics.day(containing: date(28, 12, 0), tasks: try service.allTasks(),
                                             sessions: try service.allSessions(), calendar: calendar)
    #expect(completedDay.investedSeconds == 0)
    #expect(completedDay.completedTasks.count == 1)
    #expect(TimeMetrics.forTask(task, sessions: try service.allSessions()).actualWorkSeconds == 2700)
}

@Test @MainActor func dashboardUsesPeriodWorkAndExplicitCompletionDenominator() throws {
    let (container, service) = try TestStorage.memory()
    defer { withExtendedLifetime(container) {} }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let monday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 16))!
    let finished = try service.create(title: "跨周完成", estimatedMinutes: 4, at: monday.addingTimeInterval(-120))
    try service.start(finished, at: monday.addingTimeInterval(-120))
    try service.complete(finished, at: monday.addingTimeInterval(60))
    let abandoned = try service.create(title: "当天放弃", estimatedMinutes: 5, at: monday)
    try service.start(abandoned, at: monday.addingTimeInterval(60))
    try service.abandon(abandoned, at: monday.addingTimeInterval(90))
    let pending = try service.create(title: "当天待办", estimatedMinutes: 5, at: monday)
    let future = try service.create(title: "明天待办", estimatedMinutes: 5,
                                    plannedStartAt: calendar.date(byAdding: .day, value: 1, to: monday), at: monday)
    let tasks = try service.allTasks()
    let sessions = try service.allSessions()

    let day = ReviewStatistics.dashboard(containing: monday, weekly: false, tasks: tasks, sessions: sessions, reviews: [], calendar: calendar)
    #expect(day.comparison.actualSeconds == 180)
    #expect(day.totalSeconds == 90)
    #expect(day.allocations.map(\.id) == [finished.id, abandoned.id])
    #expect(day.unfinished.map(\.id) == [pending.id])
    #expect(day.completionRate == 0.5)

    let week = ReviewStatistics.dashboard(containing: monday, weekly: true, tasks: tasks, sessions: sessions, reviews: [], calendar: calendar)
    #expect(week.comparison.count == 1)
    #expect(week.totalSeconds == 180)
    #expect(week.allocations.map(\.id) == [finished.id])
    #expect(Set(week.unfinished.map(\.id)) == [pending.id, future.id])
    #expect(week.completionRate == 1.0 / 3.0)
}

@Test @MainActor func review21WeekSeparatesWorkDatesCompletionDatesAndPendingCounts() throws {
    let (container, service) = try TestStorage.memory()
    defer { withExtendedLifetime(container) {} }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let monday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 16))!
    let now = monday.addingTimeInterval(2 * 86400 + 3600)
    let crossWeek = try service.create(title: "跨周完成", estimatedMinutes: 4, at: monday.addingTimeInterval(-120))
    try service.start(crossWeek, at: monday.addingTimeInterval(-120))
    try service.complete(crossWeek, at: monday.addingTimeInterval(60))
    let abandoned = try service.create(title: "保留实际投入", estimatedMinutes: 5, at: monday)
    try service.start(abandoned, at: monday.addingTimeInterval(60))
    try service.abandon(abandoned, at: monday.addingTimeInterval(90))
    let running = try service.create(title: "跨午夜运行", estimatedMinutes: 10, at: monday)
    try service.start(running, at: monday.addingTimeInterval(86400 - 60))
    let future = try service.create(title: "未来任务", estimatedMinutes: 5, plannedStartAt: monday.addingTimeInterval(5 * 86400), at: monday)
    let tasks = try service.allTasks()
    let trend = ReviewStatistics.weekTrend(containing: monday, tasks: tasks, sessions: try service.allSessions(), now: now, calendar: calendar)
    #expect(trend.days.count == 7)
    #expect(trend.completedCount == 1)
    #expect(trend.unfinishedCount == 2)
    #expect(trend.days[0].completedTasks.map(\.id) == [crossWeek.id])
    #expect(trend.days[0].unfinishedTasks.map(\.id) == [running.id])
    #expect(trend.days[0].investedSeconds == 150)
    #expect(trend.days[0].completedActualSeconds == 180)
    #expect(trend.days[0].deviationRate == -0.25)
    #expect(trend.days[1].investedSeconds == 86400)
    #expect(trend.days[1].deviationRate == nil)
    #expect(trend.days[2].investedSeconds == 3600)
    #expect(trend.days[3].investedSeconds == nil)
    #expect(trend.days[5].unfinishedTasks.map(\.id) == [future.id])
    #expect(trend.investedSeconds == 90150)
}

@Test @MainActor func review21RatesUseWeightedSecondsAndRefreshAfterCorrection() throws {
    let (container, service) = try TestStorage.memory()
    defer { withExtendedLifetime(container) {} }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let monday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 16))!
    let first = try service.create(title: "小任务", estimatedMinutes: 1, at: monday)
    try service.start(first, at: monday)
    try service.complete(first, at: monday.addingTimeInterval(120.5))
    let second = try service.create(title: "大任务", estimatedMinutes: 3, at: monday)
    try service.start(second, at: monday.addingTimeInterval(200))
    try service.complete(second, at: monday.addingTimeInterval(290.25))
    func snapshot() throws -> ReviewWeekTrend {
        ReviewStatistics.weekTrend(containing: monday, tasks: try service.allTasks(), sessions: try service.allSessions(),
                                   now: monday.addingTimeInterval(86400 * 2), calendar: calendar)
    }
    let trend = try snapshot()
    #expect(abs(trend.days[0].deviationRate! - (210.75 - 240) / 240) < 0.000001)
    #expect(trend.investedSeconds == 210.75)
    try service.updateFinish(second, to: monday.addingTimeInterval(86400 + 10), at: monday.addingTimeInterval(86400 * 2))
    let updated = try snapshot()
    #expect(updated.days[0].completedTasks.map(\.id) == [first.id])
    #expect(updated.days[1].completedTasks.map(\.id) == [second.id])
    #expect(updated.days[1].investedSeconds == 0)
    #expect(updated.days[1].deviationRate == (90.25 - 180) / 180)
    #expect(updated.investedSeconds == 210.75)
    #expect(updated.unfinishedCount == 0)
}

@Test @MainActor func review21UsesCalendarDaysAcrossDSTAndEmptyWeeks() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 10))!
    let sunday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 12))!
    let trend = ReviewStatistics.weekTrend(containing: sunday, tasks: [], sessions: [], now: now, calendar: calendar)
    let nextDay = calendar.date(byAdding: .day, value: 1, to: trend.days[6].date)!
    #expect(nextDay.timeIntervalSince(trend.days[6].date) == 25 * 3600)
    #expect(trend.investedSeconds == 0)
    #expect(trend.completedCount == 0)
    #expect(trend.days.allSatisfy { $0.deviationRate == nil && $0.investedSeconds == 0 })
}

@Test @MainActor func effortDeviationToleranceKeepsMeasuredValuesAndWeeklyTotals() throws {
    let (container, service) = try TestStorage.memory()
    defer { withExtendedLifetime(container) {} }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let monday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 16))!

    let examples: [(difference: TimeInterval, exceedsTolerance: Bool)] = [
        (-301, true), (-300, false), (-299, false), (0, false),
        (295, false), (300, false), (301, true)
    ]
    for (index, example) in examples.enumerated() {
        let start = monday.addingTimeInterval(Double(index) * 4_000)
        let task = try service.create(title: "阈值 \(index)", estimatedMinutes: 60, at: start)
        try service.start(task, at: start)
        let finish = start.addingTimeInterval(3_600 + example.difference)
        try service.complete(task, at: finish)
        let metrics = TimeMetrics.forTask(task, sessions: try service.sessions(for: task))
        #expect(metrics.hasEffortDeviation == example.exceedsTolerance)
        #expect(metrics.effortDeviationSeconds == example.difference)
        #expect(metrics.effortDeviationRate == example.difference / 3_600)
    }

    let tasks = try service.allTasks()
    let sessions = try service.allSessions()
    let day = ReviewStatistics.dashboard(containing: monday, weekly: false, tasks: tasks,
                                         sessions: sessions, reviews: [], calendar: calendar)
    let week = ReviewStatistics.week(containing: monday, tasks: tasks, sessions: sessions,
                                    reviews: [], calendar: calendar)
    let trend = ReviewStatistics.weekTrend(containing: monday, tasks: tasks, sessions: sessions, calendar: calendar)
    #expect(week.count == 7)
    #expect(week.underestimatedCount == 1)
    #expect(week.overestimatedCount == 1)
    #expect(day.comparison.deviationSeconds == -4)
    let rawRate = -4.0 / (7 * 3_600)
    #expect(day.comparison.deviationRate == rawRate)
    #expect(week.deviationRate == rawRate)
    #expect(trend.days.first?.deviationRate == rawRate)
}

@Test @MainActor func liveTimerUsesPersistedSessionsAndExcludesPausedTime() throws {
    let (container, service) = try TestStorage.memory()
    let base = Date(timeIntervalSince1970: 1_800_000_000)
    let task = try service.create(title: "系统计时", estimatedMinutes: 30)
    try service.start(task, at: base)
    let running = TaskTimerSnapshot(task: task, sessions: try service.allSessions())
    #expect(running.isRunning)
    #expect(running.countingFrom == base)
    #expect(running.elapsed(at: base.addingTimeInterval(3661)) == 3661)
    try service.pause(task, at: base.addingTimeInterval(3661))
    let paused = TaskTimerSnapshot(task: task, sessions: try service.allSessions())
    #expect(!paused.isRunning)
    #expect(paused.countingFrom == nil)
    #expect(paused.elapsed(at: base.addingTimeInterval(10_000)) == 3661)
    try service.start(task, at: base.addingTimeInterval(7200))
    let resumed = TaskTimerSnapshot(task: task, sessions: try service.allSessions())
    #expect(resumed.isRunning)
    #expect(resumed.countingFrom == base.addingTimeInterval(7200 - 3661))
    #expect(resumed.elapsed(at: base.addingTimeInterval(7260)) == 3721)
    withExtendedLifetime(container) {}
}

@Test @MainActor func liveTimerIconFollowsTaskStatusWhileSessionQueryLoads() throws {
    let (container, service) = try TestStorage.memory()
    let task = try service.create(title: "图标状态", estimatedMinutes: 10)
    try service.start(task)
    // Task and session queries can refresh separately. Icon state must still match the task.
    let loadingSessions = TaskTimerSnapshot(task: task, sessions: [])
    #expect(loadingSessions.isRunning)
    #expect(loadingSessions.runningSince == nil)
    try service.pause(task)
    let paused = TaskTimerSnapshot(task: task, sessions: try service.allSessions())
    #expect(!paused.isRunning)
    withExtendedLifetime(container) {}
}

@Test @MainActor func liveTimerSnapshotPublishesRenamedTaskAndOriginalEstimate() throws {
    let (container, service) = try TestStorage.memory()
    let base = Date(timeIntervalSince1970: 1_800_000_000)
    let finish = base.addingTimeInterval(8 * 3600)
    let task = try service.create(title: "整理需求", estimatedMinutes: 90,
                                  plannedStartAt: base, plannedFinishAt: finish)
    try service.start(task, at: base)
    let original = TaskTimerSnapshot(task: task, sessions: try service.allSessions())
    #expect(original.title == "整理需求")
    #expect(original.estimatedMinutes == 90)
    try service.update(task, title: "整理需求与验收标准", estimatedMinutes: 90,
                       plannedStartAt: base, plannedFinishAt: finish)
    let renamed = TaskTimerSnapshot(task: task, sessions: try service.allSessions())
    #expect(renamed.title == "整理需求与验收标准")
    #expect(renamed.estimatedMinutes == 90)
    #expect(renamed != original)
    #expect(renamed.elapsed(at: base.addingTimeInterval(61)) == 61)
    withExtendedLifetime(container) {}
}

@Test @MainActor func liveTimerSnapshotDoesNotInferMissingEstimateFromDates() {
    let base = Date(timeIntervalSince1970: 1_800_000_000)
    let task = TaskRecord(title: "旧记录", plannedStartAt: base, estimatedMinutes: 0,
                          plannedFinishAt: base.addingTimeInterval(3600))
    let snapshot = TaskTimerSnapshot(task: task, sessions: [])
    #expect(snapshot.estimatedMinutes == nil)
}
