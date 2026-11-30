import Foundation
import Testing
@testable import TranscriptionCore

private let esc: UInt16 = 53
private let leftArrow: UInt16 = 123

@Suite struct HotkeyStateMachineTests {
    @Test func holdStartsAndFinishes() {
        var m = HotkeyStateMachine()
        #expect(m.flagsChanged(fn: true, shift: false, at: 0) == [.startHold])
        #expect(m.flagsChanged(fn: false, shift: false, at: 1) == [.finishHold])
        #expect(m.state == .idle)
    }

    @Test func quickTapCancels() {
        var m = HotkeyStateMachine()
        _ = m.flagsChanged(fn: true, shift: false, at: 0)
        #expect(m.flagsChanged(fn: false, shift: false, at: 0.1) == [.cancel])
        #expect(m.state == .idle)
    }

    @Test func unrelatedFlagChangesIgnored() {
        var m = HotkeyStateMachine()
        #expect(m.flagsChanged(fn: false, shift: true, at: 0) == [])
        _ = m.flagsChanged(fn: true, shift: false, at: 1)
        #expect(m.flagsChanged(fn: true, shift: false, at: 1.5) == [])
        #expect(m.state == .holding)
    }

    @Test func otherKeyDuringHoldCancelsWithoutConsuming() {
        var m = HotkeyStateMachine()
        _ = m.flagsChanged(fn: true, shift: false, at: 0)
        let r = m.keyDown(leftArrow, at: 0.5)
        #expect(r.actions == [.cancel])
        #expect(r.consume == false)
        #expect(m.flagsChanged(fn: false, shift: false, at: 1) == [])
        #expect(m.state == .idle)
    }

    @Test func escapeDuringHoldCancelsAndConsumes() {
        var m = HotkeyStateMachine()
        _ = m.flagsChanged(fn: true, shift: false, at: 0)
        let r = m.keyDown(esc, at: 1)
        #expect(r.actions == [.cancel])
        #expect(r.consume)
        #expect(m.flagsChanged(fn: false, shift: false, at: 2) == [])
    }

    @Test func fnWithShiftStartsToggle() {
        var m = HotkeyStateMachine()
        #expect(m.flagsChanged(fn: true, shift: true, at: 0) == [.startToggle])
        #expect(m.flagsChanged(fn: false, shift: true, at: 0.2) == [])
        #expect(m.flagsChanged(fn: false, shift: false, at: 0.3) == [])
        #expect(m.state == .toggling)
    }

    @Test func shiftAddedDuringHoldUpgradesToToggle() {
        var m = HotkeyStateMachine()
        _ = m.flagsChanged(fn: true, shift: false, at: 0)
        #expect(m.flagsChanged(fn: true, shift: true, at: 0.1) == [.convertToToggle])
        #expect(m.flagsChanged(fn: false, shift: true, at: 0.2) == [])
        #expect(m.state == .toggling)
    }

    @Test func fnAloneDuringToggleIgnored() {
        var m = HotkeyStateMachine()
        _ = m.flagsChanged(fn: true, shift: true, at: 0)
        _ = m.flagsChanged(fn: false, shift: false, at: 0.2)
        #expect(m.flagsChanged(fn: true, shift: false, at: 5) == [])
        #expect(m.flagsChanged(fn: false, shift: false, at: 6) == [])
        #expect(m.state == .toggling)
    }

    @Test func fnShiftAgainFinishesToggle() {
        var m = HotkeyStateMachine()
        _ = m.flagsChanged(fn: true, shift: true, at: 0)
        _ = m.flagsChanged(fn: false, shift: false, at: 0.2)
        #expect(m.flagsChanged(fn: true, shift: true, at: 10) == [.finishToggle])
        #expect(m.flagsChanged(fn: false, shift: false, at: 10.2) == [])
        #expect(m.state == .idle)
    }

    @Test func fnThenShiftFinishesToggle() {
        var m = HotkeyStateMachine()
        // Start Fn-first (hold upgraded to toggle), release both.
        _ = m.flagsChanged(fn: true, shift: false, at: 0)
        _ = m.flagsChanged(fn: true, shift: true, at: 0.1)
        _ = m.flagsChanged(fn: false, shift: true, at: 0.2)
        _ = m.flagsChanged(fn: false, shift: false, at: 0.3)
        // Stop Fn-first as well.
        #expect(m.flagsChanged(fn: true, shift: false, at: 5) == [])
        #expect(m.flagsChanged(fn: true, shift: true, at: 5.1) == [.finishToggle])
        #expect(m.state == .idle)
        // Releasing afterwards starts nothing.
        #expect(m.flagsChanged(fn: true, shift: false, at: 5.2) == [])
        #expect(m.flagsChanged(fn: false, shift: false, at: 5.3) == [])
        #expect(m.state == .idle)
    }

    @Test func shiftThenFnStartsAndFinishesToggle() {
        var m = HotkeyStateMachine()
        _ = m.flagsChanged(fn: false, shift: true, at: 0)
        #expect(m.flagsChanged(fn: true, shift: true, at: 0.1) == [.startToggle])
        _ = m.flagsChanged(fn: false, shift: false, at: 0.3)
        _ = m.flagsChanged(fn: false, shift: true, at: 5)
        #expect(m.flagsChanged(fn: true, shift: true, at: 5.1) == [.finishToggle])
    }

    @Test func escapeDuringToggleCancelsAndConsumes() {
        var m = HotkeyStateMachine()
        _ = m.flagsChanged(fn: true, shift: true, at: 0)
        _ = m.flagsChanged(fn: false, shift: false, at: 0.2)
        let r = m.keyDown(esc, at: 3)
        #expect(r.actions == [.cancel])
        #expect(r.consume)
        #expect(m.state == .idle)
    }

    @Test func typingDuringToggleIsPassedThrough() {
        var m = HotkeyStateMachine()
        _ = m.flagsChanged(fn: true, shift: true, at: 0)
        _ = m.flagsChanged(fn: false, shift: false, at: 0.2)
        let r = m.keyDown(0, at: 3)
        #expect(r.actions == [])
        #expect(r.consume == false)
        #expect(m.state == .toggling)
    }

    @Test func escapeWhenIdlePassesThrough() {
        var m = HotkeyStateMachine()
        let r = m.keyDown(esc, at: 0)
        #expect(r.actions == [])
        #expect(r.consume == false)
    }

    @Test func sessionEndedExternallyResetsToIdle() {
        var m = HotkeyStateMachine()
        _ = m.flagsChanged(fn: true, shift: true, at: 0)
        m.reset()
        #expect(m.state == .idle)
        #expect(m.flagsChanged(fn: true, shift: false, at: 1) == [])  // fn already counted as down
    }
}
