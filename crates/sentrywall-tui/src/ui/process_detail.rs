use ratatui::layout::{Constraint, Flex, Layout, Rect};
use ratatui::text::{Line, Span};
use ratatui::widgets::{Block, Borders, Cell, Clear, Paragraph, Row, Table};
use ratatui::Frame;

use crate::app::AppState;
use crate::theme::Theme;

pub fn draw(f: &mut Frame, state: &AppState) {
    let Some(selected) = state.selected_connection() else {
        return;
    };

    let pid = selected.process.pid;
    let name = &selected.process.name;

    // Find all connections for this process
    let process_conns: Vec<_> = state
        .connections
        .iter()
        .filter(|c| c.process.pid == pid)
        .collect();

    let area = centered_rect(70, 60, f.area());
    f.render_widget(Clear, area);

    let chunks = Layout::default()
        .constraints([
            Constraint::Length(4),
            Constraint::Min(5),
            Constraint::Length(1),
        ])
        .margin(1)
        .split(area);

    // Process info header
    let exe = selected
        .process
        .exe_path
        .as_ref()
        .map(|p| p.display().to_string())
        .unwrap_or_else(|| "unknown".into());

    let info = Paragraph::new(vec![
        Line::from(vec![
            Span::styled("Process: ", Theme::header()),
            Span::raw(format!("{} (PID {})", name, pid)),
        ]),
        Line::from(vec![
            Span::styled("Path:    ", Theme::header()),
            Span::raw(exe),
        ]),
        Line::from(vec![
            Span::styled("Conns:   ", Theme::header()),
            Span::raw(process_conns.len().to_string()),
        ]),
    ])
    .block(
        Block::default()
            .borders(Borders::ALL)
            .title(format!(" {} ", name))
            .border_style(Theme::title()),
    );
    f.render_widget(info, chunks[0]);

    // Connections table
    let header = Row::new(["Proto", "Local Addr", "Remote Addr", "State", "Hostname"])
        .style(Theme::header());

    let rows = process_conns.iter().map(|conn| {
        Row::new(vec![
            Cell::from(conn.id.protocol.to_string()),
            Cell::from(conn.id.local_addr.to_string()),
            Cell::from(conn.id.remote_addr.to_string()),
            Cell::from(conn.state.to_string()),
            Cell::from(conn.hostname.as_deref().unwrap_or("-").to_string()),
        ])
    });

    let table = Table::new(
        rows,
        [
            Constraint::Length(5),
            Constraint::Length(22),
            Constraint::Length(22),
            Constraint::Length(12),
            Constraint::Min(10),
        ],
    )
    .header(header)
    .block(
        Block::default()
            .borders(Borders::ALL)
            .border_style(Theme::dim()),
    );

    f.render_widget(table, chunks[1]);

    // Footer hint
    let hint = Paragraph::new(Span::styled(" Press Esc/Enter/q to close", Theme::dim()));
    f.render_widget(hint, chunks[2]);
}

fn centered_rect(percent_x: u16, percent_y: u16, r: Rect) -> Rect {
    let [area] = Layout::horizontal([Constraint::Percentage(percent_x)])
        .flex(Flex::Center)
        .areas(r);
    let [area] = Layout::vertical([Constraint::Percentage(percent_y)])
        .flex(Flex::Center)
        .areas(area);
    area
}
