import SwiftUI

struct ProcessSidebar: View {
    @Environment(ConnectionMonitorVM.self) private var vm

    var body: some View {
        @Bindable var vm = vm

        List(selection: $vm.selectedProcessName) {
            Section("All Connections (\(vm.filteredConnections.count))") {
                // "All" entry
                Label {
                    HStack {
                        Text("All Processes")
                        Spacer()
                        Text("\(vm.filteredConnections.count)")
                            .foregroundStyle(.secondary)
                            .font(.caption)
                    }
                } icon: {
                    Image(systemName: "globe")
                }
                .tag(nil as String?)
            }

            Section("Processes") {
                ForEach(vm.processGroups, id: \.name) { group in
                    Label {
                        HStack {
                            Text(group.name)
                            Spacer()
                            Text("\(group.count)")
                                .foregroundStyle(.secondary)
                                .font(.caption)
                        }
                    } icon: {
                        Image(systemName: "app.fill")
                            .foregroundStyle(.blue)
                    }
                    .tag(group.name as String?)
                }
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 300)
    }
}
