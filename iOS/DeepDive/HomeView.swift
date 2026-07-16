import SwiftUI

/// The mastery board: each topic shows its hours, progress to the next milestone, and a
/// "Resume your [topic]?" nudge. Tap a topic to open its detail; the + adds a topic.
struct HomeView: View {
    @EnvironmentObject var appModel: AppModel
    @EnvironmentObject var store: Store

    @State private var showSettings = false
    @State private var showAddTopic = false
    @State private var logTarget: TopicStats?

    private var totalHoursLabel: String {
        MasteryMath.hoursLabel(minutes: appModel.totalMinutesAllTopics)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DDBackground()
                if appModel.stats.isEmpty {
                    emptyState
                } else {
                    board
                }
            }
            .navigationTitle("Mastery")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { Haptics.tap(); showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                    .accessibilityIdentifier("settings-button")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Haptics.tap(); showAddTopic = true } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add topic")
                    .accessibilityIdentifier("add-topic-button")
                }
            }
            .tint(Color.ddAccent)
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showAddTopic) { AddTopicView() }
            .sheet(item: $logTarget) { stat in
                if let topic = appModel.topic(id: stat.id) {
                    LogSessionView(topic: topic)
                }
            }
        }
    }

    // MARK: Board

    private var board: some View {
        ScrollView {
            VStack(spacing: 14) {
                summaryHeader
                ForEach(appModel.stats) { stat in
                    NavigationLink {
                        if let topic = appModel.topic(id: stat.id) {
                            TopicDetailView(topic: topic)
                        }
                    } label: {
                        TopicBoardCard(stat: stat) { logTarget = stat }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
    }

    private var summaryHeader: some View {
        HStack(spacing: 12) {
            MetricTile(value: totalHoursLabel, label: "Total logged")
            MetricTile(value: "\(appModel.stats.count)", label: "Topics")
        }
        .padding(.top, 4)
    }

    // MARK: Empty state

    private var emptyState: some View {
        VStack(spacing: 18) {
            Image(systemName: "square.stack.3d.up")
                .font(.system(size: 52, weight: .regular))
                .foregroundStyle(Color.ddAccent)
            Text("Start your mastery board")
                .font(.title2.weight(.bold))
            Text("Add a topic you're working toward — iOS, Piano, Spanish — then log your focus sessions.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
            Button("Add your first topic") { Haptics.tap(); showAddTopic = true }
                .prominentButton()
                .accessibilityIdentifier("empty-add-topic")
        }
        .padding()
    }
}

/// One topic row on the mastery board.
struct TopicBoardCard: View {
    let stat: TopicStats
    var onLog: () -> Void

    private var tint: Color { TopicColor.at(stat.colorTag).color }
    private var hoursText: String {
        String(format: "%.1f", stat.totalHours).replacingOccurrences(of: ".0", with: "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Circle().fill(tint).frame(width: 10, height: 10)
                Text(stat.name).font(.headline)
                Spacer()
                Text("\(hoursText)h")
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundStyle(tint)
            }

            VStack(alignment: .leading, spacing: 6) {
                MasteryProgressBar(progress: stat.progressToNextMilestone, tint: tint)
                HStack {
                    Text("\(stat.lastMilestoneHours)h")
                        .font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    Text("Next: \(stat.nextMilestoneHours)h")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 14) {
                Label("\(stat.currentStreak)d", systemImage: "flame")
                    .font(.caption).foregroundStyle(.secondary)
                Label(String(format: "%.1f", stat.depthAverage), systemImage: "scope")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button {
                    Haptics.tap(); onLog()
                } label: {
                    Text(stat.sessionCount == 0 ? "Log first session" : "Resume \(stat.name)")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .foregroundStyle(tint)
            }
        }
        .ddCard()
    }
}
