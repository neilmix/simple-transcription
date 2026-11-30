import AppKit
import AVFoundation

// Diagnostic mode: `SimpleTranscription --transcribe-file <audio>` runs an audio file through the
// same session/conversion path the microphone uses, prints the transcript, and exits.
let args = CommandLine.arguments
if args.count == 3, args[1] == "--transcribe-file" {
    Task { @MainActor in
        do {
            let file = try AVAudioFile(forReading: URL(fileURLWithPath: args[2]))
            let session = try await SpeechEngine().makeSession { text in
                FileHandle.standardError.write(Data("… \(text)\n".utf8))
            }
            try await session.start()
            while file.framePosition < file.length {
                guard let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096) else { break }
                try file.read(into: buf)
                if buf.frameLength == 0 { break }
                session.append(buf)
            }
            print(await session.finish())
            exit(0)
        } catch {
            FileHandle.standardError.write(Data("error: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
    RunLoop.main.run()
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
