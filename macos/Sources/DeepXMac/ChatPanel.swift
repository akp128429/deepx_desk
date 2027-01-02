import SwiftUI

struct ChatPanel: View {
    @EnvironmentObject private var model: AssistantModel
    @State private var draft = ""

    private var messages: [String] { model.conversation }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 18, weight: .semibold)).foregroundColor(.cyan)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Chat with Jarvis").font(.headline)
                    Text(model.geminiConnected ? "Gemini Live · Connected" : (model.localModels.isRunning ? "On-device AI · Ready" : "Connect Gemini or start a local model"))
                        .font(.caption2).foregroundColor(.secondary)
                }
                Spacer()
                if model.isSpeaking { Label("Speaking", systemImage: "waveform").font(.caption).foregroundColor(.green) }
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
                            VStack(spacing: 10) {
                                Image(systemName: "sparkles").font(.system(size: 34)).foregroundColor(.secondary)
                                Text("Start a conversation").font(.title3.weight(.semibold))
                                Text("Ask a question, discuss your screen, or give Jarvis a Mac task.").font(.callout).foregroundColor(.secondary).multilineTextAlignment(.center)
                                HStack(spacing: 8) {
                                    suggestion("Summarize my current screen")
                                    suggestion("What can you help me with?")
                                }
                            }.frame(maxWidth: .infinity).padding(.top, 58)
                        } else {
                            ForEach(Array(messages.enumerated()), id: \.offset) { index, line in
                                ChatMessageRow(line: line).id(index)
                            }
                        }
                        if model.pendingAction != nil {
                            approvalCard
                        }
                    }.padding(16)
                }
                .onChange(of: messages.count) { count in
                    if count > 0 { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(count - 1, anchor: .bottom) } }
                }
            }
            Divider()
            HStack(alignment: .bottom, spacing: 10) {
                TextField("Message Jarvis…", text: $draft, axis: .vertical)
                    .lineLimit(1...5)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(send)
                Button(action: send) {
                    Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold))
                        .frame(width: 32, height: 32)
                }.buttonStyle(.borderedProminent).disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.padding(12)
            HStack(spacing: 12) {
                Button(model.isListening ? "Listening…" : "Dictate") { model.startListening() }.disabled(model.isListening || model.geminiConnected)
                Button("Stop dictation") { model.stopListening() }.disabled(!model.isListening)
                Button("Understand screen") { model.readScreen() }
                Spacer()
                Text(model.status).font(.caption2).foregroundColor(.secondary).lineLimit(1)
            }.padding(.horizontal, 14).padding(.bottom, 10)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.18), lineWidth: 1))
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
        Button(value) { draft = value; send() }.buttonStyle(.bordered)
    }

    private func send() {
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        model.command = value
        model.sendToGemini()
        draft = ""
    }
}

private struct ChatMessageRow: View {
    let line: String
    private var isUser: Bool { line.hasPrefix("You:") || line.hasPrefix("You ·") }
    private var isAudit: Bool { line.hasPrefix("ACTION AUDIT") || line.hasPrefix("APPROVED ·") || line.hasPrefix("REJECTED ·") || line.hasPrefix("CANCELLED ·") || line.hasPrefix("EXPIRED ·") || line.hasPrefix("UNDO ·") }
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
                if isUser { Spacer(minLength: 35) } else { Spacer(minLength: 35) }
            }.frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
        }
    }
}
