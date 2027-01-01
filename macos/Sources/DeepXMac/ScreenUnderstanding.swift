import AppKit
import Dispatch
import Vision
import CoreGraphics

final class ScreenUnderstanding {
    func readVisibleScreen(completion: @escaping (Result<String, Error>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            var displayCount: UInt32 = 0
            let capacity: UInt32 = 16
            var displayIDs = [CGDirectDisplayID](repeating: 0, count: Int(capacity))
            let status = CGGetActiveDisplayList(capacity, &displayIDs, &displayCount)
            guard status == .success, displayCount > 0 else {
                completion(.failure(self.failure("No active display was found.")))
                return
            }

            let windowInfo = (CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]]) ?? []
            let ownPID = ProcessInfo.processInfo.processIdentifier
            var reports: [String] = []

            for (index, displayID) in displayIDs.prefix(Int(displayCount)).enumerated() {
                let bounds = CGDisplayBounds(displayID)
                guard !bounds.isEmpty else { continue }
                let ids: [NSNumber] = windowInfo.compactMap { info in
                    guard
                        let owner = info[kCGWindowOwnerPID as String] as? pid_t,
                        owner != ownPID,
                        let layer = info[kCGWindowLayer as String] as? Int,
                        layer == 0,
                        let alpha = info[kCGWindowAlpha as String] as? Double,
                        alpha > 0.01,
                        let number = info[kCGWindowNumber as String] as? NSNumber,
                        let rectDictionary = info[kCGWindowBounds as String] as? NSDictionary,
                        let rect = CGRect(dictionaryRepresentation: rectDictionary),
                        rect.intersects(bounds)
                    else { return nil }
                    return number
                }

                guard !ids.isEmpty,
                      let image = CGImage(windowListFromArrayScreenBounds: bounds, windowArray: ids as CFArray, imageOption: .bestResolution) else {
                    reports.append("Display \(index + 1): no capturable app windows (or Screen Recording permission is missing).")
                    continue
                }

                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["en-US", "hi-IN"]
                request.usesLanguageCorrection = true
                do {
                    try VNImageRequestHandler(cgImage: image).perform([request])
                    let lines = (request.results ?? []).compactMap { observation -> String? in
                        guard let text = observation.topCandidates(1).first?.string else { return nil }
                        let box = observation.boundingBox
                        let x = Int(bounds.minX + box.minX * bounds.width)
                        let y = Int(bounds.minY + (1 - box.maxY) * bounds.height)
                        return "(x:\(x), y:\(y)) \(text)"
                    }
                    reports.append("DISPLAY \(index + 1) [\(Int(bounds.width))×\(Int(bounds.height))]:\n" + (lines.isEmpty ? "No readable text found." : lines.joined(separator: "\n")))
                } catch {
                    reports.append("Display \(index + 1): OCR failed — \(error.localizedDescription)")
                }
            }

            completion(.success(reports.isEmpty ? "No readable app windows were captured." : reports.joined(separator: "\n\n")))
        }
    }

    private func failure(_ message: String) -> NSError {
        NSError(domain: "DeepXScreen", code: 1, userInfo: [NSLocalizedDescriptionKey: message + " Check Screen Recording permission in System Settings → Privacy & Security."])
    }
}
