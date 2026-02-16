import Foundation
import SQLite3

struct TimelineEntry: Identifiable {
    let id: Int64
    let timestamp: Date
    let type: String        // "opened", "closed", "stateChanged"
    let process: String
    let hostname: String?
    let remoteAddr: String
    let protocolName: String
    let category: String
    let verdict: String?
}

final class TimelineStore {
    static let shared = TimelineStore()

    // SQLITE_TRANSIENT tells SQLite to copy the string data immediately,
    // avoiding use-after-free from temporary NSString conversions.
    private static let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private var db: OpaquePointer?
    private var buffer: [(type: String, process: String, hostname: String?, remoteAddr: String, protocolName: String, category: String, verdict: String?)] = []
    private let bufferLimit = 10
    private let queue = DispatchQueue(label: "com.sentrywall.timeline", qos: .utility)

    private init() {
        openDatabase()
        createTable()
        prune()
    }

    deinit {
        sqlite3_close(db)
    }

    // MARK: - Database Setup

    private func openDatabase() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("Sentrywall")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dbPath = dir.appendingPathComponent("timeline.sqlite").path

        if sqlite3_open(dbPath, &db) != SQLITE_OK {
            print("[TimelineStore] Failed to open database: \(String(cString: sqlite3_errmsg(db)))")
        }

