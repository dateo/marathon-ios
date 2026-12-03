import AVFoundation
import Observation
import Speech

/// Dictation for the prompt card: Apple's speech recognizer, on the iPhone
/// only (`requiresOnDeviceRecognition`), so the audio never leaves the phone
/// and costs nothing. The words appear in the draft while you speak; a second
/// tap stops. Where the phone has no on-device model for the language, it
/// says so instead of sending audio to Apple.
@MainActor
@Observable
final class Dictation {
    enum State: Equatable { case idle, starting, listening }

    private(set) var state: State = .idle
    /// Why dictation stopped or could not start, for the banner.
    var problem: String?

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var stopTimer: Task<Void, Never>?
    /// Counts dictations, so a late result of an earlier one cannot end this one.
    private var run = 0

    /// One dictation lasts at most a minute; tap again to go on.
    static let maxSeconds: UInt64 = 60

    var isActive: Bool { state != .idle }

    /// The recognizer for the phone's language, or for English when the
    /// phone's language has none.
    static func recognizer() -> SFSpeechRecognizer? {
        SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    }

    /// Starts listening. `update` gets the whole text heard so far, again and
    /// again while you speak.
    func start(update: @escaping @MainActor (String) -> Void) async {
        guard state == .idle else { return }
        problem = nil
        state = .starting
        guard await Self.speechAllowed() else {
            fail("Speech recognition is off for marathon: allow it in Settings › marathon.")
            return
        }
        guard await AVAudioApplication.requestRecordPermission() else {
            fail("The microphone is off for marathon: allow it in Settings › marathon.")
            return
        }
        guard let recognizer = Self.recognizer(), recognizer.isAvailable else {
            fail("Speech recognition is not available right now.")
            return
        }
        guard recognizer.supportsOnDeviceRecognition else {
            let name = Locale.current.localizedString(forIdentifier: recognizer.locale.identifier) ?? recognizer.locale.identifier
            fail("This iPhone cannot recognize \(name) on the device, and marathon does not send audio elsewhere. Use the keyboard's microphone instead.")
            return
        }

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            fail("The microphone cannot be used: \(error.localizedDescription)")
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        self.request = request

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.feed(request))
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            fail("The microphone cannot be used: \(error.localizedDescription)")
            return
        }

        run += 1
        let thisRun = run
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let final = result?.isFinal ?? false
            Task { @MainActor in
                guard let self, self.run == thisRun else { return }
                if let text { update(text) }
                if final || error != nil { self.finish() }
            }
        }
        state = .listening
        stopTimer = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.maxSeconds * 1_000_000_000)
            await MainActor.run { self?.stop() }
        }
    }

    /// Stops listening; the last words still arrive through `update`.
    func stop() {
        guard state != .idle else { return }
        request?.endAudio()
        finish()
    }

    private func finish() {
        stopTimer?.cancel()
        stopTimer = nil
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        request = nil
        task?.finish()
        task = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        state = .idle
    }

    private func fail(_ message: String) {
        problem = message
        finish()
    }

    /// The microphone tap: runs on the audio thread, off the main actor.
    private nonisolated static func feed(_ request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock {
        { buffer, _ in request.append(buffer) }
    }

    private static func speechAllowed() async -> Bool {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: return true
        case .notDetermined:
            return await withCheckedContinuation { cont in
                SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0 == .authorized) }
            }
        default: return false
        }
    }

    /// The draft with the dictated text after what was there before.
    static func joined(_ before: String, _ heard: String) -> String {
        let head = before.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !heard.isEmpty else { return before }
        return head.isEmpty ? heard : head + " " + heard
    }
}
