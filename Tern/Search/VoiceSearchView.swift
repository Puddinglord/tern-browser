import AVFoundation
import Speech
import SwiftUI

/// Turns speech into text with Apple's on-device recognizer.
@Observable
final class VoiceRecognizer {
    private(set) var text = ""
    private(set) var message: String?
    private(set) var isListening = false
    /// True once the person has spoken and then paused.
    private(set) var isFinished = false

    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var silence: Task<Void, Never>?
    @ObservationIgnored private var session: AVCaptureSession?
    @ObservationIgnored private var recorder: MicrophoneRecorder?

    func start() {
        work = Task {
            do {
                try await listen()
            } catch is CancellationError {
            } catch {
                message = "Voice search stopped working. Try again in a moment."
            }
            isListening = false
        }
    }

    func stop() {
        work?.cancel()
        silence?.cancel()
        isListening = false
        recorder?.stop()
        recorder = nil
        if let session {
            self.session = nil
            Task { await Self.setRunning(false, session) }
        }
    }

    private func listen() async throws {
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            message = "Turn on Microphone for Tern in Settings to search by voice."
            return
        }
        guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: .current),
              let microphone = AVCaptureDevice.default(for: .audio) else {
            message = "Voice search isn't available on this iPhone."
            return
        }
        let transcriber = DictationTranscriber(locale: locale, preset: .progressiveShortDictation)
        if let download = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            message = "Getting voice search ready. This happens once."
            try await download.downloadAndInstall()
            message = nil
        }
        try Task.checkCancellation()
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        if #available(iOS 27.0, *) {
            let input = try await CaptureInputSequenceProvider.providerWithSession(from: microphone, compatibleWith: [transcriber])
            try Task.checkCancellation()
            session = input.captureSession
            try await analyzer.start(inputSequence: input.analyzerInputs)
            try Task.checkCancellation()
            await Self.setRunning(true, input.captureSession)
        } else {
            let recorder = MicrophoneRecorder()
            self.recorder = recorder
            try await analyzer.start(inputSequence: recorder.start(for: transcriber))
        }
        try Task.checkCancellation()
        isListening = true

        var finished = ""
        for try await result in transcriber.results {
            let part = String(result.text.characters)
            if result.isFinal { finished += part }
            text = (result.isFinal ? finished : finished + part).trimmingCharacters(in: .whitespaces)
            waitForSilence()
        }
    }

    /// Starting and stopping block for a moment, so they happen off the main thread.
    private static func setRunning(_ isRunning: Bool, _ session: AVCaptureSession) async {
        // Safe: Apple documents both calls as usable from any thread.
        nonisolated(unsafe) let session = session
        await Task.detached {
            if isRunning { session.startRunning() } else { session.stopRunning() }
        }.value
    }

    private func waitForSilence() {
        silence?.cancel()
        guard !text.isEmpty else { return }
        silence = Task {
            try? await Task.sleep(for: .seconds(1.4))
            if !Task.isCancelled { isFinished = true }
        }
    }
}

/// Feeds the microphone to the recognizer on iOS 26. From iOS 27, Speech does this itself.
private final class MicrophoneRecorder {
    private let engine = AVAudioEngine()
    private var continuation: AsyncStream<AnalyzerInput>.Continuation?

    func start(for transcriber: DictationTranscriber) async throws -> AsyncStream<AnalyzerInput> {
        let audio = AVAudioSession.sharedInstance()
        try audio.setCategory(.record, mode: .measurement, options: .duckOthers)
        try audio.setActive(true)
        let source = engine.inputNode.outputFormat(forBus: 0)
        guard let target = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]),
              let converter = AVAudioConverter(from: source, to: target) else { throw CocoaError(.featureUnsupported) }
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        self.continuation = continuation
        engine.inputNode.installTap(onBus: 0, bufferSize: 4_096, format: source, block: Self.tap(converter, target, continuation))
        engine.prepare()
        try engine.start()
        return stream
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        continuation?.finish()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Runs on the audio thread, so it can't belong to the main actor.
    nonisolated private static func tap(_ converter: AVAudioConverter, _ target: AVAudioFormat,
                                        _ continuation: AsyncStream<AnalyzerInput>.Continuation) -> AVAudioNodeTapBlock {
        { buffer, _ in
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * target.sampleRate / buffer.format.sampleRate) + 16
            guard let converted = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
            nonisolated(unsafe) var pending: AVAudioPCMBuffer? = buffer
            converter.convert(to: converted, error: nil) { _, status in
                status.pointee = pending == nil ? .noDataNow : .haveData
                defer { pending = nil }
                return pending
            }
            if converted.frameLength > 0 { continuation.yield(AnalyzerInput(buffer: converted)) }
        }
    }
}

struct VoiceSearchView: View {
    let onFinish: (String) -> Void
    @State private var recognizer = VoiceRecognizer()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 24) {
            Text(recognizer.message ?? (recognizer.text.isEmpty ? "Say what you're looking for" : recognizer.text))
                .font(.title2.weight(.medium))
                .foregroundStyle(recognizer.text.isEmpty ? .secondary : .primary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentTransition(.opacity)
            Button { onFinish(recognizer.text) } label: {
                Icon.voice.image
                    .font(.largeTitle)
                    .frame(width: 88, height: 88)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .background {
                if recognizer.isListening && !reduceMotion {
                    // Signal an open microphone without sampling audio a second time.
                    TimelineView(.animation(minimumInterval: 1 / 30)) { tick in
                        let phase = tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
                        Circle().stroke(.tint.opacity(0.45 * (1 - phase)), lineWidth: 2)
                            .scaleEffect(1 + 0.36 * phase)
                    }
                }
            }
            .disabled(recognizer.text.isEmpty)
            .opacity(recognizer.isListening ? 1 : 0.6)
            .accessibilityLabel("Search")
        }
        .padding(28)
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: { Icon.close.image.frame(width: 44, height: 44) }
                .buttonStyle(.plain)
                .accessibilityLabel("Cancel voice search")
                .padding(8)
        }
        .onAppear { recognizer.start() }
        .onDisappear { recognizer.stop() }
        .onChange(of: recognizer.isFinished) { onFinish(recognizer.text) }
        .sensoryFeedback(.start, trigger: recognizer.isListening) { _, isListening in isListening }
    }
}
