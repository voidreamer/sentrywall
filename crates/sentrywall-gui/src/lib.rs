mod convert;
mod license;

use std::collections::HashSet;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use serde::Serialize;
use tokio::sync::{mpsc, oneshot};

use sentrywall_rules::{
    default_rules_path, load_rules, save_rules, Rule, RuleAction, RuleEngine, Verdict,
};

#[swift_bridge::bridge]
mod ffi {
    extern "Rust" {
        type MonitorHandle;

        #[swift_bridge(init)]
        fn new() -> MonitorHandle;

        fn start(&mut self);
        fn stop(&mut self);
        fn pause(&self);
        fn resume(&self);
        fn is_paused(&self) -> bool;

        // Rule management
        fn get_rules_json(&self) -> String;
        fn add_rule_json(&self, json: String) -> String;
        fn update_rule_json(&self, json: String) -> String;
        fn remove_rule(&self, id: String) -> String;
        fn reorder_rule(&self, from_index: usize, to_index: usize);
        fn toggle_rule(&self, id: String) -> String;
        fn create_rule_from_connection(&self, connection_json: String) -> String;

        // Default policy
        fn set_default_policy(&self, allow: bool);
        fn get_default_policy(&self) -> bool;

        // Per-process bandwidth
        #[swift_bridge(associated_to = MonitorHandle)]
        fn process_network_bytes(pid: i32) -> String;

        // License management
        #[swift_bridge(associated_to = MonitorHandle)]
        fn validate_license(key: String) -> String;
        #[swift_bridge(associated_to = MonitorHandle)]
        fn get_license_status() -> String;
        #[swift_bridge(associated_to = MonitorHandle)]
        fn activate_license(key: String) -> String;
    }

    extern "Swift" {
        fn swift_on_snapshot(json: String);
        fn swift_on_event(json: String);
        fn swift_on_bandwidth(json: String);
        fn swift_on_rules_changed(json: String);
        fn swift_on_connection_blocked(json: String);
    }
}

pub struct MonitorHandle {
    runtime: Option<tokio::runtime::Runtime>,
    stop_tx: Option<oneshot::Sender<()>>,
    paused: Arc<AtomicBool>,
    rule_engine: Arc<Mutex<RuleEngine>>,
    rules_path: PathBuf,
}

/// A connection with its verdict, serialized flat for Swift.
#[derive(Serialize)]
struct JudgedConnection<'a> {
    #[serde(flatten)]
    connection: &'a sentrywall_core::connection::Connection,
    verdict: Verdict,
}

impl MonitorHandle {
    fn new() -> Self {
        let rules_path = default_rules_path();
        let rules = load_rules(&rules_path).unwrap_or_else(|e| {
            tracing::error!("failed to load rules: {}", e);
            Vec::new()
        });
        let rule_engine = Arc::new(Mutex::new(RuleEngine::with_rules(rules)));

        let runtime = match tokio::runtime::Builder::new_multi_thread()
            .enable_all()
            .build()
        {
            Ok(rt) => Some(rt),
            Err(e) => {
                tracing::error!("failed to create tokio runtime: {}", e);
                None
            }
        };

        Self {
            runtime,
            stop_tx: None,
            paused: Arc::new(AtomicBool::new(false)),
            rule_engine,
            rules_path,
        }
    }

    fn start(&mut self) {
        let Some(runtime) = self.runtime.as_ref() else {
            tracing::error!("cannot start monitor: tokio runtime not available");
            return;
        };

        let (stop_tx, stop_rx) = oneshot::channel();
        self.stop_tx = Some(stop_tx);

        let paused = self.paused.clone();
        let rule_engine = self.rule_engine.clone();

        runtime.spawn(async move {
            run_monitor(stop_rx, paused, rule_engine).await;
        });
    }

    fn stop(&mut self) {
        if let Some(tx) = self.stop_tx.take() {
            let _ = tx.send(());
        }
    }

    fn pause(&self) {
        self.paused.store(true, Ordering::Relaxed);
    }

    fn resume(&self) {
        self.paused.store(false, Ordering::Relaxed);
    }

    fn is_paused(&self) -> bool {
        self.paused.load(Ordering::Relaxed)
    }

    // --- Rule management ---

    fn get_rules_json(&self) -> String {
        let engine = self.rule_engine.lock().unwrap();
        serde_json::to_string(engine.rules()).unwrap_or_else(|_| "[]".into())
    }

    fn add_rule_json(&self, json: String) -> String {
        let rule: Rule = match serde_json::from_str(&json) {
            Ok(r) => r,
            Err(e) => return format!("{{\"error\":\"{}\"}}", e),
        };
        let mut engine = self.rule_engine.lock().unwrap();
        engine.add_rule(rule);
        self.persist_and_notify(&engine);
        self.get_rules_json_inner(&engine)
    }

