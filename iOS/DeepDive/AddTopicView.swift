import SwiftUI

/// Create a new topic. Color coding is a Pro feature; free users get the default blue.
struct AddTopicView: View {
    @EnvironmentObject var appModel: AppModel
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var colorTag = 0
    @State private var showPaywall = false

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Topic") {
                    TextField("e.g. iOS, Piano, Spanish", text: $name)
                        .accessibilityIdentifier("topic-name-field")
                }

                Section {
                    if store.isPro {
                        colorPicker
                    } else {
                        Button {
                            Haptics.tap(); showPaywall = true
                        } label: {
                            HStack {
                                Label("Color coding", systemImage: "paintpalette")
                                Spacer()
                                Image(systemName: "lock.fill")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Color")
                } footer: {
                    if !store.isPro {
                        Text("Color-code your topics with DeepDive Pro.")
                    }
                }
            }
            .navigationTitle("New topic")
            .navigationBarTitleDisplayMode(.inline)
            .tint(Color.ddAccent)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add") {
                        appModel.addTopic(name: trimmed, colorTag: colorTag)
                        Haptics.success()
                        dismiss()
                    }
                    .disabled(trimmed.isEmpty)
                    .accessibilityIdentifier("save-topic-button")
                }
            }
            .sheet(isPresented: $showPaywall) { PaywallView() }
        }
    }

    private var colorPicker: some View {
        HStack(spacing: 14) {
            ForEach(TopicColor.all) { tc in
                ColorSwatch(topicColor: tc, selected: tc.id == colorTag) {
                    Haptics.tap(); colorTag = tc.id
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }
}
