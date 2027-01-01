# DeepX Jarvis macOS Feature Parity & Completion Checklist

Target is intentionally limited to Intel x86_64 MacBook Air 7,2 on macOS Monterey 12.7.6. Minimum deployment target: macOS 12.3. Do not add Windows, Linux, or Apple Silicon build targets.

This document distinguishes existing implementation from work that must be completed. A feature is not complete merely because a UI control or tool declaration exists; it must work on the target Mac and have a test or a documented OS-permission limitation.

## Current implemented foundation (verify on-device before marking production-ready)

- [x] Native SwiftUI application shell and menu-bar entry.
- [x] Floating companion panel.
- [x] Six companion identities and bundled WebP thumbnail assets.
- [x] Initial native SceneKit procedural 3D renderer for the selected companion, with low-poly geometry, 30 FPS cap, idle/listening/thinking/speaking/wave motion, eye blinking and basic mouth opening while speaking.
- [ ] Original Blender source meshes and animation files are not present in this repository. The current native renderer is a procedural articulated rig, not original mesh parity.
- [x] Drive the procedural jaw from live Gemini PCM amplitude; this is audio-reactive mouth movement, not phoneme/viseme alignment.
- [x] Gemini Live WebSocket session, microphone capture, PCM audio playback, text/audio transcription hooks, function calling and Keychain API-key storage.
- [x] On-demand screen capture and Vision OCR.
- [x] Accessibility tree inspection, focused-element inspection, AXPress and AXValue operations.
- [x] Approval-gated app launch, single/right/double click, interpolated drag path, scrolling, keyboard, typing, accessibility actions and file operations.
- [x] Persistent remembered approvals for safe navigation (app launch, browser URL open, open path, scroll, safe navigation keys) enabled by default with a revoke control.\n- [x] Per-category remember-once grants for app/file navigation, folder creation and copy/move after explicit approval; voice phrases approve/reject/approve always are accepted from dictation and Gemini input transcription.\n- [x] Sensitive typing, screen clicks, Trash, memory deletion and external submissions remain fresh-approval actions; macOS TCC/Automation permission prompts remain OS-controlled.\n- [x] Local reusable skill library: create/update/delete named workflow instructions, persist on device, run with Gemini Live or local Qwen/Llama/Gemma; skill text cannot bypass action approvals.
- [x] Local SQLite WAL memory and chat-history search.
- [x] Authenticated loopback MCP endpoint bound to 127.0.0.1, with live bearer-token rotation and revocation controls.
- [x] Basic app bundle, Intel architecture, DMG packaging and CI smoke test.

These items still require physical testing on the user's Monterey MacBook Air. CI launch success is not equivalent to target-device validation.

## Local model integration (new implementation; release validation pending)

- [x] Add a selectable local GGUF catalog: Qwen 3 0.6B, Meta Llama 3.2 1B Instruct and Gemma 3 1B IT, all Q4_K_M.
- [x] Add on-demand model download to the user's Application Support directory; do not bundle multi-hundred-MB model weights in the DMG.
- [x] Add an Intel x86_64 CPU-only llama.cpp server build and app-bundle resource packaging step.
- [x] Add dashboard controls to select, download, start and stop local inference.
- [x] Route ordinary chat to the active local model when Gemini Live is disconnected; preserve the native approval-gated desktop command path.
- [x] Provide recent local SQLite memory context and on-demand Vision OCR text to local chat.
- [ ] Verify model downloads, llama-server startup and real inference for all three models on Monterey 12.7.6 / Intel HD 6000 / 8 GB RAM.
- [ ] Add local model streaming tokens, download progress/cancel, model deletion and memory-aware auto-unload.
- [ ] Add local tool/function calling and raw-image vision; current local integration is text inference plus OCR-extracted text, not Gemini Live duplex voice or full vision.

## Required completion work

