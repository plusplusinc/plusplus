/// How a number done stands against its plan, by the color it takes: done's purple for the same,
/// green for more, yellow for less.
public enum PlanStanding: Hashable, Sendable {
    case same
    case more
    case less

    var color: ColorToken {
        switch self {
        case .same: .done
        case .more: .accentThin
        case .less: .less
        }
    }

    /// Which way it went, for eyes that don't tell the colors apart.
    var arrow: String {
        switch self {
        case .same: ""
        case .more: "↑"
        case .less: "↓"
        }
    }
}
