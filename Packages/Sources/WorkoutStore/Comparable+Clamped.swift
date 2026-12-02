extension Comparable {
    /// Held to `range`: its lower bound if below, its upper if above. DesignSystem has its own,
    /// public; this one stays internal so the app, which imports both, sees one.
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
