import SwiftUI

private let previewRows = [
    PreviewRow(title: "Goblet squat", detail: "Kettlebell"),
    PreviewRow(title: "Push-up", detail: nil),
    PreviewRow(title: "Farmer\u{2019}s carry", detail: "Dumbbells"),
    PreviewRow(title: "Plank", detail: "60 s"),
]

private func previewRail(drag: RailDragState<UUID>? = nil, cardOffset: CGFloat = 0) -> some View {
    Rail(previewRows, drag: drag, cardOffset: cardOffset) { exercise in
        RowLabel(title: exercise.title, detail: exercise.detail).railRow()
    } end: {
        FloatingButtonRoom()
    }
    .padding()
    .background(Color.pp(.background))
}

#Preview {
    previewRail()
}

#Preview("Lifted at its place") {
    let lifted = previewRows[1]
    previewRail(drag: RailDragState(
        lifted: lifted.id,
        origin: .before(previewRows[2].id),
        slot: .before(previewRows[2].id),
        grab: 20,
    ), cardOffset: 8)
}

#Preview("Gap two rows down") {
    let lifted = previewRows[1]
    previewRail(drag: RailDragState(
        lifted: lifted.id,
        origin: .before(previewRows[2].id),
        slot: .end,
        grab: 20,
    ), cardOffset: -110)
}

#Preview("A superset going from one round to two") {
    @Previewable @State var repeats = false
    let pair = previewRows.prefix(2).map(\.id)
    Rail(previewRows, links: [pair[0]], doneOnce: repeats ? [] : Set(pair)) { exercise in
        RowLabel(title: exercise.title, detail: exercise.detail).railRow()
    } end: {
        Button(repeats ? "One round" : "Two rounds") {
            repeats.toggle()
        }
    }
    .padding()
    .background(Color.pp(.background))
}

private struct PreviewRow: Identifiable {
    let id = UUID()
    let title: String
    let detail: String?
}
