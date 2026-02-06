import SwiftUI

struct FilterBar: View {
    @Environment(ConnectionMonitorVM.self) private var vm

    var body: some View {
        @Bindable var vm = vm

        HStack(spacing: 8) {
            TextField("Search...", text: $vm.searchText)
                .textFieldStyle(.roundedBorder)
                .frame(width: 180)

            Toggle("TCP", isOn: $vm.showTCP)
                .toggleStyle(.button)
                .controlSize(.small)

            Toggle("UDP", isOn: $vm.showUDP)
                .toggleStyle(.button)
                .controlSize(.small)

            Toggle("LISTEN", isOn: $vm.showListen)
                .toggleStyle(.button)
                .controlSize(.small)
        }
    }
}
