use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::Duration;

use tokio::sync::{mpsc, oneshot};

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
    }

    extern "Swift" {
        fn swift_on_snapshot(json: String);
        fn swift_on_event(json: String);
        fn swift_on_bandwidth(json: String);
    }
}

pub struct MonitorHandle {
    runtime: Option<tokio::runtime::Runtime>,
    stop_tx: Option<oneshot::Sender<()>>,
    paused: Arc<AtomicBool>,
}

impl MonitorHandle {
    fn new() -> Self {
        Self {
            runtime: Some(
                tokio::runtime::Builder::new_multi_thread()
                    .enable_all()
                    .build()
                    .expect("failed to create tokio runtime"),
            ),
            stop_tx: None,
            paused: Arc::new(AtomicBool::new(false)),
        }
    }

    fn start(&mut self) {
        let (stop_tx, stop_rx) = oneshot::channel();
        self.stop_tx = Some(stop_tx);

        let paused = self.paused.clone();

        let runtime = self.runtime.as_ref().expect("runtime not available");
        runtime.spawn(async move {
            run_monitor(stop_rx, paused).await;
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
}

async fn run_monitor(stop_rx: oneshot::Receiver<()>, paused: Arc<AtomicBool>) {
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

    // Forward events/snapshots to Swift as JSON
    let paused_snap = paused.clone();
    let snapshot_task = tokio::spawn(async move {
        while let Some(snapshot) = snapshot_rx.recv().await {
            if paused_snap.load(Ordering::Relaxed) {
                continue;
            }
            match serde_json::to_string(&snapshot) {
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
