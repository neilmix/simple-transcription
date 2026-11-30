import AppKit
import AVFoundation
import ServiceManagement
import TranscriptionCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let speech = SpeechEngine()
    private let hotkeys = HotkeyMonitor()
    private let mic = MicrophoneCapture()
    private let live = LiveOverlay()
    private let indicator = ToggleIndicator()
    private let toast = Toast()
    private let store = TranscriptStore(root: TranscriptStore.defaultRoot)
    private lazy var searchWindow = SearchWindowController(store: store)

    private var statusItem: NSStatusItem!
    private var modelStatus = "Speech model: preparing…"

    // Current session. Hotkey actions are serialized through `queue` so a release that
    // arrives while the session is still starting is handled after the start completes.
    private var session: TranscriptionSession?
    private var mode: TranscriptMode = .hold
    private var startedAt = Date()
    private var queue: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setUpStatusItem()
        registerLoginItem()
        AVCaptureDevice.requestAccess(for: .audio) { _ in }

        hotkeys.onAction = { [weak self] action in self?.enqueue { await self?.handle(action) } }
        startHotkeysWhenTrusted()

        Task {
            do {
                try await speech.prepare()
                modelStatus = "Speech model: ready"
            } catch {
                modelStatus = "Speech model: \(error.localizedDescription)"
                NSLog("SimpleTranscription: prepare failed \(error)")
            }
        }
    }

    // MARK: Hotkey handling

    private func enqueue(_ op: @escaping @MainActor () async -> Void) {
        let previous = queue
        queue = Task { await previous?.value; await op() }
    }

    private func handle(_ action: HotkeyStateMachine.Action) async {
        switch action {
        case .startHold: await begin(.hold)
        case .startToggle: await begin(.toggle)
        case .convertToToggle:
            guard session != nil else { return }
            mode = .toggle
            live.hide()
            indicator.show()
        case .finishHold, .finishToggle: await finish()
        case .cancel: await cancel()
        }
    }

    private func begin(_ newMode: TranscriptMode) async {
        guard session == nil else { return }
        mode = newMode
        startedAt = Date()
        if newMode == .hold { live.show() } else { indicator.show() }
        setRecording(true)
        do {
            let s = try await speech.makeSession { [weak self] text in self?.live.model.text = text }
            try mic.start(into: s)
            try await s.start()
            session = s
        } catch {
            mic.stop()
            tearDownUI()
            hotkeys.reset()
            toast.show("Couldn't start: \(error.localizedDescription)", symbol: "exclamationmark.triangle", duration: 4)
            NSLog("SimpleTranscription: start failed \(error)")
        }
    }

    private func finish() async {
        guard let s = session else { return }
        session = nil
        mic.stop()
        live.model.finishing = true
        let text = await s.finish().trimmingCharacters(in: .whitespacesAndNewlines)
        tearDownUI()
        guard !text.isEmpty else { return }

        do {
            try store.save(text: text, mode: mode, startedAt: startedAt, duration: Date().timeIntervalSince(startedAt))
        } catch {
            NSLog("SimpleTranscription: save failed \(error)")
            toast.show("Couldn't save transcript", symbol: "exclamationmark.triangle", duration: 3)
        }

        switch mode {
        case .toggle:
            TextInserter.copy(text)
            toast.show("Saved · copied to clipboard")
        case .hold:
            switch InsertionPolicy.plan(for: TextInserter.focusState()) {
            case .paste(let restore):
                TextInserter.paste(text, restoreClipboard: restore)
                if !restore { toast.show("Copied to clipboard") }
            case .copyOnly:
                TextInserter.copy(text)
                toast.show("Copied to clipboard")
            }
        }
    }

    private func cancel() async {
        guard let s = session else { tearDownUI(); return }
        session = nil
        mic.stop()
        await s.cancel()
        tearDownUI()
    }

    private func tearDownUI() {
        live.hide()
        indicator.hide()
        setRecording(false)
    }

    // MARK: Permissions & login item

    private func startHotkeysWhenTrusted() {
        let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if AXIsProcessTrustedWithOptions(prompt), hotkeys.start() { return }
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, AXIsProcessTrusted(), self.hotkeys.start() else { return }
                timer.invalidate()
            }
        }
    }

    private func registerLoginItem() {
        let service = SMAppService.mainApp
        guard service.status != .enabled else { return }
        do { try service.register() } catch { NSLog("SimpleTranscription: login item failed \(error)") }
    }

    /// 0 = "Do Nothing" in System Settings › Keyboard › "Press 🌐 key to".
    private var fnKeyIsFree: Bool {
        (CFPreferencesCopyAppValue("AppleFnUsageType" as CFString, "com.apple.HIToolbox" as CFString) as? Int) == 0
    }

    // MARK: Menu bar

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        setRecording(false)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    private func setRecording(_ on: Bool) {
        let name = on ? "record.circle.fill" : "waveform"
        statusItem.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: "Simple Transcription")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func info(_ title: String) {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }
        func action(_ title: String, _ selector: Selector, key: String = "") {
            let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
            item.target = self
            menu.addItem(item)
        }

        info("Hold Fn to dictate · Fn+Shift to toggle")
        info(modelStatus)
        if !AXIsProcessTrusted() || !hotkeys.isRunning {
            action("⚠️ Grant Accessibility access…", #selector(openAccessibilitySettings))
        }
        if AVCaptureDevice.authorizationStatus(for: .audio) != .authorized {
            action("⚠️ Grant Microphone access…", #selector(openMicrophoneSettings))
        }
        if !fnKeyIsFree {
            action("⚠️ Set “Press 🌐 key to” Do Nothing…", #selector(openKeyboardSettings))
        }
        if SMAppService.mainApp.status == .requiresApproval {
            action("⚠️ Allow Launch at Login…", #selector(openLoginItemsSettings))
        }
        menu.addItem(.separator())
        action("Search Transcripts…", #selector(showSearch), key: "f")
        action("Open Transcripts Folder", #selector(openFolder))
        menu.addItem(.separator())
        action("Quit Simple Transcription", #selector(quit), key: "q")
    }

    @objc private func showSearch() { searchWindow.show() }

    @objc private func openFolder() {
        try? FileManager.default.createDirectory(at: store.root, withIntermediateDirectories: true)
        NSWorkspace.shared.open(store.root)
    }

    private func openSettings(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:\(pane)")!)
    }

    @objc private func openAccessibilitySettings() {
        openSettings("com.apple.preference.security?Privacy_Accessibility")
    }

    @objc private func openMicrophoneSettings() {
        openSettings("com.apple.preference.security?Privacy_Microphone")
    }

    @objc private func openKeyboardSettings() { openSettings("com.apple.Keyboard-Settings.extension") }
    @objc private func openLoginItemsSettings() { SMAppService.openSystemSettingsLoginItems() }
    @objc private func quit() { NSApp.terminate(nil) }
}
