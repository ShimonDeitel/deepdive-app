import SwiftUI

/// One topic: headline stats, milestone progress, a depth trend, and the session history.
struct TopicDetailView: View {
    @EnvironmentObject var appModel: AppModel
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    let topic: Topic

    @State private var showLog = false
    @State private var showPaywall = false
    @State private var showRename = false
    @State private var renameText = ""
    @State private var showTargetEditor = false
    @State private var targetText = ""

    private var stat: TopicStats { appModel.stats(for: topic) }
    private var tint: Color { TopicColor.at(topic.colorTag).color }
    private var sessions: [Session] { appModel.sessions(for: topic) }

    /// Oldest -> newest depths for the trend (last 20 sessions).
    private var trendDepths: [Int] {
        sessions.prefix(20).reversed().map { $0.depth }
    }

    var body: some View {
        ZStack {
            DDBackground()
            ScrollView {
                VStack(spacing: 14) {
                    milestoneCard
                    metricsRow
                    if trendDepths.count >= 2 { trendCard }
                    if store.isPro {
                        customTargetCard
                        colorCard
                    }
                    historySection
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle(topic.name)
        .navigationBarTitleDisplayMode(.inline)
        .tint(Color.ddAccent)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { menu }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                Haptics.tap(); showLog = true
            } label: {
                Label("Log a session", systemImage: "plus.circle.fill")
                    .frame(maxWidth: .infinity).padding(.vertical, 4)
            }
            .prominentButton()
            .padding(.horizontal)
            .padding(.bottom, 8)
            .accessibilityIdentifier("detail-log-button")
        }
        .sheet(isPresented: $showLog) { LogSessionView(topic: topic) }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .alert("Rename topic", isPresented: $showRename) {
            TextField("Name", text: $renameText)
            Button("Save") { appModel.renameTopic(topic, name: renameText) }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Custom milestone", isPresented: $showTargetEditor) {
            TextField("Target hours", text: $targetText)
                .keyboardType(.numberPad)
            Button("Save") {
                appModel.setCustomTarget(topic, hours: Int(targetText.trimmingCharacters(in: .whitespaces)))
            }
            if topic.customTargetHours != nil {
                Button("Clear target", role: .destructive) {
                    appModel.setCustomTarget(topic, hours: nil)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Set your own hour target for \(topic.name). The board aims at this goal until you reach it.")
        }
    }

    // MARK: Menu

    private var menu: some View {
        Menu {
            Button { renameText = topic.name; showRename = true } label: {
                Label("Rename", systemImage: "pencil")
            }
            if topic.isArchived {
                Button { appModel.setArchived(topic, false) } label: {
                    Label("Unarchive", systemImage: "tray.and.arrow.up")
                }
            } else if store.isPro {
                Button { appModel.setArchived(topic, true) } label: {
                    Label("Archive", systemImage: "archivebox")
                }
            } else {
                Button { showPaywall = true } label: {
                    Label("Archive (Pro)", systemImage: "lock")
                }
            }
            Divider()
            Button(role: .destructive) {
                appModel.deleteTopic(topic); dismiss()
            } label: {
                Label("Delete topic", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("Topic options")
        .accessibilityIdentifier("topic-menu")
    }

    // MARK: Cards

    private var milestoneCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(String(format: "%.1f", stat.totalHours))
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .foregroundStyle(tint)
                Text("hours").font(.headline).foregroundStyle(.secondary)
                Spacer()
            }
            MasteryProgressBar(progress: stat.progressToNextMilestone, tint: tint, height: 10)
            HStack {
                Text("\(stat.lastMilestoneHours)h reached")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("Next milestone: \(stat.nextMilestoneHours)h")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .ddCard()
    }

    private var metricsRow: some View {
        HStack(spacing: 12) {
            MetricTile(value: "\(stat.sessionCount)", label: "Sessions", tint: tint)
            MetricTile(value: "\(stat.currentStreak)d", label: "Streak", tint: tint)
            MetricTile(value: String(format: "%.1f", stat.depthAverage), label: "Avg depth", tint: tint)
        }
    }

    private var trendCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Depth trend").font(.subheadline.weight(.semibold))
            DepthTrend(depths: trendDepths, tint: tint)
                .frame(height: 60)
            Text("Last \(trendDepths.count) sessions · best streak \(stat.longestStreak)d")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .ddCard()
    }

    private var customTargetCard: some View {
        Button {
            Haptics.tap()
            targetText = topic.customTargetHours.map(String.init) ?? ""
            showTargetEditor = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Custom milestone", systemImage: "flag.checkered")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                if let target = topic.customTargetHours, target > 0 {
                    Text("Aiming for \(target)h")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Set your own hour target for this topic.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .ddCard()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("custom-target-card")
    }

    private var colorCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Color").font(.subheadline.weight(.semibold))
            HStack(spacing: 14) {
                ForEach(TopicColor.all) { tc in
                    ColorSwatch(topicColor: tc, selected: tc.id == topic.colorTag) {
                        Haptics.tap(); appModel.setColor(topic, tag: tc.id)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .ddCard()
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("History").font(.headline)
            if sessions.isEmpty {
                Text("No sessions yet. Tap Log a session to begin.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
            } else {
                ForEach(sessions) { s in
                    SessionRow(session: s, tint: tint) { appModel.deleteSession(s) }
                }
            }
        }
        .padding(.top, 4)
    }
}

/// One row in the session history.
struct SessionRow: View {
    let session: Session
    let tint: Color
    var onDelete: () -> Void

    private static let df: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "MMM d · h:mm a"; return f
    }()

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 2) {
                Text("\(session.depth)")
                    .font(.headline.weight(.bold).monospacedDigit())
                    .foregroundStyle(tint)
                Text("depth").font(.system(size: 9)).foregroundStyle(.secondary)
            }
            .frame(width: 44)

            VStack(alignment: .leading, spacing: 2) {
                Text(MasteryMath.hoursLabel(minutes: session.minutes))
                    .font(.subheadline.weight(.semibold))
                Text(Self.df.string(from: session.date))
                    .font(.caption).foregroundStyle(.secondary)
                if let note = session.note, !note.isEmpty {
                    Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10).padding(.horizontal, 14)
        .background(Color.ddCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contextMenu {
            Button(role: .destructive) { onDelete() } label: {
                Label("Delete session", systemImage: "trash")
            }
        }
    }
}