    fn update_rule_json(&self, json: String) -> String {
        let rule: Rule = match serde_json::from_str(&json) {
            Ok(r) => r,
            Err(e) => return format!("{{\"error\":\"{}\"}}", e),
        };
        let mut engine = self.rule_engine.lock().unwrap();
        if let Err(e) = engine.update_rule(rule) {
            return format!("{{\"error\":\"{}\"}}", e);
        }
        self.persist_and_notify(&engine);
        self.get_rules_json_inner(&engine)
    }

    fn remove_rule(&self, id: String) -> String {
        let uuid: uuid::Uuid = match id.parse() {
            Ok(u) => u,
            Err(e) => return format!("{{\"error\":\"{}\"}}", e),
        };
        let mut engine = self.rule_engine.lock().unwrap();
        if let Err(e) = engine.remove_rule(uuid) {
            return format!("{{\"error\":\"{}\"}}", e);
        }
        self.persist_and_notify(&engine);
        self.get_rules_json_inner(&engine)
    }

    fn reorder_rule(&self, from_index: usize, to_index: usize) {
        let mut engine = self.rule_engine.lock().unwrap();
        engine.reorder(from_index, to_index);
        self.persist_and_notify(&engine);
    }

    fn toggle_rule(&self, id: String) -> String {
        let uuid: uuid::Uuid = match id.parse() {
            Ok(u) => u,
            Err(e) => return format!("{{\"error\":\"{}\"}}", e),
        };
        let mut engine = self.rule_engine.lock().unwrap();
        if let Err(e) = engine.toggle_rule(uuid) {
            return format!("{{\"error\":\"{}\"}}", e);
        }
        self.persist_and_notify(&engine);
        self.get_rules_json_inner(&engine)
    }

    fn create_rule_from_connection(&self, connection_json: String) -> String {
        let conn: sentrywall_core::connection::Connection =
            match serde_json::from_str(&connection_json) {
                Ok(c) => c,
                Err(e) => return format!("{{\"error\":\"{}\"}}", e),
            };

        let info = convert::to_connection_info(&conn);
        let mut rule = Rule::new(format!("Rule for {}", conn.process.name), RuleAction::Deny);
        rule.process = sentrywall_rules::ProcessMatcher::Name(conn.process.name.clone());

        if let Some(hostname) = &conn.hostname {
            rule.remote_host = sentrywall_rules::HostMatcher::Hostname(hostname.clone());
        } else {
            rule.remote_host = sentrywall_rules::HostMatcher::Ip(info.remote_ip);
        }

        rule.remote_port = sentrywall_rules::PortMatcher::Exact(info.remote_port);
        rule.protocol = match info.protocol {
            sentrywall_rules::ConnectionProtocol::Tcp => sentrywall_rules::ProtocolFilter::Tcp,
            sentrywall_rules::ConnectionProtocol::Udp => sentrywall_rules::ProtocolFilter::Udp,
        };

        serde_json::to_string(&rule).unwrap_or_else(|e| format!("{{\"error\":\"{}\"}}", e))
    }

    fn set_default_policy(&self, allow: bool) {
        let action = if allow {
            RuleAction::Allow
        } else {
            RuleAction::Deny
        };
        let mut engine = self.rule_engine.lock().unwrap();
        engine.set_default_action(action);
        self.persist_and_notify(&engine);
    }

    fn get_default_policy(&self) -> bool {
        let engine = self.rule_engine.lock().unwrap();
        matches!(engine.default_action(), RuleAction::Allow)
    }

    fn validate_license(key: String) -> String {
        match license::validate_license_key(&key) {
            Ok(info) => serde_json::to_string(&info).unwrap_or_else(|_| "{}".into()),
            Err(e) => format!("{{\"error\":\"{}\"}}", e),
        }
    }

    fn get_license_status() -> String {
        let status = license::get_license_status();
        serde_json::to_string(&status).unwrap_or_else(|_| "{}".into())
    }

    fn activate_license(key: String) -> String {
        match license::activate_license(&key) {
            Ok(info) => serde_json::to_string(&info).unwrap_or_else(|_| "{}".into()),
            Err(e) => format!("{{\"error\":\"{}\"}}", e),
        }
    }

    fn process_network_bytes(pid: i32) -> String {
        #[cfg(target_os = "macos")]
        {
            use sentrywall_core::platform::macos;
            match macos::process_network_bytes(pid) {
                Some((rx, tx)) => format!("{{\"rx\":{},\"tx\":{}}}", rx, tx),
                None => "null".to_string(),
            }
        }
        #[cfg(not(target_os = "macos"))]
        {
            let _ = pid;
            "null".to_string()
        }
    }

