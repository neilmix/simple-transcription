import AppKit
import CoreGraphics
import TranscriptionCore

/// Global Fn/Globe hotkey via a CGEventTap. Requires the Accessibility permission.
/// Runs on the main run loop; actions are delivered on the main thread.
final class HotkeyMonitor {
    var onAction: ((HotkeyStateMachine.Action) -> Void)?
    private var machine = HotkeyStateMachine()
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    var isRunning: Bool { tap != nil }

    /// Returns false if the tap couldn't be created (Accessibility not granted).
    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }
        let mask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: { _, type, event, refcon in
                let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(refcon!).takeUnretainedValue()
                return monitor.handle(type: type, event: event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    /// The owner ended the session itself (error, etc.).
    func reset() { machine.reset() }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let now = ProcessInfo.processInfo.systemUptime
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        case .flagsChanged:
            let flags = event.flags
            dispatch(machine.flagsChanged(
                fn: flags.contains(.maskSecondaryFn), shift: flags.contains(.maskShift), at: now))
        case .keyDown:
            let code = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            let (actions, consume) = machine.keyDown(code, at: now)
            dispatch(actions)
            if consume { return nil }
        default:
            break
        }
        return Unmanaged.passUnretained(event)
    }

    private func dispatch(_ actions: [HotkeyStateMachine.Action]) {
        for a in actions {
            DispatchQueue.main.async { [weak self] in self?.onAction?(a) }
        }
    }
}
