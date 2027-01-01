import AppKit
import SwiftUI

@MainActor final class DeepXAppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var companionPanel: NSPanel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func attach(model: AssistantModel) {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "DeepX Jarvis")
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Open DeepX Jarvis", action: #selector(openDashboard), keyEquivalent: "j"))
        menu.addItem(NSMenuItem(title: "Show / Hide Floating Companions", action: #selector(toggleCompanion), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit DeepX Jarvis", action: #selector(quitApp), keyEquivalent: "q"))
        menu.items.forEach { $0.target = self }
        item.menu = menu
        statusItem = item

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 190),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: CompanionGallery().environmentObject(model).padding(12).background(.ultraThinMaterial).cornerRadius(18))
        if let screen = NSScreen.main {
            let visible = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: visible.maxX - 520, y: visible.maxY - 220))
        }
        companionPanel = panel
        panel.orderFrontRegardless()
    }

    @objc private func openDashboard() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { !($0 is NSPanel) }) {
            window.makeKeyAndOrderFront(nil)
        } else {
            NSApp.sendAction(Selector(("showWindow:")), to: nil, from: nil)
        }
    }

    @objc private func toggleCompanion() {
        guard let panel = companionPanel else { return }
        if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
    }

    @objc private func quitApp() { NSApp.terminate(nil) }
}

@main struct DeepXMacApp: App {
    @NSApplicationDelegateAdaptor(DeepXAppDelegate.self) private var appDelegate
    @StateObject private var model = AssistantModel()
    var body: some Scene {
        WindowGroup("DeepX Jarvis") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 900, minHeight: 760)
                .onAppear { appDelegate.attach(model: model) }
        }
        .windowStyle(.hiddenTitleBar)
    }
}
