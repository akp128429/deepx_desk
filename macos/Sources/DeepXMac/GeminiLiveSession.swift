import AVFoundation
import Foundation
import Security

final class GeminiLiveSession: NSObject {
    private let queue = DispatchQueue(label: "ai.skydive.deepx.live", qos: .userInitiated)
    private var session: URLSession?
    private var socket: URLSessionWebSocketTask?
    private var pendingSetupMessage: [String: Any]?
    private var audioEngine: AVAudioEngine?
    private var outputEngine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var outputFormat: AVAudioFormat?
    private var connected = false
    private var stopped = false
    private var reconnectScheduled = false
    private var reconnectAttempts = 0
    private var connectionGeneration = 0
    private var automaticReconnectInProgress = false
    private var savedAPIKey = ""
    private var savedModel = ""
    private var savedVoiceName = "Kore"
    private var savedSystemPrompt = ""
    private var onText: (String) -> Void = { _ in }
    private var onUserTranscript: (String) -> Void = { _ in }
    private var onStatus: (String) -> Void = { _ in }
    private var onAudioActivity: (Bool) -> Void = { _ in }
    private var onAudioLevel: (Float) -> Void = { _ in }
    private var onToolCall: (String, [String: Any], String?) -> Void = { _, _, _ in }

    func connect(apiKey: String, model: String, voiceName: String = "Kore", systemPrompt: String,
                 onText: @escaping (String) -> Void,
                 onStatus: @escaping (String) -> Void,
                 onAudioActivity: @escaping (Bool) -> Void = { _ in },
                 onAudioLevel: @escaping (Float) -> Void = { _ in },
                 onUserTranscript: @escaping (String) -> Void = { _ in },
                 onToolCall: @escaping (String, [String: Any], String?) -> Void = { _, _, _ in }) {
        if !automaticReconnectInProgress { reconnectAttempts = 0 }
        disconnect()
        savedAPIKey = apiKey
        savedModel = model
        savedVoiceName = voiceName
        savedSystemPrompt = systemPrompt
        self.onText = onText
        self.onStatus = onStatus
        self.onAudioActivity = onAudioActivity
        self.onAudioLevel = onAudioLevel
        self.onUserTranscript = onUserTranscript
        self.onToolCall = onToolCall
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            onStatus("Gemini API key is required.")
            return
        }
        // Gemini Developer API authenticates raw Live WebSockets with ?key=... .
        // x-goog-api-key is not the documented handshake mechanism for this endpoint.
        var endpointComponents = URLComponents(string: "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent")!
        endpointComponents.queryItems = [URLQueryItem(name: "key", value: apiKey)]
        guard let endpoint = endpointComponents.url else {
            onStatus("Gemini Live URL could not be created. Check the API key format.")
            return
        }
        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 30
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        let urlSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        let task = urlSession.webSocketTask(with: request)
        self.session = urlSession
        self.socket = task
        self.stopped = false
        let safeModel = model.hasPrefix("models/") ? model : "models/" + model
        let setup: [String: Any] = [
            "setup": [
                "model": safeModel,
                "generationConfig": [
                    "responseModalities": ["AUDIO"],
                    "speechConfig": ["voiceConfig": ["prebuiltVoiceConfig": ["voiceName": voiceName]]]
                ],
                "systemInstruction": ["parts": [["text": systemPrompt]]],
                "realtimeInputConfig": [
                    "activityHandling": "START_OF_ACTIVITY_INTERRUPTS",
                    "automaticActivityDetection": ["disabled": false, "prefixPaddingMs": 60, "silenceDurationMs": 600]
                ],
                "tools": [["functionDeclarations": [
                    ["name":"open_app","description":"Prepare opening a named installed Mac application. User approval is required.","parameters":["type":"OBJECT","properties":["app_name":["type":"STRING"]],"required":["app_name"]]],
                    ["name":"open_url","description":"Prepare opening a validated http or https URL in the default browser. User approval is required.","parameters":["type":"OBJECT","properties":["url":["type":"STRING"]],"required":["url"]]],
                    ["name":"inspect_browser_page","description":"Inspect the active Safari or Chrome tab title and URL. macOS Automation permission may be requested.","parameters":["type":"OBJECT","properties":[:]]],
                    ["name":"extract_browser_page","description":"Read up to 12,000 characters of visible page text from the active Safari or Chrome tab. Does not click or submit forms.","parameters":["type":"OBJECT","properties":[:]]],
                    ["name":"list_browser_tabs","description":"List open tabs across Safari or Chrome windows, with window and tab indexes.","parameters":["type":"OBJECT","properties":[:]]],
                    ["name":"select_browser_tab","description":"Prepare selecting a browser tab by 1-based window and tab indexes. User approval is required.","parameters":["type":"OBJECT","properties":["window_index":["type":"INTEGER"],"tab_index":["type":"INTEGER"]],"required":["window_index","tab_index"]]],
                    ["name":"inspect_browser_forms","description":"Inspect visible non-password form controls in the active browser tab. Never expose password or file input values.","parameters":["type":"OBJECT","properties":[:]]],
                    ["name":"fill_browser_form","description":"Prepare filling browser form controls using CSS selectors and values. Password, file, hidden and disabled fields are blocked. User approval is required.","parameters":["type":"OBJECT","properties":["fields":["type":"OBJECT"]],"required":["fields"]]],
                    ["name":"submit_browser_form","description":"Prepare submitting a validated browser form selected by CSS selector. User approval is required; inspect the result after submission.","parameters":["type":"OBJECT","properties":["selector":["type":"STRING"]],"required":["selector"]]],
                    ["name":"click_screen","description":"Prepare clicking a screen coordinate. User approval is required.","parameters":["type":"OBJECT","properties":["x":["type":"NUMBER"],"y":["type":"NUMBER"]],"required":["x","y"]]],
                    ["name":"right_click_screen","description":"Prepare a right click at a screen coordinate. User approval is required.","parameters":["type":"OBJECT","properties":["x":["type":"NUMBER"],"y":["type":"NUMBER"]],"required":["x","y"]]],
                    ["name":"double_click_screen","description":"Prepare a double click at a screen coordinate. User approval is required.","parameters":["type":"OBJECT","properties":["x":["type":"NUMBER"],"y":["type":"NUMBER"]],"required":["x","y"]]],
                    ["name":"drag_screen","description":"Prepare dragging from a start coordinate to an end coordinate. User approval is required.","parameters":["type":"OBJECT","properties":["x1":["type":"NUMBER"],"y1":["type":"NUMBER"],"x2":["type":"NUMBER"],"y2":["type":"NUMBER"]],"required":["x1","y1","x2","y2"]]],
                    ["name":"scroll_screen","description":"Prepare a vertical scroll. User approval is required.","parameters":["type":"OBJECT","properties":["delta_y":["type":"INTEGER"]],"required":["delta_y"]]],
                    ["name":"press_key","description":"Prepare pressing a supported key or safe command shortcut. User approval is required.","parameters":["type":"OBJECT","properties":["key":["type":"STRING"]],"required":["key"]]],
                    ["name":"type_text","description":"Prepare typing text into the focused app. User approval is required.","parameters":["type":"OBJECT","properties":["text":["type":"STRING"]],"required":["text"]]],
                    ["name":"press_element","description":"Prepare pressing an exact accessibility element in the frontmost app. User approval is required.","parameters":["type":"OBJECT","properties":["target":["type":"STRING"]],"required":["target"]]],
                    ["name":"set_element_value","description":"Prepare setting an accessibility text field. User approval is required.","parameters":["type":"OBJECT","properties":["target":["type":"STRING"],"value":["type":"STRING"]],"required":["target","value"]]],
                    ["name":"read_screen","description":"Capture and OCR the visible screen after the user requests screen understanding.","parameters":["type":"OBJECT","properties":[:]]],
                    ["name":"list_directory","description":"List a local directory, skipping hidden files.","parameters":["type":"OBJECT","properties":["path":["type":"STRING"]],"required":["path"]]],
                    ["name":"read_text_file","description":"Read a local UTF-8 text file up to 1 MB, excluding credential locations.","parameters":["type":"OBJECT","properties":["path":["type":"STRING"]],"required":["path"]]],
                    ["name":"inspect_accessibility_tree","description":"Read bounded accessibility controls from the frontmost app.","parameters":["type":"OBJECT","properties":[:]]],
                    ["name":"inspect_focus","description":"Read the currently focused accessibility element.","parameters":["type":"OBJECT","properties":[:]]],
                    ["name":"remember_fact","description":"Propose saving a useful user fact to local memory. User approval is required.","parameters":["type":"OBJECT","properties":["fact":["type":"STRING"]],"required":["fact"]]],
                    ["name":"recall_memory","description":"Search locally saved user memories.","parameters":["type":"OBJECT","properties":["query":["type":"STRING"]],"required":["query"]]],
                    ["name":"search_past_chats","description":"Search local conversation history.","parameters":["type":"OBJECT","properties":["query":["type":"STRING"]],"required":["query"]]],
                    ["name":"forget_memory","description":"Propose deleting one exact saved memory. User approval is required.","parameters":["type":"OBJECT","properties":["exact_fact":["type":"STRING"]],"required":["exact_fact"]]],
                    ["name":"open_path","description":"Prepare opening a local file or folder. User approval is required.","parameters":["type":"OBJECT","properties":["path":["type":"STRING"]],"required":["path"]]],
                    ["name":"create_folder","description":"Prepare creating a local folder. User approval is required.","parameters":["type":"OBJECT","properties":["path":["type":"STRING"]],"required":["path"]]],
                    ["name":"copy_item","description":"Prepare copying a local item without overwriting. User approval is required.","parameters":["type":"OBJECT","properties":["source":["type":"STRING"],"destination":["type":"STRING"]],"required":["source","destination"]]],
                    ["name":"move_item","description":"Prepare moving a local item without overwriting. User approval is required.","parameters":["type":"OBJECT","properties":["source":["type":"STRING"],"destination":["type":"STRING"]],"required":["source","destination"]]],
                    ["name":"trash_item","description":"Prepare moving a local item to Trash. User approval is required.","parameters":["type":"OBJECT","properties":["path":["type":"STRING"]],"required":["path"]]]
                ]]],
                "inputAudioTranscription": [:],
                "outputAudioTranscription": [:],
                "contextWindowCompression": ["slidingWindow": [:]],
                "sessionResumption": KeychainStore.get("gemini.session.handle").map { ["handle": $0] } ?? [:]
            ]
        ]
        pendingSetupMessage = setup
        task.resume()
        receiveNext()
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
        reconnectScheduled = false
        pendingSetupMessage = nil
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
        onAudioLevel(0)
    }

    func sendToolResponse(id: String?, name: String, result: String) {
        var response: [String: Any] = ["name": name, "response": ["result": result]]
        if let id { response["id"] = id }
        sendJSON(["toolResponse": ["functionResponses": [response]]])
    }

    private func scheduleReconnect(reason: String) {
        guard !stopped, !reconnectScheduled, !savedAPIKey.isEmpty, reconnectAttempts < 6 else {
            if reconnectAttempts >= 6 && !stopped {
                onStatus("Gemini reconnect limit reached. Reconnect manually.")
            }
            return
        }
        reconnectScheduled = true
        reconnectAttempts += 1
        let delay = min(pow(2.0, Double(reconnectAttempts - 1)), 30.0)
        onStatus("\(reason) Reconnecting in \(Int(delay))s (attempt \(reconnectAttempts)/6)…")
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, !self.stopped, self.reconnectScheduled else { return }
            self.reconnectScheduled = false
            self.automaticReconnectInProgress = true
            self.connect(
                apiKey: self.savedAPIKey,
                model: self.savedModel,
                voiceName: self.savedVoiceName,
                systemPrompt: self.savedSystemPrompt,
                onText: self.onText,
                onStatus: self.onStatus,
                onAudioActivity: self.onAudioActivity,
                onAudioLevel: self.onAudioLevel,
                onUserTranscript: self.onUserTranscript,
                onToolCall: self.onToolCall
            )
            self.automaticReconnectInProgress = false
        }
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
            guard let self, self.socket === socket, !self.stopped else { return }
            switch result {
            case .failure(let error):
                self.connected = false
                self.onAudioActivity(false)
                self.onAudioLevel(0)
                let responseCode = (socket.response as? HTTPURLResponse)?.statusCode
                let detail = (responseCode.map { "HTTP \($0): " } ?? "") + error.localizedDescription
                let lower = detail.lowercased()
                if responseCode == 400 || responseCode == 401 || responseCode == 403 || responseCode == 404 ||
                   lower.contains("401") || lower.contains("403") || lower.contains("unauthorized") ||
                   lower.contains("invalid api key") || lower.contains("permission denied") {
                    self.stopped = true
                    self.socket?.cancel(with: .goingAway, reason: nil)
                    self.socket = nil
                    self.session?.invalidateAndCancel()
                    self.session = nil
                    self.onStatus("Gemini authentication/model access failed: \(detail). Check the API key, selected model and Live API access in Google AI Studio. Automatic retries stopped.")
                } else {
                    self.scheduleReconnect(reason: "Gemini Live disconnected: \(detail)")
                }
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
            connectionGeneration += 1
            let generation = connectionGeneration
            queue.asyncAfter(deadline: .now() + 30) { [weak self] in
                guard let self, self.connected, self.connectionGeneration == generation else { return }
                self.reconnectAttempts = 0
                self.onStatus("Gemini Live connection stable. Automatic reconnect budget reset.")
            }
            reconnectScheduled = false
            onStatus("Gemini Live connected. Speak naturally or send a message.")
            startMicrophone()
            return
        }
        if let goAway = root["goAway"] as? [String: Any] {
            let remaining = goAway["timeLeft"] as? String ?? "unknown"
            scheduleReconnect(reason: "Gemini server requested session rotation (GoAway; time left: \(remaining)).")
            return
        }
        if let error = root["error"] as? [String: Any] {
            let message = error["message"] as? String ?? "Unknown API error"
            let code = (error["code"] as? NSNumber)?.stringValue ?? (error["status"] as? String ?? "unknown")
            let lower = (message + " " + code).lowercased()
            if lower.contains("unavailable") || lower.contains("timeout") || lower.contains("internal") || lower.contains("overloaded") || lower.contains("resource_exhausted") || lower.contains("429") || lower.contains("503") {
                onStatus("Gemini temporary service error (\(code)): \(message)")
                scheduleReconnect(reason: "Temporary Gemini service error.")
            } else {
                stopped = true
                connected = false
                audioEngine?.stop()
                audioEngine = nil
                socket?.cancel(with: .goingAway, reason: nil)
                socket = nil
                session?.invalidateAndCancel()
                session = nil
                onStatus("Gemini rejected the Live session (\(code)): \(message). Check the API key, model access and Live API availability.")
            }
            return
        }
        if let handle = (root["sessionResumptionUpdate"] as? [String: Any])?["newHandle"] as? String, !handle.isEmpty { KeychainStore.set(handle, for: "gemini.session.handle") }
        if let call = root["toolCall"] as? [String: Any], let calls = call["functionCalls"] as? [[String: Any]] {
            for item in calls {
                let name = item["name"] as? String ?? ""
                let args = item["args"] as? [String: Any] ?? [:]
                let id = item["id"] as? String
                if !name.isEmpty { onToolCall(name, args, id) }
            }
            return
        }
        guard let content = root["serverContent"] as? [String: Any] else { return }
        if let input = content["inputTranscription"] as? [String: Any],
           let text = input["text"] as? String, !text.isEmpty {
            onText("You: " + text)
            onUserTranscript(text)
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
            onAudioLevel(0)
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
        var energy: Double = 0
        data.withUnsafeBytes { raw in
            let input = raw.bindMemory(to: Int16.self)
            for i in 0..<samples {
                let sample = Float(Int16(littleEndian: input[i])) / 32768.0
                channel[i] = sample
                energy += Double(sample * sample)
            }
        }
        buffer.frameLength = AVAudioFrameCount(samples)
        let rms = samples > 0 ? Float(sqrt(energy / Double(samples))) : 0
        onAudioActivity(true)
        onAudioLevel(min(1, rms * 5.5))
        player.scheduleBuffer(buffer) { [weak self] in
            self?.onAudioActivity(false)
            self?.onAudioLevel(0)
        }
        if !player.isPlaying { player.play() }
    }
}

