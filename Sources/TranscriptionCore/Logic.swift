import Foundation

// MARK: - Search

public enum TranscriptSearch {
    static func terms(_ query: String) -> [String] {
        query.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Keeps transcripts containing every whitespace-separated term (case- and diacritic-insensitive).
    public static func filter(_ items: [Transcript], query: String) -> [Transcript] {
        let terms = terms(query)
        guard !terms.isEmpty else { return items }
        return items.filter { t in
            terms.allSatisfy { t.text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }

    /// Single-line excerpt around the first match of the first term.
    public static func snippet(_ text: String, query: String, radius: Int = 60) -> String {
        let flat = text.replacingOccurrences(of: "\n", with: " ")
        guard let term = terms(query).first,
              let r = flat.range(of: term, options: [.caseInsensitive, .diacriticInsensitive])
        else {
            return flat.count > radius * 2 ? String(flat.prefix(radius * 2)) + "…" : flat
        }
        let start = flat.index(r.lowerBound, offsetBy: -radius, limitedBy: flat.startIndex) ?? flat.startIndex
        let end = flat.index(r.upperBound, offsetBy: radius, limitedBy: flat.endIndex) ?? flat.endIndex
        return (start > flat.startIndex ? "…" : "") + flat[start..<end] + (end < flat.endIndex ? "…" : "")
    }
}

// MARK: - Live transcript accumulation

/// Combines finalized segments with the current volatile (in-progress) guess.
public struct TranscriptAccumulator: Sendable {
    public private(set) var finalizedText = ""
    public private(set) var volatileText = ""

    public init() {}

    public var text: String { Self.join(finalizedText, volatileText) }

    public mutating func apply(_ segment: String, isFinal: Bool) {
        if isFinal {
            finalizedText = Self.join(finalizedText, segment)
            volatileText = ""
        } else {
            volatileText = segment
        }
    }

    static func join(_ a: String, _ b: String) -> String {
        let a = a.trimmingCharacters(in: .whitespaces), b = b.trimmingCharacters(in: .whitespaces)
        if a.isEmpty { return b }
        if b.isEmpty { return a }
        return a + " " + b
    }
}

// MARK: - Insertion

public enum FocusState: Sendable, Equatable {
    /// No focused UI element at all.
    case none
    /// Focused element is known to accept text.
    case text
    /// Something is focused but we can't tell whether it takes text.
    case unknown
}

public enum FocusClassifier {
    static let textRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]

    public static func classify(hasFocusedElement: Bool, role: String?, isEditable: Bool) -> FocusState {
        guard hasFocusedElement else { return .none }
        if isEditable { return .text }
        if let role, textRoles.contains(role) { return .text }
        return .unknown
    }
}

public enum InsertionPlan: Sendable, Equatable {
    /// Paste via Cmd+V. If `restoreClipboard`, put the user's prior clipboard back afterwards.
    case paste(restoreClipboard: Bool)
    case copyOnly
}

public enum InsertionPolicy {
    public static func plan(for focus: FocusState) -> InsertionPlan {
        switch focus {
        case .text: .paste(restoreClipboard: true)
        // Unsure: paste anyway, and leave the transcript on the clipboard in case the paste went nowhere.
        case .unknown: .paste(restoreClipboard: false)
        case .none: .copyOnly
        }
    }
}
