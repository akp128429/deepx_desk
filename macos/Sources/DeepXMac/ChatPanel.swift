import SwiftUI
import Foundation

struct ChatPanel: View {
    @EnvironmentObject private var model: AssistantModel
    @State private var draft = ""
    @State private var isSending = false

    private var messages: [String] { model.conversation }
    private var hasAPIKey: Bool { !model.geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 19, weight: .semibold)).foregroundColor(.cyan)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Chat with Jarvis").font(.headline)
                    Text(connectionDescription).font(.caption2).foregroundColor(.secondary)
                }
                Spacer()
                if isSending { ProgressView().controlSize(.small) }
                if model.isSpeaking { Label("Speaking", systemImage: "waveform").font(.caption).foregroundColor(.green) }
                if !model.geminiConnected && hasAPIKey {
                    Button("Reconnect Live") { model.connectGemini() }
                        .buttonStyle(.bordered).disabled(isSending)
                }
                Button { model.clearConversationHistory() } label: {
                    Label("Clear chat", systemImage: "trash").labelStyle(.iconOnly)
                }.help("Clear local chat history")
                Button { model.stopAllActivity() } label: {
                    Label("Stop", systemImage: "stop.fill").labelStyle(.iconOnly)
                }.tint(.red).help("Stop voice, pending action, MCP and local model")
            }.padding(.horizontal, 14).padding(.vertical, 12)

            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if messages.isEmpty {
                            VStack(spacing: 12) {
                                Image(systemName: "sparkles").font(.system(size: 38)).foregroundColor(.secondary)
                                Text("Start a conversation").font(.title3.weight(.semibold))
                                Text("Ask questions, discuss your screen, or get help with your Mac.")
                                    .font(.callout).foregroundColor(.secondary).multilineTextAlignment(.center)
                                HStack(spacing: 8) {
                                    suggestion("What can you help me with?")
                                    suggestion("Explain what is on my screen")
                                }
                            }.frame(maxWidth: .infinity).padding(.top, 64)
                        } else {
                            ForEach(Array(messages.enumerated()), id: \.offset) { index, line in
                                ChatMessageRow(line: line).id(index)
                            }
                        }
                        if model.pendingAction != nil { approvalCard }
                        if isSending {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("Jarvis is thinking…").font(.caption).foregroundColor(.secondary)
                            }.padding(.leading, 28)
                        }
                    }.padding(16)
                }
                .onChange(of: messages.count) { count in
                    if count > 0 { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(count - 1, anchor: .bottom) } }
                }
            }
            Divider()
            HStack(alignment: .bottom, spacing: 10) {
                TextField("Message Jarvis…", text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(send)
                    .disabled(isSending)
                Button(action: send) {
                    Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold))
                        .frame(width: 34, height: 34)
                }.buttonStyle(.borderedProminent)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending)
            }.padding(12)
            HStack(spacing: 12) {
                Button(model.isListening ? "Listening…" : "Dictate") { model.startListening() }
                    .disabled(model.isListening || model.geminiConnected || isSending)
                Button("Stop dictation") { model.stopListening() }.disabled(!model.isListening)
                Button("Understand screen") { model.readScreen() }
                Spacer()
                Text(model.status).font(.caption2).foregroundColor(.secondary).lineLimit(2)
            }.padding(.horizontal, 14).padding(.bottom, 10)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.18), lineWidth: 1))
    }

    private var connectionDescription: String {
        if model.geminiConnected { return "Gemini Live · Voice connected" }
        if model.localModels.isRunning { return "On-device model · Private local chat" }
        if hasAPIKey { return "Gemini text chat available · Live voice disconnected" }
        return "Connect Gemini or start a local model to chat"
    }

    private var approvalCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Approval required", systemImage: "hand.raised.fill").font(.subheadline.bold()).foregroundColor(.orange)
            Text(model.pendingAction?.detail ?? "").font(.callout).textSelection(.enabled)
            HStack {
                Button("Cancel") { model.cancelPendingAction() }
                Button("Reject", role: .destructive) { model.rejectPendingAction() }
                Button("Approve once") { model.approvePendingAction() }.buttonStyle(.borderedProminent)
            }
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.orange.opacity(0.09)).clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func suggestion(_ value: String) -> some View {
        Button(value) { send(value) }.buttonStyle(.bordered)
    }

    private func send() { send(draft) }

    private func send(_ raw: String) {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !isSending else { return }

        if model.geminiConnected || (model.localModels.isRunning && !isDesktopCommand(value)) {
            model.command = value
            model.sendToGemini()
            draft = ""
            return
        }

        if isDesktopCommand(value) {
            model.command = value
            model.submitCommand()
            draft = ""
            return
        }

        guard hasAPIKey else {
            model.status = "Chat is not connected. Add a Gemini API key and press Reconnect Live, or start a downloaded local model."
            return
        }

        model.appendConversation("You: " + value)
        draft = ""
        isSending = true
        model.status = "Gemini Live is offline. Sending this message through Gemini 3.8 Flash text chat…"
        let history = Array(model.conversation.suffix(24))
        let key = model.geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        Task { await sendTextFallback(history: history, apiKey: key) }
    }

    private func isDesktopCommand(_ value: String) -> Bool {
        let lower = value.lowercased()
        return ["open ", "click ", "type ", "press ", "set ", "create folder ", "copy ", "move ", "trash ", "list ", "read file ", "open path ", "screen", "read screen", "tree", "inspect "].contains { lower.hasPrefix($0) }
    }

    private func sendTextFallback(history: [String], apiKey: String) async {
        var contents: [[String: Any]] = []
        for line in history {
            let role: String
            if line.hasPrefix("You:") || line.hasPrefix("You ·") { role = "user" }
            else if line.hasPrefix("Jarvis:") || line.hasPrefix("Jarvis (local):") || line.hasPrefix("Jarvis ·") { role = "model" }
            else { continue }

            let text: String
            if let range = line.range(of: ": ") { text = String(line[range.upperBound...]) }
            else if let range = line.range(of: " · ") { text = String(line[range.upperBound...]) }
            else { text = line }
            guard !text.isEmpty else { continue }

            if contents.last?["role"] as? String == role {
                var parts = contents[contents.count - 1]["parts"] as? [[String: Any]] ?? []
                parts.append(["text": text])
                contents[contents.count - 1]["parts"] = parts
            } else {
                contents.append(["role": role, "parts": [["text": text]]])
            }
        }

        guard contents.last?["role"] as? String == "user" else {
            await finishFallback(error: "No user message was available to send.")
            return
        }

        let systemText = "You are DeepX Jarvis, a helpful desktop AI assistant. Answer in the user's language. This is text-chat fallback while Gemini Live voice is disconnected. You cannot execute Mac actions or call desktop tools in this mode; do not claim that you opened, clicked, typed, changed, or deleted anything. For Mac-control requests, explain that Live connection must be restored and that consequential actions require user approval."
        let payload: [String: Any] = [
            "systemInstruction": ["parts": [["text": systemText]]],
            "contents": contents,
            "generationConfig": ["maxOutputTokens": 1536]
        ]

        do {
            let endpoint = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash:generateContent")!
            var request = URLRequest(url: endpoint)
            request.httpMethod = "POST"
            request.timeoutInterval = 60
            request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: payload)
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw NSError(domain: "DeepXGeminiChat", code: -1, userInfo: [NSLocalizedDescriptionKey: "Gemini returned an invalid HTTP response."])
            }
            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            guard (200...299).contains(http.statusCode) else {
                let errorObject = object?["error"] as? [String: Any]
                let message = errorObject?["message"] as? String ?? String(data: data, encoding: .utf8) ?? "Unknown provider error"
                throw NSError(domain: "DeepXGeminiChat", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Gemini HTTP \(http.statusCode): \(message)"])
            }
            let candidates = object?["candidates"] as? [[String: Any]] ?? []
            let content = candidates.first?["content"] as? [String: Any]
            let parts = content?["parts"] as? [[String: Any]] ?? []
            let answer = parts.compactMap { $0["text"] as? String }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !answer.isEmpty else {
                throw NSError(domain: "DeepXGeminiChat", code: -2, userInfo: [NSLocalizedDescriptionKey: "Gemini returned no text. Check the model response and API access."])
            }
            await MainActor.run {
                model.appendConversation("Jarvis: " + answer)
                model.status = "Gemini text reply received. Live voice remains disconnected."
                isSending = false
            }
        } catch {
            await finishFallback(error: error.localizedDescription)
        }
    }

    @MainActor
    private func finishFallback(error: String) {
        model.status = "Gemini chat failed: " + error
        model.appendConversation("Jarvis (error): " + error)
        isSending = false
    }
}

