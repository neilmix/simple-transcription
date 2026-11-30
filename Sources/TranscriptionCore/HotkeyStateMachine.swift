import Foundation

/// Pure state machine for the Fn/Globe hotkey.
///
/// - Hold Fn: transcribe while held (`startHold` … `finishHold`). Releases shorter than
///   `minimumHold` are treated as accidental taps and cancelled.
/// - Fn + Shift (either key order): toggle mode on. Fn + Shift again (either order): off.
/// - Escape during any session: cancel, and the Escape keystroke is swallowed.
/// - Any other key while holding Fn (e.g. Fn+Arrow = Home): cancel, key passes through.
public struct HotkeyStateMachine: Sendable {
    public enum State: Sendable, Equatable {
        case idle
        case holding
        case toggling
        /// A hold was cancelled; ignore everything until Fn is released.
        case suppressed
    }

    public enum Action: Sendable, Equatable {
        case startHold
        case finishHold
        case startToggle
        case convertToToggle
        case finishToggle
        case cancel
    }

    public static let escapeKeyCode: UInt16 = 53

    public private(set) var state: State = .idle
    public var minimumHold: TimeInterval = 0.25
    private var fnDown = false
    private var comboDown = false
    private var holdStart: TimeInterval = 0

    public init() {}

    /// Feed every modifier change. Times are seconds on any monotonic clock.
    public mutating func flagsChanged(fn: Bool, shift: Bool, at time: TimeInterval) -> [Action] {
        let pressed = fn && !fnDown
        let released = !fn && fnDown
        // Fn+Shift just became fully held, in either key order.
        let comboPressed = fn && shift && !comboDown
        fnDown = fn
        comboDown = fn && shift

        switch state {
        case .idle:
            guard pressed else { return [] }
            if shift {
                state = .toggling
                return [.startToggle]
            }
            state = .holding
            holdStart = time
            return [.startHold]

        case .holding:
            if released {
                state = .idle
                return time - holdStart < minimumHold ? [.cancel] : [.finishHold]
            }
            if fn && shift {
                state = .toggling
                return [.convertToToggle]
            }
            return []

        case .toggling:
            guard comboPressed else { return [] }
            state = .idle
            return [.finishToggle]

        case .suppressed:
            if !fn { state = .idle }
            return []
        }
    }

    public mutating func keyDown(_ keyCode: UInt16, at time: TimeInterval) -> (actions: [Action], consume: Bool) {
        let isEscape = keyCode == Self.escapeKeyCode
        switch state {
        case .holding:
            state = fnDown ? .suppressed : .idle
            return ([.cancel], isEscape)
        case .toggling where isEscape:
            state = fnDown ? .suppressed : .idle
            return ([.cancel], true)
        default:
            return ([], false)
        }
    }

    /// Call when a session ends for reasons outside the hotkey (e.g. an error).
    public mutating func reset() {
        state = .idle
    }
}
