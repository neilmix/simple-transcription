import AppKit
import ApplicationServices
import TranscriptionCore

enum TextInserter {
    /// Inspects the frontmost app's focused UI element via the Accessibility API.
    static func focusState() -> FocusState {
        guard let app = NSWorkspace.shared.frontmostApplication else { return .none }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        // Electron/Chromium apps only expose their AX tree once asked to.
        AXUIElementSetAttributeValue(appElement, "AXManualAccessibility" as CFString, kCFBooleanTrue)

        var focused: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(appElement, kAXFocusedUIElementAttribute as CFString, &focused)
        if err == .noValue { return .none }
        guard err == .success, let focused else { return .unknown }
        let element = focused as! AXUIElement

        var roleRef: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleRef)
        var editableAncestor: CFTypeRef?
        let hasEditableAncestor = AXUIElementCopyAttributeValue(
            element, "AXEditableAncestor" as CFString, &editableAncestor) == .success
        var rangeSettable: DarwinBoolean = false
        AXUIElementIsAttributeSettable(element, kAXSelectedTextRangeAttribute as CFString, &rangeSettable)

        return FocusClassifier.classify(
            hasFocusedElement: true,
            role: roleRef as? String,
            isEditable: hasEditableAncestor || rangeSettable.boolValue)
    }

    static func copy(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    /// Pastes `text` into the focused app with a synthetic Cmd+V.
    static func paste(_ text: String, restoreClipboard: Bool) {
        let pb = NSPasteboard.general
        let saved = restoreClipboard ? snapshot(pb) : nil

        pb.clearContents()
        pb.setString(text, forType: .string)
        if restoreClipboard {
            // Hint to clipboard managers that this entry is temporary.
            pb.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        }
        let ourChange = pb.changeCount

        let src = CGEventSource(stateID: .privateState)
        let vKey: CGKeyCode = 9  // ANSI "v"
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: down)
            e?.flags = .maskCommand
            e?.post(tap: .cghidEventTap)
        }

        guard let saved else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            // Don't clobber anything the user copied in the meantime.
            guard pb.changeCount == ourChange else { return }
            pb.clearContents()
            if !saved.isEmpty { pb.writeObjects(saved) }
        }
    }

    private static func snapshot(_ pb: NSPasteboard) -> [NSPasteboardItem] {
        (pb.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }
}