        // Enable WAL mode for better concurrent performance
        sqlite3_exec(db, "PRAGMA journal_mode=WAL", nil, nil, nil)
    }

    private func createTable() {
        let sql = """
        CREATE TABLE IF NOT EXISTS events (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            timestamp REAL NOT NULL,
            type TEXT NOT NULL,
            process TEXT NOT NULL,
            hostname TEXT,
            remote_addr TEXT NOT NULL,
            protocol TEXT NOT NULL,
            category TEXT NOT NULL,
            verdict TEXT
        );
        CREATE INDEX IF NOT EXISTS idx_events_timestamp ON events(timestamp);
        CREATE INDEX IF NOT EXISTS idx_events_process_timestamp ON events(process, timestamp);
        """
        sqlite3_exec(db, sql, nil, nil, nil)
    }

    // MARK: - Record

    func record(type: String, process: String, hostname: String?, remoteAddr: String, protocolName: String, category: String, verdict: String?) {
        queue.async { [weak self] in
            guard let self else { return }
            self.buffer.append((type: type, process: process, hostname: hostname, remoteAddr: remoteAddr, protocolName: protocolName, category: category, verdict: verdict))
            if self.buffer.count >= self.bufferLimit {
                self.flushBuffer()
            }
        }
    }

    func recordEvent(_ event: ConnectionEvent, classifier: DomainClassifier) {
        switch event {
        case .opened(let conn, _, _):
            let cat = classifier.classify(conn.hostname)
            record(
                type: "opened",
                process: conn.process.name,
                hostname: conn.hostname,
                remoteAddr: conn.connId.remote_addr,
                protocolName: conn.connId.protocol.displayName,
                category: cat.label,
                verdict: conn.verdict?.action == .Deny ? "denied" : "allowed"
            )
        case .closed(let connId, let proc, _, _):
            record(
                type: "closed",
                process: proc.name,
                hostname: nil,
                remoteAddr: connId.remote_addr,
                protocolName: connId.protocol.displayName,
                category: "unknown",
                verdict: nil
            )
        case .stateChanged(let connId, let proc, _, _, _, _):
            record(
                type: "stateChanged",
                process: proc.name,
                hostname: nil,
                remoteAddr: connId.remote_addr,
                protocolName: connId.protocol.displayName,
                category: "unknown",
                verdict: nil
            )
        }
    }

    private func flushBuffer() {
        guard !buffer.isEmpty else { return }
        let entries = buffer
        buffer.removeAll()

        sqlite3_exec(db, "BEGIN TRANSACTION", nil, nil, nil)

        let sql = "INSERT INTO events (timestamp, type, process, hostname, remote_addr, protocol, category, verdict) VALUES (?, ?, ?, ?, ?, ?, ?, ?)"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
            return
        }

        let now = Date().timeIntervalSince1970

        let transient = Self.SQLITE_TRANSIENT
        for entry in entries {
            sqlite3_bind_double(stmt, 1, now)
            sqlite3_bind_text(stmt, 2, (entry.type as NSString).utf8String, -1, transient)
            sqlite3_bind_text(stmt, 3, (entry.process as NSString).utf8String, -1, transient)
            if let hostname = entry.hostname {
                sqlite3_bind_text(stmt, 4, (hostname as NSString).utf8String, -1, transient)
            } else {
                sqlite3_bind_null(stmt, 4)
            }
            sqlite3_bind_text(stmt, 5, (entry.remoteAddr as NSString).utf8String, -1, transient)
            sqlite3_bind_text(stmt, 6, (entry.protocolName as NSString).utf8String, -1, transient)
            sqlite3_bind_text(stmt, 7, (entry.category as NSString).utf8String, -1, transient)
            if let verdict = entry.verdict {
                sqlite3_bind_text(stmt, 8, (verdict as NSString).utf8String, -1, transient)
            } else {
                sqlite3_bind_null(stmt, 8)
            }

            sqlite3_step(stmt)
            sqlite3_reset(stmt)
        }

        sqlite3_finalize(stmt)
        sqlite3_exec(db, "COMMIT", nil, nil, nil)
    }

    // MARK: - Query

    func query(
        processName: String? = nil,
        hostname: String? = nil,
        since: Date? = nil,
        limit: Int = 500
    ) -> [TimelineEntry] {
        // Flush any buffered entries first
        queue.sync { self.flushBuffer() }

        var conditions: [String] = []
        if processName != nil { conditions.append("process = ?") }
        if hostname != nil { conditions.append("hostname LIKE ?") }
        if since != nil { conditions.append("timestamp >= ?") }

        var sql = "SELECT id, timestamp, type, process, hostname, remote_addr, protocol, category, verdict FROM events"
        if !conditions.isEmpty {
            sql += " WHERE " + conditions.joined(separator: " AND ")
        }
        sql += " ORDER BY timestamp DESC LIMIT \(limit)"

        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }

        let transient = Self.SQLITE_TRANSIENT
        var idx: Int32 = 1
        if let processName {
            sqlite3_bind_text(stmt, idx, (processName as NSString).utf8String, -1, transient)
            idx += 1
        }
        if let hostname {
            sqlite3_bind_text(stmt, idx, ("%\(hostname)%" as NSString).utf8String, -1, transient)
            idx += 1
        }
        if let since {
            sqlite3_bind_double(stmt, idx, since.timeIntervalSince1970)
        }

        var results: [TimelineEntry] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let entry = TimelineEntry(
                id: sqlite3_column_int64(stmt, 0),
                timestamp: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 1)),
                type: String(cString: sqlite3_column_text(stmt, 2)),
                process: String(cString: sqlite3_column_text(stmt, 3)),
                hostname: sqlite3_column_type(stmt, 4) != SQLITE_NULL ? String(cString: sqlite3_column_text(stmt, 4)) : nil,
                remoteAddr: String(cString: sqlite3_column_text(stmt, 5)),
                protocolName: String(cString: sqlite3_column_text(stmt, 6)),
                category: String(cString: sqlite3_column_text(stmt, 7)),
                verdict: sqlite3_column_type(stmt, 8) != SQLITE_NULL ? String(cString: sqlite3_column_text(stmt, 8)) : nil
            )
            results.append(entry)
        }

        sqlite3_finalize(stmt)
        return results
    }

    // MARK: - Prune

    func prune(olderThan days: Int = 30) {
        let cutoff = Date().addingTimeInterval(-Double(days * 86400)).timeIntervalSince1970
        let sql = "DELETE FROM events WHERE timestamp < ?"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        sqlite3_bind_double(stmt, 1, cutoff)
        sqlite3_step(stmt)
        sqlite3_finalize(stmt)
    }
}
