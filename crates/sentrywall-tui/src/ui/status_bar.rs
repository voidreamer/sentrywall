use ratatui::layout::Rect;
use ratatui::text::{Line, Span};
use ratatui::widgets::Paragraph;
use ratatui::Frame;

use crate::app::{AppState, InputMode};
use crate::theme::Theme;

pub fn draw(f: &mut Frame, state: &AppState, area: Rect) {
    let line = match state.input_mode {
        InputMode::Filter => Line::from(vec![
            Span::styled(" /", Theme::filter_active()),
            Span::styled(&state.filter_text, Theme::filter_active()),
            Span::styled("█", Theme::filter_active()),
            Span::raw("  "),
            Span::styled("Enter:Apply  Esc:Cancel", Theme::dim()),
        ]),
        InputMode::Normal => Line::from(vec![
            Span::styled(" q", Theme::help_key()),
            Span::styled(":Quit  ", Theme::help_desc()),
            Span::styled("/", Theme::help_key()),
            Span::styled(":Filter  ", Theme::help_desc()),
            Span::styled("s", Theme::help_key()),
            Span::styled(":Sort  ", Theme::help_desc()),
            Span::styled("S", Theme::help_key()),
            Span::styled(":Reverse  ", Theme::help_desc()),
            Span::styled("p", Theme::help_key()),
            Span::styled(":Pause  ", Theme::help_desc()),
            Span::styled("Enter", Theme::help_key()),
            Span::styled(":Detail  ", Theme::help_desc()),
            Span::styled("?", Theme::help_key()),
            Span::styled(":Help  ", Theme::help_desc()),
            Span::styled("Tab", Theme::help_key()),
            Span::styled(":View", Theme::help_desc()),
        ]),
    };

    let paragraph = Paragraph::new(line).style(Theme::status_bar());
    f.render_widget(paragraph, area);
}