    fn persist_and_notify(&self, engine: &RuleEngine) {
        if let Err(e) = save_rules(&self.rules_path, engine.rules()) {
            tracing::error!("failed to save rules: {}", e);
        }

        // Notify the Network Extension that rules have changed
        extern "C" {
            fn notify_post(name: *const std::ffi::c_char) -> u32;
        }
        unsafe {
            notify_post(b"com.sentrywall.rules-changed\0".as_ptr() as *const _);
        }

        let json = self.get_rules_json_inner(engine);
        ffi::swift_on_rules_changed(json);
    }

    fn get_rules_json_inner(&self, engine: &RuleEngine) -> String {
        serde_json::to_string(engine.rules()).unwrap_or_else(|_| "[]".into())
    }
}

async fn run_monitor(
    stop_rx: oneshot::Receiver<()>,
    paused: Arc<AtomicBool>,
    rule_engine: Arc<Mutex<RuleEngine>>,
) {
    use sentrywall_core::monitor::ConnectionMonitor;
    use sentrywall_core::platform::default_scanner;

    let scanner = default_scanner();
    let monitor = ConnectionMonitor::new(scanner, Duration::from_secs(1));

    let (event_tx, mut event_rx) = mpsc::channel(256);
    let (snapshot_tx, mut snapshot_rx) = mpsc::channel(16);

    // Spawn the core monitor loop
    tokio::spawn(async move {
        monitor.run(event_tx, snapshot_tx).await;
    });

    // Forward snapshots enriched with verdicts to Swift
    let paused_snap = paused.clone();
    let engine_snap = rule_engine;
    let snapshot_task = tokio::spawn(async move {
        let mut notified_blocked: HashSet<String> = HashSet::new();
        let mut prune_counter: u32 = 0;

        while let Some(snapshot) = snapshot_rx.recv().await {
            if paused_snap.load(Ordering::Relaxed) {
                continue;
            }

            let mut engine = engine_snap.lock().unwrap();

            // Prune expired temporary rules every ~60 seconds
            prune_counter += 1;
            if prune_counter >= 60 {
                prune_counter = 0;
                let pruned = engine.prune_expired();
                if pruned > 0 {
                    tracing::info!("Pruned {} expired rule(s)", pruned);
                    // Re-serialize rules to Swift so UI updates
                    let rules_json = serde_json::to_string(engine.rules())
                        .unwrap_or_else(|_| "[]".into());
                    ffi::swift_on_rules_changed(rules_json);
                }
            }
            let judged: Vec<JudgedConnection> = snapshot
                .iter()
                .map(|conn| {
                    let info = convert::to_connection_info(conn);
                    let verdict = engine.evaluate(&info);
                    JudgedConnection {
                        connection: conn,
                        verdict,
                    }
                })
                .collect();
            drop(engine);

            // Notify Swift of newly blocked connections
            for jc in &judged {
                if jc.verdict.action == RuleAction::Deny {
                    let key = format!(
                        "{}:{}",
                        jc.connection.process.name, jc.connection.id.remote_addr
                    );
                    if notified_blocked.insert(key) {
                        if let Ok(json) = serde_json::to_string(jc) {
                            ffi::swift_on_connection_blocked(json);
                        }
                    }
                }
            }

            // Evict old entries to prevent unbounded growth
            if notified_blocked.len() > 1000 {
                notified_blocked.clear();
            }

            match serde_json::to_string(&judged) {
                Ok(json) => ffi::swift_on_snapshot(json),
                Err(e) => tracing::error!("snapshot serialize error: {}", e),
            }
        }
    });

    // Bandwidth sampling at 1 Hz
    let paused_bw = paused.clone();
    let bandwidth_task = tokio::spawn(async move {
        use sentrywall_core::BandwidthSampler;

        let mut sampler = BandwidthSampler::new();
        let mut interval = tokio::time::interval(Duration::from_secs(1));
        loop {
            interval.tick().await;
            if paused_bw.load(Ordering::Relaxed) {
                continue;
            }
            let sample = sampler.sample();
            match serde_json::to_string(&sample) {
                Ok(json) => ffi::swift_on_bandwidth(json),
                Err(e) => tracing::error!("bandwidth serialize error: {}", e),
            }
        }
    });

    let paused_evt = paused;
    let event_task = tokio::spawn(async move {
        while let Some(event) = event_rx.recv().await {
            if paused_evt.load(Ordering::Relaxed) {
                continue;
            }
            match serde_json::to_string(&event) {
                Ok(json) => ffi::swift_on_event(json),
                Err(e) => tracing::error!("event serialize error: {}", e),
            }
        }
    });

    // Wait for stop signal
    let _ = stop_rx.await;

    snapshot_task.abort();
    event_task.abort();
    bandwidth_task.abort();
}
