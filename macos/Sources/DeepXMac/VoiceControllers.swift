import AVFoundation
import Speech
import Foundation

final class VoiceInputController {
    private let engine = AVAudioEngine()
    private let audioQueue = DispatchQueue(label: "ai.skydive.deepx.voice-input")
    private let stateLock = NSLock()
    private var generation = 0
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var tapInstalled = false
    private var latestTranscript = ""
    private var pendingTranscriptWorkItem: DispatchWorkItem?
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))

    private func currentGeneration() -> Int {
        stateLock.lock()
        defer { stateLock.unlock() }
        return generation
    }

    private func isCurrent(_ value: Int) -> Bool {
        currentGeneration() == value
    }

    func start(onText: @escaping (String) -> Void, onStatus: @escaping (String) -> Void) {
        stateLock.lock()
        generation += 1
        let current = generation
        stateLock.unlock()

        SFSpeechRecognizer.requestAuthorization { [weak self] speechStatus in
            guard let self, self.isCurrent(current) else { return }
            guard speechStatus == .authorized else {
                DispatchQueue.main.async {
                    guard self.isCurrent(current) else { return }
                    onStatus("Speech Recognition permission was not granted.")
                }
                return
            }
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
                guard let self, self.isCurrent(current) else { return }
                guard granted else {
                    DispatchQueue.main.async {
                        guard self.isCurrent(current) else { return }
                        onStatus("Microphone permission was not granted.")
                    }
                    return
                }
                self.startAudio(onText: onText, onStatus: onStatus, generation: current)
            }
        }
    }

    private func startAudio(onText: @escaping (String) -> Void,
                            onStatus: @escaping (String) -> Void,
                            generation: Int) {
        audioQueue.async { [weak self] in
            guard let self, self.isCurrent(generation) else { return }
            do {
                let audioRequest = SFSpeechAudioBufferRecognitionRequest()
                audioRequest.shouldReportPartialResults = true
                if self.recognizer?.supportsOnDeviceRecognition == true {
                    audioRequest.requiresOnDeviceRecognition = true
                }
                self.request = audioRequest
                let input = self.engine.inputNode
                let format = input.outputFormat(forBus: 0)
                input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                    audioRequest.append(buffer)
                }
                self.tapInstalled = true
                self.engine.prepare()
                guard self.isCurrent(generation) else {
                    self.cleanupAudio()
                    return
                }
                try self.engine.start()
                self.task = self.recognizer?.recognitionTask(with: audioRequest) { [weak self] result, error in
                    guard let self, self.isCurrent(generation) else { return }
                    if let result {
                        let text = result.bestTranscription.formattedString
                        let isFinal = result.isFinal
                        DispatchQueue.main.async {
                            guard self.isCurrent(generation) else { return }
                            self.pendingTranscriptWorkItem?.cancel()
                            self.latestTranscript = text
                            if isFinal {
                                onText(text)
                            } else {
                                // Wait for a short pause so a partial "approve" is not
                                // acted on before the user finishes saying "approved, wait".
                                let work = DispatchWorkItem { [weak self] in
                                    guard let self, self.isCurrent(generation),
                                          self.latestTranscript == text else { return }
                                    onText(text)
                                }
                                self.pendingTranscriptWorkItem = work
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
                            }
                        }
                    }
                    if let error {
                        DispatchQueue.main.async {
                            guard self.isCurrent(generation) else { return }
                            onStatus("Voice recognition stopped: \(error.localizedDescription)")
                        }
                        self.audioQueue.async { [weak self] in self?.cleanupAudio() }
                    }
                }
                DispatchQueue.main.async {
                    guard self.isCurrent(generation) else { return }
                    onStatus("Listening… say “Approved” or “Reject” while an action is pending.")
                }
            } catch {
                self.cleanupAudio()
                DispatchQueue.main.async {
                    guard self.isCurrent(generation) else { return }
                    onStatus("Could not start microphone: \(error.localizedDescription)")
                }
            }
        }
    }

    func stop() {
        stateLock.lock()
        generation += 1
        stateLock.unlock()
        DispatchQueue.main.async {
            self.pendingTranscriptWorkItem?.cancel()
            self.pendingTranscriptWorkItem = nil
            self.latestTranscript = ""
        }
        audioQueue.async { [weak self] in self?.cleanupAudio() }
    }

    private func cleanupAudio() {
        if engine.isRunning { engine.stop() }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
    }
}

final class VoiceOutputController {
    private let synthesizer = AVSpeechSynthesizer()
    func speak(_ text: String) {
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        synthesizer.speak(utterance)
    }
    func stop() { synthesizer.stopSpeaking(at: .immediate) }
}
