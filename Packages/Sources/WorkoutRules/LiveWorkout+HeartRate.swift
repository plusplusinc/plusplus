import Foundation

// A workout's readings as they come.

extension [HeartRate] {
    /// Keeps `reading` in its place by when it was read; one already kept is dropped.
    public mutating func keep(_ reading: HeartRate) {
        let place = lastIndex { $0.at <= reading.at }.map { $0 + 1 } ?? 0
        guard place == 0 || self[place - 1].at != reading.at else { return }
        insert(reading, at: place)
    }

    /// Keeps those of `others`, read somewhere else, that fall where this has none near
    /// (`HeartRate.gapFilled`): what it missed, and never a second source between its own.
    public mutating func fillGaps(from others: [HeartRate]) {
        let own = self
        for reading in others {
            let next = own.firstIndex { $0.at > reading.at } ?? own.endIndex
            let near = own[Swift.max(next - 1, 0) ..< Swift.min(next + 1, own.endIndex)]
            if near.allSatisfy({
                abs($0.at.timeIntervalSince(reading.at)) > HeartRate.gapFilled
            }) {
                keep(reading)
            }
        }
    }
}
