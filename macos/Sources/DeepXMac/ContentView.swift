import SwiftUI
struct ContentView: View {
 @EnvironmentObject private var model: AssistantModel
 var body: some View {
  VStack(spacing: 0) {
   HStack(spacing: 12) {
    Image(systemName: "sparkles").font(.system(size: 26, weight: .semibold)).foregroundColor(.cyan)
    VStack(alignment: .leading, spacing: 2) { Text("DEEPX JARVIS").font(.headline); Text("Mac desktop assistant · Intel build").font(.caption).foregroundColor(.secondary) }
    Spacer(); Text("LOCAL CONTROL").font(.caption2).foregroundColor(.secondary)
   }.padding(20)
   Divider()
   CompanionGallery().padding(.horizontal, 22).padding(.vertical, 14)
   Divider()
   HStack(alignment: .top, spacing: 18) {
    VStack(alignment: .leading, spacing: 12) {
     Text("Your Mac, under your control").font(.title2.bold())
     Text("DeepX prepares an action and waits for your approval before executing it.").foregroundColor(.secondary)
     Label(model.accessibilityGranted ? "Accessibility enabled" : "Accessibility permission required", systemImage: model.accessibilityGranted ? "checkmark.shield.fill" : "lock.shield").font(.caption).foregroundColor(model.accessibilityGranted ? .green : .orange)
     Button("Check macOS permissions") { model.refreshPermissions() }
     Button { model.readScreen() } label: { Label("Understand current screen", systemImage: "viewfinder") }.buttonStyle(.borderedProminent)
     Text("Status").font(.headline); Text(model.status).font(.callout).foregroundColor(.secondary)
     Spacer()
     Text("Current port status: original companions and screen OCR are bundled. Voice, desktop automation, MCP and memory are still under development.").font(.caption2).foregroundColor(.secondary)
    }.frame(maxWidth: .infinity, alignment: .leading)
    VStack(alignment: .leading, spacing: 10) {
     Text("Command").font(.headline)
     TextField("Try: open Safari  /  read screen", text: $model.command).textFieldStyle(.roundedBorder).onSubmit { model.submitCommand() }
     HStack { Button("Prepare action") { model.submitCommand() }.buttonStyle(.borderedProminent); Button(model.isListening ? "Listening…" : "Listen") { model.startListening() }.disabled(model.isListening); Button("Stop") { model.stopListening() }.disabled(!model.isListening); Button("Speak status") { model.speakStatus() } }
     if let pending = model.pendingAction {
      Divider(); Text("Approval required").font(.headline).foregroundColor(.orange); Text(pending.detail)
      HStack { Button("Reject") { model.rejectPendingAction() }; Button("Approve & execute") { model.approvePendingAction() }.buttonStyle(.borderedProminent) }
     }
     Divider(); Text("Recent activity").font(.headline)
     ForEach(Array(model.history.prefix(8).enumerated()), id: \.offset) { _, item in Text("• \(item)").font(.caption).textSelection(.enabled) }
    }.frame(width: 300, alignment: .leading)
   }.padding(22)
   if !model.screenText.isEmpty {
    Divider()
    VStack(alignment: .leading) { Text("Visible screen text").font(.headline); ScrollView { Text(model.screenText).font(.system(.caption, design: .monospaced)).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled) }.frame(maxHeight: 130) }.padding(16)
   }
   Divider()
   VStack(alignment: .leading, spacing: 8) {
    Text("Local memory").font(.headline)
    HStack { TextField("Save a fact on this Mac (manual only)", text: $model.memoryDraft); Button("Save") { model.saveMemory() }.disabled(model.memoryDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty); Button("Refresh") { model.loadMemories() } }
    ForEach(Array(model.memories.prefix(5).enumerated()), id: \\.offset) { _, item in Text("• \\(item)").font(.caption).foregroundColor(.secondary) }
   }.padding(.horizontal, 22).padding(.vertical, 10)
  }.background(Color(nsColor: .windowBackgroundColor))
 }
}
