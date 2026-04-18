use std::fs;
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

use crate::error::Result;
use crate::rule::Rule;

#[derive(Debug, Serialize, Deserialize)]
struct RulesFile {
    version: u32,
    rules: Vec<Rule>,
}

const CURRENT_VERSION: u32 = 1;

/// Path to the rules file in `~/Library/Application Support/Sentrywall`.
///
/// Returns `None` if `$HOME` is not set. The previous implementation silently
/// fell back to `/tmp`, which made rules world-readable and non-persistent; we
/// now force callers to handle the missing-home case explicitly.
pub fn default_rules_path() -> Option<PathBuf> {
    let home = std::env::var_os("HOME")?;
    Some(
        PathBuf::from(home)
            .join("Library/Application Support/Sentrywall")
            .join("rules.json"),
    )
}

pub fn load_rules(path: &Path) -> Result<Vec<Rule>> {
    if !path.exists() {
        tracing::info!(
            "rules file not found at {}, starting with empty rules",
            path.display()
        );
        return Ok(Vec::new());
    }

    let contents = fs::read_to_string(path)?;
    let file: RulesFile = serde_json::from_str(&contents)?;
    tracing::info!("loaded {} rules from {}", file.rules.len(), path.display());
    Ok(file.rules)
}

pub fn save_rules(path: &Path, rules: &[Rule]) -> Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }

    let file = RulesFile {
        version: CURRENT_VERSION,
        rules: rules.to_vec(),
    };

    let json = serde_json::to_string_pretty(&file)?;
    fs::write(path, json)?;
    tracing::info!("saved {} rules to {}", rules.len(), path.display());
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::rule::{Rule, RuleAction};
    use std::fs;

    #[test]
    fn round_trip() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("rules.json");

        let rules = vec![
            Rule::new("allow all".into(), RuleAction::Allow),
            Rule::new("deny telemetry".into(), RuleAction::Deny),
        ];

        save_rules(&path, &rules).unwrap();
        let loaded = load_rules(&path).unwrap();

        assert_eq!(loaded.len(), 2);
        assert_eq!(loaded[0].name, "allow all");
        assert_eq!(loaded[1].name, "deny telemetry");
    }

    #[test]
    fn load_missing_file_returns_empty() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("nonexistent.json");

        let rules = load_rules(&path).unwrap();
        assert!(rules.is_empty());
    }

    #[test]
    fn creates_parent_dirs() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("nested/dir/rules.json");

        let rules = vec![Rule::new("test".into(), RuleAction::Allow)];
        save_rules(&path, &rules).unwrap();

        assert!(path.exists());
        let contents = fs::read_to_string(&path).unwrap();
        assert!(contents.contains("test"));
    }

    #[test]
    fn saved_json_contains_version() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("rules.json");

        save_rules(&path, &[]).unwrap();

        let contents = fs::read_to_string(&path).unwrap();
        let value: serde_json::Value = serde_json::from_str(&contents).unwrap();
        assert_eq!(value["version"], 1);
    }
}
