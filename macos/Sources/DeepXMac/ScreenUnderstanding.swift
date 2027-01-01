import AppKit
import Dispatch
import Vision
final class ScreenUnderstanding {
 func readVisibleScreen(completion: @escaping (Result<String, Error>) -> Void) {
  DispatchQueue.global(qos: .userInitiated).async(execute: DispatchWorkItem(block: {
   guard let image = CGWindowListCreateImage(.null, .optionOnScreenOnly, kCGNullWindowID, .bestResolution) else {
    completion(.failure(NSError(domain: "DeepXScreen", code: 1, userInfo: [NSLocalizedDescriptionKey: "Screen capture failed. Enable Screen Recording permission in System Settings → Privacy & Security."]))); return
   }
   let request = VNRecognizeTextRequest(); request.recognitionLevel = .accurate; request.recognitionLanguages = ["en-US", "hi-IN"]; request.usesLanguageCorrection = true
   do { try VNImageRequestHandler(cgImage: image).perform([request]); let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }; completion(.success(lines.joined(separator: "\n"))) }
   catch { completion(.failure(error)) }
  }))
 }
}
