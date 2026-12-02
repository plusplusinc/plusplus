nonisolated extension Comparable {
    /// Held to `range`: its lower bound if below, its upper if above.
    public func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
