import Foundation

public enum TranscriptMode: String, Sendable, Equatable {
    case hold
    case toggle
}

public struct Transcript: Sendable, Equatable, Identifiable {
    public var date: Date
    public var mode: TranscriptMode
    /// Seconds, whole-second precision once round-tripped through disk.
    public var duration: TimeInterval
    public var text: String
    public var fileURL: URL?

    public var id: String { fileURL?.path ?? "\(date.timeIntervalSince1970)" }

    public init(date: Date, mode: TranscriptMode, duration: TimeInterval, text: String, fileURL: URL? = nil) {
        self.date = date
        self.mode = mode
        self.duration = duration
        self.text = text
        self.fileURL = fileURL
    }
}

/// On-disk layout: `<root>/YYYY-MM/YYYY-MM-DD_HHMMSS.md`, each file:
///
///     # 2026-11-30 14:32:07 · hold · 0:42
///
///     <text>
public enum TranscriptFormat {
    static let separator = " · "

    private static func formatter(_ format: String, _ tz: TimeZone) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = tz
        f.dateFormat = format
        return f
    }

    public static func relativePath(for date: Date, timeZone: TimeZone, suffix: Int = 1) -> String {
        let folder = formatter("yyyy-MM", timeZone).string(from: date)
        let base = formatter("yyyy-MM-dd_HHmmss", timeZone).string(from: date)
        return "\(folder)/\(base)\(suffix > 1 ? "-\(suffix)" : "").md"
    }

    public static func duration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    static func parseDuration(_ s: String) -> TimeInterval? {
        let parts = s.split(separator: ":").map { Int($0) }
        guard !parts.isEmpty, parts.count <= 3, parts.allSatisfy({ $0 != nil }) else { return nil }
        return TimeInterval(parts.reduce(0) { $0 * 60 + $1! })
    }

    public static func render(_ t: Transcript, timeZone: TimeZone) -> String {
        let stamp = formatter("yyyy-MM-dd HH:mm:ss", timeZone).string(from: t.date)
        return "# \(stamp)\(separator)\(t.mode.rawValue)\(separator)\(duration(t.duration))\n\n\(t.text)\n"
    }

    public static func parse(_ contents: String, timeZone: TimeZone) -> Transcript? {
        guard contents.hasPrefix("# ") else { return nil }
        let headerEnd = contents.firstIndex(of: "\n") ?? contents.endIndex
        let fields = contents[contents.index(contents.startIndex, offsetBy: 2)..<headerEnd]
            .components(separatedBy: separator)
        guard fields.count == 3,
              let date = formatter("yyyy-MM-dd HH:mm:ss", timeZone).date(from: fields[0]),
              let mode = TranscriptMode(rawValue: fields[1]),
              let duration = parseDuration(fields[2])
        else { return nil }
        let body = contents[headerEnd...].trimmingCharacters(in: .whitespacesAndNewlines)
        return Transcript(date: date, mode: mode, duration: duration, text: body)
    }
}

public struct TranscriptStore: Sendable {
    public let root: URL
    public let timeZone: TimeZone

    public init(root: URL, timeZone: TimeZone = .current) {
        self.root = root
        self.timeZone = timeZone
    }

    /// `~/Library/Mobile Documents/com~apple~CloudDocs/Transcripts` (iCloud Drive).
    public static var defaultRoot: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Transcripts", isDirectory: true)
    }

    /// Writes the transcript; returns nil (writing nothing) if the text is blank.
    @discardableResult
    public func save(text: String, mode: TranscriptMode, startedAt: Date, duration: TimeInterval) throws -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let doc = TranscriptFormat.render(
            Transcript(date: startedAt, mode: mode, duration: duration, text: trimmed), timeZone: timeZone)
        let fm = FileManager.default
        var suffix = 1
        while true {
            let url = root.appendingPathComponent(
                TranscriptFormat.relativePath(for: startedAt, timeZone: timeZone, suffix: suffix))
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if try writeExclusively(doc, to: url) { return url }
            suffix += 1
        }
    }

    private func writeExclusively(_ doc: String, to url: URL) throws -> Bool {
        let fd = open(url.path, O_WRONLY | O_CREAT | O_EXCL, 0o644)
        if fd < 0 {
            if errno == EEXIST { return false }
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
        }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        try handle.write(contentsOf: Data(doc.utf8))
        try handle.close()
        return true
    }

    /// All transcripts under root, newest first. Unparseable files are skipped.
    public func loadAll() -> [Transcript] {
        guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return [] }
        var result: [Transcript] = []
        for case let url as URL in e where url.pathExtension == "md" {
            guard let contents = try? String(contentsOf: url, encoding: .utf8),
                  var t = TranscriptFormat.parse(contents, timeZone: timeZone) else { continue }
            t.fileURL = url
            result.append(t)
        }
        return result.sorted { ($0.date, $0.id) > ($1.date, $1.id) }
    }
}
