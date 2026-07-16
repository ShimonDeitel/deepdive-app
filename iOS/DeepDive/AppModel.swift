import Foundation
import SwiftData
import SwiftUI

/// App state: owns the SwiftData store (Topic + Session), derives per-topic mastery stats and
/// the monthly report. Aggregates are always derived from sessions — never stored as truth.
@MainActor
final class AppModel: ObservableObject {
    let container: ModelContainer
    weak var store: Store?

    @Published private(set) var stats: [TopicStats] = []          // active topics, sorted
    @Published private(set) var archivedStats: [TopicStats] = []  // archived topics
    @Published private(set) var totalMinutesAllTopics = 0

    init(container: ModelContainer) {
        self.container = container
        #if DEBUG
        seedIfRequested()
        #endif
        refresh()
    }

    // MARK: Container (local-only persistence; no CloudKit)

    static func makeContainer() -> ModelContainer {
        let schema = Schema([Topic.self, Session.self])
        let local = ModelConfiguration(schema: schema)
        if let c = try? ModelContainer(for: schema, configurations: local) { return c }
        let mem = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try! ModelContainer(for: schema, configurations: mem)
    }

    // MARK: Topics

    @discardableResult
    func addTopic(name: String, colorTag: Int = 0) -> Topic {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let ctx = container.mainContext
        // Color coding is a Pro bonus — free users always store the default tag.
        let tag = (store?.isPro == true) ? max(0, min(colorTag, TopicColor.all.count - 1)) : 0
        let topic = Topic(name: trimmed.isEmpty ? "Untitled" : trimmed, colorTag: tag)
        ctx.insert(topic)
        try? ctx.save()
        refresh()
        return topic
    }

    func renameTopic(_ topic: Topic, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        topic.name = trimmed
        try? container.mainContext.save()
        refresh()
    }

    func setColor(_ topic: Topic, tag: Int) {
        guard store?.isPro == true else { return }   // Pro-only
        topic.colorTag = max(0, min(tag, TopicColor.all.count - 1))
        try? container.mainContext.save()
        refresh()
    }

    /// Set (or clear, with `nil`/`<= 0`) a Pro custom hour target for this topic. Pro-only:
    /// free users can never set one, so the advertised "Custom milestones" benefit re-checks the
    /// verified StoreKit entitlement here, not just in the UI.
    func setCustomTarget(_ topic: Topic, hours: Int?) {
        guard store?.isPro == true else { return }   // Pro-only
        if let h = hours, h > 0 {
            topic.customTargetHours = min(h, 100_000)
        } else {
            topic.customTargetHours = nil
        }
        try? container.mainContext.save()
        refresh()
    }

    func setArchived(_ topic: Topic, _ archived: Bool) {
        // Archiving is a Pro feature; un-archiving is always allowed so nothing gets stuck.
        if archived && store?.isPro != true { return }
        topic.isArchived = archived
        try? container.mainContext.save()
        refresh()
    }

