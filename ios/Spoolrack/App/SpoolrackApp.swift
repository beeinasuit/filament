import SwiftUI
import UserNotifications

@main
struct SpoolrackApp: App {
    @State private var store = Store()
    @Environment(\.scenePhase) private var scenePhase

    init() { UNUserNotificationCenter.current().delegate = NotificationDelegate.shared }

    var body: some Scene {
        WindowGroup {
            RackView()
                .environment(store)
                .onAppear {
                    #if DEBUG
                    // Launch arguments for screenshots in the simulator; not compiled into release builds.
                    let args = ProcessInfo.processInfo.arguments
                    if args.contains("-demoRack"), store.shelf.isEmpty { store.addSampleRack() }
                    if args.contains("-demoPrint"), store.activePrint == nil { store.startPrint(name: "Benchy", estimatedSeconds: 3600) }
                    #endif
                }
        }
        .onChange(of: scenePhase) { _, phase in
            // Pick up changes made elsewhere (a printer deducting filament in Spoolman, another device).
            if phase == .active {
                store.scheduleSpoolmanSync()
                store.updateWidgets()
                PrintLiveActivity.sync(store.activePrint)
            }
        }
    }
}
