use ratatui::layout::Rect;
use ratatui::text::{Line, Span};
use ratatui::widgets::{Block, Borders, List, ListItem};
use ratatui::Frame;
use sentrywall_core::ConnectionEvent;

use crate::app::{AppState, View};
use crate::theme::Theme;

pub fn draw(f: &mut Frame, state: &AppState, area: Rect) {
    let is_active = state.active_view == View::ConnectionLog;

    let items: Vec<ListItem> = state
        .event_log
        .iter()
        .take(area.height.saturating_sub(2) as usize) // visible area
        .map(|event| {
            let line = format_event(event);
            ListItem::new(line)
        })
        .collect();

    let border_style = if is_active {
        Theme::title()
    } else {
        Theme::dim()
    };

    let list = List::new(items).block(
        Block::default()
            .borders(Borders::ALL)
            .title(format!(" Event Log ({}) ", state.event_log.len()))
            .border_style(border_style),
    );

    f.render_widget(list, area);
}

fn format_event(event: &ConnectionEvent) -> Line<'static> {
    let time = event.timestamp().format("%H:%M:%S").to_string();

    match event {
        ConnectionEvent::Opened { connection, .. } => {
            let remote = connection.id.remote_addr.to_string();
            let hostname = connection
                .hostname
                .as_deref()
                .map(|h| format!(" ({})", h))
                .unwrap_or_default();
            Line::from(vec![
                Span::styled(format!("[{}] ", time), Theme::dim()),
                Span::styled("NEW   ", Theme::event_new()),
                Span::raw(format!(
                    "{} {} → {}{}",
                    connection.process.name, connection.id.protocol, remote, hostname
                )),
            ])
        }
        ConnectionEvent::Closed { id, process, .. } => Line::from(vec![
            Span::styled(format!("[{}] ", time), Theme::dim()),
            Span::styled("CLOSE ", Theme::event_close()),
            Span::raw(format!(
                "{} {} → {}",
                process.name, id.protocol, id.remote_addr
            )),
        ]),
        ConnectionEvent::StateChanged {
            id,
            process,
            old_state,
            new_state,
            ..
        } => Line::from(vec![
            Span::styled(format!("[{}] ", time), Theme::dim()),
            Span::styled("STATE ", Theme::event_change()),
            Span::raw(format!(
                "{} {} → {} {} → {}",
                process.name, id.protocol, id.remote_addr, old_state, new_state
            )),
        ]),
    }
}
