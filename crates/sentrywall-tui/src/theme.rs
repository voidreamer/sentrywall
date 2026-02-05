use ratatui::style::{Color, Modifier, Style};

pub struct Theme;

impl Theme {
    pub fn established() -> Style {
        Style::default().fg(Color::Green)
    }

    pub fn listen() -> Style {
        Style::default().fg(Color::Yellow)
    }

    pub fn closing() -> Style {
        Style::default().fg(Color::Red)
    }

    pub fn localhost() -> Style {
        Style::default().fg(Color::DarkGray)
    }

    pub fn selected() -> Style {
        Style::default()
            .bg(Color::DarkGray)
            .add_modifier(Modifier::BOLD)
    }

    pub fn header() -> Style {
        Style::default()
            .fg(Color::Cyan)
            .add_modifier(Modifier::BOLD)
    }

    pub fn status_bar() -> Style {
        Style::default().bg(Color::DarkGray).fg(Color::White)
    }

    pub fn title() -> Style {
        Style::default()
            .fg(Color::Cyan)
            .add_modifier(Modifier::BOLD)
    }

    pub fn event_new() -> Style {
        Style::default().fg(Color::Green)
    }

    pub fn event_close() -> Style {
        Style::default().fg(Color::Red)
    }

    pub fn event_change() -> Style {
        Style::default().fg(Color::Yellow)
    }

    pub fn help_key() -> Style {
        Style::default()
            .fg(Color::Yellow)
            .add_modifier(Modifier::BOLD)
    }

    pub fn help_desc() -> Style {
        Style::default().fg(Color::White)
    }

    pub fn filter_active() -> Style {
        Style::default().fg(Color::Yellow)
    }

    pub fn paused() -> Style {
        Style::default()
            .fg(Color::Red)
            .add_modifier(Modifier::BOLD)
    }

    pub fn dim() -> Style {
        Style::default().fg(Color::DarkGray)
    }
}
