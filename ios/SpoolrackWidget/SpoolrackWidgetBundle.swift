import SwiftUI
import WidgetKit

@main
struct SpoolrackWidgetBundle: WidgetBundle {
    var body: some Widget {
        PrintStatusWidget()
        PrintLiveActivityWidget()
    }
}
