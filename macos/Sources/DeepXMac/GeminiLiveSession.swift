import AVFoundation
import Foundation
import Security

final class GeminiLiveSession: NSObject {
    private let queue = DispatchQueue(label: "ai.skydive.deepx.live", qos: .userInitiated)
    private var session: URLSession?
    private var socket: URLSessionWebSocketTask?
    private var audioEngine: AVAudioEngine?
    private var outputEngine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var outputFormat: AVAudioFormat?
    private var connected = false
    private var stopped = false
    private var onText: (String) -> Void = { _ in }
    private var onStatus: (String) -> Void = { _ in }
    private var onAudioActivity: (Bool) -> Void = { _ in }

    func connect(apiKey: String, model: String, systemPrompt: String,
                 onText: @escaping (String) -> Void,
                 onStatus: @escaping (String) -> Void,
                 onAudioActivity: @escaping (Bool) -> Void = { _ in }) {
        disconnect()
        self.onText = onText
        self.onStatus = onStatus
        self.onAudioActivity = onAudioActivity
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            onStatus("Gemini API key is required.")
            return
        }
        let endpoint = URL(string: "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent")!
        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 20
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        let urlSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        let task = urlSession.webSocketTask(with: request)
        self.session = urlSession
        self.socket = task
        self.stopped = false
        task.resume()
        receiveNext()
        let safeModel = model.hasPrefix("models/") ? model : "models/" + model
        let setup: [String: Any] = [
            "setup": [
                "model": safeModel,
                "generationConfig": [
                    "responseModalities": ["AUDIO"],
                    "speechConfig": ["voiceConfig": ["prebuiltVoiceConfig": ["voiceName": "Kore"]]]
                ],
                "systemInstruction": ["parts": [["text": systemPrompt]]],
                "realtimeInputConfig": [
                    "activityHandling": "START_OF_ACTIVITY_INTERRUPTS",
                    "automaticActivityDetection": ["disabled": false, "prefixPaddingMs": 60, "silenceDurationMs": 600]
                ],
                "inputAudioTranscription": [:],
                "outputAudioTranscription": [:],
                "contextWindowCompression": ["slidingWindow": [:]],
                "sessionResumption": KeychainStore.get("gemini.session.handle").map { ["handle": $0] } ?? [:]
            ]
        ]
        sendJSON(setup)
        onStatus("Connecting to Gemini Live…")
    }

    func sendText(_ text: String) {
        guard connected, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            onStatus("Gemini Live is not connected yet.")
            return
        }
        sendJSON(["realtimeInput": ["text": text]])
    }

    func disconnect() {
        stopped = true
        connected = false
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine = nil
        outputEngine?.stop()
        outputEngine = nil
        player?.stop()
        player = nil
        outputFormat = nil
        socket?.cancel(with: .normalClosure, reason: nil)
        socket = nil
        session?.invalidateAndCancel()
        session = nil
        onAudioActivity(false)
    }

    private func sendJSON(_ value: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: value),
              let text = String(data: data, encoding: .utf8) else { return }
        socket?.send(.string(text)) { [weak self] error in
            if let error { self?.onStatus("Gemini send error: \(error.localizedDescription)") }
        }
    }

    private func receiveNext() {
        guard !stopped, let socket else { return }
        socket.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(let error):
                self.connected = false
                self.onStatus("Gemini Live disconnected: \(error.localizedDescription)")
            case .success(let message):
                switch message {
                case .string(let text): self.handleFrame(Data(text.utf8))
                case .data(let data): self.handleFrame(data)
                @unknown default: break
                }
                self.receiveNext()
            }
        }
    }

    private func handleFrame(_ data: Data) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if root["setupComplete"] != nil {
            connected = true
            onStatus("Gemini Live connected. Speak naturally or send a message.")
            startMicrophone()
            return
        }
        if let error = root["error"] as? [String: Any] {
            onStatus("Gemini Live error: \(error["message"] as? String ?? "Unknown API error")")
            return
        }
        if let handle = (root["sessionResumptionUpdate"] as? [String: Any])?["newHandle"] as? String, !handle.isEmpty { KeychainStore.set(handle, for: "gemini.session.handle") }
        guard let content = root["serverContent"] as? [String: Any] else { return }
        if let input = content["inputTranscription"] as? [String: Any],
           let text = input["text"] as? String, !text.isEmpty {
            onText("You: " + text)
        }
        if let output = content["outputTranscription"] as? [String: Any],
           let text = output["text"] as? String, !text.isEmpty {
            onText("Jarvis: " + text)
        }
        if let turn = content["modelTurn"] as? [String: Any],
           let parts = turn["parts"] as? [[String: Any]] {
            for part in parts {
                if let inline = part["inlineData"] as? [String: Any],
                   let encoded = inline["data"] as? String,
                   let pcm = Data(base64Encoded: encoded) {
                    playPCM24k(pcm)
                }
                if let text = part["text"] as? String, !text.isEmpty {
                    onText("Jarvis: " + text)
                }
            }
        }
        if content["interrupted"] as? Bool == true {
            player?.stop()
            onAudioActivity(false)
        }
        if content["turnComplete"] as? Bool == true {
            onStatus("Gemini finished its response.")
        }
        if let handle = (root["sessionResumptionUpdate"] as? [String: Any])?["newHandle"] as? String {
            KeychainStore.set(handle, for: "gemini.session.handle")
        }
    }

    private func startMicrophone() {
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
            guard let self, granted else {
                self?.onStatus("Microphone permission is required for live voice.")
                return
            }
            self.queue.async { self.configureMicrophone() }
        }
    }

    private func configureMicrophone() {
        guard !stopped else { return }
        do {
            let engine = AVAudioEngine()
            let input = engine.inputNode
            let sourceFormat = input.outputFormat(forBus: 0)
            guard let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true),
                  let converter = AVAudioConverter(from: sourceFormat, to: target) else {
                onStatus("Could not configure 16 kHz microphone conversion.")
                return
            }
            input.installTap(onBus: 0, bufferSize: 2048, format: sourceFormat) { [weak self] buffer, _ in
                guard let self, self.connected, !self.stopped else { return }
                let ratio = 16000.0 / sourceFormat.sampleRate
                let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio + 64)
                guard let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
                var supplied = false
                var conversionError: NSError?
                converter.convert(to: output, error: &conversionError) { _, status in
                    if supplied { status.pointee = .noDataNow; return nil }
                    supplied = true
                    status.pointee = .haveData
                    return buffer
                }
                if conversionError == nil, output.frameLength > 0,
                   let channel = output.int16ChannelData {
                    let bytes = Data(bytes: channel[0], count: Int(output.frameLength) * 2)
                    let packet = ["realtimeInput": ["audio": ["mimeType": "audio/pcm;rate=16000", "data": bytes.base64EncodedString()]]] as [String: Any]
                    self.sendJSON(packet)
                }
            }
            engine.prepare()
            try engine.start()
            audioEngine = engine
            onStatus("Microphone streaming to Gemini Live.")
        } catch {
            onStatus("Microphone start failed: \(error.localizedDescription)")
        }
    }

    private func playPCM24k(_ data: Data) {
        guard data.count >= 2 else { return }
        if player == nil {
            let engine = AVAudioEngine()
            guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24000, channels: 1, interleaved: false) else { return }
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            do { try engine.start(); node.play() } catch { onStatus("Audio playback failed: \(error.localizedDescription)"); return }
            outputEngine = engine
            player = node
            outputFormat = format
        }
        guard let player, let format = outputFormat,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(data.count / 2)),
              let channel = buffer.floatChannelData?[0] else { return }
        let samples = data.count / 2
        data.withUnsafeBytes { raw in
            let input = raw.bindMemory(to: Int16.self)
            for i in 0..<samples { channel[i] = Float(Int16(littleEndian: input[i])) / 32768.0 }
        }
        buffer.frameLength = AVAudioFrameCount(samples)
        onAudioActivity(true)
        player.scheduleBuffer(buffer) { [weak self] in self?.onAudioActivity(false) }
        if !player.isPlaying { player.play() }
    }
}

extension GeminiLiveSession: URLSessionWebSocketDelegate {
    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        onStatus("Gemini secure WebSocket opened; waiting for setup.")
    }
    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        connected = false
        if !stopped { onStatus("Gemini Live socket closed (\(closeCode.rawValue)).") }
    }
}

enum KeychainStore {
    static func set(_ value: String, for key: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "ai.skydive.deepx.mac", kSecAttrAccount as String: key]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
    static func get(_ key: String) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "ai.skydive.deepx.mac", kSecAttrAccount as String: key, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
