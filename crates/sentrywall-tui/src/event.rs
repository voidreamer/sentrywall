use std::time::Duration;

use crossterm::event::{Event, EventStream};
use futures::StreamExt;
use sentrywall_core::{Connection, ConnectionEvent};
use tokio::sync::mpsc;

use crate::action::AppEvent;

/// Multiplexes crossterm terminal events, monitor events, and ticks into a single stream.
pub struct EventHandler {
    rx: mpsc::UnboundedReceiver<AppEvent>,
}

impl EventHandler {
    pub fn new(
        tick_rate: Duration,
        mut event_rx: mpsc::Receiver<ConnectionEvent>,
        mut snapshot_rx: mpsc::Receiver<Vec<Connection>>,
    ) -> Self {
        let (tx, rx) = mpsc::unbounded_channel();

        // Crossterm events
        let tx_key = tx.clone();
        tokio::spawn(async move {
            let mut reader = EventStream::new();
            loop {
                if let Some(Ok(event)) = reader.next().await {
                    match event {
                        Event::Key(key) => {
                            if tx_key.send(AppEvent::Key(key)).is_err() {
                                return;
                            }
                        }
                        Event::Resize(w, h) => {
                            if tx_key.send(AppEvent::Resize(w, h)).is_err() {
                                return;
                            }
                        }
                        _ => {}
                    }
                }
            }
        });

        // Monitor events
        let tx_monitor = tx.clone();
        tokio::spawn(async move {
            while let Some(event) = event_rx.recv().await {
                if tx_monitor
                    .send(AppEvent::ConnectionEvent(event))
                    .is_err()
                {
                    return;
                }
            }
        });

        // Snapshot events
        let tx_snapshot = tx.clone();
        tokio::spawn(async move {
            while let Some(snapshot) = snapshot_rx.recv().await {
                if tx_snapshot.send(AppEvent::Snapshot(snapshot)).is_err() {
                    return;
                }
            }
        });

        // Tick
        let tx_tick = tx;
        tokio::spawn(async move {
            let mut interval = tokio::time::interval(tick_rate);
            loop {
                interval.tick().await;
                if tx_tick.send(AppEvent::Tick).is_err() {
                    return;
                }
            }
        });

        Self { rx }
    }

    pub async fn next(&mut self) -> Option<AppEvent> {
        self.rx.recv().await
    }
}
