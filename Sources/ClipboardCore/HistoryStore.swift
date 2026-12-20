import CryptoKit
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

/// Only changed rows are sealed on each capture. The boards row also verifies the key for empty libraries.
struct HistoryStore {
    let file: URL
    var hasExistingData: Bool {
        guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return true }
        return size > 0
    }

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
        BEGIN IMMEDIATE;
        CREATE TABLE IF NOT EXISTS clips (id TEXT UNIQUE, payload BLOB NOT NULL);
        """
        guard sqlite3_exec(db, setup, nil, nil, nil) == SQLITE_OK else { throw Failure.database }
        defer { if sqlite3_get_autocommit(db) == 0 { sqlite3_exec(db, "ROLLBACK", nil, nil, nil) } }
        let value = try body(db)
        guard sqlite3_exec(db, "COMMIT", nil, nil, nil) == SQLITE_OK else { throw Failure.database }
        return value
    }

    private let keyProvider: (Bool) throws -> SymmetricKey
    private var key: SymmetricKey?

    init(file: URL, keyProvider: @escaping (Bool) throws -> SymmetricKey) {
        self.file = file
        self.keyProvider = keyProvider
    }

    private static func version(_ db: OpaquePointer) throws -> Int32 {
        var query: OpaquePointer?
        defer { sqlite3_finalize(query) }
        guard sqlite3_prepare_v2(db, "PRAGMA user_version", -1, &query, nil) == SQLITE_OK,
              sqlite3_step(query) == SQLITE_ROW else { throw Failure.database }
        return sqlite3_column_int(query, 0)
    }

    private static func legacyBoards(_ db: OpaquePointer) throws -> [String] {
        var query: OpaquePointer?
        defer { sqlite3_finalize(query) }
        guard sqlite3_exec(db, "CREATE TABLE IF NOT EXISTS pinboards (name TEXT PRIMARY KEY)", nil, nil, nil) == SQLITE_OK,
              sqlite3_prepare_v2(db, "SELECT name FROM pinboards ORDER BY name", -1, &query, nil) == SQLITE_OK
        else { throw Failure.database }
        var names: [String] = []
        var step = sqlite3_step(query)
        while step == SQLITE_ROW {
            guard let value = sqlite3_column_text(query, 0) else { throw Failure.corruptRow }
            names.append(String(cString: value))
            step = sqlite3_step(query)
        }
        guard step == SQLITE_DONE else { throw Failure.database }
        return names
    }

    // Part of the on-disk format, independent of the app's display name.
    private static func context(_ id: String) -> Data { Data("psst.history.v1/\(id)".utf8) }

    private static func put<T: Encodable>(_ value: T, id: String, key: SymmetricKey, db: OpaquePointer) throws {
        let data = try PropertyListEncoder().encode(value)
        guard let sealed = try AES.GCM.seal(data, using: key, authenticating: context(id)).combined
        else { throw Failure.corruptRow }
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO clips VALUES (?, ?)", -1, &statement, nil) == SQLITE_OK,
              sqlite3_bind_text(statement, 1, id, -1, transient) == SQLITE_OK,
              sealed.withUnsafeBytes({ sqlite3_bind_blob(statement, 2, $0.baseAddress, Int32($0.count), transient) }) == SQLITE_OK,
              sqlite3_step(statement) == SQLITE_DONE else { throw Failure.database }
    }

    mutating func load() throws -> [Clip] {
        let result = try transaction { db in
            let version = try Self.version(db)
            guard version == 0 || version == 1 else { throw Failure.database }
            let legacy = version == 0
            let key = try keyProvider(legacy)
            var names: [String]? = legacy ? try Self.legacyBoards(db) : nil
            var clips: [Clip] = []
            let decoder = PropertyListDecoder()
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            guard sqlite3_prepare_v2(db, "SELECT id, payload FROM clips ORDER BY rowid DESC", -1, &statement, nil) == SQLITE_OK
            else { throw Failure.database }
            var step = sqlite3_step(statement)
            while step == SQLITE_ROW {
                guard let name = sqlite3_column_text(statement, 0),
                      let bytes = sqlite3_column_blob(statement, 1) else { throw Failure.corruptRow }
                let id = String(cString: name)
                let payload = Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, 1)))
                let data = legacy ? payload : try AES.GCM.open(AES.GCM.SealedBox(combined: payload),
                                                               using: key, authenticating: Self.context(id))
                if !legacy && id == "boards" {
                    names = try decoder.decode([String].self, from: data)
                } else {
                    let clip = try decoder.decode(Clip.self, from: data)
                    guard id == clip.id.uuidString else { throw Failure.corruptRow }
                    clips.append(clip)
                }
                step = sqlite3_step(statement)
            }
            guard step == SQLITE_DONE, let names else { throw Failure.corruptRow }
            // Decode everything before changing anything. A failed conversion rolls back
            // both tables and the format version together.
            if legacy {
                guard sqlite3_exec(db, "DELETE FROM clips; DROP TABLE pinboards; PRAGMA user_version=1", nil, nil, nil) == SQLITE_OK
                else { throw Failure.database }
                try Self.put(names, id: "boards", key: key, db: db)
                for clip in clips.reversed() {
                    try Self.put(clip, id: clip.id.uuidString, key: key, db: db)
                }
            }
            return (key: key, boards: names, clips: clips)
        }
        key = result.key
        boards = result.boards
        let clips = result.clips
        saved = Dictionary(uniqueKeysWithValues: clips.map { ($0.id, Stamp($0)) })
        return clips.sorted { $0.copiedAt > $1.copiedAt }
    }

    mutating func save(_ clips: [Clip], boards names: [String]) throws {
        let current = Dictionary(uniqueKeysWithValues: clips.map { ($0.id, Stamp($0)) })
        let removed = saved.keys.filter { current[$0] == nil }
        let changed = clips.reversed().filter { saved[$0.id] != Stamp($0) }
        guard !removed.isEmpty || !changed.isEmpty || names != boards else { return }
        // Clear History can remove the store while saving is still enabled.
        if key == nil {
            guard !FileManager.default.fileExists(atPath: file.path) else { throw Failure.database }
            _ = try load()
        }
        guard let key else { throw Failure.database }
        try transaction { db in
            guard try Self.version(db) == 1 else { throw Failure.database }
            if names != boards {
                try Self.put(names, id: "boards", key: key, db: db)
            }
            for id in removed {
                let sql = "DELETE FROM clips WHERE id = '\(id.uuidString)'"
                guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw Failure.database }
            }
            for clip in changed {
                try Self.put(clip, id: clip.id.uuidString, key: key, db: db)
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
        key = nil
        saved.removeAll()
        boards.removeAll()
    }
}
