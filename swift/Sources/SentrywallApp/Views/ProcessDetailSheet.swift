import SwiftUI

struct ProcessDetailSheet: View {
    let connection: Connection
    @Environment(\.dismiss) private var dismiss
    @Environment(ConnectionMonitorVM.self) private var vm

    var processConnections: [Connection] {
        vm.connections.filter { $0.process.name == connection.process.name }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                Image(systemName: "app.fill")
                    .font(.title)
                    .foregroundStyle(.blue)
                VStack(alignment: .leading) {
                    Text(connection.process.name)
                        .font(.title2.bold())
                    Text("PID \(connection.process.pid)")
                        .foregroundStyle(.secondary)
                    if let path = connection.process.exe_path {
                        Text(path)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }

            Divider()

            // Connection list for this process
            Text("\(processConnections.count) connections")
                .font(.headline)

            Table(of: Connection.self) {
                TableColumn("Proto") { conn in
                    Text(conn.connId.protocol.displayName)
                        .font(.system(.body, design: .monospaced))
                }
                .width(50)

                TableColumn("State") { conn in
                    Text(conn.state.displayName)
                        .foregroundStyle(conn.stateColor)
                        .font(.system(.body, design: .monospaced))
                }
                .width(100)

                TableColumn("Local") { conn in
                    Text(conn.connId.local_addr)
                        .font(.system(.caption, design: .monospaced))
                }

                TableColumn("Remote") { conn in
                    Text(conn.connId.remote_addr)
                        .font(.system(.caption, design: .monospaced))
                }

                TableColumn("Host") { conn in
                    Text(conn.hostname ?? "—")
                        .font(.caption)
                }
            } rows: {
                ForEach(processConnections) { conn in
                    TableRow(conn)
                }
            }
        }
        .padding()
        .frame(minWidth: 700, minHeight: 400)
    }
}
