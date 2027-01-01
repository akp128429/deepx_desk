import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

final class MacDesktopController {
    func click(x: Double, y: Double) throws {
        guard AXIsProcessTrusted() else { throw permissionError() }
        let height = Double(CGDisplayPixelsHigh(CGMainDisplayID()))
        let point = CGPoint(x: x, y: height - y)
        guard let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left),
              let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left) else {
            throw NSError(domain: "DeepXDesktop", code: 2, userInfo: [NSLocalizedDescriptionKey: "Could not create mouse events."])
        }
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    func typeText(_ text: String) throws {
        guard AXIsProcessTrusted() else { throw permissionError() }
        guard !text.isEmpty, text.count <= 2000 else {
            throw NSError(domain: "DeepXDesktop", code: 3, userInfo: [NSLocalizedDescriptionKey: "Text must contain between 1 and 2,000 characters."])
        }
        let units = Array(text.utf16)
        for start in stride(from: 0, to: units.count, by: 20) {
            let chunk = Array(units[start..<min(start + 20, units.count)])
            guard let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
                  let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false) else {
                throw NSError(domain: "DeepXDesktop", code: 4, userInfo: [NSLocalizedDescriptionKey: "Could not create keyboard events."])
            }
            chunk.withUnsafeBufferPointer { buffer in
                down.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
                up.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
            }
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
    }

    func focusedElementSummary() -> String {
        guard AXIsProcessTrusted() else { return "Accessibility permission is required to inspect UI controls." }
        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let element = focused else { return "No focused accessibility element was found." }
        let ax = element as! AXUIElement
        let role = attribute(kAXRoleAttribute, from: ax) ?? "Unknown control"
        let title = attribute(kAXTitleAttribute, from: ax) ?? ""
        let value = attribute(kAXValueAttribute, from: ax) ?? ""
        return [role, title, value].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func attribute(_ key: String, from element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private func permissionError() -> NSError {
        NSError(domain: "DeepXDesktop", code: 1, userInfo: [NSLocalizedDescriptionKey: "Enable Accessibility for DeepX Jarvis in System Settings → Privacy & Security → Accessibility."])
    }
}
