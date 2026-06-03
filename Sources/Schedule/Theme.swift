import SwiftUI

enum Theme {
    /// App accent — a warm orange.
    static let accent = Color(red: 0.95, green: 0.52, blue: 0.12)
    static let accentSoft = accent.opacity(0.14)

    static let cardCorner: CGFloat = 9

    /// Subtle window-wide background gradient.
    static var canvas: LinearGradient {
        LinearGradient(
            colors: [Color(NSColor.windowBackgroundColor),
                     Color(NSColor.windowBackgroundColor).opacity(0.6)],
            startPoint: .top, endPoint: .bottom)
    }

    static var headerGradient: LinearGradient {
        LinearGradient(colors: [accent.opacity(0.16), accent.opacity(0.02)],
                       startPoint: .leading, endPoint: .trailing)
    }
}

extension Font {
    /// Oxygen at an explicit point size + weight. Base body size is 21.
    static func ox(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom("Oxygen", fixedSize: size).weight(weight)
    }
}

extension AppStore {
    /// Resolved color for a task: the nearest assigned color up the parent chain,
    /// faded by how many levels down it is (subtask more transparent, sub-subtask
    /// more so). Falls back to the default accent (faded by depth) when none is set.
    func displayColor(for task: TaskItem) -> Color {
        let fades: [Double] = [1.0, 0.6, 0.4, 0.3]
        var steps = 0
        var current: TaskItem? = task
        while let t = current {
            if let hex = t.colorHex, let c = Color(hex: hex) {
                return c.opacity(fades[min(steps, fades.count - 1)])
            }
            steps += 1
            current = t.parentID.flatMap { self.task($0) }
        }
        let d = depth(of: task)
        return Theme.accent.opacity(fades[min(d, fades.count - 1)])
    }
}
