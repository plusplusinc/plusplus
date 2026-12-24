import SwiftUI

/// What the heart rate button's card says in place of the chart when there is no heart rate to
/// draw: a title, a line on what to do, and a key where the app can do it, beside that line, and
/// under it at the accessibility text sizes.
public struct HeartRateNotice: View {
    private let title: String
    private let detail: String
    private let key: String?
    private let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        _ title: String,
        detail: String,
        key: String? = nil,
        action: @escaping () -> Void = { },
    ) {
        self.title = title
        self.detail = detail
        self.key = key
        self.action = action
    }

    public var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.md))
            : AnyLayout(HStackLayout(spacing: Spacing.md))
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .font(.ppPrimaryKey)
                .foregroundStyle(.pp(.textPrimary))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            layout {
                Text(detail)
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let key {
                    Button(key, action: action)
                        .buttonStyle(.pill)
                        .fixedSize()
                }
            }
        }
    }
}

#Preview {
    HeartRateNotice(
        "Your Watch isn't in this workout",
        detail: "Put it on, unlock it, and open PlusPlus there.",
        key: "Try again",
    )
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
