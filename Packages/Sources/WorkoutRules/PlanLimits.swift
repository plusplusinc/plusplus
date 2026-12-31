/// The values a stored plan can hold; a stored value outside them reads as the default. A
/// stepper stays within them too.
package enum PlanLimits {
    static let sets = 1 ... 99
    static let reps = 1 ... 999
    /// A timed set's time, in seconds: up to 99:59.
    static let seconds = 1 ... 5999
    /// In the weight's own unit, from none, ending on a value every step lands on: 5 lb, 2 kg,
    /// 2.5 kg.
    static let weight = 0.0 ... 1000.0
    /// A heart rate target's ends, in beats a minute.
    package static let heartRate = 30 ... 250
    /// The numbers a zone can have: Apple Health takes up to nine.
    package static let heartRateZones = 1 ... 9
    /// A rest, in seconds: none to 10 min.
    package static let rest = 0 ... 600
    /// A rest's step, a row's or a superset's.
    static let restStep = 15
}
