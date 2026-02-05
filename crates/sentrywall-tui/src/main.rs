mod action;
mod app;
mod event;
mod terminal;
mod theme;
mod ui;

use std::time::Duration;

use sentrywall_core::monitor::ConnectionMonitor;
use sentrywall_core::platform;
use tokio::sync::mpsc;

use crate::action::AppAction;
use crate::app::AppState;
use crate::event::EventHandler;

#[tokio::main]
async fn main() -> color_eyre::Result<()> {
    // Initialize logging to file so it doesn't interfere with TUI
    let file_appender = tracing_appender::rolling::never("/tmp", "sentrywall.log");
    let (non_blocking, _guard) = tracing_appender::non_blocking(file_appender);
    tracing_subscriber::fmt()
        .with_writer(non_blocking)
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| "sentrywall=info".into()),
        )
        .init();

    // Create channels
    let (event_tx, event_rx) = mpsc::channel(256);
    let (snapshot_tx, snapshot_rx) = mpsc::channel(16);

    // Start monitor
    let scanner = platform::default_scanner();
    let monitor = ConnectionMonitor::new(scanner, Duration::from_secs(1));
    tokio::spawn(async move {
        monitor.run(event_tx, snapshot_tx).await;
    });

    // Setup terminal
    let mut tui = terminal::setup()?;

    // Create event handler
    let mut events = EventHandler::new(Duration::from_millis(250), event_rx, snapshot_rx);

    // App state
    let mut state = AppState::new();

    // Initial render
    tui.draw(|f| ui::draw(f, &state))?;

    // Main event loop
    while let Some(event) = events.next().await {
        let action = state.update(event);
        match action {
            AppAction::Quit => break,
            AppAction::Render => {
                tui.draw(|f| ui::draw(f, &state))?;
            }
            AppAction::None => {}
        }
    }

    // Restore terminal
    terminal::restore()?;

    Ok(())
}
