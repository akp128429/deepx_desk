import SwiftUI
@main struct DeepXMacApp: App {
 @StateObject private var model = AssistantModel()
 var body: some Scene { WindowGroup("DeepX Jarvis") { ContentView().environmentObject(model).frame(minWidth: 760, minHeight: 560) }.windowStyle(.hiddenTitleBar) }
}
