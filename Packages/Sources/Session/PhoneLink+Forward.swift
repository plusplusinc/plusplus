extension PhoneLink {
    /// The app came back from the background: asks the Watch for what it holds, as what it
    /// sent meanwhile may never have been applied. The Watch sends it again on its own timer
    /// too; this brings it at once. With no link, asks the queued way (`askAgain()`).
    public func comeForward() {
        askAgain()
        guard isConnected, running != nil else { return }
        isAnswered = false
        sayHello()
        refreshHeartRateZones()
    }

    /// Reads the zones a ride's target may name, and sends the plan again where they changed: the
    /// Watch has only the beats a minute they came to.
    func refreshHeartRateZones() {
        Task { [weak self, health = session?.health] in
            guard await health?.refreshHeartRateZones() == true else { return }
            self?.sendPlanAgain()
        }
    }
}
