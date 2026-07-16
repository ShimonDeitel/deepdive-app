import SwiftUI

/// A flat progress bar toward the next mastery milestone.
struct MasteryProgressBar: View {
    var progress: Double          // 0…1
    var tint: Color = .ddAccent
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.ddField)
                Capsule().fill(tint)
                    .frame(width: max(0, min(1, progress)) * geo.size.width)
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel("Progress to next milestone")
        .accessibilityValue("\(Int((progress * 100).rounded())) percent")
    }
}

/// A small labelled metric tile.
struct MetricTile: View {
    let value: String
    let label: String
    var tint: Color = .ddAccent
    var body: some View {
        VStack(spacing: 4) {
            Text(value).font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(Color.ddCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// 1–10 depth picker rendered as ten ticks with a slider feel, plus a numeric readout.
struct DepthSlider: View {
    @Binding var depth: Int

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Focus depth").font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(depth) / 10")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.ddAccent)
                    .monospacedDigit()
            }
            HStack(spacing: 6) {
                ForEach(1...10, id: \.self) { i in
                    Capsule()
                        .fill(i <= depth ? Color.ddAccent : Color.ddField)
                        .frame(height: 26)
                        .onTapGesture { Haptics.tap(); depth = i }
                        .accessibilityLabel("Depth \(i)")
                }
            }
            Text(DepthSlider.label(for: depth))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    static func label(for depth: Int) -> String {
        switch depth {
        case 1...3: return "Distracted / shallow"
        case 4...6: return "Engaged"
        case 7...8: return "Deep focus"
        default:    return "Total immersion"
        }
    }
}

/// A small sparkline of recent session depths (1–10), newest on the right.
struct DepthTrend: View {
    var depths: [Int]            // chronological order (oldest -> newest)
    var tint: Color = .ddAccent

    var body: some View {
        GeometryReader { geo in
            let pts = points(in: geo.size)
            ZStack {
                if pts.count >= 2 {
                    Path { p in
                        p.move(to: pts[0])
                        for pt in pts.dropFirst() { p.addLine(to: pt) }
                    }
                    .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
                ForEach(Array(pts.enumerated()), id: \.offset) { _, pt in
                    Circle().fill(tint).frame(width: 4, height: 4).position(pt)
                }
            }
        }
    }

    private func points(in size: CGSize) -> [CGPoint] {
        guard !depths.isEmpty else { return [] }
        let maxX = max(1, depths.count - 1)
        return depths.enumerated().map { idx, d in
            let x = depths.count == 1 ? size.width / 2 : size.width * CGFloat(idx) / CGFloat(maxX)
            let y = size.height * (1 - (CGFloat(d - 1) / 9))   // depth 1..10 -> bottom..top
            return CGPoint(x: x, y: y)
        }
    }
}

/// A round color swatch (used in the Pro color picker).
struct ColorSwatch: View {
    let topicColor: TopicColor
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Circle()
                .fill(topicColor.color)
                .frame(width: 30, height: 30)
                .overlay(
                    Circle().strokeBorder(.primary.opacity(selected ? 0.9 : 0), lineWidth: 2)
                )
                .overlay(
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .opacity(selected ? 1 : 0)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(topicColor.name)
    }
}
