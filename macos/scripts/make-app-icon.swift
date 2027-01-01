import AppKit
import Foundation

let output = CommandLine.arguments[1]
let size = NSSize(width: 1024, height: 1024)
let image = NSImage(size: size)
image.lockFocus()
let bounds = NSRect(origin: .zero, size: size)
let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 24, dy: 24), xRadius: 220, yRadius: 220)
let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 0.02, green: 0.12, blue: 0.28, alpha: 1),
    NSColor(calibratedRed: 0.02, green: 0.48, blue: 0.62, alpha: 1),
    NSColor(calibratedRed: 0.28, green: 0.18, blue: 0.62, alpha: 1)
])!
gradient.draw(in: path, angle: -35)
let config = NSImage.SymbolConfiguration(pointSize: 570, weight: .medium)
if let symbol = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "DeepX Jarvis")?.withSymbolConfiguration(config) {
    symbol.isTemplate = false
    symbol.draw(in: NSRect(x: 210, y: 210, width: 604, height: 604), from: .zero, operation: .sourceOver, fraction: 1)
}
image.unlockFocus()
guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Could not render DeepX app icon")
}
try png.write(to: URL(fileURLWithPath: output))
