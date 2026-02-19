use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::error::{Result, RulesError};
use crate::matcher::ConnectionInfo;
use crate::rule::{Rule, RuleAction};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Verdict {
    pub action: RuleAction,
    pub matched_rule_id: Option<Uuid>,
    pub matched_rule_name: Option<String>,
}

impl Verdict {
    pub fn default_allow() -> Self {
        Self {
            action: RuleAction::Allow,
            matched_rule_id: None,
            matched_rule_name: None,
        }
    }
}

pub struct RuleEngine {
    rules: Vec<Rule>,
    default_action: RuleAction,
}

impl RuleEngine {
    pub fn new() -> Self {
        Self {
            rules: Vec::new(),
            default_action: RuleAction::Allow,
        }
    }

    pub fn with_rules(rules: Vec<Rule>) -> Self {
        Self {
            rules,
            default_action: RuleAction::Allow,
        }
    }

    pub fn set_default_action(&mut self, action: RuleAction) {
        self.default_action = action;
    }

    pub fn default_action(&self) -> RuleAction {
        self.default_action
    }

    pub fn evaluate(&self, conn: &ConnectionInfo) -> Verdict {
        for rule in &self.rules {
            if rule.matches(conn) {
                return Verdict {
                    action: rule.action,
                    matched_rule_id: Some(rule.id),
                    matched_rule_name: Some(rule.name.clone()),
                };
            }
        }
        Verdict {
            action: self.default_action,
            matched_rule_id: None,
            matched_rule_name: None,
        }
    }

    pub fn rules(&self) -> &[Rule] {
        &self.rules
    }

    pub fn add_rule(&mut self, rule: Rule) {
        self.rules.push(rule);
    }

    pub fn insert_rule(&mut self, index: usize, rule: Rule) {
        let idx = index.min(self.rules.len());
        self.rules.insert(idx, rule);
    }

    pub fn remove_rule(&mut self, id: Uuid) -> Result<Rule> {
        let pos = self
            .rules
            .iter()
            .position(|r| r.id == id)
            .ok_or(RulesError::NotFound(id))?;
        Ok(self.rules.remove(pos))
    }

    pub fn update_rule(&mut self, updated: Rule) -> Result<()> {
        let existing = self
            .rules
            .iter_mut()
            .find(|r| r.id == updated.id)
            .ok_or(RulesError::NotFound(updated.id))?;
        *existing = updated;
        Ok(())
    }

    pub fn reorder(&mut self, from: usize, to: usize) {
        if from >= self.rules.len() || to >= self.rules.len() {
            return;
        }
        let rule = self.rules.remove(from);
        self.rules.insert(to, rule);
    }

    pub fn toggle_rule(&mut self, id: Uuid) -> Result<bool> {
        let rule = self
            .rules
            .iter_mut()
            .find(|r| r.id == id)
            .ok_or(RulesError::NotFound(id))?;
        rule.enabled = !rule.enabled;
        Ok(rule.enabled)
    }

    /// Remove all expired temporary rules. Returns count of removed rules.
    pub fn prune_expired(&mut self) -> usize {
        let before = self.rules.len();
        self.rules.retain(|r| !r.is_expired());
        before - self.rules.len()
    }
}

impl Default for RuleEngine {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::matcher::{ConnectionInfo, ConnectionProtocol};
    use crate::rule::{ProcessMatcher, RuleAction};
    use chrono::{Duration, Utc};
    use std::net::{IpAddr, Ipv4Addr};

    fn test_conn() -> ConnectionInfo {
        ConnectionInfo {
            process_name: "Safari".into(),
            exe_path: Some("/Applications/Safari.app/Contents/MacOS/Safari".into()),
            remote_ip: IpAddr::V4(Ipv4Addr::new(93, 184, 216, 34)),
            remote_port: 443,
            remote_hostname: Some("example.com".into()),
            protocol: ConnectionProtocol::Tcp,
            country_code: Some("US".into()),
        }
    }

    #[test]
    fn default_allow_when_no_rules() {
        let engine = RuleEngine::new();
        let verdict = engine.evaluate(&test_conn());
        assert_eq!(verdict.action, RuleAction::Allow);
        assert!(verdict.matched_rule_id.is_none());
    }

    #[test]
    fn first_match_wins() {
        let mut deny = Rule::new("deny safari".into(), RuleAction::Deny);
        deny.process = ProcessMatcher::Name("Safari".into());

        let mut allow = Rule::new("allow safari".into(), RuleAction::Allow);
        allow.process = ProcessMatcher::Name("Safari".into());

        // Deny first → verdict should be Deny
        let engine = RuleEngine::with_rules(vec![deny.clone(), allow.clone()]);
        let verdict = engine.evaluate(&test_conn());
        assert_eq!(verdict.action, RuleAction::Deny);
        assert_eq!(verdict.matched_rule_name.as_deref(), Some("deny safari"));

        // Allow first → verdict should be Allow
        let engine = RuleEngine::with_rules(vec![allow, deny]);
        let verdict = engine.evaluate(&test_conn());
        assert_eq!(verdict.action, RuleAction::Allow);
        assert_eq!(verdict.matched_rule_name.as_deref(), Some("allow safari"));
    }

