import AppKit
import Foundation

final class MacFileController {

    func listDirectory(_ rawPath: String) throws -> String {
        let url = try validatedURL(rawPath)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw failure("Path is not an existing directory.")
        }
        let urls = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey], options: [.skipsHiddenFiles])
        return urls.prefix(150).map { item in
            let values = try? item.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
            let kind = values?.isDirectory == true ? "DIR " : "FILE"
            let size = values?.fileSize.map { " · " + ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) } ?? ""
            return kind + " " + item.lastPathComponent + size
        }.joined(separator: "\n")
    }

    func readTextFile(_ rawPath: String) throws -> String {
        let url = try validatedURL(rawPath)
        let lower = url.path.lowercased()
        let blocked = ["/.ssh/", "/.aws/", "/.gnupg/", "/.config/gcloud/", "/.env", "/id_rsa", "/id_ed25519", "/keychain", "/credentials"]
        guard !blocked.contains(where: { lower.contains($0) }) else { throw failure("Reading credential and secret locations is blocked.") }
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true else { throw failure("Path is not a regular file.") }
        guard (values.fileSize ?? 0) <= 1_000_000 else { throw failure("File is larger than the 1 MB text-read limit.") }
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8) else { throw failure("File is not UTF-8 text.") }
        return String(text.prefix(100_000))
    }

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

    func moveToTrash(_ rawPath: String) throws -> String {
        let source = try validatedURL(rawPath)
        guard FileManager.default.fileExists(atPath: source.path) else { throw failure("Path does not exist.") }
        var resultingURL: NSURL?
        try FileManager.default.trashItem(at: source, resultingItemURL: &resultingURL)
        guard let trashedURL = resultingURL as URL? else { throw failure("Item was moved to Trash, but macOS did not return its restore location.") }
        return trashedURL.path
    }

    func restoreFromTrash(_ trashedPath: String, to originalPath: String) throws {
        let trashed = try validatedURL(trashedPath)
        let original = try validatedURL(originalPath)
        guard FileManager.default.fileExists(atPath: trashed.path) else { throw failure("The trashed item is no longer available for undo.") }
        guard !FileManager.default.fileExists(atPath: original.path) else { throw failure("Original path is occupied; undo will not overwrite it.") }
        try FileManager.default.moveItem(at: trashed, to: original)
    }

    func removeEmptyFolder(_ rawPath: String) throws {
        let folder = try validatedURL(rawPath)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue else { throw failure("Undo target is not a folder.") }
        let contents = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        guard contents.isEmpty else { throw failure("Folder is no longer empty; undo refused to delete its contents.") }
        try FileManager.default.removeItem(at: folder)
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
