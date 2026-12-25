extension PhoneLink {
    /// The app came back from the background: asks the Watch for what it holds, as what it
    /// sent meanwhile may never have been applied. The Watch sends it again on its own timer
    /// too; this brings it at once. With no link, asks the queued way (`askAgain()`).
    public func comeForward() {
        askAgain()
        settleAwake()
        guard isConnected, running != nil else { return }
        isAnswered = false
        sayHello()
    }

    /// Reads the zones a ride's target may name where there are none, as on a launch by the Watch
    /// in the background. Not where there are: read with the phone locked, they would be lost
    /// mid-ride, and the app reads them each time it comes to the front.
    func readMissingHeartRateZones() {
        guard let health = session?.health, health.heartRateZones.isEmpty else { return }
        Task { await health.refreshHeartRateZones() }
    }
}
