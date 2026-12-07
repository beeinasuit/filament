import SwiftUI

@main
struct SpoolrackApp: App {
    @State private var store = Store()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RackView()
                .environment(store)
        }
        .onChange(of: scenePhase) { _, phase in
            // Pick up changes made elsewhere (a printer deducting filament in Spoolman, another device).
            if phase == .active { store.scheduleSpoolmanSync() }
        }
    }
}
