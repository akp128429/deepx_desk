import AppKit
import ApplicationServices
import Combine
import Foundation
@MainActor final class AssistantModel: ObservableObject {
 @Published var command = ""
 @Published var status = "Ready — waiting for your instruction."
 @Published var screenText = ""
 @Published var pendingAction: PendingAction?
 @Published var history: [String] = []
 @Published var accessibilityGranted = AXIsProcessTrusted()
 private let screen = ScreenUnderstanding()
 private let apps = MacAppController()
 func refreshPermissions() {
  accessibilityGranted = AXIsProcessTrusted()
  status = accessibilityGranted ? "Accessibility permission is enabled." : "Enable DeepX Jarvis in System Settings → Privacy & Security → Accessibility."
 }
 func readScreen() {
  status = "Reading the visible screen…"
  screen.readVisibleScreen { [weak self] result in
   Task { @MainActor in
    switch result {
    case .success(let text): self?.screenText = text; self?.status = text.isEmpty ? "No readable text found." : "Screen text captured."; self?.history.insert("Screen OCR completed", at: 0)
    case .failure(let error): self?.status = error.localizedDescription
    }
   }
  }
 }
 func submitCommand() {
  let value = command.trimmingCharacters(in: .whitespacesAndNewlines)
  guard !value.isEmpty else { return }
  if value.lowercased().hasPrefix("open ") {
   let name = String(value.dropFirst(5))
   pendingAction = PendingAction(detail: "Open \(name)", appName: name)
  } else if ["screen", "read screen", "read my screen"].contains(value.lowercased()) { readScreen() }
  else { status = "This foundation currently supports screen OCR and approval-gated app launching."; history.insert(value, at: 0) }
  command = ""
 }
 func approvePendingAction() {
  guard let action = pendingAction else { return }
  pendingAction = nil
  do { try apps.open(action.appName); status = "Approved and executed: \(action.detail)"; history.insert("APPROVED · \(action.detail)", at: 0) }
  catch { status = "Action failed: \(error.localizedDescription)"; history.insert("FAILED · \(action.detail)", at: 0) }
 }
 func rejectPendingAction() {
  guard let action = pendingAction else { return }
  history.insert("REJECTED · \(action.detail)", at: 0); pendingAction = nil; status = "Rejected. Nothing was executed."
 }
}
struct PendingAction: Identifiable { let id = UUID(); let detail: String; let appName: String }
