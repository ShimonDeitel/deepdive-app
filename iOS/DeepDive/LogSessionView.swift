import SwiftUI

/// Log a focus session: pick a duration (stepper presets or a simple in-app timer), rate the
/// depth 1–10, optionally add a note. No device permissions — the timer is purely in-app.
struct LogSessionView: View {
    @EnvironmentObject var appModel: AppModel
    @Environment(\.dismiss) private var dismiss

    let topic: Topic

    @State private var minutes = 30
    @State private var depth = 7
    @State private var note = ""
    @State private var date = Date()

    // In-app timer
    @StateObject private var timer = SessionTimer()
    @State private var useTimer = false

    private let presets = [10, 15, 25, 30, 45, 60, 90, 120]

    var body: some View {
        NavigationStack {
            Form {
                durationSection
                Section { DepthSlider(depth: $depth) }
                Section("When") {
                    DatePicker("Date", selection: $date,
                               in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                }
                Section("Note (optional)") {
                    TextField("What did you work on?", text: $note, axis: .vertical)
                        .lineLimit(1...4)
                        .accessibilityIdentifier("session-note-field")
                }
            }
            .navigationTitle(topic.name)
            .navigationBarTitleDisplayMode(.inline)
            .tint(Color.ddAccent)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { timer.stop(); dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { save() }
                        .disabled(minutes <= 0)
                        .accessibilityIdentifier("save-session-button")
                }
            }
        }
    }

    // MARK: Duration

    private var durationSection: some View {
        Section {
            Picker("Mode", selection: $useTimer) {
                Text("Enter time").tag(false)
                Text("Live timer").tag(true)
            }
            .pickerStyle(.segmented)
            .onChange(of: useTimer) { _, on in if !on { timer.stop() } }

            if useTimer {
                timerControls
            } else {
                Stepper(value: $minutes, in: 1...600, step: 5) {
                    HStack {
                        Text("Duration")
                        Spacer()
                        Text(MasteryMath.hoursLabel(minutes: minutes))
                            .foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(presets, id: \.self) { p in
                            Button {
                                Haptics.tap(); minutes = p
                            } label: {
                                Text("\(p)m")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14).padding(.vertical, 7)
                                    .background(minutes == p ? Color.ddAccent : Color.ddCard2,
                                                in: Capsule())
                                    .foregroundStyle(minutes == p ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        } header: {
            Text("Duration")
        }
    }

    private var timerControls: some View {
        VStack(spacing: 14) {
            Text(timer.clock)
                .font(.system(size: 46, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color.ddAccent)
            HStack(spacing: 12) {
                Button(timer.isRunning ? "Pause" : (timer.elapsed > 0 ? "Resume" : "Start")) {
                    Haptics.tap()
                    timer.isRunning ? timer.pause() : timer.start()
                }
                .softButton()
                Button("Reset") { Haptics.tap(); timer.reset() }
                    .softButton()
                    .disabled(timer.elapsed == 0)
            }
            Text("Timer runs only while this screen is open.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .onChange(of: timer.elapsed) { _, secs in
            // Keep the saved duration in sync with the timer (rounded up to the next minute).
            if useTimer { minutes = max(1, Int(ceil(Double(secs) / 60.0))) }
        }
    }

    private func save() {
        let mins = useTimer ? max(1, Int(ceil(Double(timer.elapsed) / 60.0))) : minutes
        timer.stop()
        appModel.logSession(topic: topic, minutes: mins, depth: depth, date: date,
                            note: note.isEmpty ? nil : note)
        dismiss()
    }
}

/// A tiny in-app stopwatch (no notifications, no background work).
@MainActor
final class SessionTimer: ObservableObject {
    @Published private(set) var elapsed = 0      // seconds
    @Published private(set) var isRunning = false
    private var ticker: Timer?

    var clock: String {
        let m = elapsed / 60, s = elapsed % 60
        return String(format: "%02d:%02d", m, s)
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.elapsed += 1 }
        }
    }

    func pause() { isRunning = false; ticker?.invalidate(); ticker = nil }
    func reset() { pause(); elapsed = 0 }
    func stop() { pause() }

    deinit { ticker?.invalidate() }
}
