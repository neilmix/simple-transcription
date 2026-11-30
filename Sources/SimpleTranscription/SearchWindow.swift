import AppKit
import SwiftUI
import TranscriptionCore

final class SearchModel: ObservableObject {
    let store: TranscriptStore
    @Published var all: [Transcript] = []
    @Published var query = ""
    @Published var selection: Transcript.ID?
    @Published var loading = false

    init(store: TranscriptStore) { self.store = store }

    var results: [Transcript] { TranscriptSearch.filter(all, query: query) }
    var selected: Transcript? { all.first { $0.id == selection } }

    func reload() {
        loading = true
        let store = store
        // Reading files may trigger iCloud downloads, so stay off the main thread.
        DispatchQueue.global(qos: .userInitiated).async {
            let items = store.loadAll()
            DispatchQueue.main.async {
                self.all = items
                self.loading = false
                if self.selected == nil { self.selection = self.results.first?.id }
            }
        }
    }
}

private struct SearchView: View {
    @ObservedObject var model: SearchModel

    var body: some View {
        NavigationSplitView {
            List(model.results, selection: $model.selection) { t in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(SmartDate.relative(t.date)).font(.headline)
                        Spacer()
                        Text("\(t.mode.rawValue) · \(TranscriptFormat.duration(t.duration))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Text(SmartDate.full(t.date)).font(.caption).foregroundStyle(.tertiary)
                    Text(TranscriptSearch.snippet(t.text, query: model.query, radius: 50))
                        .font(.callout).foregroundStyle(.secondary).lineLimit(2)
                }
                .padding(.vertical, 2)
            }
            .navigationSplitViewColumnWidth(min: 280, ideal: 340)
            .overlay {
                if model.results.isEmpty && !model.loading {
                    Text(model.query.isEmpty ? "No transcripts yet" : "No matches")
                        .foregroundStyle(.secondary)
                }
            }
        } detail: {
            if let t = model.selected {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(SmartDate.relative(t.date)).font(.title2.weight(.semibold))
                        Text(SmartDate.full(t.date)).font(.callout).foregroundStyle(.secondary)
                        Text(t.text)
                            .font(.system(size: 15))
                            .textSelection(.enabled)
                            .padding(.top, 14)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                }
                .navigationTitle("Transcripts")
                .toolbar {
                    ToolbarItemGroup {
                        Button {
                            TextInserter.copy(t.text)
                        } label: { Label("Copy", systemImage: "doc.on.doc") }
                        .keyboardShortcut("c", modifiers: [.command, .shift])
                        if let url = t.fileURL {
                            Button {
                                NSWorkspace.shared.activateFileViewerSelecting([url])
                            } label: { Label("Show in Finder", systemImage: "folder") }
                        }
                    }
                }
            } else {
                Text("Select a transcript").foregroundStyle(.secondary)
            }
        }
        .searchable(text: $model.query, placement: .sidebar, prompt: "Search transcripts")
        .toolbar {
            Button { model.reload() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                .keyboardShortcut("r")
        }
        .frame(minWidth: 760, minHeight: 460)
    }
}

final class SearchWindowController: NSObject, NSWindowDelegate {
    private let model: SearchModel
    private var window: NSWindow?

    init(store: TranscriptStore) { model = SearchModel(store: store) }

    func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SearchView(model: model)))
            w.title = "Transcripts"
            w.setContentSize(NSSize(width: 900, height: 600))
            w.styleMask.insert(.fullSizeContentView)
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            w.setFrameAutosaveName("TranscriptsWindow")
            window = w
        }
        model.reload()
        NSApp.setActivationPolicy(.regular)  // so the window can take focus and appear in Cmd-Tab
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}
