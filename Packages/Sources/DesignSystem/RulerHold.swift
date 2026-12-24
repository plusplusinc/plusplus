/// A value a sheet holds back from where it is stored while a `ValueRuler` moves, so each tick
/// redraws only the sheet, not every screen that reads the stored value. Changes made while the
/// ruler moves, its ticks and a − / + tapped meanwhile, are held; one made at rest is written at
/// once. What is held is written as the finger lifts and again as the ruler rests, after which
/// nothing is held. Kept in the sheet's `@State`.
///
/// A value written goes to the view behind the sheet, and the sheet draws once more with the old
/// one before it comes back. Handed that, a ruler took it for a − / + tapped mid-flick, and
/// stopped. So a sheet says what it `wrote(_:over:)`, reads the stored value through
/// `current(_:)`, and calls `landed()` once it changes.
public struct RulerHold<Value: Equatable> {
    /// The stored value as the held changes found it, as the lift left it once it has lifted, and
    /// the value as changed since.
    public struct Edit {
        public let from: Value
        public let to: Value
    }

    /// Whether a ruler is moving, under the finger or coasting.
    public private(set) var isMoving = false
    /// What is held, nil with nothing held.
    public private(set) var edit: Edit?
    /// A value written that the sheet has not been handed back yet, and the one it replaces.
    private var landing: Edit?

    public init() { }

    /// The value to show: as held, else as stored.
    public func shown(_ stored: @autoclosure () -> Value) -> Value {
        edit?.to ?? current(stored())
    }

    /// The stored value, or the one on its way to replace it.
    public func current(_ stored: Value) -> Value {
        guard let landing, stored == landing.from else { return stored }
        return landing.to
    }

    /// A held value was written over `old`.
    public mutating func wrote(_ value: Value, over old: Value) {
        landing = value == old ? nil : Edit(from: old, to: value)
    }

    /// The stored value has changed: what was written is there, or something newer.
    public mutating func landed() {
        landing = nil
    }

    /// A change to the shown value: held while a ruler moves, and nil returned; at rest,
    /// returned to be written now.
    public mutating func change(_ value: Value, stored: @autoclosure () -> Value) -> Value? {
        guard isMoving else {
            landing = nil
            return value
        }
        edit = Edit(from: edit?.from ?? stored(), to: value)
        return nil
    }

    /// The ruler's motion: the held edit to write as the finger lifts and as the ruler rests,
    /// nil while a finger drags it or with nothing held. Once the lift's edit is written, it is
    /// where the next one starts from, so a value brought back to where the drag began still
    /// counts as a change.
    public mutating func move(_ motion: RulerMotion) -> Edit? {
        isMoving = motion != .resting
        let written = edit
        switch motion {
        case .dragging: return nil
        case .coasting: edit = edit.map { Edit(from: $0.to, to: $0.to) }
        case .resting: edit = nil
        }
        return written
    }

    /// Lets go of what is held while the ruler goes on moving, to be written now: a change made
    /// beside the ruler mid-flick lands on it.
    public mutating func take() -> Edit? {
        defer { edit = nil }
        return edit
    }
}
