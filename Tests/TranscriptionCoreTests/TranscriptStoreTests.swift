import Foundation
import Testing
@testable import TranscriptionCore

private let chicago = TimeZone(identifier: "America/Chicago")!

private func date(_ s: String) -> Date {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = chicago
    f.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return f.date(from: s)!
}

private func tempDir() throws -> URL {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("tmp/tests/\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@Suite struct TranscriptFormatTests {
    @Test func relativePathGroupsByMonth() {
        let path = TranscriptFormat.relativePath(for: date("2026-11-30 14:32:07"), timeZone: chicago)
        #expect(path == "2026-11/2026-11-30_143207.md")
    }

    @Test func relativePathWithCollisionSuffix() {
        let path = TranscriptFormat.relativePath(for: date("2026-01-05 09:03:01"), timeZone: chicago, suffix: 2)
        #expect(path == "2026-01/2026-01-05_090301-2.md")
    }

    @Test func formatsDurations() {
        #expect(TranscriptFormat.duration(0) == "0:00")
        #expect(TranscriptFormat.duration(42.6) == "0:42")
        #expect(TranscriptFormat.duration(62) == "1:02")
        #expect(TranscriptFormat.duration(3723) == "1:02:03")
    }

    @Test func rendersAndParsesDocument() {
        let t = Transcript(date: date("2026-11-30 14:32:07"), mode: .hold, duration: 42, text: "Hello world.\nSecond line.")
        let doc = TranscriptFormat.render(t, timeZone: chicago)
        #expect(doc == "# 2026-11-30 14:32:07 · hold · 0:42\n\nHello world.\nSecond line.\n")

        let parsed = TranscriptFormat.parse(doc, timeZone: chicago)
        #expect(parsed?.date == t.date)
        #expect(parsed?.mode == .hold)
        #expect(parsed?.duration == 42)
        #expect(parsed?.text == "Hello world.\nSecond line.")
    }

    @Test func parsesToggleModeAndLongDuration() {
        let parsed = TranscriptFormat.parse("# 2026-11-30 14:32:07 · toggle · 1:02:03\n\nHi\n", timeZone: chicago)
        #expect(parsed?.mode == .toggle)
        #expect(parsed?.duration == 3723)
    }

    @Test func parseRejectsMissingHeader() {
        #expect(TranscriptFormat.parse("just text", timeZone: chicago) == nil)
    }
}

@Suite struct TranscriptStoreTests {
    @Test func savesIntoMonthFolder() throws {
        let root = try tempDir()
        let store = TranscriptStore(root: root, timeZone: chicago)
        let url = try store.save(text: "  Hello there.  ", mode: .hold, startedAt: date("2026-11-30 14:32:07"), duration: 3)
        #expect(url?.path == root.appendingPathComponent("2026-11/2026-11-30_143207.md").path)
        let contents = try String(contentsOf: url!, encoding: .utf8)
        #expect(contents == "# 2026-11-30 14:32:07 · hold · 0:03\n\nHello there.\n")
    }

    @Test func skipsEmptyTranscripts() throws {
        let root = try tempDir()
        let store = TranscriptStore(root: root, timeZone: chicago)
        #expect(try store.save(text: " \n\t ", mode: .toggle, startedAt: Date(), duration: 1) == nil)
        let contents = try FileManager.default.contentsOfDirectory(atPath: root.path)
        #expect(contents.isEmpty)
    }

    @Test func avoidsOverwritingWithinSameSecond() throws {
        let root = try tempDir()
        let store = TranscriptStore(root: root, timeZone: chicago)
        let d = date("2026-11-30 14:32:07")
        let a = try store.save(text: "one", mode: .hold, startedAt: d, duration: 1)
        let b = try store.save(text: "two", mode: .hold, startedAt: d, duration: 1)
        #expect(a?.lastPathComponent == "2026-11-30_143207.md")
        #expect(b?.lastPathComponent == "2026-11-30_143207-2.md")
    }

    @Test func loadsAllNewestFirstIgnoringOtherFiles() throws {
        let root = try tempDir()
        let store = TranscriptStore(root: root, timeZone: chicago)
        _ = try store.save(text: "older", mode: .hold, startedAt: date("2026-10-01 08:00:00"), duration: 1)
        _ = try store.save(text: "newer", mode: .toggle, startedAt: date("2026-11-30 14:32:07"), duration: 65)
        try "junk".write(to: root.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)

        let all = store.loadAll()
        #expect(all.map(\.text) == ["newer", "older"])
        #expect(all.first?.mode == .toggle)
        #expect(all.first?.duration == 65)
        #expect(all.first?.fileURL?.lastPathComponent == "2026-11-30_143207.md")
    }

    @Test func loadAllOnMissingRootIsEmpty() {
        let store = TranscriptStore(root: URL(fileURLWithPath: "/nonexistent/\(UUID())"), timeZone: chicago)
        #expect(store.loadAll().isEmpty)
    }
}
