/// A value a sheet holds back from where it is stored while a `ValueRuler` moves, so each tick
/// redraws only the sheet, not every screen that reads the stored value. Changes made while the
/// ruler moves, its ticks and a − / + tapped meanwhile, are held; one made at rest is written at
/// once. What is held is written as the finger lifts and again as the ruler rests, after which
/// nothing is held. Kept in the sheet's `@State`.
public struct RulerHold<Value> {
    /// The stored value as the first held change found it, and the value as changed since.
    public struct Edit {
        public let from: Value
        public let to: Value
    }

    /// Whether a ruler is moving, under the finger or coasting.
    public private(set) var isMoving = false
    /// What is held, nil with nothing held.
    public private(set) var edit: Edit?

    public init() { }

    /// The value to show: as held, else as stored.
    public func shown(_ stored: Value) -> Value {
        edit?.to ?? stored
    }

    /// A change to the shown value: held while a ruler moves, and nil returned; at rest,
    /// returned to be written now.
    public mutating func change(_ value: Value, stored: Value) -> Value? {
        guard isMoving else { return value }
        edit = Edit(from: edit?.from ?? stored, to: value)
        return nil
    }

    /// The ruler's motion: the held edit to write as the finger lifts and as the ruler rests,
    /// nil while a finger drags it or with nothing held.
    public mutating func move(_ motion: RulerMotion) -> Edit? {
        isMoving = motion != .resting
        let written = motion == .dragging ? nil : edit
        if motion == .resting {
            edit = nil
        }
        return written
    }
}
