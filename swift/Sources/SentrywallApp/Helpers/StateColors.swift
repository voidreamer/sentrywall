import SwiftUI

extension ConnectionState {
    var color: Color {
        switch self {
        case .Established: return .green
        case .Listen: return .yellow
        case .SynSent, .SynReceived: return .orange
        case .FinWait1, .FinWait2, .CloseWait, .Closing, .LastAck: return .red
        case .TimeWait, .Closed: return .gray
        case .Unknown: return .secondary
        }
    }
}

extension Connection {
    var stateColor: Color {
        if isLocalhost {
            return .secondary.opacity(0.6)
        }
        return state.color
    }
}
