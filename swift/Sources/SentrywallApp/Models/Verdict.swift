import Foundation

struct Verdict: Codable, Hashable {
    let action: RuleAction
    let matched_rule_id: String?
    let matched_rule_name: String?
}
