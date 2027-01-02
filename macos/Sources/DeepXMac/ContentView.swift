import SwiftUI
import AppKit

struct ContentView: View {
 @EnvironmentObject private var model: AssistantModel
 @State private var confirmDeleteMemories = false
 @State private var confirmClearChats = false
 @State private var editingMemoryOld = ""
 @State private var editingMemoryNew = ""
 @State private var confirmUndo = false
 @State private var memoryPendingDelete = ""
 @State private var confirmDeleteOneMemory = false
 @State private var newSkillName = ""
 @State private var newSkillInstructions = ""
 @State private var skillTask = ""
 var body: some View {
  VStack(spacing: 0) {
   HStack(spacing: 12) {
    Image(systemName: "sparkles").font(.system(size: 26, weight: .semibold)).foregroundColor(.cyan)
    VStack(alignment: .leading, spacing: 2) { Text("DEEPX JARVIS").font(.headline); Text("Mac desktop assistant · Intel build").font(.caption).foregroundColor(.secondary) }
    Spacer(); Text("APPROVAL-GATED CONTROL").font(.caption2).foregroundColor(.secondary)
   }.padding(20)
   Divider()
   CompanionGallery().padding(.horizontal, 22).padding(.vertical, 14)
   Divider()
   ScrollView {
    VStack(alignment: .leading, spacing: 18) {
     HStack(alignment: .top, spacing: 18) {
      VStack(alignment: .leading, spacing: 12) {
       Text("Your Mac, under your control").font(.title2.bold())
       Label("Accessibility: " + (model.accessibilityGranted ? "enabled" : "required"), systemImage: "hand.raised").font(.caption)
       Label("Screen Recording: " + (model.screenRecordingGranted ? "enabled" : "required"), systemImage: "rectangle.dashed.badge.record").font(.caption)
       Label("Microphone: " + (model.microphoneGranted ? "enabled" : "required"), systemImage: "mic").font(.caption)
       HStack { Button("Request permissions") { model.requestPermissions() }; Button("Check permissions") { model.refreshPermissions() } }
       Toggle("Remember approval for routine navigation", isOn: $model.trustRoutineActions).toggleStyle(.switch)
       Text("When enabled, app launch, browser navigation, opening files, scrolling and safe navigation keys run without repeat prompts. Other action types can be remembered individually after you approve them. Typing, clicks, Trash and memory deletion always require fresh approval.").font(.caption2).foregroundColor(.secondary)
       Text("Voice approval works from Dictate mode or Gemini Live input transcription. Say approve, reject, or approve always while an action is waiting.").font(.caption2).foregroundColor(.secondary)
       HStack {
        Text("Remembered action types: \(model.rememberedActionCategories.count)").font(.caption2).foregroundColor(.secondary)
        Button("Revoke remembered approvals", role: .destructive) { model.clearRememberedApprovals() }
       }
       Button { model.readScreen() } label: { Label("Understand current screen", systemImage: "viewfinder") }.buttonStyle(.borderedProminent)
       Text("Status").font(.headline); Text(model.status).font(.callout).foregroundColor(.secondary).textSelection(.enabled)
      }.frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .leading, spacing: 10) {
       Text("Command").font(.headline)
       TextField("Ask Jarvis · open Safari · press Send · tree · open path ~/Downloads", text: $model.command).textFieldStyle(.roundedBorder).onSubmit { model.sendToGemini() }
       HStack {
        Button("Send") { model.sendToGemini() }.buttonStyle(.borderedProminent)
        Button(model.isListening ? "Listening…" : "Dictate") { model.startListening() }.disabled(model.isListening || model.geminiConnected)
        Button("Stop dictation") { model.stopListening() }.disabled(!model.isListening)
        Button("Speak status") { model.speakStatus() }
        Button("Stop all", role: .destructive) { model.stopAllActivity() }
       }
       if let pending = model.pendingAction {
        Divider()
        Text("Approval required").font(.headline).foregroundColor(.orange)
        Text(pending.detail).textSelection(.enabled)
        HStack {
         Button("Cancel action") { model.cancelPendingAction() }
         Button("Reject") { model.rejectPendingAction() }
         Button("Approve once") { model.approvePendingAction() }.buttonStyle(.borderedProminent)
         if model.canRememberPendingAction {
          Button("Approve & remember this type") { model.approveAndRememberPendingAction() }
         }
        }
        Text("Voice: say “approve” / “haan manzoor” once, or “approve always” to remember this eligible action type. Sensitive actions such as typing, clicks, Trash and memory deletion always need fresh approval.")
         .font(.caption2).foregroundColor(.secondary)
       }
      }.frame(width: 390, alignment: .leading)
     }
     Divider()
     VStack(alignment: .leading, spacing: 8) {
      HStack { Text("Gemini Live voice").font(.headline); Spacer(); Text(model.geminiConnected ? "CONNECTED" : "DISCONNECTED").font(.caption2).foregroundColor(model.geminiConnected ? .green : .secondary) }
      SecureField("Google Gemini API key (stored in macOS Keychain)", text: $model.geminiAPIKey)
      Picker("Gemini Live model", selection: $model.geminiModel) {
       Text("Gemini 3.8 Live · Recommended").tag("gemini-3.8-live")
       Text("Gemini Live 2.5 Flash Native Audio").tag("gemini-live-2.5-flash-native-audio")
      }.frame(maxWidth: 560)
      Picker("Assistant voice", selection: $model.geminiVoice) {
       ForEach(["Zephyr","Kore","Orus","Autonoe","Umbriel","Erinome","Laomedeia","Schedar","Achird","Sadachbia","Puck","Fenrir","Aoede","Enceladus","Algieba","Algenib","Achernar","Gacrux","Zubenelgenubi","Sadaltager","Charon","Leda","Callirrhoe","Iapetus","Despina","Rasalgethi","Alnilam","Pulcherrima","Vindemiatrix","Sulafat"], id: \\.self) { voice in Text(voice).tag(voice) }
      }.frame(maxWidth: 560)
      Text("Voice selection is applied on the next connection.").font(.caption2).foregroundColor(.secondary)
      HStack {
       Button("Connect live voice") { model.connectGemini() }.buttonStyle(.borderedProminent)
       Button("Disconnect") { model.disconnectGemini() }.disabled(!model.geminiConnected)
      }
      Text("Live microphone audio streams to Gemini; spoken replies play through your Mac. A Google API key and microphone permission are required.").font(.caption).foregroundColor(.secondary)
      ScrollView {
       VStack(alignment: .leading, spacing: 5) {
        ForEach(Array(model.conversation.suffix(12).enumerated()), id: \.offset) { _, line in
         Text(line).font(.system(.caption, design: .rounded)).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
        }
       }.padding(8)
      }.frame(height: 110).background(Color.secondary.opacity(0.07)).clipShape(RoundedRectangle(cornerRadius: 8))
     }
     Divider()
     VStack(alignment: .leading, spacing: 9) {
      HStack { Text("On-device AI models").font(.headline); Spacer(); Text(model.localModels.isRunning ? "LOCAL · RUNNING" : "LOCAL · STOPPED").font(.caption2).foregroundColor(model.localModels.isRunning ? .green : .secondary) }
      Text("Qwen, Meta Llama and Gemma run locally through the bundled Intel llama.cpp CPU runtime. Model weights are downloaded only when you choose them.")
       .font(.caption).foregroundColor(.secondary)
      Picker("Local model", selection: Binding(get: { model.localModels.selectedModelID }, set: { model.localModels.select($0) })) {
       ForEach(LocalModelOption.catalog) { option in
        Text("\(option.family) — \(option.title) (\(option.approximateGB))").tag(option.id)
       }
      }.frame(maxWidth: 560)
      HStack {
       Button("Download model") { model.localModels.downloadSelectedModel() }
        .disabled(model.localModels.isDownloading || LocalModelOption.catalog.first(where: { $0.id == model.localModels.selectedModelID }).map { model.localModels.isDownloaded($0) } ?? true)
       Button("Start local AI") { model.localModels.start() }
        .disabled(model.localModels.isRunning || model.localModels.isDownloading)
       Button("Stop local AI") { model.localModels.stop() }.disabled(!model.localModels.isRunning)
      }
      if model.localModels.isDownloading { ProgressView(value: model.localModels.downloadProgress).frame(maxWidth: 560) }
      Text(model.localModels.status).font(.caption).foregroundColor(.secondary).textSelection(.enabled)
      Text("When Gemini Live is disconnected, normal chat uses the running local model. Desktop-control commands still use the approval workflow. Local inference is CPU-only and may respond slowly on 8 GB Intel Macs.")
       .font(.caption2).foregroundColor(.secondary)
     }
     Divider()
     VStack(alignment: .leading, spacing: 10) {
      HStack { Text("Skills · Learn reusable workflows").font(.headline); Spacer(); Text("\(model.skills.count) saved").font(.caption2).foregroundColor(.secondary) }
      Text("Create reusable instructions once, then run them with Gemini Live or a local Qwen/Llama/Gemma model. Skills are stored on this Mac; they do not retrain model weights or bypass action approvals.")
       .font(.caption).foregroundColor(.secondary)
      TextField("Skill name (e.g. Daily research summary)", text: $newSkillName).textFieldStyle(.roundedBorder)
      Text("Skill instructions").font(.caption).foregroundColor(.secondary)
      TextEditor(text: $newSkillInstructions).frame(minHeight: 75, maxHeight: 120).overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.25)))
      HStack {
       Button("Save skill") { model.saveSkill(name: newSkillName, instructions: newSkillInstructions); newSkillName = ""; newSkillInstructions = "" }
        .disabled(newSkillName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || newSkillInstructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
       Button("Clear") { newSkillName = ""; newSkillInstructions = "" }
      }
      TextField("Task for selected skill (e.g. summarize this page)", text: $skillTask).textFieldStyle(.roundedBorder)
      ForEach(model.skills) { skill in
       HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: 3) {
         Text(skill.name).font(.subheadline.weight(.semibold))
         Text(skill.instructions).font(.caption).foregroundColor(.secondary).lineLimit(2)
        }
        Spacer()
        Button("Run") { model.runSkill(skill, task: skillTask) }.disabled(skillTask.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        Button("Delete", role: .destructive) { model.deleteSkill(skill) }
       }
      }
     }
     Divider()
     VStack(alignment: .leading, spacing: 8) {
      HStack { Text("MCP bridge").font(.headline); Spacer(); Text(model.mcpRunning ? "RUNNING" : "STOPPED").font(.caption2).foregroundColor(model.mcpRunning ? .green : .secondary) }
      Text("Authenticated loopback endpoint: 127.0.0.1:8789/mcp").font(.caption).foregroundColor(.secondary)
      HStack {
       Button(model.mcpRunning ? "Stop MCP" : "Start MCP") { model.mcpRunning ? model.stopMCP() : model.startMCP() }
       Button("Copy client config") { model.copyMCPConfig() }.disabled(model.mcpToken.isEmpty)
       Button("Rotate token") { model.rotateMCPToken() }.disabled(!model.mcpRunning)
       Button("Revoke token", role: .destructive) { model.revokeMCPToken() }.disabled(model.mcpToken.isEmpty && !model.mcpRunning)
      }
      Text("MCP tools can read status/screen/focused control and prepare app, click or typing actions. Actions follow your remembered approval policy; sensitive actions still require fresh approval here.").font(.caption).foregroundColor(.secondary)
     }
     Divider()
     VStack(alignment: .leading, spacing: 8) {
      Text("Local memory").font(.headline)
      HStack {
       TextField("Save a fact on this Mac (manual only)", text: $model.memoryDraft)
       Button("Save") { model.saveMemory() }.disabled(model.memoryDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
       Button("Refresh") { model.loadMemories() }
      }
      ForEach(Array(model.memories.prefix(20).enumerated()), id: \.offset) { _, item in
       HStack {
        Text("• \(item)").font(.caption).foregroundColor(.secondary).lineLimit(2)
        Spacer()
        Button("Edit") { editingMemoryOld = item; editingMemoryNew = item }
        Button("Delete", role: .destructive) { memoryPendingDelete = item; confirmDeleteOneMemory = true }
       }
      }
      if !editingMemoryOld.isEmpty {
       TextField("Edit saved memory", text: $editingMemoryNew)
       HStack {
        Button("Save edit") { model.editMemory(old: editingMemoryOld, new: editingMemoryNew); editingMemoryOld = ""; editingMemoryNew = "" }.disabled(editingMemoryNew.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        Button("Cancel") { editingMemoryOld = ""; editingMemoryNew = "" }
       }
      }
      if !model.undoDescription.isEmpty {
       HStack { Text("Undo available: " + model.undoDescription).font(.caption).foregroundColor(.secondary); Button("Undo last file action") { confirmUndo = true } }
      }
      HStack {
       Button("Export local data") { model.exportLocalData() }
       Button("Backup database") { model.backupLocalDatabase() }
       Button("Check database") { model.checkMemoryIntegrity() }
       Button("Clear chat history", role: .destructive) { confirmClearChats = true }
       Button("Delete all memories", role: .destructive) { confirmDeleteMemories = true }
      }
     }
     .confirmationDialog("Delete this saved memory?", isPresented: $confirmDeleteOneMemory, titleVisibility: .visible) {
      Button("Delete memory", role: .destructive) { model.deleteMemory(memoryPendingDelete); memoryPendingDelete = "" }
      Button("Cancel", role: .cancel) { memoryPendingDelete = "" }
     } message: { Text("This deletes only the selected local memory from this Mac.") }
     .confirmationDialog("Delete every locally saved memory?", isPresented: $confirmDeleteMemories, titleVisibility: .visible) {
      Button("Delete all memories", role: .destructive) { model.deleteAllMemories() }
      Button("Cancel", role: .cancel) {}
     } message: {
      Text("This permanently deletes local memory records from this Mac. Export first if you need a copy.")
     }
     .confirmationDialog("Undo the last file operation?", isPresented: $confirmUndo, titleVisibility: .visible) {
      Button("Undo file operation", role: .destructive) { model.undoLastFileAction() }
      Button("Cancel", role: .cancel) {}
     } message: { Text("Undo will not overwrite existing files. If the original path is occupied or the folder is no longer empty, the operation will safely fail.") }
     .confirmationDialog("Clear all local chat history?", isPresented: $confirmClearChats, titleVisibility: .visible) {
      Button("Clear chat history", role: .destructive) { model.clearConversationHistory() }
      Button("Cancel", role: .cancel) {}
     } message: {
      Text("This deletes the locally stored conversation history. It does not delete Google-side session data.")
     }
     if !model.screenText.isEmpty {
      Divider()
      VStack(alignment: .leading) {
       Text("Visible screen text").font(.headline)
       Text(model.screenText).font(.system(.caption, design: .monospaced)).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
      }
     }
     VStack(alignment: .leading, spacing: 6) {
      Text("Recent activity").font(.headline)
      ForEach(Array(model.history.prefix(8).enumerated()), id: \.offset) { _, item in Text("• \(item)").font(.caption).textSelection(.enabled) }
     }
     Text("Current implementation: six animated companion identities, procedural SceneKit 3D, Gemini Live audio session with bounded reconnect, authenticated loopback MCP bridge, multi-display OCR, accessibility inspection, approval-gated desktop/file actions, cancellable 60-second approvals and local SQLite memory with export/delete and persisted action audit. Original rigged 3D models, browser/app-specific workflows, full undo/recovery and target-Mac validation remain unfinished.").font(.caption2).foregroundColor(.secondary)
    }.padding(22)
   }
  }
  .frame(minWidth: 900, minHeight: 760)
  .background(Color(nsColor: .windowBackgroundColor))
  .onAppear { model.loadMemories(); model.restoreUndoOperation() }
 }
}
