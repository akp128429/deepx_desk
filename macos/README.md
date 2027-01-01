# DeepX Jarvis — macOS Intel port

This is a native Swift/SwiftUI macOS implementation of the Android DeepX Jarvis concept. It is not an APK repackaged as a Mac app.

## Supported target

- Intel x86_64 only.
- MacBookAir7,2 / Intel HD Graphics 6000 target.
- macOS Monterey 12.3+ (the user's target is Monterey 12.7.6).
- 8 GB RAM-class device: keep rendering, OCR, audio buffering and background work bounded.
- No Windows, Linux or Apple Silicon build targets.

## Current implementation

The current branch contains:

- Native SwiftUI dashboard, menu-bar item and floating companion panel.
- Six original companion visual designs with bundled WebP animation states. These are animated 2D assets, **not original interactive 3D meshes**.
- Gemini Live WebSocket voice session, microphone/audio playback, transcription hooks, function calls and Keychain storage for the API key.
- On-demand screen capture and Vision OCR.
- Accessibility tree/focused-element inspection and AX press/value interaction.
- Approval-gated app launch, click, text entry, accessibility actions and file operations.
- Local SQLite WAL memory and conversation-history search.
- Authenticated loopback MCP endpoint at 127.0.0.1:8789/mcp.
- Intel DMG packaging, resource checks, code-signature checks and CI GUI-launch smoke test.

These are implementation foundations, not a claim of complete Android feature parity. Some app controls may not expose accessibility elements, macOS permissions must be granted by the user, and network/Gemini availability is required for cloud voice.

## Remaining parity work

The complete feature matrix and release gates are tracked in [FEATURE_PARITY.md](FEATURE_PARITY.md). Important remaining areas include real 3D model rendering, reconnect/session-resumption hardening, richer app/browser workflows, multi-display screen understanding, robust undo/recovery, granular privacy/history controls, expanded MCP compatibility, performance profiling and full target-device testing.

## Build

Requires Xcode Command Line Tools and Swift 5.9+:

```sh
cd macos
chmod +x scripts/build-dmg.sh
scripts/build-dmg.sh
```

The build is ad-hoc signed for local testing. It is not Developer ID notarized unless a future release explicitly configures and verifies notarization. On first open, macOS may require Finder → right-click the app → Open.

## Permissions

The user must grant required permissions in System Settings → Privacy & Security, including Accessibility, Screen Recording and Microphone. DeepX Jarvis cannot bypass macOS TCC consent. After granting permissions, use Check permissions in the app.

## Privacy and safety

- Gemini Live voice processing sends audio/text to Google's service; an API key and network connection are required.
- Local memories and chat history are stored in a local SQLite database.
- Gemini API credentials and MCP bearer token are stored in macOS Keychain.
- Consequential desktop/file operations require an explicit in-app approval.
- No unrestricted shell execution is provided.
- Screen/document/webpage content is untrusted input and must not override the assistant's safety rules.

## Release terminology

- **Build successful:** CI compile, architecture, bundle/resource and DMG checks pass.
- **Launch verified:** CI GUI launch smoke test passes.
- **Monterey device verified:** installed and exercised on the actual MacBookAir7,2 running Monterey 12.7.6.
- **Feature complete:** all agreed feature-parity items and target-device tests pass.

A successful CI build alone does not prove physical MacBook Air runtime compatibility or full feature completion.
