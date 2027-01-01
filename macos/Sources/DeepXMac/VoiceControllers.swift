import AVFoundation
import Speech
import Foundation

final class VoiceInputController {
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))

    func start(onText: @escaping (String) -> Void, onStatus: @escaping (String) -> Void) {
        SFSpeechRecognizer.requestAuthorization { [weak self] speechStatus in
            guard let self else { return }
            guard speechStatus == .authorized else {
                DispatchQueue.main.async { onStatus("Speech Recognition permission was not granted.") }
                return
            }
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                guard granted else {
                    DispatchQueue.main.async { onStatus("Microphone permission was not granted.") }
                    return
                }
                self.startAudio(onText: onText, onStatus: onStatus)
            }
        }
    }

    private func startAudio(onText: @escaping (String) -> Void, onStatus: @escaping (String) -> Void) {
        do {
            let audioRequest = SFSpeechAudioBufferRecognitionRequest()
            audioRequest.shouldReportPartialResults = true
            if recognizer?.supportsOnDeviceRecognition == true {
                audioRequest.requiresOnDeviceRecognition = true
            }
            request = audioRequest
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                audioRequest.append(buffer)
            }
            engine.prepare()
            try engine.start()
            task = recognizer?.recognitionTask(with: audioRequest) { result, error in
                if let result {
                    let text = result.bestTranscription.formattedString
                    DispatchQueue.main.async { onText(text) }
                }
                if let error {
                    DispatchQueue.main.async { onStatus("Voice recognition stopped: \(error.localizedDescription)") }
                }
            }
            DispatchQueue.main.async { onStatus("Listening… select Stop when finished.") }
        } catch {
            DispatchQueue.main.async { onStatus("Could not start microphone: \(error.localizedDescription)") }
            stop()
        }
    }

    func stop() {
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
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
