import ClipboardCore
import CryptoKit
import Foundation
import SQLite3

extension HistoryChecks {
    static func testEncryption() throws {
        // Match the other tests. SQLite NOFOLLOW rejects symlinked system temp paths.
        let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent(".build").appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("test.sqlite")
        let board = MemoryClipboard()
        var policy = HistoryPolicy()
        policy.persistent = true
        let secret = "synthetic-private-text-431"
        let pin = "synthetic-pinboard-169"
        let memory = ClipboardHistory(board: board)
        board.text = secret
        memory.poll(source: "SyntheticSource")
        let clip = memory.clips[0]
        let payload = try PropertyListEncoder().encode(clip).map { String(format: "%02x", $0) }.joined()
        func sql(_ script: String) {
            var db: OpaquePointer?
            precondition(sqlite3_open(file.path, &db) == SQLITE_OK)
            defer { sqlite3_close(db) }
            precondition(sqlite3_exec(db, script, nil, nil, nil) == SQLITE_OK)
        }
        sql("""
            CREATE TABLE clips (id TEXT UNIQUE, payload BLOB NOT NULL);
            CREATE TABLE pinboards (name TEXT PRIMARY KEY);
            INSERT INTO clips VALUES ('\(clip.id.uuidString)', X'\(payload)');
            INSERT INTO pinboards VALUES ('\(pin)');
            """)
        func open(_ provider: @escaping (Bool) throws -> SymmetricKey) -> ClipboardHistory {
            let history = ClipboardHistory(board: board, file: file, keyProvider: provider)
            history.configure(policy)
            return history
        }
        func assertPreserved(_ provider: @escaping (Bool) throws -> SymmetricKey) throws {
            let before = try Data(contentsOf: file)
            let blocked = open(provider)
            precondition(blocked.storageFailed && !blocked.policy.persistent && blocked.clips.isEmpty)
            board.text = "in-memory only"
            blocked.poll()
            blocked.clear()
            blocked.configure(HistoryPolicy())
            let after = try Data(contentsOf: file)
            precondition(before == after && blocked.storageFailed)
        }
        try assertPreserved { _ in throw CocoaError(.fileReadNoPermission) }
        // Force a failure after the legacy tables have been cleared in the transaction.
        sql("CREATE TRIGGER reject_write BEFORE INSERT ON clips BEGIN SELECT RAISE(ABORT, 'test'); END")
        try assertPreserved(testKey)
        sql("DROP TRIGGER reject_write")
        let restored = open(testKey)
        precondition(restored.items == [secret] && restored.boards == [pin])
        try restored.organize(clip.id, title: "SyntheticTitle", toggleBoard: pin)
        let bytes = try Data(contentsOf: file)
        for text in [secret, pin, "SyntheticSource", "SyntheticTitle", "bplist00"] {
            precondition(bytes.range(of: Data(text.utf8)) == nil)
        }
        try assertPreserved { create in
            precondition(!create)
            throw CocoaError(.fileReadNoPermission)
        }
        try assertPreserved { _ in SymmetricKey(size: .bits256) }
        precondition(open(testKey).clips.first?.details.title == "SyntheticTitle")
        // Recreate the encrypted rows written by psst Beta 2 using its original format.
        func betaTwoRow<T: Encodable>(_ id: String, _ value: T) throws -> String {
            let data = try PropertyListEncoder().encode(value)
            let box = try AES.GCM.seal(data, using: testKey(false),
                                       authenticating: Data("psst.history.v1/\(id)".utf8))
            return box.combined!.map { String(format: "%02x", $0) }.joined()
        }
        let oldClip = try betaTwoRow(clip.id.uuidString, clip)
        let oldBoards = try betaTwoRow("boards", [pin])
        sql("""
            UPDATE clips SET payload=X'\(oldClip)' WHERE id='\(clip.id.uuidString)';
            UPDATE clips SET payload=X'\(oldBoards)' WHERE id='boards';
            """)
        let upgraded = open { create in
            precondition(!create)
            return testKey(false)
        }
        precondition(!upgraded.storageFailed && upgraded.items == [secret] && upgraded.boards == [pin])
        try upgraded.saveSnippet(title: "Name", text: "Mira Chen")
        precondition(open(testKey).clips.first?.source == "CocoPaste")
        sql("UPDATE clips SET payload=zeroblob(length(payload)) WHERE id != 'boards'")
        try assertPreserved(testKey)
    }
}