extension GeminiLiveSession: URLSessionWebSocketDelegate {
    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        guard self.socket === webSocketTask, !stopped else { return }
        onStatus("Gemini secure WebSocket opened; sending Live session setup…")
        guard let setup = pendingSetupMessage else {
            onStatus("Gemini setup payload is missing. Press Reconnect.")
            return
        }
        pendingSetupMessage = nil
        sendJSON(setup)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let webSocketTask = task as? URLSessionWebSocketTask,
              self.socket === webSocketTask, !stopped, let error else { return }
        let httpStatus = (webSocketTask.response as? HTTPURLResponse)?.statusCode
        let detail = (httpStatus.map { "HTTP \($0): " } ?? "") + error.localizedDescription
        if httpStatus == 400 || httpStatus == 401 || httpStatus == 403 || httpStatus == 404 {
            stopped = true
            connected = false
            onStatus("Gemini connection rejected (\(detail)). Check the API key, selected model and Live API access. No automatic retry will be made for this error.")
        } else {
            scheduleReconnect(reason: "Gemini WebSocket transport failed: \(detail).")
        }
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        guard self.socket === webSocketTask, !stopped else { return }
        connected = false
        scheduleReconnect(reason: "Gemini Live socket closed (\(closeCode.rawValue)).")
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
    static func delete(_ key: String) {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "ai.skydive.deepx.mac", kSecAttrAccount as String: key]
        SecItemDelete(query as CFDictionary)
    }

    static func get(_ key: String) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "ai.skydive.deepx.mac", kSecAttrAccount as String: key, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
