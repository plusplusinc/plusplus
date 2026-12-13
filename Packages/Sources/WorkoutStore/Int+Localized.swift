import Foundation

extension Int {
    /// The number written for `locale`: its digits and grouping.
    public func localized(_ locale: Locale) -> String {
        formatted(.number.locale(locale))
    }
}
