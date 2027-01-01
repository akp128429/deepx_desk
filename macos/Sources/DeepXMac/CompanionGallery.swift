import AppKit
import ImageIO
import SwiftUI

private struct Companion: Identifiable {
    let id: String
    let title: String
}

struct CompanionGallery: View {
    @EnvironmentObject private var model: AssistantModel
    @State private var selected = "aura"
    private let companions = [
        Companion(id: "aura", title: "AURA"),
        Companion(id: "winged_visor", title: "Winged Visor"),
        Companion(id: "aero", title: "Aero"),
        Companion(id: "nova", title: "Nova"),
        Companion(id: "lumi", title: "Lumi"),
        Companion(id: "pulse", title: "Pulse")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("YOUR COMPANION").font(.headline)
                Spacer()
                Text("6 ORIGINAL DESIGNS").font(.caption2).foregroundColor(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(companions) { companion in
                        Button { selected = companion.id } label: {
                            VStack(spacing: 7) {
                                let state = model.pendingAction != nil ? "think" : model.isSpeaking ? "wave" : model.geminiConnected ? "listen" : "idle"
                                AnimatedWebPView(resource: companion.id + "/" + companion.id + "_" + state)
                                    .frame(width: 112, height: 112)
                                    .background(Color.black.opacity(0.18))
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                Text(companion.title).font(.caption).fontWeight(selected == companion.id ? .bold : .regular)
                            }
                            .padding(7)
                            .background(selected == companion.id ? Color.cyan.opacity(0.15) : Color.secondary.opacity(0.07))
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected == companion.id ? Color.cyan.opacity(0.7) : Color.clear, lineWidth: 1.5))
                        }.buttonStyle(.plain)
                    }
                }
            }
            let liveState = model.pendingAction != nil ? "thinking" : model.isSpeaking ? "speaking" : model.geminiConnected ? "listening" : "idle"
            HStack(spacing: 12) {
                SceneKitCompanionView(companionID: selected, state: liveState, audioLevel: model.audioLevel)
                    .frame(width: 190, height: 205)
                    .background(Color.black.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                VStack(alignment: .leading, spacing: 6) {
                    Text(companions.first(where: { $0.id == selected })?.title ?? "AURA")
                        .font(.title3.bold())
                    Text("LIVE 3D COMPANION").font(.caption2).foregroundColor(.cyan)
                    Text("Procedural 3D character · animated face · speaking mouth · idle and attention poses")
                        .font(.caption).foregroundColor(.secondary)
                    Text("State: " + liveState.capitalized).font(.caption2).foregroundColor(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(Color.secondary.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 18))
            Text("Original animated states switch between idle, listening, thinking and speaking.")
                .font(.caption2).foregroundColor(.secondary)
        }
    }
}

private struct AnimatedWebPView: View {
    let resource: String
    private let frames: [CGImage]

    init(resource: String) {
        self.resource = resource
        let parts = resource.split(separator: "/")
        let name = String(parts.last ?? "")
        let folder = parts.dropLast().joined(separator: "/")
        let subdirectory = "Companions/" + folder

        // Never touch Bundle.module here: SwiftPM's generated accessor traps when its
        // resource bundle is not where the generated code expects inside a .app.
        var candidates: [URL] = []
        if let root = Bundle.main.resourceURL { candidates.append(root) }
        if let root = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources", isDirectory: true) as URL? {
            candidates.append(root)
        }
        if let root = Bundle.main.resourceURL {
            let bundleNames = ["DeepXMac_DeepXMac.bundle", "DeepXMac.bundle"]
            for bundleName in bundleNames {
                let bundleURL = root.appendingPathComponent(bundleName, isDirectory: true)
                if let bundle = Bundle(url: bundleURL), let bundleRoot = bundle.resourceURL {
                    candidates.append(bundleRoot)
                }
            }
        }

        var loaded: [CGImage] = []
        for candidate in candidates {
            let url = BundleResourceLocator.url(name: name, extension: "webp", subdirectory: subdirectory, root: candidate)
                ?? candidate.appendingPathComponent(name + ".webp")
            guard FileManager.default.fileExists(atPath: url.path),
                  let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { continue }
            let count = CGImageSourceGetCount(source)
            loaded = (0..<count).compactMap { CGImageSourceCreateImageAtIndex(source, $0, nil) }
            if !loaded.isEmpty { break }
        }
        self.frames = loaded
    }

    var body: some View {
        if frames.isEmpty {
            Image(systemName: "sparkles").font(.system(size: 42)).foregroundColor(.cyan)
        } else {
            TimelineView(.animation(minimumInterval: 0.12, paused: false)) { timeline in
                let frame = Int(timeline.date.timeIntervalSinceReferenceDate / 0.12) % frames.count
                Image(decorative: frames[frame], scale: 1).resizable().scaledToFit()
            }
        }
    }
}

private enum BundleResourceLocator {
    static func url(name: String, extension ext: String, subdirectory: String, root: URL) -> URL? {
        let direct = root.appendingPathComponent(subdirectory, isDirectory: true).appendingPathComponent(name + "." + ext)
        if FileManager.default.fileExists(atPath: direct.path) { return direct }
        return Bundle(url: root)?.url(forResource: name, withExtension: ext, subdirectory: subdirectory)
    }
}
