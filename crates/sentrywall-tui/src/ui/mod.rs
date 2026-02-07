pub mod connection_list;
pub mod connection_log;
pub mod help;
pub mod process_detail;
pub mod status_bar;

use ratatui::layout::{Constraint, Direction, Layout, Rect};
use ratatui::Frame;

use crate::app::AppState;

pub fn draw(f: &mut Frame, state: &AppState) {
    let chunks = Layout::default()
        .direction(Direction::Vertical)
        .constraints([
            Constraint::Length(1), // title bar
            Constraint::Min(10),   // main content (connections table)
            Constraint::Length(8), // event log
            Constraint::Length(1), // status bar
        ])
        .split(f.area());

    draw_title_bar(f, state, chunks[0]);
    connection_list::draw(f, state, chunks[1]);
    connection_log::draw(f, state, chunks[2]);
    status_bar::draw(f, state, chunks[3]);

    // Overlays
    if state.show_help {
        help::draw(f, state);
    }

    if state.show_detail {
        process_detail::draw(f, state);
    }
}

fn draw_title_bar(f: &mut Frame, state: &AppState, area: Rect) {
    use ratatui::text::{Line, Span};
    use ratatui::widgets::Paragraph;

    use crate::theme::Theme;

    let mut spans = vec![Span::styled(" sentrywall v0.1.0", Theme::title())];

    if state.paused {
        spans.push(Span::raw("  "));
        spans.push(Span::styled("[PAUSED]", Theme::paused()));
    }

    spans.push(Span::raw("  "));
    spans.push(Span::styled(
        format!("[TCP: {}]", state.tcp_count),
        if state.show_tcp {
            Theme::established()
        } else {
            Theme::dim()
        },
    ));
    spans.push(Span::raw(" "));
    spans.push(Span::styled(
        format!("[UDP: {}]", state.udp_count),
        if state.show_udp {
            Theme::established()
        } else {
            Theme::dim()
        },
    ));

    if !state.filter_text.is_empty() {
        spans.push(Span::raw("  "));
        spans.push(Span::styled(
            format!("[Filter: {}]", state.filter_text),
            Theme::filter_active(),
        ));
    }

    spans.push(Span::raw("  "));
    spans.push(Span::styled(
        format!(
            "Sort: {} {}",
            state.sort_column.label(),
            if state.sort_ascending { "↑" } else { "↓" }
        ),
        Theme::dim(),
    ));

    let paragraph = Paragraph::new(Line::from(spans));
    f.render_widget(paragraph, area);
}
