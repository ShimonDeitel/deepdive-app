import Foundation
import SwiftUI

// MARK: - Topic color coding (a Pro feature; free always renders accent)

/// A small fixed palette for color-coding topics. Index 0 is the default Apple blue.
struct TopicColor: Identifiable, Equatable {
    let id: Int
    let name: String
    let hex: String

    var color: Color { Color(hex: hex) }

    static let all: [TopicColor] = [
        TopicColor(id: 0, name: "Blue",   hex: "#007AFF"),
        TopicColor(id: 1, name: "Teal",   hex: "#30B0C7"),
        TopicColor(id: 2, name: "Green",  hex: "#34C759"),
        TopicColor(id: 3, name: "Indigo", hex: "#5856D6"),
        TopicColor(id: 4, name: "Orange", hex: "#FF9500"),
        TopicColor(id: 5, name: "Pink",   hex: "#FF2D55"),
    ]

    /// Resolve a stored colorTag to a palette entry, clamped to a safe range.
    static func at(_ tag: Int) -> TopicColor {
        guard tag >= 0, tag < all.count else { return all[0] }
        return all[tag]
    }
}

// MARK: - Pure mastery math (unit-tested, no SwiftData / no UIKit)

enum MasteryMath {
    /// The hour milestones a learner climbs toward. Past the last fixed rung we step by 1000h.
    static let baseMilestones: [Int] = [10, 25, 50, 100, 250, 500, 1000]

    /// True when a Pro custom target is set, positive, and the learner hasn't reached it yet.
    /// Once a custom target is reached we fall back to the shared ladder so the learner keeps
    /// climbing instead of getting stuck at a finished goal.
    static func usesCustomTarget(forMinutes minutes: Int, customTargetHours: Int?) -> Bool {
        guard let t = customTargetHours, t > 0 else { return false }
        return Double(minutes) / 60.0 < Double(t)
    }

    /// Next milestone (in hours) strictly above the given minutes of practice.
    static func nextMilestone(forMinutes minutes: Int) -> Int {
        let hours = Double(minutes) / 60.0
        for m in baseMilestones where Double(m) > hours { return m }
        // Beyond 1000h: round up to the next whole 1000.
        let next = (Int(hours) / 1000 + 1) * 1000
        return max(next, baseMilestones.last! + 1000)
    }

    /// Next milestone honoring an optional Pro per-topic custom target.
    static func nextMilestone(forMinutes minutes: Int, customTargetHours: Int?) -> Int {
        if usesCustomTarget(forMinutes: minutes, customTargetHours: customTargetHours) {
            return customTargetHours!
        }
        return nextMilestone(forMinutes: minutes)
    }

    /// Greatest milestone (in hours) already reached, else 0.
    static func previousMilestone(forMinutes minutes: Int) -> Int {
        let hours = Double(minutes) / 60.0
        var prev = 0
        for m in baseMilestones where Double(m) <= hours { prev = m }
        if hours >= Double(baseMilestones.last!) {
            let band = (Int(hours) / 1000) * 1000
            prev = max(prev, band)
        }
        return prev
    }

    /// Previous milestone honoring an optional Pro per-topic custom target. When aiming at a
    /// custom target, the band's lower bound is the highest fixed rung still below the target
    /// (or 0), so progress fills smoothly toward the custom goal.
    static func previousMilestone(forMinutes minutes: Int, customTargetHours: Int?) -> Int {
        guard usesCustomTarget(forMinutes: minutes, customTargetHours: customTargetHours) else {
            return previousMilestone(forMinutes: minutes)
        }
        let target = customTargetHours!
        var lo = 0
        for m in baseMilestones where m < target { lo = m }
        return lo
    }

    /// Progress 0…1 through the band between the previous and next milestone.
    static func progress(forMinutes minutes: Int) -> Double {
        progress(forMinutes: minutes, customTargetHours: nil)
    }

    /// Progress honoring an optional Pro per-topic custom target.
    static func progress(forMinutes minutes: Int, customTargetHours: Int?) -> Double {
        let hours = Double(minutes) / 60.0
        let lo = Double(previousMilestone(forMinutes: minutes, customTargetHours: customTargetHours))
        let hi = Double(nextMilestone(forMinutes: minutes, customTargetHours: customTargetHours))
        guard hi > lo else { return 0 }
        return min(1, max(0, (hours - lo) / (hi - lo)))
    }

    // MARK: Streaks (calendar-day based)

    /// Current streak of consecutive days ending today (or yesterday, if today isn't logged yet).
    static func currentStreak(days: Set<Date>, cal: Calendar) -> Int {
        guard !days.isEmpty else { return 0 }
        var day = cal.startOfDay(for: .now)
        if !days.contains(day) {
            guard let yesterday = cal.date(byAdding: .day, value: -1, to: day),
                  days.contains(yesterday) else { return 0 }
            day = yesterday
        }
        var streak = 0
        while days.contains(day) {
            streak += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return streak
    }

    /// Longest run of consecutive logged days, ever.
    static func longestStreak(days: Set<Date>, cal: Calendar) -> Int {
        guard !days.isEmpty else { return 0 }
        let sorted = days.sorted()
        var best = 1, run = 1
        for i in 1..<sorted.count {
            if let prev = cal.date(byAdding: .day, value: 1, to: sorted[i - 1]), prev == sorted[i] {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
        }
        return best
    }

    /// Mean depth (1–10) across the given sessions, rounded to one decimal; 0 when empty.
    static func depthAverage(_ depths: [Int]) -> Double {
        guard !depths.isEmpty else { return 0 }
        let mean = Double(depths.reduce(0, +)) / Double(depths.count)
        return (mean * 10).rounded() / 10
    }

    /// "12h 30m" style label from minutes.
    static func hoursLabel(minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        if h == 0 { return "\(m)m" }
        if m == 0 { return "\(h)h" }
        return "\(h)h \(m)m"
    }
}

// MARK: - Monthly report card (a Pro feature; pure value computation)

struct MonthlyReport: Equatable {
    let totalMinutes: Int
    let sessionCount: Int
    let depthAverage: Double
    let activeDays: Int
    let topTopicName: String?
    let topTopicMinutes: Int

    var totalHours: Double { Double(totalMinutes) / 60.0 }
    var isEmpty: Bool { sessionCount == 0 }
}
