import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// Local-only SQLite3 persistence layer for WireLens.
/// Never sends any captured data, rules, or settings to external servers.
final class SQLiteStore {
    static let shared = SQLiteStore()

    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "io.wirelens.sqlite", qos: .utility)
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    let databaseURL: URL

    init(databaseURL: URL? = nil) {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec

        if let url = databaseURL {
            self.databaseURL = url
        } else {
            let docs = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let folder = docs.appendingPathComponent("WireLens", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            self.databaseURL = folder.appendingPathComponent("wirelens.sqlite3")
        }

        openAndMigrate()
    }

    deinit {
        if let db = db {
            sqlite3_close(db)
        }
    }

    private func openAndMigrate() {
        queue.sync {
            if sqlite3_open_v2(
                databaseURL.path,
                &db,
                SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX,
                nil
            ) != SQLITE_OK {
                return
            }
            execute("PRAGMA journal_mode = WAL;")
            execute("PRAGMA synchronous = NORMAL;")
            execute("""
                CREATE TABLE IF NOT EXISTS flows (
                    id TEXT PRIMARY KEY,
                    timestamp REAL NOT NULL,
                    host TEXT NOT NULL,
                    method TEXT NOT NULL,
                    status_code INTEGER,
                    is_pinned INTEGER NOT NULL DEFAULT 0,
                    payload BLOB NOT NULL
                );
                CREATE INDEX IF NOT EXISTS idx_flows_ts ON flows(timestamp DESC);
                CREATE INDEX IF NOT EXISTS idx_flows_host ON flows(host);
                CREATE TABLE IF NOT EXISTS kv_store (
                    key TEXT PRIMARY KEY,
                    value BLOB NOT NULL,
                    updated_at REAL NOT NULL
                );
            """)
        }
    }

    @discardableResult
    private func execute(_ sql: String) -> Bool {
        guard let db = db else { return false }
        var errMsg: UnsafeMutablePointer<CChar>?
        let status = sqlite3_exec(db, sql, nil, nil, &errMsg)
        if status != SQLITE_OK, let errMsg = errMsg {
            sqlite3_free(errMsg)
            return false
        }
        return true
    }

    // MARK: - Flows

    func saveFlow(_ flow: CapturedFlow) {
        queue.async { [weak self] in
            self?.upsertFlowSync(flow)
        }
    }

    func saveFlows(_ flows: [CapturedFlow]) {
        guard !flows.isEmpty else { return }
        queue.async { [weak self] in
            guard let self = self else { return }
            self.execute("BEGIN TRANSACTION;")
            for flow in flows {
                self.upsertFlowSync(flow)
            }
            self.execute("COMMIT;")
        }
    }

    private func upsertFlowSync(_ flow: CapturedFlow) {
        guard let db = db, let data = try? encoder.encode(flow) else { return }
        let sql = """
            INSERT INTO flows (id, timestamp, host, method, status_code, is_pinned, payload)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                timestamp = excluded.timestamp,
                host = excluded.host,
                method = excluded.method,
                status_code = excluded.status_code,
                is_pinned = excluded.is_pinned,
                payload = excluded.payload;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_text(stmt, 1, flow.id.uuidString, -1, SQLITE_TRANSIENT)
        sqlite3_bind_double(stmt, 2, flow.timestamp.timeIntervalSince1970)
        sqlite3_bind_text(stmt, 3, flow.host, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(stmt, 4, flow.method, -1, SQLITE_TRANSIENT)
        if let code = flow.statusCode {
            sqlite3_bind_int(stmt, 5, Int32(code))
        } else {
            sqlite3_bind_null(stmt, 5)
        }
        sqlite3_bind_int(stmt, 6, flow.isPinned ? 1 : 0)
        _ = data.withUnsafeBytes { bytes in
            sqlite3_bind_blob(stmt, 7, bytes.baseAddress, Int32(data.count), SQLITE_TRANSIENT)
        }
        sqlite3_step(stmt)
    }

    func loadFlows(limit: Int = 500) -> [CapturedFlow] {
        queue.sync {
            guard let db = db else { return [] }
            let sql = "SELECT payload FROM flows ORDER BY timestamp DESC LIMIT ?;"
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_int(stmt, 1, Int32(limit))

            var results: [CapturedFlow] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                if let ptr = sqlite3_column_blob(stmt, 0) {
                    let count = Int(sqlite3_column_bytes(stmt, 0))
                    let data = Data(bytes: ptr, count: count)
                    if let flow = try? decoder.decode(CapturedFlow.self, from: data) {
                        results.append(flow)
                    }
                }
            }
            return results
        }
    }

    func deleteFlow(id: UUID) {
        queue.async { [weak self] in
            guard let db = self?.db else { return }
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, "DELETE FROM flows WHERE id = ?;", -1, &stmt, nil) == SQLITE_OK else { return }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_text(stmt, 1, id.uuidString, -1, SQLITE_TRANSIENT)
            sqlite3_step(stmt)
        }
    }

    func clearUnpinnedFlows() {
        queue.async { [weak self] in
            self?.execute("DELETE FROM flows WHERE is_pinned = 0;")
        }
    }

    func clearAllFlows() {
        queue.async { [weak self] in
            self?.execute("DELETE FROM flows;")
            self?.execute("VACUUM;")
        }
    }

    func pruneFlows(maxCount: Int) {
        queue.async { [weak self] in
            guard let db = self?.db else { return }
            let sql = """
                DELETE FROM flows WHERE is_pinned = 0 AND id NOT IN (
                    SELECT id FROM flows ORDER BY timestamp DESC LIMIT ?
                );
            """
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_int(stmt, 1, Int32(max(100, maxCount)))
            sqlite3_step(stmt)
        }
    }

    var databaseSizeBytes: Int64 {
        let attrs = try? FileManager.default.attributesOfItem(atPath: databaseURL.path)
        return (attrs?[.size] as? Int64) ?? 0
    }

    // MARK: - Key-Value Store (Rules, Collections, Environments, Settings)

    func saveCodable<T: Encodable>(_ value: T, forKey key: String) {
        queue.async { [weak self] in
            guard let self = self, let db = self.db, let data = try? self.encoder.encode(value) else { return }
            let sql = """
                INSERT INTO kv_store (key, value, updated_at)
                VALUES (?, ?, ?)
                ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at;
            """
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_text(stmt, 1, key, -1, SQLITE_TRANSIENT)
            _ = data.withUnsafeBytes { bytes in
                sqlite3_bind_blob(stmt, 2, bytes.baseAddress, Int32(data.count), SQLITE_TRANSIENT)
            }
            sqlite3_bind_double(stmt, 3, Date().timeIntervalSince1970)
            sqlite3_step(stmt)
        }
    }

    func loadCodable<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        queue.sync {
            guard let db = db else { return nil }
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT value FROM kv_store WHERE key = ?;", -1, &stmt, nil) == SQLITE_OK else {
                return nil
            }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_text(stmt, 1, key, -1, SQLITE_TRANSIENT)
            guard sqlite3_step(stmt) == SQLITE_ROW, let ptr = sqlite3_column_blob(stmt, 0) else {
                return nil
            }
            let count = Int(sqlite3_column_bytes(stmt, 0))
            let data = Data(bytes: ptr, count: count)
            return try? decoder.decode(type, from: data)
        }
    }
}
