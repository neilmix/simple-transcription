import AppKit
import SwiftUI

/// Borderless, non-activating, click-through panel that floats above everything on all Spaces.
private func makePanel(size: NSSize) -> NSPanel {
    let panel = NSPanel(
        contentRect: NSRect(origin: .zero, size: size),
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: true)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.level = .statusBar
    panel.ignoresMouseEvents = true
    panel.hidesOnDeactivate = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    return panel
}

private var activeScreen: NSScreen {
    let mouse = NSEvent.mouseLocation
    return NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens[0]
}

// MARK: - Live transcript overlay (hold mode)

final class LiveTextModel: ObservableObject {
    @Published var text = ""
    @Published var finishing = false
}

private struct LiveTextView: View {
    @ObservedObject var model: LiveTextModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                Text(model.text.isEmpty ? "Listening…" : model.text)
                    .font(.system(size: 17))
                    .foregroundStyle(model.text.isEmpty ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 18).padding(.vertical, 14)
                Color.clear.frame(height: 1).id("bottom")
            }
            .onChange(of: model.text) { proxy.scrollTo("bottom", anchor: .bottom) }
        }
        .overlay(alignment: .topTrailing) {
            Circle().fill(model.finishing ? Color.secondary : Color.red)
                .frame(width: 8, height: 8).padding(10)
        }
        .frame(width: 640, height: 136)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .environment(\.colorScheme, .dark)
    }
}

final class LiveOverlay {
    let model = LiveTextModel()
    private lazy var panel: NSPanel = {
        let p = makePanel(size: NSSize(width: 640, height: 136))
        p.contentView = NSHostingView(rootView: LiveTextView(model: model))
        return p
    }()

    func show() {
        model.text = ""
        model.finishing = false
        let f = activeScreen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: f.midX - 320, y: f.minY + 80))
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }
}

// MARK: - Toggle-mode indicator

private struct PulsingDot: View {
    @State private var dim = false
    var body: some View {
        Circle().fill(Color.red)
            .frame(width: 12, height: 12)
            .opacity(dim ? 0.35 : 1)
            .padding(6)
            .background(Circle().fill(.black.opacity(0.35)))
            .onAppear {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dim = true }
            }
    }
}

final class ToggleIndicator {
    private var panel: NSPanel?

    func show() {
        hide()
        let p = makePanel(size: NSSize(width: 24, height: 24))
        p.contentView = NSHostingView(rootView: PulsingDot())
        let f = activeScreen.visibleFrame
        p.setFrameOrigin(NSPoint(x: f.midX - 12, y: f.maxY - 36))
        p.orderFrontRegardless()
        panel = p
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
    }
}

// MARK: - Brief confirmation toast

final class Toast {
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?

    func show(_ message: String, symbol: String = "doc.on.clipboard", duration: TimeInterval = 1.5) {
        panel?.orderOut(nil)
        let view = Label(message, systemImage: symbol)
            .font(.system(size: 14, weight: .medium))
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .environment(\.colorScheme, .dark)
            .fixedSize()
        let host = NSHostingView(rootView: view)
        let size = host.fittingSize
        let p = makePanel(size: size)
        p.contentView = host
        let f = activeScreen.visibleFrame
        p.setFrameOrigin(NSPoint(x: f.midX - size.width / 2, y: f.minY + 80))
        p.orderFrontRegardless()
        panel = p

        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.panel?.orderOut(nil)
            self?.panel = nil
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }
}
