import AppKit
import Foundation

final class MacAppController {
 func open(_ appName: String) throws {
  let roots = [
   URL(fileURLWithPath: "/Applications", isDirectory: true),
   URL(fileURLWithPath: "/System/Applications", isDirectory: true),
   FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
  ]
  var candidates: [URL] = []
  for root in roots {
   guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
   for case let url as URL in enumerator where url.pathExtension == "app" {
    candidates.append(url)
   }
  }
  guard let url = candidates.first(where: {
   $0.deletingPathExtension().lastPathComponent.localizedCaseInsensitiveCompare(appName) == .orderedSame
  }) ?? candidates.first(where: {
   $0.deletingPathExtension().lastPathComponent.localizedCaseInsensitiveContains(appName)
  }) else {
   throw NSError(domain: "DeepXApps", code: 404, userInfo: [NSLocalizedDescriptionKey: "No installed application matched “\(appName)”."])
  }
  try NSWorkspace.shared.launchApplication(at: url, options: [.default], configuration: [:])
 }
}
