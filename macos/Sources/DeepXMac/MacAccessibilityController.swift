import AppKit
import ApplicationServices

final class MacAccessibilityController {
    func treeSummary(maxNodes: Int = 180) -> String {
        guard AXIsProcessTrusted() else { return "Accessibility permission is required." }
        guard let app = NSWorkspace.shared.frontmostApplication else { return "No frontmost application." }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        var lines: [String] = ["APP: \(app.localizedName ?? "Unknown")"]
        var visited = 0
        walk(root, depth: 0, visited: &visited, maxNodes: maxNodes, lines: &lines)
        return lines.joined(separator: "\n")
    }

    func press(_ target: String) throws {
        let element = try find(target)
        let result = AXUIElementPerformAction(element, kAXPressAction as CFString)
        guard result == .success else { throw failure("Could not press the matching control (AX error \(result.rawValue)).") }
    }

    func setValue(target: String, value: String) throws {
        guard value.count <= 2000 else { throw failure("Value is longer than 2,000 characters.") }
        let element = try find(target)
        let result = AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, value as CFTypeRef)
        guard result == .success else { throw failure("Could not set the matching control value (AX error \(result.rawValue)).") }
    }

    private func find(_ target: String) throws -> AXUIElement {
        guard AXIsProcessTrusted() else { throw failure("Enable Accessibility in System Settings → Privacy & Security → Accessibility.") }
        guard let app = NSWorkspace.shared.frontmostApplication else { throw failure("No active application.") }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        var count = 0
        if let match = search(root, target: target.lowercased(), depth: 0, count: &count) { return match }
        throw failure("No accessibility element matched “\(target)” in \(app.localizedName ?? "the active app").")
    }

    private func search(_ element: AXUIElement, target: String, depth: Int, count: inout Int) -> AXUIElement? {
        if depth > 9 || count > 500 { return nil }
        count += 1
        let candidates = [kAXTitleAttribute, kAXDescriptionAttribute, kAXIdentifierAttribute, kAXValueAttribute]
        for key in candidates {
            if let value = stringAttribute(key, element), value.lowercased() == target { return element }
        }
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &raw) == .success,
              let children = raw as? [AXUIElement] else { return nil }
        for child in children {
            if let match = search(child, target: target, depth: depth + 1, count: &count) { return match }
        }
        return nil
    }

    private func walk(_ element: AXUIElement, depth: Int, visited: inout Int, maxNodes: Int, lines: inout [String]) {
        guard depth <= 7, visited < maxNodes else { return }
        visited += 1
        let role = stringAttribute(kAXRoleAttribute, element) ?? "Element"
        let title = stringAttribute(kAXTitleAttribute, element) ?? ""
        let description = stringAttribute(kAXDescriptionAttribute, element) ?? ""
        let identifier = stringAttribute(kAXIdentifierAttribute, element) ?? ""
        let value = stringAttribute(kAXValueAttribute, element) ?? ""
        let label = [title, description, identifier, value].filter { !$0.isEmpty }.joined(separator: " | ")
        lines.append(String(repeating: "  ", count: depth) + role + (label.isEmpty ? "" : ": " + label.prefix(180)))
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &raw) == .success,
              let children = raw as? [AXUIElement] else { return }
        for child in children { walk(child, depth: depth + 1, visited: &visited, maxNodes: maxNodes, lines: &lines) }
    }

    private func stringAttribute(_ key: String, _ element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        if let string = value as? String { return string }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }

    private func failure(_ message: String) -> NSError {
        NSError(domain: "DeepXAccessibility", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
