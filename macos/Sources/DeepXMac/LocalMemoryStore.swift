import Foundation
import SQLite3

final class LocalMemoryStore {
    private var db: OpaquePointer?
    private let lock = NSLock()
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init() throws {
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("DeepXJarvis", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: root.path)
        let path = root.appendingPathComponent("memory.sqlite").path
        guard sqlite3_open(path, &db) == SQLITE_OK else { throw failure("Could not open local memory database.") }
        try execute("PRAGMA journal_mode=WAL;")
        try execute("PRAGMA busy_timeout=3000;")
        try execute("CREATE TABLE IF NOT EXISTS memories (id INTEGER PRIMARY KEY AUTOINCREMENT, body TEXT NOT NULL, created_at REAL NOT NULL);")
        try execute("CREATE TABLE IF NOT EXISTS chat_history (id INTEGER PRIMARY KEY AUTOINCREMENT, line TEXT NOT NULL, created_at REAL NOT NULL);")
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
    }

    deinit { sqlite3_close(db) }

    func save(_ raw: String) throws {
        let body = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, body.count <= 1000 else { throw failure("Memory must be 1–1,000 characters.") }
        let secret = try NSRegularExpression(pattern: "(?i)\\b(password|passcode|otp|one.time.password|api[_ -]?key|secret|bearer|private key|token|credential|access[_ -]?key|ssh key|client[_ -]?secret|refresh[_ -]?token)\\b")
        let range = NSRange(body.startIndex..., in: body)
        guard secret.firstMatch(in: body, range: range) == nil else { throw failure("This looks like a secret or credential. It was not saved.") }
        lock.lock(); defer { lock.unlock() }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "INSERT INTO memories(body, created_at) VALUES(?, ?)", -1, &statement, nil) == SQLITE_OK else {
            throw failure("Could not prepare memory insert.")
        }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, body, -1, transient)
        sqlite3_bind_double(statement, 2, Date().timeIntervalSince1970)
        guard sqlite3_step(statement) == SQLITE_DONE else { throw failure("Could not save memory.") }
    }

    func recent(limit: Int = 20) -> [String] {
        lock.lock(); defer { lock.unlock() }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT body FROM memories ORDER BY id DESC LIMIT ?", -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(max(1, min(limit, 100))))
        var rows: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            if let value = sqlite3_column_text(statement, 0) { rows.append(String(cString: value)) }
        }
        return rows
    }


    func appendChat(_ line: String) {
        let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 5000 else { return }
        let sensitive = try? NSRegularExpression(pattern: "(?i)\\b(password|passcode|otp|api[_ -]?key|secret|bearer|token|credential|private key|ssh key)\\b")
        if sensitive?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil { return }
        lock.lock(); defer { lock.unlock() }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "INSERT INTO chat_history(line, created_at) VALUES(?, ?)", -1, &statement, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, text, -1, transient)
        sqlite3_bind_double(statement, 2, Date().timeIntervalSince1970)
        _ = sqlite3_step(statement)
    }

    func recentChat(limit: Int = 80) -> [String] {
        lock.lock(); defer { lock.unlock() }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT line FROM chat_history ORDER BY id DESC LIMIT ?", -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(max(1, min(limit, 200))))
        var rows: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            if let value = sqlite3_column_text(statement, 0) { rows.append(String(cString: value)) }
        }
        return rows.reversed()
    }


    func searchMemories(_ query: String, limit: Int = 12) -> [String] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return recent(limit: limit) }
        lock.lock(); defer { lock.unlock() }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT body FROM memories WHERE body LIKE ? ORDER BY id DESC LIMIT ?", -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        let pattern = "%" + q + "%"
        sqlite3_bind_text(statement, 1, pattern, -1, transient)
        sqlite3_bind_int(statement, 2, Int32(max(1, min(limit, 50))))
        var rows: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            if let value = sqlite3_column_text(statement, 0) { rows.append(String(cString: value)) }
        }
        return rows
    }

    func searchChat(_ query: String, limit: Int = 12) -> [String] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        lock.lock(); defer { lock.unlock() }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT line FROM chat_history WHERE line LIKE ? ORDER BY id DESC LIMIT ?", -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        let pattern = "%" + q + "%"
        sqlite3_bind_text(statement, 1, pattern, -1, transient)
        sqlite3_bind_int(statement, 2, Int32(max(1, min(limit, 50))))
        var rows: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            if let value = sqlite3_column_text(statement, 0) { rows.append(String(cString: value)) }
        }
        return rows
    }

    func updateMemory(old rawOld: String, new rawNew: String) throws {
        let oldBody = rawOld.trimmingCharacters(in: .whitespacesAndNewlines)
        let newBody = rawNew.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !oldBody.isEmpty, !newBody.isEmpty, newBody.count <= 1000 else { throw failure("Memory text must contain 1–1,000 characters.") }
        let secret = try NSRegularExpression(pattern: "(?i)\\b(password|passcode|otp|api[_ -]?key|secret|bearer|private key|token|credential|ssh key)\\b")
        guard secret.firstMatch(in: newBody, range: NSRange(newBody.startIndex..., in: newBody)) == nil else { throw failure("This looks like a secret or credential. It was not saved.") }
        lock.lock(); defer { lock.unlock() }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "UPDATE memories SET body = ? WHERE body = ?", -1, &statement, nil) == SQLITE_OK else { throw failure("Could not prepare memory update.") }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, newBody, -1, transient)
        sqlite3_bind_text(statement, 2, oldBody, -1, transient)
        guard sqlite3_step(statement) == SQLITE_DONE, sqlite3_changes(db) > 0 else { throw failure("The original memory was not found.") }
    }

    func deleteExactMemory(_ raw: String) throws {
        let body = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { throw failure("Exact memory text is required.") }
        lock.lock(); defer { lock.unlock() }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "DELETE FROM memories WHERE body = ?", -1, &statement, nil) == SQLITE_OK else { throw failure("Could not prepare memory deletion.") }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, body, -1, transient)
        guard sqlite3_step(statement) == SQLITE_DONE, sqlite3_changes(db) > 0 else { throw failure("No exact matching memory was found.") }
    }


    func deleteAllMemories() throws {
        lock.lock(); defer { lock.unlock() }
        try execute("DELETE FROM memories;")
    }

    func deleteAllChatHistory() throws {
        lock.lock(); defer { lock.unlock() }
        try execute("DELETE FROM chat_history;")
    }

    func exportJSON() throws -> Data {
        lock.lock(); defer { lock.unlock() }
        var memoriesOut: [[String: Any]] = []
        var chatsOut: [[String: Any]] = []
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT id, body, created_at FROM memories ORDER BY id ASC", -1, &statement, nil) == SQLITE_OK else {
            throw failure("Could not prepare memory export.")
        }
        while sqlite3_step(statement) == SQLITE_ROW {
            let body = sqlite3_column_text(statement, 1).map { String(cString: $0) } ?? ""
            memoriesOut.append(["id": sqlite3_column_int64(statement, 0), "body": body, "created_at": sqlite3_column_double(statement, 2)])
        }
        sqlite3_finalize(statement)
        statement = nil
        guard sqlite3_prepare_v2(db, "SELECT id, line, created_at FROM chat_history ORDER BY id ASC", -1, &statement, nil) == SQLITE_OK else {
            throw failure("Could not prepare chat export.")
        }
        while sqlite3_step(statement) == SQLITE_ROW {
            let line = sqlite3_column_text(statement, 1).map { String(cString: $0) } ?? ""
            chatsOut.append(["id": sqlite3_column_int64(statement, 0), "line": line, "created_at": sqlite3_column_double(statement, 2)])
        }
        sqlite3_finalize(statement)
        return try JSONSerialization.data(withJSONObject: [
            "format": "deepx-jarvis-local-export-v1",
            "exported_at": Date().timeIntervalSince1970,
            "memories": memoriesOut,
            "chat_history": chatsOut
        ], options: [.prettyPrinted, .sortedKeys])
    }

    func createRotatingBackup(keep newestCount: Int = 5) throws -> URL {
        lock.lock()
        defer { lock.unlock() }
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("DeepXJarvis", isDirectory: true)
        let backupDirectory = root.appendingPathComponent("Backups", isDirectory: true)
        try FileManager.default.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: backupDirectory.path)
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let destination = backupDirectory.appendingPathComponent("memory-\(stamp).sqlite")
        var backupDB: OpaquePointer?
        guard sqlite3_open(destination.path, &backupDB) == SQLITE_OK, let backupDB else {
            if let backupDB { sqlite3_close(backupDB) }
            throw failure("Could not create a SQLite backup database.")
        }
        let backup = sqlite3_backup_init(backupDB, "main", db, "main")
        guard let backup else {
            sqlite3_close(backupDB)
            try? FileManager.default.removeItem(at: destination)
            throw failure("Could not initialise SQLite backup.")
        }
        let stepResult = sqlite3_backup_step(backup, -1)
        let finishResult = sqlite3_backup_finish(backup)
        let closeResult = sqlite3_close(backupDB)
        guard (stepResult == SQLITE_DONE || stepResult == SQLITE_OK), finishResult == SQLITE_OK, closeResult == SQLITE_OK else {
            try? FileManager.default.removeItem(at: destination)
            throw failure("SQLite backup did not finish cleanly.")
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destination.path)
        let backups = (try? FileManager.default.contentsOfDirectory(at: backupDirectory, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []
        let ordered = backups.filter { $0.pathExtension == "sqlite" }.sorted {
            let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a > b
        }
        for obsolete in ordered.dropFirst(max(1, min(newestCount, 20))) {
            try? FileManager.default.removeItem(at: obsolete)
        }
        return destination
    }

    func integrityCheck() -> String {
        lock.lock(); defer { lock.unlock() }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA quick_check;", -1, &statement, nil) == SQLITE_OK else { return "SQLite integrity check could not start." }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW, let value = sqlite3_column_text(statement, 0) else { return "SQLite integrity check returned no result." }
        let result = String(cString: value)
        return result == "ok" ? "SQLite database integrity: OK." : "SQLite database integrity warning: " + result
    }

    private func execute(_ sql: String) throws {
        var error: UnsafeMutablePointer<Int8>?
        guard sqlite3_exec(db, sql, nil, nil, &error) == SQLITE_OK else {
            let message = error.map { String(cString: $0) } ?? "SQLite operation failed."
            sqlite3_free(error)
            throw failure(message)
        }
    }

    private func failure(_ message: String) -> NSError {
        NSError(domain: "DeepXMemory", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
