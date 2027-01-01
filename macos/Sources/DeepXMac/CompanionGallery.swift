import AppKit
import ImageIO
import SwiftUI

private struct Companion: Identifiable {
    let id: String
    let title: String
    var idle: String { "\(id)_idle" }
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
            Text("Original animated states switch between idle, listening, thinking and speaking.").font(.caption2).foregroundColor(.secondary)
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
        if let url = Bundle.module.url(forResource: name, withExtension: "webp", subdirectory: "Companions/" + folder),
           let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
            let count = CGImageSourceGetCount(source)
            self.frames = (0..<count).compactMap { CGImageSourceCreateImageAtIndex(source, $0, nil) }
        } else {
            self.frames = []
        }
    }

    var body: some View {
        if frames.isEmpty {
            Image(systemName: "sparkles").font(.system(size: 42)).foregroundColor(.cyan)
        } else {
            TimelineView(.animation(minimumInterval: 0.12, paused: false)) { timeline in
                let frame = Int(timeline.date.timeIntervalSinceReferenceDate / 0.12) % frames.count
                Image(decorative: frames[frame], scale: 1)
                    .resizable()
                    .scaledToFit()
            }
        }
    }
}
