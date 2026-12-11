import Foundation
import SQLite3

enum ClipError: LocalizedError {
    case storage, missing
    var errorDescription: String? {
        self == .storage ? "无法保存草稿，请检查本机存储空间" : "找不到这份草稿"
    }
}

final class ClipDatabase {
    let path: String
    private var db: OpaquePointer?
    init() throws {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.app.wordscut.library") else { throw ClipError.storage }
        path = container.appendingPathComponent("clips.db").path
        guard sqlite3_open(path, &db) == SQLITE_OK else { throw ClipError.storage }
        sqlite3_busy_timeout(db, 2500)
        try execute("CREATE TABLE IF NOT EXISTS clips (id TEXT PRIMARY KEY, body TEXT NOT NULL DEFAULT '', created INTEGER NOT NULL, draft INTEGER NOT NULL DEFAULT 1, category TEXT, tags TEXT NOT NULL DEFAULT '[]', pending INTEGER NOT NULL DEFAULT 0, reading INTEGER NOT NULL DEFAULT 0)")
    }
    deinit { sqlite3_close(db) }

    func appendRecognized(_ text: String, key: String, id: String, separator: String) throws -> Bool {
        try execute("CREATE TABLE IF NOT EXISTS seen (clip TEXT, block TEXT, PRIMARY KEY(clip,block))")
        try execute("BEGIN IMMEDIATE")
        do {
            try execute("INSERT OR IGNORE INTO seen(clip,block) VALUES(?,?)", [id,key])
            let fresh = sqlite3_changes(db) > 0
            if fresh {
                try execute("UPDATE clips SET body=body || ? WHERE id=? AND draft=1", [separator + text,id])
            }
            try execute("COMMIT")
            return fresh
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    private func prepare(_ sql: String, _ values: [String]) throws -> OpaquePointer {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt = stmt else { throw ClipError.storage }
        for (index, value) in values.enumerated() {
            sqlite3_bind_text(stmt, Int32(index + 1), value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        }
        return stmt
    }
    func execute(_ sql: String, _ values: [String] = []) throws {
        let stmt = try prepare(sql, values)
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_DONE else { throw ClipError.storage }
    }
    func draft(_ id: String) throws -> (String, Bool) {
        let stmt = try prepare("SELECT body,reading FROM clips WHERE id=? AND draft=1", [id])
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_ROW else { throw ClipError.missing }
        return (String(cString: sqlite3_column_text(stmt, 0)), sqlite3_column_int(stmt, 1) == 1)
    }
}

