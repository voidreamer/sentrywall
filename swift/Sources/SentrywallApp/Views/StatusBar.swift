import SwiftUI

struct StatusBar: View {
    @Environment(ConnectionMonitorVM.self) private var vm

    var body: some View {
        HStack(spacing: 16) {
            // Live speeds
            HStack(spacing: 4) {
                Image(systemName: "arrow.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.blue)
                Text(vm.formattedDownSpeed)
            }

            HStack(spacing: 4) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.pink)
                Text(vm.formattedUpSpeed)
            }

            Divider()
                .frame(height: 12)

            // Cumulative
            HStack(spacing: 4) {
                Text("In:")
                    .foregroundStyle(.secondary)
                Text(vm.formattedTotalIn)
            }

            HStack(spacing: 4) {
                Text("Out:")
                    .foregroundStyle(.secondary)
                Text(vm.formattedTotalOut)
            }

            Divider()
                .frame(height: 12)

            // Connection count
            Text("\(vm.totalCount) connections")
                .foregroundStyle(.secondary)

            Spacer()

            // Active protection mode indicator
            let activeModes = ProtectionMode.allCases.filter { vm.isProtectionModeActive($0) }
            if !activeModes.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "shield.checkered")
                        .foregroundStyle(.green)
                    Text(activeModes.map { $0.label }.joined(separator: ", "))
                }
            }
        }
        .font(.system(size: 11, design: .monospaced))
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(.bar)
        .overlay(alignment: .top) {
            Divider()
        }
    }
}
