import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var appModel: AppModel
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    @AppStorage("deepdive.theme") private var themeRaw = AppTheme.system.rawValue

    @State private var showPaywall = false
    @State private var showReport = false
    @State private var restoreMessage: String?

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        return "DeepDive \(v)"
    }

    var body: some View {
        NavigationStack {
            Form {
                proSection
                proFeaturesSection
                appearanceSection
                if !appModel.archivedStats.isEmpty { archivedSection }
                aboutSection
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .tint(Color.ddAccent)
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .sheet(isPresented: $showReport) { ReportCardView() }
        }
    }

    @ViewBuilder
    private var proSection: some View {
        Section {
            if store.isPro {
                HStack {
                    Label("DeepDive Pro", systemImage: "sparkles")
                    Spacer()
                    Text("Unlocked").foregroundStyle(.secondary)
                }
            } else {
                Button {
                    Haptics.tap(); showPaywall = true
                } label: {
                    HStack {
                        Label("Unlock DeepDive Pro", systemImage: "sparkles")
                        Spacer()
                        Text(store.displayPrice).foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("settings-unlock")
                Button("Restore Purchase") {
                    Task {
                        await store.restore()
                        restoreMessage = store.isPro ? "Restored." : "No previous purchase found."
                    }
                }
                if let restoreMessage {
                    Text(restoreMessage).font(.footnote).foregroundStyle(.secondary)
                }
            }
        } footer: {
            if !store.isPro {
                Text("One-time purchase. Custom milestones, color coding, a monthly report card and topic archiving.")
            }
        }
    }

    private var proFeaturesSection: some View {
        Section("Pro") {
            Button {
                Haptics.tap()
                if store.isPro { showReport = true } else { showPaywall = true }
            } label: {
                HStack {
                    Label("Monthly report card", systemImage: "doc.text.magnifyingglass")
                    Spacer()
                    if !store.isPro {
                        Image(systemName: "lock.fill").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var appearanceSection: some View {
        Section("Appearance") {
            Picker("Theme", selection: $themeRaw) {
                ForEach(AppTheme.allCases) { Text($0.label).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
        }
    }

    private var archivedSection: some View {
        Section("Archived topics") {
            ForEach(appModel.archivedStats) { stat in
                HStack {
                    Text(stat.name)
                    Spacer()
                    Text(MasteryMath.hoursLabel(minutes: stat.totalMinutes))
                        .foregroundStyle(.secondary)
                    Button {
                        if let topic = appModel.topic(id: stat.id) {
                            appModel.setArchived(topic, false)
                        }
                    } label: {
                        Image(systemName: "tray.and.arrow.up")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Unarchive \(stat.name)")
                }
            }
        }
    }

    private var aboutSection: some View {
        Section {
            Link("Privacy Policy", destination: URL(string: "https://shimondeitel.github.io/deepdive-site/privacy.html")!)
        } footer: {
            Text(version).frame(maxWidth: .infinity, alignment: .center).padding(.top, 4)
        }
    }
}
