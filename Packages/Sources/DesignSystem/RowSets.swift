import SwiftUI

/// An exercise's sets outside its own row, as the row draws them while it is the current one: the
/// labeled line (`SetLine`), no set green; at the accessibility sizes the bars over the logged
/// sets, one to a line (`LoggedSets`). `open` takes the place in `marks` of a set tapped, one that
/// opens.
public struct RowSets: View {
    let progress: SetProgress
    let marks: [SetMark]
    let open: (Int) -> Void

    /// What `SetOpener` is equal by: this view's own, for as long as it is there.
    @State private var id = UUID()
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(progress: SetProgress, marks: [SetMark], open: @escaping (Int) -> Void) {
        self.progress = progress
        self.marks = marks
        self.open = open
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            if dynamicTypeSize.isAccessibilitySize {
                SetSegments(progress: progress, isOnSet: false)
                LoggedSets(marks: marks.map(Self.listed))
            } else {
                SetLine(progress: progress, marks: marks, isOnSet: false)
            }
        }
        .setTargets()
        .environment(\.openSet, SetOpener(row: id) { target in
            if case let .set(index) = target {
                open(index)
            }
        })
        .accessibilityElement(children: .contain)
        .accessibilityLabel(progress.spoken)
    }

    /// A set left with one side logged takes a line in the list too, since it opens.
    private static func listed(_ mark: SetMark) -> SetMark {
        var mark = mark
        if mark.opens {
            mark.state = .logged
        }
        return mark
    }
}
