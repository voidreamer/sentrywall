import SwiftUI

struct ConnectionTable: View {
    @Environment(ConnectionMonitorVM.self) private var vm

    var body: some View {
        @Bindable var vm = vm

        Table(of: Connection.self, selection: Binding(
            get: { vm.selectedConnection?.id },
            set: { newId in
                vm.selectedConnection = vm.selectedProcessConnections.first { $0.id == newId }
            }
        )) {
            TableColumn("Proto") { conn in
                Text(conn.connId.protocol.displayName)
                    .font(.system(.body, design: .monospaced))
            }
            .width(min: 40, ideal: 50, max: 60)

            TableColumn("State") { conn in
                Text(conn.state.displayName)
                    .foregroundStyle(conn.stateColor)
                    .font(.system(.body, design: .monospaced))
            }
            .width(min: 80, ideal: 100, max: 120)

            TableColumn("Process") { conn in
                Text("\(conn.process.name) (\(conn.process.pid))")
            }
            .width(min: 100, ideal: 150, max: 200)

            TableColumn("Local") { conn in
                Text(conn.connId.local_addr)
                    .font(.system(.body, design: .monospaced))
            }
            .width(min: 120, ideal: 160, max: 220)

            TableColumn("Remote") { conn in
                Text(conn.connId.remote_addr)
                    .font(.system(.body, design: .monospaced))
            }
            .width(min: 120, ideal: 160, max: 220)

            TableColumn("Hostname") { conn in
                Text(conn.hostname ?? "—")
                    .foregroundStyle(conn.hostname != nil ? .primary : .secondary)
            }
            .width(min: 100, ideal: 180)
        } rows: {
            ForEach(vm.selectedProcessConnections) { conn in
                TableRow(conn)
            }
        }
    }
}
