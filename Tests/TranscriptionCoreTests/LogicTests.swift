import Foundation
import Testing
@testable import TranscriptionCore

@Suite struct TranscriptSearchTests {
    let items = [
        Transcript(date: Date(timeIntervalSince1970: 300), mode: .hold, duration: 1, text: "Call the Plumber about the leak tomorrow."),
        Transcript(date: Date(timeIntervalSince1970: 200), mode: .toggle, duration: 1, text: "Meeting notes: budget review and café plans."),
        Transcript(date: Date(timeIntervalSince1970: 100), mode: .hold, duration: 1, text: "Plumber invoice was paid."),
    ]

    @Test func emptyQueryReturnsAll() {
        #expect(TranscriptSearch.filter(items, query: "  ").count == 3)
    }

    @Test func matchesCaseInsensitively() {
        #expect(TranscriptSearch.filter(items, query: "plumber").map(\.date.timeIntervalSince1970) == [300, 100])
    }

    @Test func requiresAllTerms() {
        #expect(TranscriptSearch.filter(items, query: "plumber leak").map(\.date.timeIntervalSince1970) == [300])
    }

    @Test func ignoresDiacritics() {
        #expect(TranscriptSearch.filter(items, query: "cafe").count == 1)
    }

    @Test func snippetCentersOnFirstMatch() {
        let long = String(repeating: "filler ", count: 30) + "the keyword is here " + String(repeating: "tail ", count: 30)
        let s = TranscriptSearch.snippet(long, query: "keyword", radius: 20)
        #expect(s.contains("keyword"))
        #expect(s.hasPrefix("…"))
        #expect(s.hasSuffix("…"))
    }

    @Test func snippetWithoutQueryIsStart() {
        #expect(TranscriptSearch.snippet("short text", query: "", radius: 20) == "short text")
    }
}

@Suite struct TranscriptAccumulatorTests {
    @Test func volatileReplacesVolatile() {
        var a = TranscriptAccumulator()
        a.apply("Hel", isFinal: false)
        a.apply("Hello wor", isFinal: false)
        #expect(a.text == "Hello wor")
    }

    @Test func finalsAppendAndClearVolatile() {
        var a = TranscriptAccumulator()
        a.apply("Hello wor", isFinal: false)
        a.apply("Hello world.", isFinal: true)
        a.apply("How are", isFinal: false)
        #expect(a.text == "Hello world. How are")
        #expect(a.finalizedText == "Hello world.")
    }

    @Test func doesNotDoubleSpace() {
        var a = TranscriptAccumulator()
        a.apply("One. ", isFinal: true)
        a.apply(" Two.", isFinal: true)
        #expect(a.text == "One. Two.")
    }
}

@Suite struct InsertionPolicyTests {
    @Test func classifiesFocus() {
        #expect(FocusClassifier.classify(hasFocusedElement: false, role: nil, isEditable: false) == .none)
        #expect(FocusClassifier.classify(hasFocusedElement: true, role: "AXTextField", isEditable: false) == .text)
        #expect(FocusClassifier.classify(hasFocusedElement: true, role: "AXTextArea", isEditable: false) == .text)
        #expect(FocusClassifier.classify(hasFocusedElement: true, role: "AXGroup", isEditable: true) == .text)
        #expect(FocusClassifier.classify(hasFocusedElement: true, role: "AXWebArea", isEditable: false) == .unknown)
        #expect(FocusClassifier.classify(hasFocusedElement: true, role: nil, isEditable: false) == .unknown)
    }

    @Test func plansInsertion() {
        #expect(InsertionPolicy.plan(for: .text) == .paste(restoreClipboard: true))
        #expect(InsertionPolicy.plan(for: .unknown) == .paste(restoreClipboard: false))
        #expect(InsertionPolicy.plan(for: .none) == .copyOnly)
    }
}
