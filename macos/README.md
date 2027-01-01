# DeepX Jarvis — macOS Intel port

Native SwiftUI implementation track, separate from the Android Gradle app. Target: Intel x86_64, macOS 12.3+ (Monterey).

Implemented foundation: native SwiftUI shell, on-demand visible-screen capture and Vision OCR, app launching through NSWorkspace gated by explicit in-app approval, basic action history, Intel DMG packaging script and CI workflow.

Not yet implemented: continuous voice conversation, speech-to-text/TTS, mouse and keyboard control, Accessibility-tree inspection and interaction, Finder/file workflows, browser workflows, local SQLite memory, MCP bridge, 3D companion, granular undo and end-to-end automation tests. Do not treat this as feature-complete until implemented and tested.

Build locally with Xcode Command Line Tools and Swift 5.9+: cd macos && chmod +x scripts/build-dmg.sh && scripts/build-dmg.sh. The app is ad-hoc signed for local testing. macOS privacy permissions remain user-controlled; Screen Recording and Accessibility must be granted in System Settings.

Safety contract: all automation must pass through explicit approval. Never run arbitrary shell commands, delete or overwrite user data, submit external forms, send messages or share files without per-action approval.