private struct ChatMessageRow: View {
    let line: String
    private var isUser: Bool { line.hasPrefix("You:") || line.hasPrefix("You ·") }
    private var isAudit: Bool {
        line.hasPrefix("ACTION AUDIT") || line.hasPrefix("APPROVED ·") || line.hasPrefix("REJECTED ·") ||
        line.hasPrefix("CANCELLED ·") || line.hasPrefix("EXPIRED ·") || line.hasPrefix("UNDO ·")
    }
    private var bodyText: String {
        if let range = line.range(of: ": ") { return String(line[range.upperBound...]) }
        if let range = line.range(of: " · ") { return String(line[range.upperBound...]) }
        return line
    }
    var body: some View {
        if isAudit {
            Text(line).font(.caption2).foregroundColor(.secondary).frame(maxWidth: .infinity).padding(.vertical, 3)
        } else {
            HStack(alignment: .top, spacing: 8) {
                if !isUser { Image(systemName: "sparkles").foregroundColor(.cyan).padding(.top, 5) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(isUser ? "You" : "Jarvis").font(.caption2.weight(.semibold)).foregroundColor(isUser ? .white.opacity(0.85) : .secondary)
                    Text(bodyText).font(.system(.body, design: .rounded)).textSelection(.enabled)
                }.padding(11)
                    .foregroundColor(isUser ? .white : .primary)
                    .background(isUser ? Color.accentColor : Color.secondary.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                Spacer(minLength: 35)
            }.frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
        }
    }
}
