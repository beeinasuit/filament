import SwiftUI

@main
struct SpoolrackApp: App {
    @State private var store = Store()

    var body: some Scene {
        WindowGroup {
            RackView()
                .environment(store)
        }
    }
}
