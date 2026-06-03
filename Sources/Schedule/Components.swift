import SwiftUI
import AppKit

enum Format {
    static func duration(minutes: Int) -> String {
        guard minutes > 0 else { return "—" }
        let h = minutes / 60
        let m = minutes % 60
        if h > 0 && m > 0 { return "\(h)h \(m)m" }
        if h > 0 { return "\(h)h" }
        return "\(m)m"
    }

    static let dayTime: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE d MMM, HH:mm"
        return f
    }()

    static let time: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    static let dayShort: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE d"
        return f
    }()
}

/// Slim progress bar with a label.
struct ProgressBar: View {
    var value: Double            // 0...1
    var tint: Color = .accentColor
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.2))
                Capsule()
                    .fill(tint)
                    .frame(width: max(0, min(1, value)) * geo.size.width)
            }
        }
        .frame(height: height)
    }
}

/// Circular progress indicator with a centered percentage.
struct ProgressRing: View {
    var value: Double          // 0...1
    var tint: Color = .accentColor
    var lineWidth: CGFloat = 5

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.secondary.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, value)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int((max(0, min(1, value))) * 100))")
                .font(.ox(12, .bold).monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }
}

/// Stepper that edits minutes in 15-minute increments with a readable label.
struct DurationStepper: View {
    @Binding var minutes: Int
    var step: Int = 15

    var body: some View {
        HStack(spacing: 8) {
            Button {
                minutes = max(0, minutes - step)
            } label: { Image(systemName: "minus") }
                .buttonStyle(.bordered)
                .disabled(minutes == 0)

            Text(Format.duration(minutes: minutes))
                .monospacedDigit()
                .frame(minWidth: 64)

            Button {
                minutes += step
            } label: { Image(systemName: "plus") }
                .buttonStyle(.bordered)
        }
    }
}

enum Palette {
    static let colors: [Color] = [
        Color(red: 0.95, green: 0.52, blue: 0.12),  // orange
        Color(red: 0.85, green: 0.33, blue: 0.10),  // burnt orange
        Color(red: 0.98, green: 0.66, blue: 0.20),  // amber
        Color(red: 0.80, green: 0.22, blue: 0.18),  // brick red
        Color(red: 0.96, green: 0.42, blue: 0.30),  // coral
        Color(red: 0.72, green: 0.45, blue: 0.16),  // bronze
        Color(red: 0.90, green: 0.60, blue: 0.10),  // gold
        Color(red: 0.88, green: 0.40, blue: 0.45),  // rose
        Color(red: 0.70, green: 0.35, blue: 0.12),  // terracotta
        Color(red: 0.99, green: 0.74, blue: 0.34),  // honey
    ]
    /// Stable color for a task id.
    static func color(for id: UUID) -> Color {
        let h = abs(id.uuidString.hashValue)
        return colors[h % colors.count]
    }
}

extension Color {
    /// Create from a "#RRGGBB" (or "RRGGBB") hex string.
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = Int(s, radix: 16) else { return nil }
        self = Color(red: Double((v >> 16) & 0xFF) / 255,
                     green: Double((v >> 8) & 0xFF) / 255,
                     blue: Double(v & 0xFF) / 255)
    }

    /// "#RRGGBB" representation in sRGB.
    var hexString: String? {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        let r = Int(round(c.redComponent * 255))
        let g = Int(round(c.greenComponent * 255))
        let b = Int(round(c.blueComponent * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

extension Date {
    /// Round down to the nearest `minutes`-minute boundary.
    func floored(toMinutes minutes: Int) -> Date {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: self)
        var c = comps
        c.minute = (comps.minute ?? 0) / minutes * minutes
        c.second = 0
        return cal.date(from: c) ?? self
    }

    func adding(minutes: Int) -> Date {
        Calendar.current.date(byAdding: .minute, value: minutes, to: self) ?? self
    }
}
