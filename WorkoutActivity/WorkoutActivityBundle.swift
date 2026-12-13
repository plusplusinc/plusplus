import SwiftUI
import WidgetKit

/// The extension holds the workout's Live Activity alone: no Home or Lock Screen widget.
@main
struct WorkoutActivityBundle: WidgetBundle {
    var body: some Widget {
        WorkoutActivityWidget()
    }
}
