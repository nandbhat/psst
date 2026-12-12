import Foundation
import SQLite3

public struct HistoryPolicy: Codable, Equatable {
    public var persistent = false
    public var maxItems = 100
    public var maxBytes = 25 * 1024 * 1024
    public var lifetime: TimeInterval = 0
    public var excludedApps: [String: String] = [:] // bundle ID to display name
    public init() {}
}

/// An opt-in local store. Only changed rows are encoded on each capture.
struct HistoryStore {
    let file: URL
    private struct Stamp: Equatable {
        let copiedAt: Date
        let revision: UUID?
        init(_ clip: Clip) {
            copiedAt = clip.copiedAt
            revision = clip.revision
        }
    }

    private var saved: [UUID: Stamp] = [:]
    private(set) var boards: [String] = []
    private enum Failure: Error { case database, corruptRow }

    private func transaction<T>(_ body: (OpaquePointer) throws -> T) throws -> T {
        let directory = file.deletingLastPathComponent()
        let fm = FileManager.default
        if !fm.fileExists(atPath: directory.path) {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
        }
        var connection: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOFOLLOW
        let result = sqlite3_open_v2(file.path, &connection, flags, nil)
        defer { sqlite3_close(connection) }
        guard result == SQLITE_OK, let db = connection else { throw Failure.database }
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        let setup = """
        PRAGMA secure_delete=ON;
        PRAGMA journal_mode=DELETE;
        CREATE TABLE IF NOT EXISTS clips (id TEXT UNIQUE, payload BLOB NOT NULL);
        CREATE TABLE IF NOT EXISTS pinboards (name TEXT PRIMARY KEY);
        BEGIN IMMEDIATE;
        """
        guard sqlite3_exec(db, setup, nil, nil, nil) == SQLITE_OK else { throw Failure.database }
        let value = try body(db)
        guard sqlite3_exec(db, "COMMIT", nil, nil, nil) == SQLITE_OK else { throw Failure.database }
        return value
    }

    init(file: URL) { self.file = file }

    mutating func load() throws -> [Clip] {
        var names: [String] = []
        let clips: [Clip] = try transaction { db in
            var boardQuery: OpaquePointer?
            defer { sqlite3_finalize(boardQuery) }
            guard sqlite3_prepare_v2(db, "SELECT name FROM pinboards ORDER BY name", -1, &boardQuery, nil) == SQLITE_OK
            else { throw Failure.database }
            var step = sqlite3_step(boardQuery)
            while step == SQLITE_ROW {
                guard let value = sqlite3_column_text(boardQuery, 0) else { throw Failure.corruptRow }
                names.append(String(cString: value))
                step = sqlite3_step(boardQuery)
            }
            guard step == SQLITE_DONE else { throw Failure.database }
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            guard sqlite3_prepare_v2(db, "SELECT payload FROM clips ORDER BY rowid DESC",
                                     -1, &statement, nil) == SQLITE_OK else { throw Failure.database }
            var result: [Clip] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_DONE: return result
                case SQLITE_ROW:
                    guard let bytes = sqlite3_column_blob(statement, 0) else { throw Failure.corruptRow }
                    let data = Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, 0)))
                    result.append(try PropertyListDecoder().decode(Clip.self, from: data))
                default: throw Failure.database
                }
            }
        }
        boards = names
        saved = Dictionary(clips.map { ($0.id, Stamp($0)) }, uniquingKeysWith: { first, _ in first })
        return clips.sorted { $0.copiedAt > $1.copiedAt }
    }

    mutating func save(_ clips: [Clip], boards names: [String]) throws {
        let current = Dictionary(uniqueKeysWithValues: clips.map { ($0.id, Stamp($0)) })
        let removed = saved.keys.filter { current[$0] == nil }
        let changed = clips.reversed().filter { saved[$0.id] != Stamp($0) }
        guard !removed.isEmpty || !changed.isEmpty || names != boards else { return }
        try transaction { db in
            if names != boards {
                guard sqlite3_exec(db, "DELETE FROM pinboards", nil, nil, nil) == SQLITE_OK else { throw Failure.database }
                for name in names {
                    var statement: OpaquePointer?
                    defer { sqlite3_finalize(statement) }
                    guard sqlite3_prepare_v2(db, "INSERT INTO pinboards VALUES (?)", -1, &statement, nil) == SQLITE_OK,
                          sqlite3_bind_text(statement, 1, name, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) == SQLITE_OK,
                          sqlite3_step(statement) == SQLITE_DONE else { throw Failure.database }
                }
            }
            for id in removed {
                // UUID strings are generated locally and contain only hex digits and hyphens.
                let sql = "DELETE FROM clips WHERE id = '\(id.uuidString)'"
                guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw Failure.database }
            }
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            for clip in changed {
                let data = try encoder.encode(clip)
                var statement: OpaquePointer?
                defer { sqlite3_finalize(statement) }
                let sql = "INSERT OR REPLACE INTO clips VALUES (?, ?)"
                guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { throw Failure.database }
                let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
                guard sqlite3_bind_text(statement, 1, clip.id.uuidString, -1, transient) == SQLITE_OK,
                      data.withUnsafeBytes({ sqlite3_bind_blob(statement, 2, $0.baseAddress, Int32($0.count), transient) }) == SQLITE_OK,
                      sqlite3_step(statement) == SQLITE_DONE else { throw Failure.database }
            }
        }
        saved = current
        boards = names
    }

    mutating func erase() throws {
        let fm = FileManager.default
        for suffix in ["-journal", "-shm", "-wal", ""] {
            let path = file.path + suffix
            guard fm.fileExists(atPath: path) else { continue }
            let attrs = try fm.attributesOfItem(atPath: path)
            guard attrs[.type] as? FileAttributeType == .typeRegular else { throw Failure.database }
            try fm.removeItem(atPath: path)
        }
        saved.removeAll()
        boards.removeAll()
    }
}
