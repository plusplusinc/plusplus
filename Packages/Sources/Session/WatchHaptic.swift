/// What the Watch plays on the wrist, named by what happened; the Watch app picks each feel.
public enum WatchHaptic: Equatable, Sendable {
    case setLogged
    case restEnded
    case startInEnded
    case setRanOut
    case finished
}
