import Foundation

struct BandwidthSample: Codable, Identifiable {
    let timestamp: Double
    let bytes_in: UInt64
    let bytes_out: UInt64
    let rate_in: UInt64
    let rate_out: UInt64

    var id: Double { timestamp }
}