### A. Companion and interaction experience
- [ ] Obtain/locate licensed original 3D source meshes and rigged animation files; current renderer is procedural geometry, not the original companion models.
- [x] Add a native SceneKit renderer with a low-poly procedural fallback, 30 FPS target and reduced antialiasing for Intel integrated graphics.
- [ ] Replace procedural nodes with production skinned meshes/rigs; implement phoneme/viseme alignment, facial blendshape expressions and animation retargeting. Original source meshes are not included.
- [ ] Map idle, listening, thinking, speaking, interrupted, error and approval-needed states to real animation transitions.
- [ ] Add companion selection persistence, size/position controls, hide/show, click-through toggle and multi-display positioning.
- [ ] Add optional launch-at-login with explicit opt-in and a clear disable control.

### B. Voice and conversation reliability
- [ ] Verify the selected Gemini Live model ID and wire protocol against current official API docs before release.
- [x] Implement bounded exponential reconnect, GoAway handling, Keychain session-resumption handle and retry-budget reset after a stable 30-second connection.
- [ ] Add jitter, duplicate-message protection and full sleep/wake/device interruption recovery.
- [ ] Handle microphone device changes, sleep/wake, permission revocation, audio route changes, interruptions and output-device changes.
- [ ] Add push-to-talk and hands-free modes, mute indicator, explicit stop control and visible recording status.
- [ ] Add conversation persistence, new-chat/delete/export controls and bounded context compaction.
- [ ] Add offline/unavailable state and clear API quota/network error messages.
- [ ] Keep API keys and session tokens in Keychain; never log secrets or audio payloads.

### C. Screen understanding and desktop control
- [ ] Add selectable screen/window/region capture; exclude the assistant panel and support multiple displays.
- [ ] Add OCR layout/coordinates and image understanding with user-visible capture indicator.
- [ ] Add bounded AX traversal with roles, labels, values, enabled state, frame, focused element and safe target disambiguation.
- [x] Add keyboard shortcuts, scroll, drag, double-click and right-click primitives.
- [ ] Add coordinate calibration, multi-step gesture paths and reliable target revalidation.
- [ ] Add explicit foreground-app targeting and revalidation immediately before execution.
- [ ] Add permission diagnostics and deep links to the correct Monterey Privacy & Security panes.
- [ ] Never attempt to bypass TCC, Accessibility, Screen Recording, Microphone or Automation consent.

### D. App workflows and browser
- [ ] Build full workflow adapters for Finder, Mail, Calendar, Notes, Preview and System Settings. Generic installed-app launch is implemented.
- [x] Add Safari/Chrome active-tab title+URL inspection, visible page-text extraction (12,000-character cap) and validated http/https URL opening. Forms, tabs and browser-specific workflows remain unfinished.
- [ ] Implement browser navigation, tab inspection, page text extraction and form filling through accessibility/browser-supported interfaces.
- [ ] Require a fresh approval for send, submit, purchase, publish, share, delete, install, permission changes and other consequential actions.
- [ ] Treat webpage/document content as untrusted data; never execute instructions embedded in page content.
- [ ] Clearly report unsupported app controls rather than pretending success.

### E. Files and productivity
- [ ] Add Finder selection/context, file preview, search and metadata operations.
- [ ] Add document workflows for PDF/text/CSV with bounded parsing and user-selected locations.
- [ ] Add safe rename, archive/extract and batch operations with preview and conflict handling.
- [ ] Add explicit confirmation for destructive/bulk operations and no silent overwrite.
- [x] Add undo for file copy, move, Trash restore and empty-folder creation (with no-overwrite/empty-folder guards).
- [x] Persist the latest reversible file undo record across app restarts for folder creation, Trash restore, copy-to-Trash and move-back operations.
- [ ] Add multi-step undo history and broader workflow recovery; irreversible external actions cannot be undone by the app.

