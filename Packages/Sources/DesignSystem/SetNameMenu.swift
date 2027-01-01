import SwiftUI

/// A set's name on its line (`StepLine`), brighter while the set is picked.
struct SetName: View {
    let name: String
    let isPicked: Bool

    var body: some View {
        Text(AttributedString.monoNumbers(name, font: .ppRowTitleNumber))
            .font(.ppRowTitle)
            .foregroundStyle(.pp(isPicked ? .textPrimary : .textSecondary))
            .lineLimit(1)
            .minimumScaleFactor(SetSteps.shrink)
    }
}

/// The name of a set done a side at a time, which opens the system's menu of one number for both
/// sides or one for each, two small arrows after it, faint until the set is picked. Opening it
/// picks the set. The whole of the name's column is the button, beside both lines where there are
/// two.
struct SetNameMenu: View {
    let name: String
    let isPicked: Bool
    let isSplit: Bool
    let onOpen: () -> Void
    let onSplit: (Bool) -> Void

    /// The arrows of a set not picked.
    private static let faint = 0.6

    static func title(isSplit: Bool) -> LocalizedStringKey {
        isSplit ? "Left and right" : "One number"
    }

    var body: some View {
        #if os(watchOS)
        SetName(name: name, isPicked: isPicked)
        #else
        Menu {
            Picker(name, selection: Binding { isSplit } set: { onSplit($0) }) {
                ForEach([false, true], id: \.self) { isSplit in
                    Text(Self.title(isSplit: isSplit)).tag(isSplit)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: Spacing.xs) {
                SetName(name: name, isPicked: isPicked)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.ppRowTitle)
                    .imageScale(.small)
                    .foregroundStyle(.pp(.textSecondary))
                    .opacity(isPicked ? 1 : Self.faint)
                    .accessibilityHidden(true)
            }
            .frame(
                maxWidth: .infinity,
                minHeight: Touch.minimum,
                maxHeight: .infinity,
                alignment: .leading,
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        #if canImport(UIKit)
        .gesture(MenuTap(action: onOpen))
        #endif
        #endif
    }
}

#if canImport(UIKit) && !os(watchOS)
/// A tap on a menu, beside the one that opens it. The menu takes the touch from SwiftUI's own
/// gestures, and its contents can't tell: they stay once it closes, and appear while it is closed.
private struct MenuTap: UIGestureRecognizerRepresentable {
    let action: () -> Void

    func makeCoordinator(converter _: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UITapGestureRecognizer {
        let tap = UITapGestureRecognizer()
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        return tap
    }

    func handleUIGestureRecognizerAction(_: UITapGestureRecognizer, context _: Context) {
        action()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(
            _: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith _: UIGestureRecognizer,
        ) -> Bool {
            true
        }
    }
}
#endif