    #[test]
    fn add_and_remove_rule() {
        let mut engine = RuleEngine::new();
        let rule = Rule::new("test".into(), RuleAction::Deny);
        let id = rule.id;

        engine.add_rule(rule);
        assert_eq!(engine.rules().len(), 1);

        engine.remove_rule(id).unwrap();
        assert_eq!(engine.rules().len(), 0);
    }

    #[test]
    fn remove_nonexistent_returns_error() {
        let mut engine = RuleEngine::new();
        let result = engine.remove_rule(Uuid::new_v4());
        assert!(result.is_err());
    }

    #[test]
    fn insert_rule_at_index() {
        let mut engine = RuleEngine::new();
        let r1 = Rule::new("first".into(), RuleAction::Allow);
        let r2 = Rule::new("second".into(), RuleAction::Deny);
        let r3 = Rule::new("inserted".into(), RuleAction::Deny);

        engine.add_rule(r1);
        engine.add_rule(r2);
        engine.insert_rule(1, r3);

        assert_eq!(engine.rules().len(), 3);
        assert_eq!(engine.rules()[1].name, "inserted");
    }

    #[test]
    fn update_rule() {
        let mut engine = RuleEngine::new();
        let mut rule = Rule::new("original".into(), RuleAction::Allow);
        engine.add_rule(rule.clone());

        rule.name = "updated".into();
        rule.action = RuleAction::Deny;
        engine.update_rule(rule).unwrap();

        assert_eq!(engine.rules()[0].name, "updated");
        assert_eq!(engine.rules()[0].action, RuleAction::Deny);
    }

    #[test]
    fn reorder_rules() {
        let mut engine = RuleEngine::new();
        engine.add_rule(Rule::new("a".into(), RuleAction::Allow));
        engine.add_rule(Rule::new("b".into(), RuleAction::Deny));
        engine.add_rule(Rule::new("c".into(), RuleAction::Allow));

        engine.reorder(0, 2);
        assert_eq!(engine.rules()[0].name, "b");
        assert_eq!(engine.rules()[1].name, "c");
        assert_eq!(engine.rules()[2].name, "a");
    }

    #[test]
    fn toggle_rule() {
        let mut engine = RuleEngine::new();
        let rule = Rule::new("toggleable".into(), RuleAction::Deny);
        let id = rule.id;
        engine.add_rule(rule);

        assert!(engine.rules()[0].enabled);
        engine.toggle_rule(id).unwrap();
        assert!(!engine.rules()[0].enabled);
        engine.toggle_rule(id).unwrap();
        assert!(engine.rules()[0].enabled);
    }

    #[test]
    fn reorder_out_of_bounds_is_noop() {
        let mut engine = RuleEngine::new();
        engine.add_rule(Rule::new("a".into(), RuleAction::Allow));
        engine.reorder(0, 5); // out of bounds
        assert_eq!(engine.rules()[0].name, "a");
    }

    #[test]
    fn expired_rule_does_not_match() {

        let mut rule = Rule::new("temp deny".into(), RuleAction::Deny);
        rule.process = ProcessMatcher::Name("TestApp".into());
        rule.expires_at = Some(Utc::now() - Duration::seconds(10));

        let engine = RuleEngine::with_rules(vec![rule]);
        let conn = ConnectionInfo {
            process_name: "TestApp".into(),
            ..test_conn()
        };
        let verdict = engine.evaluate(&conn);
        assert_eq!(verdict.action, RuleAction::Allow);
        assert!(verdict.matched_rule_id.is_none());
    }

    #[test]
    fn non_expired_rule_matches() {

        let mut rule = Rule::new("temp deny".into(), RuleAction::Deny);
        rule.process = ProcessMatcher::Name("TestApp".into());
        rule.expires_at = Some(Utc::now() + Duration::hours(1));

        let engine = RuleEngine::with_rules(vec![rule]);
        let conn = ConnectionInfo {
            process_name: "TestApp".into(),
            ..test_conn()
        };
        let verdict = engine.evaluate(&conn);
        assert_eq!(verdict.action, RuleAction::Deny);
    }

    #[test]
    fn prune_expired_removes_only_expired() {

        let mut expired = Rule::new("expired".into(), RuleAction::Deny);
        expired.expires_at = Some(Utc::now() - Duration::seconds(10));

        let mut active = Rule::new("active".into(), RuleAction::Deny);
        active.expires_at = Some(Utc::now() + Duration::hours(1));

        let permanent = Rule::new("permanent".into(), RuleAction::Allow);

        let mut engine = RuleEngine::with_rules(vec![expired, active, permanent]);
        let pruned = engine.prune_expired();

        assert_eq!(pruned, 1);
        assert_eq!(engine.rules().len(), 2);
        assert_eq!(engine.rules()[0].name, "active");
        assert_eq!(engine.rules()[1].name, "permanent");
    }
}
