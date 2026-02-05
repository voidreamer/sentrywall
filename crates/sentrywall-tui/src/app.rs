use std::collections::VecDeque;

use crossterm::event::{KeyCode, KeyEvent, KeyModifiers};
use sentrywall_core::connection::Protocol;
use sentrywall_core::{Connection, ConnectionEvent, ConnectionState};

use crate::action::{AppAction, AppEvent};

const MAX_LOG_ENTRIES: usize = 500;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum View {
    ConnectionList,
    ConnectionLog,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SortColumn {
    Pid,
    Process,
    Protocol,
    LocalAddr,
    RemoteAddr,
    State,
    Hostname,
}

impl SortColumn {
    pub fn next(self) -> Self {
        match self {
            SortColumn::Pid => SortColumn::Process,
            SortColumn::Process => SortColumn::Protocol,
            SortColumn::Protocol => SortColumn::LocalAddr,
            SortColumn::LocalAddr => SortColumn::RemoteAddr,
            SortColumn::RemoteAddr => SortColumn::State,
            SortColumn::State => SortColumn::Hostname,
            SortColumn::Hostname => SortColumn::Pid,
        }
    }

    pub fn prev(self) -> Self {
        match self {
            SortColumn::Pid => SortColumn::Hostname,
            SortColumn::Process => SortColumn::Pid,
            SortColumn::Protocol => SortColumn::Process,
            SortColumn::LocalAddr => SortColumn::Protocol,
            SortColumn::RemoteAddr => SortColumn::LocalAddr,
            SortColumn::State => SortColumn::RemoteAddr,
            SortColumn::Hostname => SortColumn::State,
        }
    }

    pub fn label(&self) -> &'static str {
        match self {
            SortColumn::Pid => "PID",
            SortColumn::Process => "Process",
            SortColumn::Protocol => "Proto",
            SortColumn::LocalAddr => "Local Addr",
            SortColumn::RemoteAddr => "Remote Addr",
            SortColumn::State => "State",
            SortColumn::Hostname => "Hostname",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum InputMode {
    Normal,
    Filter,
}

pub struct AppState {
    pub connections: Vec<Connection>,
    pub filtered_connections: Vec<Connection>,
    pub event_log: VecDeque<ConnectionEvent>,
    pub selected_index: usize,
    pub log_scroll: usize,
    pub active_view: View,
    pub input_mode: InputMode,
    pub filter_text: String,
    pub sort_column: SortColumn,
    pub sort_ascending: bool,
    pub paused: bool,
    pub show_tcp: bool,
    pub show_udp: bool,
    pub show_listen: bool,
    pub show_help: bool,
    pub show_detail: bool,
    pub tcp_count: usize,
    pub udp_count: usize,
}

impl AppState {
    pub fn new() -> Self {
        Self {
            connections: Vec::new(),
            filtered_connections: Vec::new(),
            event_log: VecDeque::with_capacity(MAX_LOG_ENTRIES),
            selected_index: 0,
            log_scroll: 0,
            active_view: View::ConnectionList,
            input_mode: InputMode::Normal,
            filter_text: String::new(),
            sort_column: SortColumn::Process,
            sort_ascending: true,
            paused: false,
            show_tcp: true,
            show_udp: true,
            show_listen: true,
            show_help: false,
            show_detail: false,
            tcp_count: 0,
            udp_count: 0,
        }
    }

    pub fn update(&mut self, event: AppEvent) -> AppAction {
        match event {
            AppEvent::ConnectionEvent(ce) => {
                self.event_log.push_front(ce);
                if self.event_log.len() > MAX_LOG_ENTRIES {
                    self.event_log.pop_back();
                }
                AppAction::Render
            }
            AppEvent::Snapshot(snapshot) => {
                if !self.paused {
                    self.tcp_count = snapshot
                        .iter()
                        .filter(|c| c.id.protocol == Protocol::Tcp)
                        .count();
                    self.udp_count = snapshot
                        .iter()
                        .filter(|c| c.id.protocol == Protocol::Udp)
                        .count();
                    self.connections = snapshot;
                    self.apply_filters_and_sort();
                }
                AppAction::Render
            }
            AppEvent::Tick => AppAction::Render,
            AppEvent::Key(key) => self.handle_key(key),
            AppEvent::Resize(_, _) => AppAction::Render,
        }
    }

    fn handle_key(&mut self, key: KeyEvent) -> AppAction {
        // Global shortcuts that work in any mode
        if key.code == KeyCode::Char('c') && key.modifiers.contains(KeyModifiers::CONTROL) {
            return AppAction::Quit;
        }

        match self.input_mode {
            InputMode::Filter => self.handle_filter_key(key),
            InputMode::Normal => self.handle_normal_key(key),
        }
    }

    fn handle_filter_key(&mut self, key: KeyEvent) -> AppAction {
        match key.code {
            KeyCode::Esc => {
                self.input_mode = InputMode::Normal;
                self.filter_text.clear();
                self.apply_filters_and_sort();
                AppAction::Render
            }
            KeyCode::Enter => {
                self.input_mode = InputMode::Normal;
                AppAction::Render
            }
            KeyCode::Backspace => {
                self.filter_text.pop();
                self.apply_filters_and_sort();
                AppAction::Render
            }
            KeyCode::Char(c) => {
                self.filter_text.push(c);
                self.apply_filters_and_sort();
                AppAction::Render
            }
            _ => AppAction::None,
        }
    }

    fn handle_normal_key(&mut self, key: KeyEvent) -> AppAction {
        if self.show_help {
            self.show_help = false;
            return AppAction::Render;
        }

        if self.show_detail {
            match key.code {
                KeyCode::Esc | KeyCode::Enter | KeyCode::Char('q') => {
                    self.show_detail = false;
                    return AppAction::Render;
                }
                _ => return AppAction::None,
            }
        }

        match key.code {
            KeyCode::Char('q') => AppAction::Quit,
            KeyCode::Char('j') | KeyCode::Down => {
                self.move_selection(1);
                AppAction::Render
            }
            KeyCode::Char('k') | KeyCode::Up => {
                self.move_selection(-1);
                AppAction::Render
            }
            KeyCode::Char('g') => {
                match self.active_view {
                    View::ConnectionList => self.selected_index = 0,
                    View::ConnectionLog => self.log_scroll = 0,
                }
                AppAction::Render
            }
            KeyCode::Char('G') => {
                match self.active_view {
                    View::ConnectionList => {
                        if !self.filtered_connections.is_empty() {
                            self.selected_index = self.filtered_connections.len() - 1;
                        }
                    }
                    View::ConnectionLog => {
                        self.log_scroll = self.event_log.len().saturating_sub(1);
                    }
                }
                AppAction::Render
            }
            KeyCode::Char('/') => {
                self.input_mode = InputMode::Filter;
                self.filter_text.clear();
                AppAction::Render
            }
            KeyCode::Char('s') => {
                self.sort_column = self.sort_column.next();
                self.apply_filters_and_sort();
                AppAction::Render
            }
            KeyCode::Char('S') => {
                self.sort_ascending = !self.sort_ascending;
                self.apply_filters_and_sort();
                AppAction::Render
            }
            KeyCode::Char('p') => {
                self.paused = !self.paused;
                AppAction::Render
            }
            KeyCode::Char('t') => {
                self.show_tcp = !self.show_tcp;
                self.apply_filters_and_sort();
                AppAction::Render
            }
            KeyCode::Char('u') => {
                self.show_udp = !self.show_udp;
                self.apply_filters_and_sort();
                AppAction::Render
            }
            KeyCode::Char('l') => {
                self.show_listen = !self.show_listen;
                self.apply_filters_and_sort();
                AppAction::Render
            }
            KeyCode::Char('?') => {
                self.show_help = !self.show_help;
                AppAction::Render
            }
            KeyCode::Enter => {
                if self.active_view == View::ConnectionList
                    && !self.filtered_connections.is_empty()
                {
                    self.show_detail = true;
                }
                AppAction::Render
            }
            KeyCode::Tab => {
                self.active_view = match self.active_view {
                    View::ConnectionList => View::ConnectionLog,
                    View::ConnectionLog => View::ConnectionList,
                };
                AppAction::Render
            }
            _ => AppAction::None,
        }
    }

    fn move_selection(&mut self, delta: i32) {
        match self.active_view {
            View::ConnectionList => {
                let len = self.filtered_connections.len();
                if len == 0 {
                    return;
                }
                let new_idx = self.selected_index as i32 + delta;
                self.selected_index = new_idx.clamp(0, len as i32 - 1) as usize;
            }
            View::ConnectionLog => {
                let len = self.event_log.len();
                if len == 0 {
                    return;
                }
                let new_scroll = self.log_scroll as i32 + delta;
                self.log_scroll = new_scroll.clamp(0, len as i32 - 1) as usize;
            }
        }
    }

    pub fn apply_filters_and_sort(&mut self) {
        let filter_lower = self.filter_text.to_lowercase();

        let mut filtered: Vec<Connection> = self
            .connections
            .iter()
            .filter(|c| {
                // Protocol filter
                match c.id.protocol {
                    Protocol::Tcp if !self.show_tcp => return false,
                    Protocol::Udp if !self.show_udp => return false,
                    _ => {}
                }

                // Listen filter
                if c.state == ConnectionState::Listen && !self.show_listen {
                    return false;
                }

                // Text filter
                if !filter_lower.is_empty() {
                    let searchable = format!(
                        "{} {} {} {} {} {} {}",
                        c.process.pid,
                        c.process.name,
                        c.id.protocol,
                        c.id.local_addr,
                        c.id.remote_addr,
                        c.state,
                        c.hostname.as_deref().unwrap_or("")
                    )
                    .to_lowercase();
                    if !searchable.contains(&filter_lower) {
                        return false;
                    }
                }

                true
            })
            .cloned()
            .collect();

        // Sort
        filtered.sort_by(|a, b| {
            let ord = match self.sort_column {
                SortColumn::Pid => a.process.pid.cmp(&b.process.pid),
                SortColumn::Process => a.process.name.cmp(&b.process.name),
                SortColumn::Protocol => a.id.protocol.cmp(&b.id.protocol),
                SortColumn::LocalAddr => a
                    .id
                    .local_addr
                    .to_string()
                    .cmp(&b.id.local_addr.to_string()),
                SortColumn::RemoteAddr => a
                    .id
                    .remote_addr
                    .to_string()
                    .cmp(&b.id.remote_addr.to_string()),
                SortColumn::State => a.state.to_string().cmp(&b.state.to_string()),
                SortColumn::Hostname => {
                    let ha = a.hostname.as_deref().unwrap_or("");
                    let hb = b.hostname.as_deref().unwrap_or("");
                    ha.cmp(hb)
                }
            };
            if self.sort_ascending {
                ord
            } else {
                ord.reverse()
            }
        });

        self.filtered_connections = filtered;

        // Clamp selection
        if !self.filtered_connections.is_empty() {
            self.selected_index = self
                .selected_index
                .min(self.filtered_connections.len() - 1);
        } else {
            self.selected_index = 0;
        }
    }

    pub fn selected_connection(&self) -> Option<&Connection> {
        self.filtered_connections.get(self.selected_index)
    }
}

