use ratatui::layout::{Constraint, Flex, Layout, Rect};
use ratatui::text::{Line, Span};
use ratatui::widgets::{Block, Borders, Clear, Paragraph};
use ratatui::Frame;

use crate::app::AppState;
use crate::theme::Theme;

pub fn draw(f: &mut Frame, _state: &AppState) {
    let area = centered_rect(50, 60, f.area());
    f.render_widget(Clear, area);

    let keybindings = vec![
        ("q", "Quit"),
        ("j/↓", "Move down"),
        ("k/↑", "Move up"),
        ("g", "Go to top"),
        ("G", "Go to bottom"),
        ("/", "Filter (search across all columns)"),
        ("s", "Cycle sort column"),
        ("S", "Reverse sort order"),
        ("p", "Pause/resume updates"),
        ("t", "Toggle TCP connections"),
        ("u", "Toggle UDP connections"),
        ("l", "Toggle LISTEN connections"),
        ("Enter", "Show process detail"),
        ("Tab", "Switch view (connections/log)"),
        ("?", "Toggle this help"),
        ("Ctrl+C", "Force quit"),
    ];

    let lines: Vec<Line> = keybindings
        .iter()
        .map(|(key, desc)| {
            Line::from(vec![
                Span::styled(format!("  {:>10}", key), Theme::help_key()),
                Span::raw("  "),
                Span::styled(*desc, Theme::help_desc()),
            ])
        })
        .collect();

    let paragraph = Paragraph::new(lines).block(
        Block::default()
            .borders(Borders::ALL)
            .title(" Help ")
            .border_style(Theme::title()),
    );

    f.render_widget(paragraph, area);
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
