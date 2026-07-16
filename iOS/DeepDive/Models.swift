import Foundation
import SwiftData

// MARK: - SwiftData models
//
// CloudKit-mirroring rules: every stored property has a default, no `@Attribute(.unique)`,
// and relationships are modeled by a plain `topicId` foreign key (no SwiftData relationship
// graph) so the schema mirrors cleanly to a private CloudKit database.

/// A subject the user is working toward mastery in (iOS, Piano, Spanish…).
@Model
final class Topic {
    var id: UUID = UUID()
    var name: String = ""
    /// Index into `TopicColor.all`. Free users always render as `.accent`; Pro can color-code.
    var colorTag: Int = 0
    var createdAt: Date = Date.now
    var isArchived: Bool = false
    /// A Pro custom hour target for this topic. When set (> 0), it overrides the global milestone
    /// ladder for the topic's "next milestone". `nil` (the default) keeps the shared ladder.
    var customTargetHours: Int?

    init(id: UUID = UUID(), name: String = "", colorTag: Int = 0,
         createdAt: Date = .now, isArchived: Bool = false,
         customTargetHours: Int? = nil) {
        self.id = id
        self.name = name
        self.colorTag = colorTag
        self.createdAt = createdAt
        self.isArchived = isArchived
        self.customTargetHours = customTargetHours
    }
}

/// One logged focus session against a topic, with a depth (focus quality) rating 1–10.
@Model
final class Session {
    var id: UUID = UUID()
    var topicId: UUID = UUID()
    var minutes: Int = 0
    /// 1–10 quality of focus for this block. Clamped on insert.
    var depth: Int = 5
    var date: Date = Date.now
    var note: String?

    init(id: UUID = UUID(), topicId: UUID, minutes: Int, depth: Int,
         date: Date = .now, note: String? = nil) {
        self.id = id
        self.topicId = topicId
        self.minutes = max(0, minutes)
        self.depth = min(10, max(1, depth))
        self.date = date
        self.note = note
    }
}

// MARK: - Aggregates (pure value type, never persisted — derived from sessions)

/// Rolled-up stats for one topic. All math lives in `MasteryMath` so it is unit-testable
/// without touching SwiftData.
struct TopicStats: Identifiable, Equatable {
    let id: UUID            // == topic.id
    let name: String
    let colorTag: Int
    let isArchived: Bool
    let totalMinutes: Int
    let sessionCount: Int
    let depthAverage: Double
    let currentStreak: Int
    let longestStreak: Int
    let lastSessionDate: Date?
    /// A Pro per-topic hour target (in hours). When set and not yet reached, it overrides the
    /// shared milestone ladder. `nil` keeps the global ladder.
    let customTargetHours: Int?

    var totalHours: Double { Double(totalMinutes) / 60.0 }

    /// True when this topic is aiming at a custom Pro target that hasn't been reached yet.
    var hasActiveCustomTarget: Bool {
        guard let t = customTargetHours, t > 0 else { return false }
        return totalHours < Double(t)
    }

    /// The next hour milestone to aim for. Honors a Pro custom target until it's reached, then
    /// falls back to the shared ladder (10, 25, 50, 100, 250, 500, 1000, then +1000…).
    var nextMilestoneHours: Int {
        MasteryMath.nextMilestone(forMinutes: totalMinutes, customTargetHours: customTargetHours)
    }

    /// The milestone just achieved (0 if none yet).
    var lastMilestoneHours: Int {
        MasteryMath.previousMilestone(forMinutes: totalMinutes, customTargetHours: customTargetHours)
    }

    /// 0…1 progress through the current milestone band.
    var progressToNextMilestone: Double {
        MasteryMath.progress(forMinutes: totalMinutes, customTargetHours: customTargetHours)
    }
}
