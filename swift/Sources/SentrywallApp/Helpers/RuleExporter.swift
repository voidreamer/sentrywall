import Foundation

struct RuleExportFile: Codable {
    let version: Int
    let exported_at: String
    let rules: [FirewallRule]
}

enum RuleExporter {
    static func exportRules(_ rules: [FirewallRule], to url: URL) throws {
        let exportFile = RuleExportFile(
            version: 1,
            exported_at: ConnectionMonitorVM.iso8601Formatter.string(from: Date()),
            rules: rules
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(exportFile)
        try data.write(to: url, options: .atomic)
    }

    static func importRules(from url: URL) throws -> [FirewallRule] {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        let exportFile = try decoder.decode(RuleExportFile.self, from: data)
        return exportFile.rules
    }
}
