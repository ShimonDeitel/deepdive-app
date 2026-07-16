import XCTest
import SwiftData
@testable import DeepDive

/// Unit tests for the pure mastery logic: milestones, streaks, depth averages, and the
/// SwiftData-backed AppModel aggregation + Pro gating.
final class DeepDiveTests: XCTestCase {

    // MARK: - Milestone math

    func testNextMilestoneClimbsTheLadder() {
        XCTAssertEqual(MasteryMath.nextMilestone(forMinutes: 0), 10)        // 0h -> 10h
        XCTAssertEqual(MasteryMath.nextMilestone(forMinutes: 9 * 60), 10)   // 9h -> 10h
        XCTAssertEqual(MasteryMath.nextMilestone(forMinutes: 10 * 60), 25)  // exactly 10h -> 25h
        XCTAssertEqual(MasteryMath.nextMilestone(forMinutes: 60 * 60), 100) // 60h -> 100h
        XCTAssertEqual(MasteryMath.nextMilestone(forMinutes: 1000 * 60), 2000) // 1000h -> 2000h
    }

    func testPreviousMilestoneAndProgress() {
        // 30h is between 25 and 50 -> previous 25, next 50, progress (30-25)/(50-25)=0.2
        let mins = 30 * 60
        XCTAssertEqual(MasteryMath.previousMilestone(forMinutes: mins), 25)
        XCTAssertEqual(MasteryMath.nextMilestone(forMinutes: mins), 50)
        XCTAssertEqual(MasteryMath.progress(forMinutes: mins), 0.2, accuracy: 0.0001)

        // Zero hours -> 0 progress against the first band 0..10.
        XCTAssertEqual(MasteryMath.previousMilestone(forMinutes: 0), 0)
        XCTAssertEqual(MasteryMath.progress(forMinutes: 0), 0, accuracy: 0.0001)
        // Progress is always clamped to 0...1.
        XCTAssertLessThanOrEqual(MasteryMath.progress(forMinutes: 5_000 * 60), 1.0)
    }

    // MARK: - Custom milestone (Pro per-topic target)

    func testCustomTargetOverridesLadderUntilReached() {
        // A 40h target while at 30h: next milestone is the target (40, not the ladder's 50),
        // the band's lower bound is the highest fixed rung below 40 (25), and progress runs 25->40.
        let mins = 30 * 60
        XCTAssertEqual(MasteryMath.nextMilestone(forMinutes: mins, customTargetHours: 40), 40)
        XCTAssertEqual(MasteryMath.previousMilestone(forMinutes: mins, customTargetHours: 40), 25)
        XCTAssertEqual(MasteryMath.progress(forMinutes: mins, customTargetHours: 40),
                       (30.0 - 25.0) / (40.0 - 25.0), accuracy: 0.0001)
    }

    func testCustomTargetFallsBackToLadderOnceReached() {
        // Once the 40h target is met (at 45h), we fall back to the shared ladder (next 50).
        let mins = 45 * 60
        XCTAssertEqual(MasteryMath.nextMilestone(forMinutes: mins, customTargetHours: 40), 50)
        XCTAssertEqual(MasteryMath.nextMilestone(forMinutes: mins, customTargetHours: 40),
                       MasteryMath.nextMilestone(forMinutes: mins))
    }

    func testNilOrZeroCustomTargetMatchesLadder() {
        let mins = 30 * 60
        XCTAssertEqual(MasteryMath.nextMilestone(forMinutes: mins, customTargetHours: nil),
                       MasteryMath.nextMilestone(forMinutes: mins))
        XCTAssertEqual(MasteryMath.nextMilestone(forMinutes: mins, customTargetHours: 0),
                       MasteryMath.nextMilestone(forMinutes: mins))
    }

    // MARK: - Depth average

    func testDepthAverageRoundsToOneDecimalAndHandlesEmpty() {
        XCTAssertEqual(MasteryMath.depthAverage([]), 0, accuracy: 0.0001)
        XCTAssertEqual(MasteryMath.depthAverage([5, 5, 5]), 5.0, accuracy: 0.0001)
        XCTAssertEqual(MasteryMath.depthAverage([7, 8]), 7.5, accuracy: 0.0001)
        // (8+9+9)/3 = 8.666… -> 8.7
        XCTAssertEqual(MasteryMath.depthAverage([8, 9, 9]), 8.7, accuracy: 0.0001)
    }

    func testHoursLabelFormatting() {
        XCTAssertEqual(MasteryMath.hoursLabel(minutes: 0), "0m")
        XCTAssertEqual(MasteryMath.hoursLabel(minutes: 45), "45m")
        XCTAssertEqual(MasteryMath.hoursLabel(minutes: 60), "1h")
        XCTAssertEqual(MasteryMath.hoursLabel(minutes: 150), "2h 30m")
    }

    // MARK: - Streaks

