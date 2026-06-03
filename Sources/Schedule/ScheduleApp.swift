import SwiftUI

@main
struct ScheduleApp: App {
    @State private var store = AppStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup("Schedule") {
            RootView()
                .environment(store)
                .tint(Theme.accent)
                .font(.custom("Oxygen", size: 16))
                .frame(minWidth: 900, minHeight: 600)
                .task {
                    NotificationManager.requestAuthorization()
                    NotificationManager.reschedule(from: store)
                }
        }
        .windowStyle(.titleBar)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { NotificationManager.reschedule(from: store) }
        }
    }
}
