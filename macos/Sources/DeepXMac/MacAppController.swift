import AppKit
final class MacAppController {
 func open(_ appName: String) throws {
  let apps = NSWorkspace.shared.urlsForApplications(toOpen: URL(fileURLWithPath: "/Applications"))
  guard let url = apps.first(where: { $0.deletingPathExtension().lastPathComponent.localizedCaseInsensitiveContains(appName) }) ?? apps.first(where: { $0.lastPathComponent.localizedCaseInsensitiveContains(appName) }) else {
   throw NSError(domain: "DeepXApps", code: 404, userInfo: [NSLocalizedDescriptionKey: "No installed application matched “\(appName)”."])
  }
  try NSWorkspace.shared.launchApplication(at: url, options: [.default], configuration: [:])
 }
}
