use sentrywall_core::{Connection, ConnectionEvent};

/// Events coming into the app from external sources.
#[derive(Debug)]
pub enum AppEvent {
    /// A connection event from the monitor.
    ConnectionEvent(ConnectionEvent),
    /// A new snapshot of all connections.
    Snapshot(Vec<Connection>),
    /// Terminal tick for rendering.
    Tick,
    /// A crossterm key event.
    Key(crossterm::event::KeyEvent),
    /// Terminal resize.
    Resize(u16, u16),
}

/// Actions produced by the update function.
#[derive(Debug)]
pub enum AppAction {
    Quit,
    Render,
    None,
}
