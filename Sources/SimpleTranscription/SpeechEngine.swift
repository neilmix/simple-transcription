import AVFoundation
import Speech
import TranscriptionCore

enum SpeechEngineError: LocalizedError {
    case unsupportedLocale
    case noAudioFormat
    case converterFailed

    var errorDescription: String? {
        switch self {
        case .unsupportedLocale: "English speech model isn't supported on this Mac."
        case .noAudioFormat: "Couldn't determine an audio format for the speech model."
        case .converterFailed: "Couldn't convert microphone audio for the speech model."
        }
    }
}

/// Shared, long-lived setup: locale, model assets, analyzer audio format.
@MainActor
final class SpeechEngine {
    static let requestedLocale = Locale(identifier: "en-US")

    private(set) var locale: Locale?
    private(set) var analyzerFormat: AVAudioFormat?

    func makeTranscriber(locale: Locale) -> SpeechTranscriber {
        SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
    }

    /// Resolves the locale, downloads the on-device model if needed, and caches the audio format.
    func prepare() async throws {
        if analyzerFormat != nil { return }
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Self.requestedLocale) else {
            throw SpeechEngineError.unsupportedLocale
        }
        let transcriber = makeTranscriber(locale: locale)
        // Asset installation fails unless the locale is reserved for this app first.
        if !(await AssetInventory.reservedLocales).contains(locale) {
            try await AssetInventory.reserve(locale: locale)
        }
        if await AssetInventory.status(forModules: [transcriber]) != .installed,
           let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            NSLog("SimpleTranscription: downloading speech model for \(locale.identifier)")
            try await request.downloadAndInstall()
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw SpeechEngineError.noAudioFormat
        }
        self.locale = locale
        self.analyzerFormat = format
    }

    func makeSession(onText: @escaping @MainActor (String) -> Void) async throws -> TranscriptionSession {
        try await prepare()
        return TranscriptionSession(transcriber: makeTranscriber(locale: locale!), format: analyzerFormat!, onText: onText)
    }
}

/// One transcription: audio buffers in, live text out, final text on finish.
@MainActor
final class TranscriptionSession {
    private let transcriber: SpeechTranscriber
    private let analyzer: SpeechAnalyzer
    private let format: AVAudioFormat
    private let input: AsyncStream<AnalyzerInput>
    private let continuation: AsyncStream<AnalyzerInput>.Continuation
    private var resultsTask: Task<Void, Never>?
    private var accumulator = TranscriptAccumulator()
    private let onText: @MainActor (String) -> Void
    private let converterBox = ConverterBox()

    init(transcriber: SpeechTranscriber, format: AVAudioFormat, onText: @escaping @MainActor (String) -> Void) {
        self.transcriber = transcriber
        self.format = format
        self.onText = onText
        self.analyzer = SpeechAnalyzer(
            modules: [transcriber],
            options: .init(priority: .userInitiated, modelRetention: .processLifetime))
        (input, continuation) = AsyncStream<AnalyzerInput>.makeStream()
    }

    var text: String { accumulator.text }

    func start() async throws {
        let results = transcriber.results
        resultsTask = Task { [weak self] in
            do {
                for try await r in results {
                    guard let self else { return }
                    self.accumulator.apply(String(r.text.characters), isFinal: r.isFinal)
                    self.onText(self.accumulator.text)
                }
            } catch {
                NSLog("SimpleTranscription: results error \(error)")
            }
        }
        try await analyzer.start(inputSequence: input)
    }

    /// Thread-safe; call from the audio thread. Converts to the analyzer's format.
    nonisolated func append(_ buffer: AVAudioPCMBuffer) {
        guard let converted = converterBox.convert(buffer, to: format) else { return }
        continuation.yield(AnalyzerInput(buffer: converted))
    }

    /// Flushes remaining audio through the model and returns the full transcript.
    func finish() async -> String {
        continuation.finish()
        do {
            try await analyzer.finalizeAndFinishThroughEndOfInput()
        } catch {
            NSLog("SimpleTranscription: finalize error \(error)")
        }
        await resultsTask?.value
        return accumulator.text
    }

    func cancel() async {
        continuation.finish()
        await analyzer.cancelAndFinishNow()
        resultsTask?.cancel()
    }
}

/// Lazily-built AVAudioConverter, used only from one audio thread at a time.
private final class ConverterBox: @unchecked Sendable {
    private var converter: AVAudioConverter?
    private let lock = NSLock()

    func convert(_ buffer: AVAudioPCMBuffer, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        lock.lock(); defer { lock.unlock() }
        if buffer.format == format { return buffer }
        if converter == nil || converter!.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
            converter?.primeMethod = .none
        }
        guard let converter else { return nil }
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 1
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        var consumed = false
        var error: NSError?
        let status = converter.convert(to: out, error: &error) { _, inputStatus in
            if consumed {
                inputStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            inputStatus.pointee = .haveData
            return buffer
        }
        if status == .error {
            NSLog("SimpleTranscription: convert error \(String(describing: error))")
            return nil
        }
        return out.frameLength > 0 ? out : nil
    }
}

/// Microphone capture. A fresh engine per session so the current default input device is used.
final class MicrophoneCapture {
    private var engine: AVAudioEngine?

    func start(into session: TranscriptionSession) throws {
        let engine = AVAudioEngine()
        let node = engine.inputNode
        let format = node.outputFormat(forBus: 0)
        node.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in
            session.append(buffer)
        }
        engine.prepare()
        try engine.start()
        self.engine = engine
    }

    func stop() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }
}
