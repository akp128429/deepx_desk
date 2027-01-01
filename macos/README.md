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
- Gemini Live WebSocket voice session, microphone/audio playback, transcription hooks, function calls and Keychain storage for the API key.\n- On-device Qwen 3 0.6B, Meta Llama 3.2 1B and Gemma 3 1B GGUF model choices, downloaded on demand and run through a bundled Intel x86_64 CPU llama.cpp server. Local text chat is used when Gemini Live is disconnected.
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

## Local models\n\nOpen **On-device AI models** in the dashboard, select Qwen, Meta Llama or Gemma, download the selected quantized GGUF weights, then choose **Start local AI**. The runtime is bundled in the Intel DMG; model weights are optional downloads stored under `~/Library/Application Support/DeepXJarvis/Models`. Local chat uses a loopback-only server on `127.0.0.1:18089`; it is not exposed to the network. Stop local AI to release memory. On an 8 GB Intel Mac, start with Qwen 0.6B; 1B models use more memory and CPU time. Local models provide text chat, can use recent local SQLite memory, and can analyze screen text captured by the existing Vision OCR flow. They do not currently provide Gemini Live duplex audio, raw-image vision, or autonomous function/tool calling. Desktop commands remain in the approval-gated native workflow. Model licenses/terms are provided by their respective publishers; review them before use.\n\n## Remembered approvals and voice confirmation

Routine navigation approvals are remembered by default: launching apps, opening browser URLs or local paths, scrolling and safe navigation keys. Turn **Remember approval for routine navigation** off to restore per-action prompts. For eligible file operations (create folder, copy, move), approve once with **Approve & remember this type**; the preference is stored locally and applies to that action category. Use **Revoke remembered approvals** to clear every saved category.

While an action is waiting, say **approve** / **haan manzoor** to approve once, **reject** / **nahi** to reject, or **approve always** to remember that eligible action category. This works with Dictate mode and Gemini Live input transcription. Typing, screen clicks, Trash, memory deletion and external submissions always require fresh confirmation. macOS Accessibility, Screen Recording, Microphone and per-app Automation prompts are managed by macOS; the app cannot grant or suppress those OS permissions.

## Skills

The **Skills** section stores named reusable workflows on this Mac. Add a name and instructions, then provide a task and run the skill with Gemini Live or the selected local Qwen, Llama or Gemma model. Saving a skill reuses instructions; it does not fine-tune model weights. Skill content cannot bypass action approvals or OS permissions. Skills are stored in the local user defaults database and can be edited by saving the same name again or deleted from the dashboard.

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
