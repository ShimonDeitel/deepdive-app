import SwiftUI

/// Monthly report card (a Pro feature): a summary of this month's focus across all topics.
struct ReportCardView: View {
    @EnvironmentObject var appModel: AppModel
    @Environment(\.dismiss) private var dismiss

    private static let monthFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "MMMM yyyy"; return f
    }()

    private var report: MonthlyReport { appModel.monthlyReport() }

    var body: some View {
        NavigationStack {
            ZStack {
                DDBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        header
                        if report.isEmpty {
                            empty
                        } else {
                            metrics
                            if let name = report.topTopicName {
                                topTopicCard(name: name)
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle("Report card")
            .navigationBarTitleDisplayMode(.inline)
            .tint(Color.ddAccent)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(Color.ddAccent)
            Text(Self.monthFmt.string(from: .now)).font(.title3.weight(.bold))
        }
        .padding(.top, 8)
    }

    private var metrics: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                MetricTile(value: MasteryMath.hoursLabel(minutes: report.totalMinutes), label: "Focused")
                MetricTile(value: "\(report.sessionCount)", label: "Sessions")
            }
            HStack(spacing: 12) {
                MetricTile(value: "\(report.activeDays)", label: "Active days")
                MetricTile(value: String(format: "%.1f", report.depthAverage), label: "Avg depth")
            }
        }
    }

    private func topTopicCard(name: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Most time this month").font(.subheadline.weight(.semibold))
            HStack {
                Text(name).font(.headline)
                Spacer()
                Text(MasteryMath.hoursLabel(minutes: report.topTopicMinutes))
                    .font(.headline).foregroundStyle(Color.ddAccent).monospacedDigit()
            }
        }
        .ddCard()
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Text("No sessions yet this month")
                .font(.headline)
            Text("Log a focus session and your report card fills in.")
                .font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 40)
    }
}
