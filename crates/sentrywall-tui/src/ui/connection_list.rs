use ratatui::layout::{Constraint, Rect};
use ratatui::style::Modifier;
use ratatui::text::Text;
use ratatui::widgets::{Block, Borders, Cell, Row, Table, TableState};
use ratatui::Frame;
use sentrywall_core::connection::ConnectionState;

use crate::app::{AppState, InputMode, View};
use crate::theme::Theme;

pub fn draw(f: &mut Frame, state: &AppState, area: Rect) {
    let is_active = state.active_view == View::ConnectionList;

    let header_cells = [
        "PID",
        "Process",
        "Proto",
        "Local Addr",
        "Remote Addr",
        "State",
        "Hostname",
    ]
    .iter()
    .map(|h| {
        let style = if state.sort_column.label() == *h {
            Theme::header().add_modifier(Modifier::UNDERLINED)
        } else {
            Theme::header()
        };
        Cell::from(Text::from(*h)).style(style)
    });

    let header = Row::new(header_cells).height(1);

    let rows = state.filtered_connections.iter().map(|conn| {
        let state_style = match conn.state {
            ConnectionState::Established => Theme::established(),
            ConnectionState::Listen => Theme::listen(),
            s if s.is_closing() => Theme::closing(),
            _ => Theme::dim(),
        };

        let row_style = if conn.is_localhost() {
            Theme::localhost()
        } else {
            state_style
        };

        let hostname = conn.hostname.as_deref().unwrap_or("-");

        Row::new(vec![
            Cell::from(conn.process.pid.to_string()),
            Cell::from(conn.process.name.clone()),
            Cell::from(conn.id.protocol.to_string()),
            Cell::from(conn.id.local_addr.to_string()),
            Cell::from(conn.id.remote_addr.to_string()),
            Cell::from(conn.state.to_string()).style(state_style),
            Cell::from(hostname.to_string()),
        ])
        .style(row_style)
    });

    let title = if state.input_mode == InputMode::Filter {
        format!(" Connections [/{}] ", state.filter_text)
    } else {
        format!(" Connections ({}) ", state.filtered_connections.len())
    };

    let border_style = if is_active {
        Theme::title()
    } else {
        Theme::dim()
    };

    let table = Table::new(
        rows,
        [
            Constraint::Length(7),  // PID
            Constraint::Length(16), // Process
            Constraint::Length(5),  // Proto
            Constraint::Length(22), // Local Addr
            Constraint::Length(22), // Remote Addr
            Constraint::Length(12), // State
            Constraint::Min(15),    // Hostname
        ],
    )
    .header(header)
    .block(
        Block::default()
            .borders(Borders::ALL)
            .title(title)
            .border_style(border_style),
    )
    .row_highlight_style(Theme::selected());

    let mut table_state = TableState::default();
    table_state.select(Some(state.selected_index));

    f.render_stateful_widget(table, area, &mut table_state);
}
