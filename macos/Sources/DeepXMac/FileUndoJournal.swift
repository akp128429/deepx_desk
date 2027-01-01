import Foundation

struct FileUndoRecord: Codable {
    let kind: String
    let first: String
    let second: String?
    let description: String
    let createdAt: Date

    init(kind: String, first: String, second: String?, description: String) {
        self.kind = kind
        self.first = first
        self.second = second
        self.description = description
        self.createdAt = Date()
    }
}

enum FileUndoJournal {
    private static let key = "deepx.fileUndoRecord.v1"

    static func save(_ record: FileUndoRecord) {
        guard let data = try? JSONEncoder().encode(record) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    static func load() -> FileUndoRecord? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        guard let record = try? JSONDecoder().decode(FileUndoRecord.self, from: data),
              Date().timeIntervalSince(record.createdAt) < 60 * 60 * 24 * 30 else {
            clear()
            return nil
        }
        return record
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