    private func days(_ offsets: [Int], cal: Calendar) -> Set<Date> {
        let today = cal.startOfDay(for: Date())
        return Set(offsets.compactMap { cal.date(byAdding: .day, value: -$0, to: today) })
    }

    func testCurrentStreakCountsBackwardsAndHoldsBeforeToday() {
        let cal = Calendar.current
        XCTAssertEqual(MasteryMath.currentStreak(days: days([0, 1, 2], cal: cal), cal: cal), 3)
        // Logged yesterday and the day before, not today -> still 2 (today still possible).
        XCTAssertEqual(MasteryMath.currentStreak(days: days([1, 2], cal: cal), cal: cal), 2)
        // Today + gap + older -> just 1.
        XCTAssertEqual(MasteryMath.currentStreak(days: days([0, 2, 3], cal: cal), cal: cal), 1)
        XCTAssertEqual(MasteryMath.currentStreak(days: [], cal: cal), 0)
    }

    func testLongestStreak() {
        let cal = Calendar.current
        // Runs {0,1,2}=3 and {5,6}=2 -> 3.
        XCTAssertEqual(MasteryMath.longestStreak(days: days([0, 1, 2, 5, 6], cal: cal), cal: cal), 3)
    }

    // MARK: - Session depth clamping (model invariant)

    func testSessionClampsDepthAndMinutes() {
        let tid = UUID()
        XCTAssertEqual(Session(topicId: tid, minutes: 30, depth: 99).depth, 10)
        XCTAssertEqual(Session(topicId: tid, minutes: 30, depth: 0).depth, 1)
        XCTAssertEqual(Session(topicId: tid, minutes: -5, depth: 5).minutes, 0)
    }

    // MARK: - AppModel aggregation + Pro gating (SwiftData, in-memory)

    @MainActor
    private func memoryModel() -> AppModel {
        let container = try! ModelContainer(
            for: Topic.self, Session.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        return AppModel(container: container)
    }

    @MainActor
    func testLoggingSessionsAggregatesHoursDepthAndStreak() {
        let model = memoryModel()
        let topic = model.addTopic(name: "Piano")
        model.logSession(topic: topic, minutes: 60, depth: 8)
        model.logSession(topic: topic, minutes: 30, depth: 6)

        let stat = model.stats.first { $0.id == topic.id }
        XCTAssertNotNil(stat)
        XCTAssertEqual(stat?.totalMinutes, 90)
        XCTAssertEqual(stat?.totalHours ?? 0, 1.5, accuracy: 0.0001)
        XCTAssertEqual(stat?.sessionCount, 2)
        XCTAssertEqual(stat?.depthAverage ?? 0, 7.0, accuracy: 0.0001)  // (8+6)/2
        XCTAssertEqual(stat?.currentStreak, 1)                          // both today
        XCTAssertEqual(stat?.nextMilestoneHours, 10)
    }

    @MainActor
    func testColorCodingArchivingAndCustomTargetAreProGated() {
        let model = memoryModel()       // no Store attached -> not Pro
        let topic = model.addTopic(name: "Spanish", colorTag: 4)
        // Free users must store the default color and cannot archive.
        XCTAssertEqual(topic.colorTag, 0)
        model.setColor(topic, tag: 3)
        XCTAssertEqual(topic.colorTag, 0)
        model.setArchived(topic, true)
        XCTAssertFalse(topic.isArchived)
        XCTAssertEqual(model.archivedStats.count, 0)
        // Custom milestone is Pro-only: a free user's attempt is ignored.
        model.setCustomTarget(topic, hours: 200)
        XCTAssertNil(topic.customTargetHours)
    }

    @MainActor
    func testDeleteTopicRemovesItsSessions() {
        let model = memoryModel()
        let a = model.addTopic(name: "A")
        let b = model.addTopic(name: "B")
        model.logSession(topic: a, minutes: 10, depth: 5)
        model.logSession(topic: b, minutes: 20, depth: 5)
        model.deleteTopic(a)
        XCTAssertEqual(model.allTopics().count, 1)
        XCTAssertEqual(model.allSessions().count, 1)   // only B's session survives
        XCTAssertEqual(model.allSessions().first?.topicId, b.id)
    }

    @MainActor
    func testMonthlyReportSummarizesCurrentMonth() {
        let model = memoryModel()
        let a = model.addTopic(name: "iOS")
        let b = model.addTopic(name: "Piano")
        model.logSession(topic: a, minutes: 120, depth: 8)
        model.logSession(topic: b, minutes: 30, depth: 6)

        let report = model.monthlyReport()
        XCTAssertEqual(report.totalMinutes, 150)
        XCTAssertEqual(report.sessionCount, 2)
        XCTAssertEqual(report.depthAverage, 7.0, accuracy: 0.0001)
        XCTAssertEqual(report.topTopicName, "iOS")     // 120 > 30
        XCTAssertEqual(report.topTopicMinutes, 120)
        XCTAssertFalse(report.isEmpty)
    }
}
