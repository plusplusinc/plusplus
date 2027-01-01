import DesignSystem
import SwiftUI
import WorkoutStore

/// The exercise's dot and name. Where the clock comes down to the first line's row (the 42, 46,
/// and 49 mm), the name starts under the clock, full width. On a screen tall enough for a second
/// line (`WatchPage.nameLines(height:)`, the 46 and 49 mm), it takes one line where it fits at
/// full size and two where it does not, cut short only past two; elsewhere it keeps one line,
/// shrinking and then cut short, as it does where the clock sits above it (the 40 mm SE). Either
/// way the dot centers on the name's first line, the name takes its height whatever the page
/// offers, and the header's height holds through an exercise, its name being one.
struct ExerciseHeader: View {
    let name: String
    let dotColor: Color
    @Environment(\.watchClockRoom) private var clockRoom
    @Environment(\.watchNameLines) private var nameLines

    var body: some View {
        if nameLines > 1 {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                dot
                title.lineLimit(nameLines).fixedSize(horizontal: false, vertical: true)
            }
            .underClock()
        } else {
            HStack(spacing: 6) {
                dot
                title.lineLimit(1).minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .underClock()
        }
    }

    private var title: some View {
        Text(name)
            .ppWatchFont(.title)
            .foregroundStyle(Color.pp(.textPrimary))
    }

    /// A line of the title's height, holding the dot at its center, so the dot sits on the
    /// name's first line at any text size.
    private var dot: some View {
        Text(verbatim: " ")
            .ppWatchFont(.title)
            .hidden()
            .frame(width: 7)
            .overlay {
                Circle()
                    .fill(dotColor)
                    .frame(width: 7, height: 7)
            }
            .accessibilityHidden(true)
    }
}