    func deleteTopic(_ topic: Topic) {
        let ctx = container.mainContext
        let tid = topic.id
        let sessions = (try? ctx.fetch(FetchDescriptor<Session>(
            predicate: #Predicate { $0.topicId == tid }))) ?? []
        for s in sessions { ctx.delete(s) }
        ctx.delete(topic)
        try? ctx.save()
        refresh()
    }

    func topic(id: UUID) -> Topic? {
        try? container.mainContext.fetch(
            FetchDescriptor<Topic>(predicate: #Predicate { $0.id == id })).first
    }

    func allTopics(includeArchived: Bool = true) -> [Topic] {
        let all = (try? container.mainContext.fetch(
            FetchDescriptor<Topic>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        return includeArchived ? all : all.filter { !$0.isArchived }
    }

    // MARK: Sessions

    @discardableResult
    func logSession(topic: Topic, minutes: Int, depth: Int, date: Date = .now,
                    note: String? = nil) -> Session {
        let ctx = container.mainContext
        let clean = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let session = Session(topicId: topic.id, minutes: minutes, depth: depth, date: date,
                              note: (clean?.isEmpty ?? true) ? nil : clean)
        ctx.insert(session)
        try? ctx.save()
        refresh()
        Haptics.success()
        return session
    }

    func deleteSession(_ session: Session) {
        let ctx = container.mainContext
        ctx.delete(session)
        try? ctx.save()
        refresh()
    }

    func sessions(for topic: Topic, limit: Int? = nil) -> [Session] {
        let tid = topic.id
        var d = FetchDescriptor<Session>(predicate: #Predicate { $0.topicId == tid },
                                         sortBy: [SortDescriptor(\.date, order: .reverse)])
        if let limit { d.fetchLimit = limit }
        return (try? container.mainContext.fetch(d)) ?? []
    }

    func allSessions() -> [Session] {
        (try? container.mainContext.fetch(
            FetchDescriptor<Session>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
    }

    // MARK: Stats derivation

    func refresh() {
        let topics = allTopics()
        let sessions = allSessions()
        var byTopic: [UUID: [Session]] = [:]
        for s in sessions { byTopic[s.topicId, default: []].append(s) }

        let cal = Calendar.current
        let computed = topics.map { Self.stats(for: $0, sessions: byTopic[$0.id] ?? [], cal: cal) }

        // Active topics sorted by most hours then most recent.
        stats = computed.filter { !$0.isArchived }.sorted {
            if $0.totalMinutes != $1.totalMinutes { return $0.totalMinutes > $1.totalMinutes }
            return ($0.lastSessionDate ?? .distantPast) > ($1.lastSessionDate ?? .distantPast)
        }
        archivedStats = computed.filter { $0.isArchived }.sorted { $0.name < $1.name }
        totalMinutesAllTopics = sessions.reduce(0) { $0 + $1.minutes }
    }

    /// Pure derivation of one topic's stats from its sessions.
    nonisolated static func stats(for topic: Topic, sessions: [Session], cal: Calendar) -> TopicStats {
        let minutes = sessions.reduce(0) { $0 + $1.minutes }
        let days = Set(sessions.map { cal.startOfDay(for: $0.date) })
        return TopicStats(
            id: topic.id,
            name: topic.name,
            colorTag: topic.colorTag,
            isArchived: topic.isArchived,
            totalMinutes: minutes,
            sessionCount: sessions.count,
            depthAverage: MasteryMath.depthAverage(sessions.map { $0.depth }),
            currentStreak: MasteryMath.currentStreak(days: days, cal: cal),
            longestStreak: MasteryMath.longestStreak(days: days, cal: cal),
            lastSessionDate: sessions.map { $0.date }.max(),
            customTargetHours: topic.customTargetHours
        )
    }

    func stats(for topic: Topic) -> TopicStats {
        Self.stats(for: topic, sessions: sessions(for: topic), cal: Calendar.current)
    }

    // MARK: Monthly report (Pro)

    /// Report card for the calendar month containing `reference` (default: now).
    func monthlyReport(reference: Date = .now) -> MonthlyReport {
        let cal = Calendar.current
        let all = allSessions().filter {
            cal.isDate($0.date, equalTo: reference, toGranularity: .month)
        }
        let topicNames = Dictionary(uniqueKeysWithValues: allTopics().map { ($0.id, $0.name) })
        var minutesByTopic: [UUID: Int] = [:]
        for s in all { minutesByTopic[s.topicId, default: 0] += s.minutes }
        let top = minutesByTopic.max { $0.value < $1.value }

        return MonthlyReport(
            totalMinutes: all.reduce(0) { $0 + $1.minutes },
            sessionCount: all.count,
            depthAverage: MasteryMath.depthAverage(all.map { $0.depth }),
            activeDays: Set(all.map { cal.startOfDay(for: $0.date) }).count,
            topTopicName: top.flatMap { topicNames[$0.key] },
            topTopicMinutes: top?.value ?? 0
        )
    }

    // MARK: Account deletion — erase all local data

    func deleteAllData() {
        let ctx = container.mainContext
        try? ctx.delete(model: Session.self)
        try? ctx.delete(model: Topic.self)
        try? ctx.save()
        refresh()
    }

    // MARK: DEBUG seeding (compiled out of Release)

    #if DEBUG
    private func seedIfRequested() {
        let env = ProcessInfo.processInfo.environment
        guard env["DEEPDIVE_SEED"] == "1" else { return }
        let ctx = container.mainContext
        guard ((try? ctx.fetch(FetchDescriptor<Topic>()))?.isEmpty ?? true) else { return }
        let cal = Calendar.current
        let seeds: [(String, Int, [Int])] = [
            ("iOS Development", 0, Array(0..<14)),
            ("Piano", 2, [0, 1, 3, 4, 7, 10]),
            ("Spanish", 4, [0, 2, 5]),
        ]
        for (name, tag, offsets) in seeds {
            let topic = Topic(name: name, colorTag: tag)
            ctx.insert(topic)
            for off in offsets {
                if let day = cal.date(byAdding: .day, value: -off, to: .now) {
                    ctx.insert(Session(topicId: topic.id,
                                       minutes: [25, 45, 60, 90][off % 4],
                                       depth: [6, 7, 8, 9][off % 4], date: day))
                }
            }
        }
        try? ctx.save()
    }
    #endif
}
