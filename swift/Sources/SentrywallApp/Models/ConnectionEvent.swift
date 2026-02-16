import Foundation

/// ConnectionEvent matches Rust's externally-tagged enum serialization:
/// {"Opened": {"connection": {...}, "timestamp": "..."}}
/// {"Closed": {"id": {...}, "process": {...}, "timestamp": "..."}}
/// {"StateChanged": {"id": {...}, "process": {...}, "old_state": "...", "new_state": "...", "timestamp": "..."}}
enum ConnectionEvent: Identifiable {
    case opened(connection: Connection, timestamp: String, id: UUID = UUID())
    case closed(id: ConnectionId, process: ProcessInfo, timestamp: String, eventId: UUID = UUID())
    case stateChanged(id: ConnectionId, process: ProcessInfo, oldState: ConnectionState, newState: ConnectionState, timestamp: String, eventId: UUID = UUID())

    var id: UUID {
        switch self {
        case .opened(_, _, let id): return id
        case .closed(_, _, _, let id): return id
        case .stateChanged(_, _, _, _, _, let id): return id
        }
    }

    var timestampString: String {
        switch self {
        case .opened(_, let ts, _): return ts
        case .closed(_, _, let ts, _): return ts
        case .stateChanged(_, _, _, _, let ts, _): return ts
        }
    }

    var processInfo: ProcessInfo {
        switch self {
        case .opened(let conn, _, _): return conn.process
        case .closed(_, let proc, _, _): return proc
        case .stateChanged(_, let proc, _, _, _, _): return proc
        }
    }

    var summary: String {
        switch self {
        case .opened(let conn, _, _):
            return "NEW \(conn.connId.protocol.displayName) \(conn.process.name) → \(conn.connId.remote_addr)"
        case .closed(let connId, let proc, _, _):
            return "CLOSE \(connId.protocol.displayName) \(proc.name) → \(connId.remote_addr)"
        case .stateChanged(let connId, let proc, _, let newState, _, _):
            return "STATE \(connId.protocol.displayName) \(proc.name) → \(newState.displayName)"
        }
    }
}

extension ConnectionEvent: Decodable {
    private enum CodingKeys: String, CodingKey {
        case Opened, Closed, StateChanged
    }

    private struct OpenedPayload: Decodable {
        let connection: Connection
        let timestamp: String
    }

    private struct ClosedPayload: Decodable {
        let id: ConnectionId
        let process: ProcessInfo
        let timestamp: String
    }

    private struct StateChangedPayload: Decodable {
        let id: ConnectionId
        let process: ProcessInfo
        let old_state: ConnectionState
        let new_state: ConnectionState
        let timestamp: String
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        if let payload = try container.decodeIfPresent(OpenedPayload.self, forKey: .Opened) {
            self = .opened(connection: payload.connection, timestamp: payload.timestamp)
        } else if let payload = try container.decodeIfPresent(ClosedPayload.self, forKey: .Closed) {
            self = .closed(id: payload.id, process: payload.process, timestamp: payload.timestamp)
        } else if let payload = try container.decodeIfPresent(StateChangedPayload.self, forKey: .StateChanged) {
            self = .stateChanged(
                id: payload.id,
                process: payload.process,
                oldState: payload.old_state,
                newState: payload.new_state,
                timestamp: payload.timestamp
            )
        } else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unknown ConnectionEvent variant")
            )
        }
    }
}
