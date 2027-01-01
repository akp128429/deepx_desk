import AppKit
import Foundation

final class MacFileController {
    func openPath(_ rawPath: String) throws {
        let url = try validatedURL(rawPath)
        guard FileManager.default.fileExists(atPath: url.path) else { throw failure("The requested path does not exist.") }
        NSWorkspace.shared.open(url)
    }

    func createFolder(_ rawPath: String) throws {
        let url = try validatedURL(rawPath)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func copyItem(from rawSource: String, to rawDestination: String) throws {
        let source = try validatedURL(rawSource)
        let destination = try validatedURL(rawDestination)
        guard FileManager.default.fileExists(atPath: source.path) else { throw failure("Source path does not exist.") }
        guard !FileManager.default.fileExists(atPath: destination.path) else { throw failure("Destination already exists; overwrite is not automatic.") }
        try FileManager.default.copyItem(at: source, to: destination)
    }

    func moveItem(from rawSource: String, to rawDestination: String) throws {
        let source = try validatedURL(rawSource)
        let destination = try validatedURL(rawDestination)
        guard FileManager.default.fileExists(atPath: source.path) else { throw failure("Source path does not exist.") }
        guard !FileManager.default.fileExists(atPath: destination.path) else { throw failure("Destination already exists; overwrite is not automatic.") }
        try FileManager.default.moveItem(at: source, to: destination)
    }

    func moveToTrash(_ rawPath: String) throws {
        let source = try validatedURL(rawPath)
        guard FileManager.default.fileExists(atPath: source.path) else { throw failure("Path does not exist.") }
        var resultingURL: NSURL?
        try FileManager.default.trashItem(at: source, resultingItemURL: &resultingURL)
    }

    private func validatedURL(_ raw: String) throws -> URL {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 2048, !trimmed.contains("\0") else { throw failure("Path is empty or invalid.") }
        let expanded = (trimmed as NSString).expandingTildeInPath
        let url = URL(fileURLWithPath: expanded).standardizedFileURL
        guard url.path != "/" else { throw failure("Operations on the filesystem root are blocked.") }
        return url
    }

    private func failure(_ message: String) -> NSError {
        NSError(domain: "DeepXFiles", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
