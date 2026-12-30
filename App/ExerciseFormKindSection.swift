import DesignSystem
import SwiftUI
import WorkoutStore

/// Customize's section for what kind of exercise it is and how its sets go: Kind (Strength,
/// Mobility, or Conditioning) and Measure, each a menu reading its value in secondary text, then
/// Per side. Each saves as it changes, through the bindings `ExerciseForm` hands it.
struct ExerciseFormKindSection: View {
    @Binding var kind: ExerciseKind
    /// What Measure offers (`ExerciseList.measures(for:)`).
    let measures: [Measure]
    @Binding var measure: Measure
    @Binding var isPerSide: Bool

    var body: some View {
        Section {
            Picker("Kind", selection: $kind) {
                ForEach(ExerciseKind.alphabetical, id: \.self) { kind in
                    Text(kind.name).tag(kind)
                }
            }
            .pickerStyle(.menu)
            .tint(Color.pp(.textSecondary))
            Picker("Measure", selection: $measure) {
                ForEach(measures, id: \.self) { measure in
                    Text(measure.name).tag(measure)
                }
            }
            .pickerStyle(.menu)
            .tint(Color.pp(.textSecondary))
            Toggle("Per side", isOn: $isPerSide)
        }
        .listRowBackground(Color.pp(.surface))
    }
}

#Preview {
    @Previewable @State var kind = ExerciseKind.mobility
    @Previewable @State var measure = Measure.time
    @Previewable @State var isPerSide = true
    Form {
        ExerciseFormKindSection(
            kind: $kind,
            measures: Measure.allCases,
            measure: $measure,
            isPerSide: $isPerSide,
        )
    }
    .scrollContentBackground(.hidden)
    .background(Color.pp(.background))
}
