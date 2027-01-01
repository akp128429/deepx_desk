import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

final class MacDesktopController {
    func click(x: Double, y: Double, button: CGMouseButton = .left, clickCount: Int = 1) throws {
        guard AXIsProcessTrusted() else { throw permissionError() }
        guard clickCount == 1 || clickCount == 2 else { throw NSError(domain: "DeepXDesktop", code: 9, userInfo: [NSLocalizedDescriptionKey: "Only single and double clicks are supported."]) }
        let point = CGPoint(x: x, y: y)
        let downType: CGEventType = button == .right ? .rightMouseDown : .leftMouseDown
        let upType: CGEventType = button == .right ? .rightMouseUp : .leftMouseUp
        guard let down = CGEvent(mouseEventSource: nil, mouseType: downType, mouseCursorPosition: point, mouseButton: button),
              let up = CGEvent(mouseEventSource: nil, mouseType: upType, mouseCursorPosition: point, mouseButton: button) else {
            throw NSError(domain: "DeepXDesktop", code: 2, userInfo: [NSLocalizedDescriptionKey: "Could not create mouse events."])
        }
        down.setIntegerValueField(.mouseEventClickState, value: Int64(clickCount))
        up.setIntegerValueField(.mouseEventClickState, value: Int64(clickCount))
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    func drag(from start: CGPoint, to end: CGPoint) throws {
        guard AXIsProcessTrusted() else { throw permissionError() }
        guard [start.x, start.y, end.x, end.y].allSatisfy({ $0.isFinite && abs($0) < 20000 }) else {
            throw NSError(domain: "DeepXDesktop", code: 11, userInfo: [NSLocalizedDescriptionKey: "Drag coordinates are invalid or outside the supported range."])
        }
        guard let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: start, mouseButton: .left),
              let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: end, mouseButton: .left) else {
            throw NSError(domain: "DeepXDesktop", code: 10, userInfo: [NSLocalizedDescriptionKey: "Could not create drag events."])
        }
        down.post(tap: .cghidEventTap)
        // Interpolate the pointer path so drag targets receive intermediate movement events.
        let segments = 16
        for step in 1...segments {
            let t = CGFloat(step) / CGFloat(segments)
            let point = CGPoint(x: start.x + (end.x - start.x) * t,
                                y: start.y + (end.y - start.y) * t)
            guard let moved = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDragged,
                                      mouseCursorPosition: point, mouseButton: .left) else {
                up.post(tap: .cghidEventTap)
                throw NSError(domain: "DeepXDesktop", code: 12, userInfo: [NSLocalizedDescriptionKey: "Could not create an intermediate drag event."])
            }
            moved.post(tap: .cghidEventTap)
            Thread.sleep(forTimeInterval: 0.004)
        }
        up.post(tap: .cghidEventTap)
    }

    func scroll(vertical: Int, horizontal: Int = 0) throws {
        guard AXIsProcessTrusted() else { throw permissionError() }
        guard vertical >= -5000, vertical <= 5000, horizontal >= -5000, horizontal <= 5000, vertical != 0 || horizontal != 0 else {
            throw NSError(domain: "DeepXDesktop", code: 5, userInfo: [NSLocalizedDescriptionKey: "Scroll amount must be between -5,000 and 5,000."])
        }
        guard let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(vertical), wheel2: Int32(horizontal), wheel3: 0) else {
            throw NSError(domain: "DeepXDesktop", code: 6, userInfo: [NSLocalizedDescriptionKey: "Could not create scroll event."])
        }
        event.post(tap: .cghidEventTap)
    }

    func pressKey(_ rawKey: String) throws {
        guard AXIsProcessTrusted() else { throw permissionError() }
        let key = rawKey.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let mapping: [String: (CGKeyCode, CGEventFlags)] = [
            "return": (36, []), "enter": (36, []), "tab": (48, []), "escape": (53, []),
            "delete": (51, []), "backspace": (51, []), "space": (49, []),
            "up": (126, []), "down": (125, []), "left": (123, []), "right": (124, []),
            "home": (115, []), "end": (119, []), "pageup": (116, []), "pagedown": (121, []),
            "cmd+a": (0, .maskCommand), "cmd+c": (8, .maskCommand), "cmd+v": (9, .maskCommand),
            "cmd+x": (7, .maskCommand), "cmd+z": (6, .maskCommand), "cmd+s": (1, .maskCommand),
            "cmd+f": (3, .maskCommand), "cmd+w": (13, .maskCommand)
        ]
        guard let (code, flags) = mapping[key] else {
            throw NSError(domain: "DeepXDesktop", code: 7, userInfo: [NSLocalizedDescriptionKey: "Unsupported key. Use return, tab, escape, delete, space, arrows, home/end, pageup/pagedown or an allowed cmd shortcut."])
        }
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false) else {
            throw NSError(domain: "DeepXDesktop", code: 8, userInfo: [NSLocalizedDescriptionKey: "Could not create key event."])
        }
        down.flags = flags
        up.flags = flags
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
        guard CFGetTypeID(element) == AXUIElementGetTypeID() else { return "Focused accessibility element has an unsupported type." }
        let ax = unsafeBitCast(element, to: AXUIElement.self)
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
