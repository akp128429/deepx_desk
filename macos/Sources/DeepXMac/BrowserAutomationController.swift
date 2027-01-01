import AppKit
import Foundation

final class BrowserAutomationController {
    func openURL(_ raw: String) throws {
        guard let components = URLComponents(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = components.scheme?.lowercased(),
              ["https", "http"].contains(scheme),
              let host = components.host, !host.isEmpty,
              let url = components.url else {
            throw failure("Only complete http:// or https:// URLs are allowed.")
        }
        guard NSWorkspace.shared.open(url) else {
            throw failure("macOS could not open the URL in the default browser.")
        }
    }

    func inspectFrontBrowser() -> String {
        let script = """
        tell application "System Events"
            set frontName to name of first application process whose frontmost is true
        end tell
        if frontName is "Safari" then
            tell application "Safari"
                if (count of windows) is 0 then return "Safari has no open window."
                return "Safari · " & (name of front document) & linefeed & (URL of front document)
            end tell
        else if frontName is "Google Chrome" then
            tell application "Google Chrome"
                if (count of windows) is 0 then return "Chrome has no open window."
                return "Chrome · " & (title of active tab of front window) & linefeed & (URL of active tab of front window)
            end tell
        else
            return "Frontmost app is " & frontName & ". Switch to Safari or Google Chrome to inspect its active tab."
        end if
        """
        var error: NSDictionary?
        let result = NSAppleScript(source: script)?.executeAndReturnError(&error)
        if let error { return "Browser inspection failed or macOS Automation permission is missing: " + (error[NSAppleScript.errorMessage] as? String ?? "Unknown AppleScript error.") }
        return result?.stringValue ?? "No browser tab information was returned."
    }

    private func failure(_ message: String) -> NSError {
        NSError(domain: "DeepXBrowser", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