### F. Memory, history and privacy
- [x] Add user controls to inspect, edit, export and delete individual/all local memories and chat history.
- [x] Add SQLite quick integrity check and JSON export backup.
- [x] Add owner-only rotating SQLite backup snapshots (keep newest five).
- [ ] Add one-click validated restore, migration rollback and database corruption recovery.
- [ ] Ensure sensitive values, credentials, private browsing content and API keys are excluded from persistence by default.
- [ ] Explain that Gemini cloud voice processing sends audio/text to Google; offer a clear disconnect and data-use explanation.
- [ ] Keep local memory separate from provider-side session resumption; disclose that session resumption caches session context remotely.

### G. MCP and integrations
- [ ] Complete MCP protocol compatibility tests across clients, request cancellation semantics and concurrent-client stress testing. Request-size limits, socket timeouts and a four-client cap are implemented.
- [ ] Add tool schemas, structured errors and approval status/results to MCP responses.
- [x] Keep server loopback-only, require bearer authentication, rotate/revoke token and never expose it in logs.
- [ ] Add a copyable client configuration and clear start/stop/server-health controls.

### H. Safety and auditability
- [ ] Every action must show exact target, operation and relevant content before approval.
- [x] Approval expires automatically after 60 seconds, is single-use and can be cancelled before execution.
- [ ] Revalidate target state/focus before all coordinate and app-specific actions.
- [x] Add timestamped approval/rejection/cancellation/expiry/success/failure entries to local history and persist them in SQLite chat-history storage.
- [ ] Add detailed recovery guidance and robust undo for reversible operations.
- [x] Add dashboard Stop all control to cancel pending approval, stop dictation and Gemini voice, and stop the local MCP listener. A synchronous OS event already in execution cannot be interrupted mid-event.
- [ ] Never implement unrestricted shell execution or hidden privilege escalation.
- [ ] Ask for macOS-native permission using supported OS prompts; the user must grant it in System Settings.

### I. Performance and target compatibility
- [ ] Profile memory/CPU/GPU on Intel HD 6000 and 8 GB RAM; cap animation and image buffers.
- [ ] Use bounded queues, backpressure and audio buffer limits.
- [ ] Test sleep/wake, low disk, network loss, API timeout, app termination and database lock/corruption.
- [ ] Keep binary x86_64 only and deployment target <= 12.3.
- [ ] Verify every bundled resource exists in the final app bundle.
- [ ] Produce an ad-hoc signed Intel DMG; explain Gatekeeper first-open steps. Notarization requires Developer ID credentials and must not be claimed without it.

## Release gates

A release may be called **build successful** only after CI build, architecture, bundle/resource, code-signature and DMG checks pass.

A release may be called **launch verified** only after the GUI launch smoke test passes.

A release may be called **Monterey device verified** only after the app is installed and exercised on the actual MacBookAir7,2 running Monterey 12.7.6.

A release may be called **feature complete** only when every required item above is implemented or explicitly excluded with the user's agreement, and the target-device test matrix passes. The current procedural SceneKit renderer is an initial 3D milestone, not original companion parity. Full 3D parity additionally requires licensed source meshes, production rigs, phoneme/viseme lip-sync, facial expression controls and target-device performance validation.

## Required target-device test matrix

- Fresh install, first launch, restart, upgrade install and uninstall.
- Accessibility, Screen Recording, Microphone and Speech Recognition permission granted/denied/revoked.
- Gemini connect/disconnect, API error, quota error, Wi-Fi loss, reconnect and session resume.
- Screen OCR on Retina/non-Retina scaling, multiple displays and protected/blank windows.
- App launch, click, type, AX press/value, cancel, approve, reject and stale approval.
- File list/read/copy/move/create/trash with missing paths and name conflicts.
- MCP unauthorized/authorized requests, malformed JSON, oversized body and concurrent calls.
- SQLite restart, search, deletion, backup and simulated corruption.
- Idle CPU/RAM, animation smoothness, thermal behavior and low-memory recovery.

