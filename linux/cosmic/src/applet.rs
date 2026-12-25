use crate::service::{self, Day, Event, Item, Month, Service, Words};
use cosmic::app::{Core, Task};
use cosmic::applet::{menu_button, padded_control};
use cosmic::iced::alignment::Horizontal;
use cosmic::iced::core::text::Wrapping;
use cosmic::iced::{Alignment, Background, Border, Color, Length, Rectangle, Subscription, window};
use cosmic::surface::action::{app_popup, destroy_popup};
use cosmic::widget::{
    Column, Row, autosize, button, container, divider, icon, popover, segmented_button, segmented_control, space, text,
};
use cosmic::{Element, theme};
use std::sync::LazyLock;

/// The same event and occasion marks as on every platform; all else is the theme's.
const EVENT: Color = Color::from_rgb8(0xe6, 0x61, 0x00);
const OCCASION: Color = Color::from_rgb8(0x91, 0x41, 0xac);
const COMING_SHOWN: usize = 3;
const DAY: f32 = 40.0;
static PANEL: LazyLock<cosmic::widget::Id> = LazyLock::new(|| cosmic::widget::Id::new("gahshomar-panel"));

#[derive(Clone, Copy, Debug, Default, PartialEq)]
enum Calendar {
    #[default]
    Persian,
    Gregorian,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Picker {
    Months,
    /// Twelve years from this one.
    Years(i32),
}

#[derive(Default)]
pub struct Applet {
    core: Core,
    popup: Option<window::Id>,
    service: Option<Service>,
    words: Words,
    today: Day,
    selected: Day,
    calendar: Calendar,
    switch: segmented_button::SingleSelectModel,
    /// The month asked for; `shown` is the last one that came.
    year: i32,
    month: u8,
    shown: Month,
    coming: Vec<Item>,
    picker: Option<Picker>,
    /// After picking a month: the day to select in it.
    select_day: Option<u8>,
    /// Asked back to today; the service's answer takes us there.
    to_today: bool,
    /// The last one asked for; older answers don't count.
    asked_day: String,
    asked_month: u32,
}

#[derive(Clone, Debug)]
pub enum Message {
    Service(Event),
    Started(Box<Words>, Day),
    Day(String, Day),
    Month(u32, Month, Vec<Item>),
    /// A month past the calendar's range, or no service: stay where we are.
    NoMonth(u32),
    Failed(String),
    Toggle(Rectangle),
    Closed(window::Id),
    Surface(cosmic::surface::Action<Message>),
    Calendar(segmented_button::Entity),
    Today,
    Step(i32),
    Pick(Option<Picker>),
    PickMonth(u8),
    PickYear(i32),
    Select(String),
    Open(String),
}

/// Runs `gahshomar open WHAT`, which finds the right app for the desktop.
fn open(what: &str) {
    match tokio::process::Command::new("gahshomar").args(["open", what]).spawn() {
        Ok(mut child) => {
            tokio::spawn(async move { child.wait().await });
        }
        Err(e) => eprintln!("Gahshomar: {e}"),
    }
}

fn answer<T: Send + 'static>(
    call: impl Future<Output = zbus::Result<T>> + Send + 'static,
    done: impl Fn(T) -> Message + Send + 'static,
) -> Task<Message> {
    cosmic::task::future(async move {
        match call.await {
            Ok(v) => done(v),
            Err(e) => Message::Failed(e.to_string()),
        }
    })
}

impl Applet {
    fn start(&self) -> Task<Message> {
        let Some(s) = self.service.clone() else { return Task::none() };
        answer(async move { s.start().await }, |(w, d)| Message::Started(Box::new(w), d))
    }

    fn ask_day(&mut self, iso: String) -> Task<Message> {
        self.asked_day.clone_from(&iso);
        let Some(s) = self.service.clone() else { return Task::none() };
        answer(async move { s.day(iso.clone()).await.map(|d| (iso, d)) }, |(iso, d)| Message::Day(iso, d))
    }

    fn ask_month(&mut self) -> Task<Message> {
        self.asked_month += 1;
        let Some(s) = self.service.clone() else { return Task::none() };
        let (n, year, month) = (self.asked_month, self.year, self.month);
        let calendar = if self.calendar == Calendar::Persian { "persian" } else { "gregorian" };
        cosmic::task::future(async move {
            match s.month(calendar, year, month).await {
                Ok((m, items)) => Message::Month(n, m, items),
                Err(_) => Message::NoMonth(n),
            }
        })
    }

    /// The selected day in the calendar on screen.
    fn selected_date(&self) -> service::Date {
        if self.calendar == Calendar::Persian { self.selected.persian } else { self.selected.gregorian }
    }

    fn go_to_selected(&mut self) -> Task<Message> {
        let d = self.selected_date();
        (self.year, self.month) = (d.y, d.m);
        self.ask_month()
    }

    fn set_calendar(&mut self, calendar: Calendar) {
        self.calendar = calendar;
        self.fill_switch();
    }

    fn fill_switch(&mut self) {
        let mut entries = [(Calendar::Persian, &self.words.persian), (Calendar::Gregorian, &self.words.gregorian)];
        if self.words.rtl {
            entries.reverse();
        }
        let mut model = segmented_button::SingleSelectModel::builder();
        for (calendar, name) in entries {
            let on = calendar == self.calendar;
            let name = name.clone();
            model = model.insert(|b| {
                let b = b.text(name).data(calendar);
                if on { b.activate() } else { b }
            });
        }
        self.switch = model.build();
    }

    fn close(&mut self) -> Task<Message> {
        self.picker = None;
        match self.popup.take() {
            Some(id) => cosmic::task::message(cosmic::Action::Surface(destroy_popup(id))),
            None => Task::none(),
        }
    }

    fn show(&mut self, bounds: Rectangle) -> Task<Message> {
        self.to_today = true;
        self.set_calendar(Calendar::Persian);
        let popup = cosmic::surface::surface_task(app_popup::<Self>(
            |_| Default::default(),
            move |app| {
                let id = window::Id::unique();
                app.popup = Some(id);
                let parent = app.core.main_window_id().unwrap_or(window::Id::RESERVED);
                let mut settings = app.core.applet.get_popup_settings(parent, id, None, None, None);
                settings.positioner.size = None;
                settings.positioner.anchor_rect = Rectangle {
                    x: bounds.x.max(0.0) as i32,
                    y: bounds.y.max(0.0) as i32,
                    width: bounds.width.max(1.0) as i32,
                    height: bounds.height.max(1.0) as i32,
                };
                settings
            },
            None,
        ));
        Task::batch([popup, self.start()])
    }

    // ---- the view ----

    /// Side by side in the direction the text runs.
    fn row<'a>(&self, mut items: Vec<Element<'a, Message>>) -> Row<'a, Message, cosmic::Theme> {
        if self.words.rtl {
            items.reverse();
        }
        Row::with_children(items).align_y(Alignment::Center)
    }

    fn start_edge(&self) -> Horizontal {
        if self.words.rtl { Horizontal::Right } else { Horizontal::Left }
    }

    fn number(&self, n: i32) -> String {
        let text = n.to_string();
        if !self.words.rtl {
            return text;
        }
        text.chars().map(|c| c.to_digit(10).and_then(|d| char::from_u32(0x06F0 + d)).unwrap_or(c)).collect()
    }

    fn arrow(&self, back: bool, name: &str, press: Message) -> Element<'_, Message> {
        let left = back != self.words.rtl;
        button::icon(icon::from_name(if left { "go-previous-symbolic" } else { "go-next-symbolic" }))
            .name(name.to_string())
            .padding(8)
            .on_press(press)
            .into()
    }

    /// Twelve choices, three in a row.
    fn choices<'a>(&self, items: Vec<(String, bool, Message)>) -> Column<'a, Message, cosmic::Theme> {
        let mut rows = Vec::new();
        let mut items = items.into_iter().peekable();
        while items.peek().is_some() {
            let cells = items.by_ref().take(3).map(|(label, on, press)| {
                let class = if on { theme::Button::Suggested } else { theme::Button::Text };
                button::custom(container(text::body(label)).center_x(Length::Fill))
                    .class(class)
                    .padding([8, 4])
                    .width(Length::Fill)
                    .on_press(press)
                    .into()
            });
            rows.push(self.row(cells.collect()).spacing(4).into());
        }
        Column::with_children(rows).spacing(4)
    }

    fn picker(
        &self,
        label: &str,
        name: &str,
        open: bool,
        on_press: Picker,
        content: Option<Element<'static, Message>>,
    ) -> Element<'_, Message> {
        let face = self.row(vec![
            container(text::body(label.to_string())).width(Length::Fill).align_x(self.start_edge()).into(),
            icon::from_name("pan-down-symbolic").size(16).into(),
        ]);
        let press = Message::Pick((!open).then_some(on_press));
        let face = button::custom(face.spacing(4))
            .class(theme::Button::Standard)
            .name(format!("{name}: {label}"))
            .padding([6, 12])
            .width(Length::Fill)
            .on_press(press);
        let mut p = popover(face).position(popover::Position::Bottom).on_close(Message::Pick(None));
        if let Some(content) = content {
            p = p.popup(container(content).padding(8).width(280).class(theme::Container::Dropdown));
        }
        container(p).width(Length::FillPortion(1)).into()
    }

    fn controls(&self) -> Element<'_, Message> {
        let months = (self.picker == Some(Picker::Months)).then(|| {
            let items = self.shown.months.iter().zip(1u8..);
            self.choices(items.map(|(name, n)| (name.clone(), n == self.shown.month, Message::PickMonth(n))).collect())
                .into()
        });
        let years = if let Some(Picker::Years(from)) = self.picker {
            let items = (from..from + 12).map(|y| (self.number(y), y == self.shown.year, Message::PickYear(y)));
            let step = |by| Message::Pick(Some(Picker::Years(from + by)));
            let arrow = |back: bool, press| -> Element<'static, Message> {
                let left = back != self.words.rtl;
                button::icon(icon::from_name(if left { "go-previous-symbolic" } else { "go-next-symbolic" }))
                    .on_press(press)
                    .into()
            };
            Some(
                self.row(vec![
                    arrow(true, step(-12)),
                    self.choices(items.collect()).width(Length::Fill).into(),
                    arrow(false, step(12)),
                ])
                .into(),
            )
        } else {
            None
        };
        self.row(vec![
            self.arrow(true, &self.words.previous_month, Message::Step(-1)),
            self.picker(&self.shown.month_name, &self.words.month, months.is_some(), Picker::Months, months),
            self.picker(
                &self.shown.year_label,
                &self.words.year,
                years.is_some(),
                Picker::Years(self.shown.year - 4),
                years,
            ),
            self.arrow(false, &self.words.next_month, Message::Step(1)),
        ])
        .spacing(4)
        .into()
    }

    fn day(&self, d: &service::Cell) -> Element<'_, Message> {
        let today = d.iso == self.today.iso;
        let picked = d.iso == self.asked_day;
        let faded = !d.in_month;
        let label = text::body(d.label.clone());
        let label = if faded { label.class(theme::Text::Custom(dim)) } else { label };
        let mut dots = Vec::new();
        for (there, color) in [(d.events > 0, EVENT), (d.occasions > 0, OCCASION)] {
            if there {
                dots.push(dot(5.0, if faded { color.scale_alpha(0.5) } else { color }));
            }
        }
        let face = cosmic::iced::widget::stack![
            container(label).center(Length::Fill),
            container(self.row(dots).spacing(2))
                .width(Length::Fill)
                .height(Length::Fill)
                .align_x(Horizontal::Center)
                .align_y(cosmic::iced::alignment::Vertical::Bottom)
                .padding([0, 0, 4, 0]),
        ];
        let class = match (today, picked) {
            (true, _) => theme::Button::Suggested,
            (_, true) => theme::Button::Standard,
            _ => theme::Button::Text,
        };
        let cell = button::custom(face)
            .class(class)
            .name(format!("{} {}, {}", d.label, self.shown.title, d.other))
            .padding(0)
            .width(DAY)
            .height(DAY)
            .on_press(Message::Select(d.iso.clone()));
        container(cell).center_x(Length::Fill).into()
    }

    fn grid(&self) -> Element<'_, Message> {
        let heads = self.shown.weekdays_narrow.iter();
        let heads = heads
            .map(|h| container(text::caption(h.clone()).class(theme::Text::Custom(dim))).center_x(Length::Fill).into());
        let mut rows = vec![self.row(heads.collect()).into()];
        for week in self.shown.days.chunks(7) {
            rows.push(self.row(week.iter().map(|d| self.day(d)).collect()).into());
        }
        Column::with_children(rows).into()
    }

    fn coming(&self) -> Element<'_, Message> {
        let start = self.start_edge();
        let mut rows: Vec<Element<_>> =
            vec![container(text::heading(self.words.coming_up.clone())).width(Length::Fill).align_x(start).into()];
        for i in self.coming.iter().take(COMING_SHOWN) {
            let when = if i.in_days == 0 {
                i.in_text.clone()
            } else {
                format!("{}{}{}", i.date, self.words.separator, i.in_text)
            };
            // Names wrap; they are never cut.
            let name = text::body(i.title.clone()).wrapping(Wrapping::WordOrGlyph).width(Length::Fill).align_x(start);
            let date = text::caption(when).class(theme::Text::Custom(dim));
            let mark = dot(8.0, if i.kind == "event" { EVENT } else { OCCASION });
            rows.push(self.row(vec![mark, name.into(), date.into()]).spacing(8).into());
        }
        if self.coming.is_empty() {
            let none = text::body(self.words.nothing_coming_up.clone()).class(theme::Text::Custom(dim));
            rows.push(container(none).width(Length::Fill).align_x(start).into());
        }
        Column::with_children(rows).spacing(8).into()
    }

    fn popup_view(&self) -> Element<'_, Message> {
        let start = self.start_edge();
        let line = |t: Element<'static, Message>| container(t).width(Length::Fill).align_x(start);
        let caption = if self.selected.iso == self.today.iso { &self.words.today } else { &self.selected.other };
        let title = self.selected.title();
        let switch = self.row(vec![
            container(
                segmented_control::horizontal(&self.switch).button_padding([8, 0, 8, 0]).on_activate(Message::Calendar),
            )
            .width(Length::Fill)
            .into(),
            button::standard(self.words.today.clone()).on_press(Message::Today).into(),
        ]);
        let action = |label: &str, what: &str| {
            menu_button(container(text::body(label.to_string())).width(Length::Fill).align_x(start))
                .on_press(Message::Open(what.to_string()))
        };
        let main = Column::with_children(vec![
            line(text::caption(caption.clone()).class(theme::Text::Custom(dim)).into()).into(),
            line(text::title4(title).into()).into(),
            switch.spacing(8).into(),
            self.controls(),
            self.grid(),
        ]);
        Column::with_children(vec![
            padded_control(main.spacing(8)).into(),
            padded_control(divider::horizontal::default()).into(),
            padded_control(self.coming()).into(),
            padded_control(divider::horizontal::default()).into(),
            action(&self.words.open_app, &self.selected.iso).into(),
            action(&self.words.new_event, "--new").into(),
        ])
        .padding([8, 0])
        .into()
    }
}

fn dim(theme: &cosmic::Theme) -> cosmic::iced::widget::text::Style {
    let mut color: Color = theme.cosmic().on_bg_color().into();
    color.a *= 0.65;
    cosmic::iced::widget::text::Style { color: Some(color), ..Default::default() }
}

fn dot<'a>(size: f32, color: Color) -> Element<'a, Message> {
    container(space().width(size).height(size))
        .class(theme::Container::custom(move |_| container::Style {
            background: Some(Background::Color(color)),
            border: Border { radius: (size / 2.0).into(), ..Default::default() },
            ..Default::default()
        }))
        .into()
}

impl cosmic::Application for Applet {
    type Executor = cosmic::executor::Default;
    type Flags = ();
    type Message = Message;
    const APP_ID: &'static str = "org.gahshomar.Gahshomar.CosmicApplet";

    fn core(&self) -> &Core {
        &self.core
    }

    fn core_mut(&mut self) -> &mut Core {
        &mut self.core
    }

    fn init(core: Core, _: ()) -> (Self, Task<Message>) {
        (Self { core, ..Default::default() }, Task::none())
    }

    fn subscription(&self) -> Subscription<Message> {
        service::subscription().map(Message::Service)
    }

    fn style(&self) -> Option<cosmic::iced::theme::Style> {
        Some(cosmic::applet::style())
    }

    fn on_close_requested(&self, id: window::Id) -> Option<Message> {
        Some(Message::Closed(id))
    }

    /// Escape closes the open menu, then the month.
    fn on_escape(&mut self) -> Task<Message> {
        if self.picker.take().is_some() { Task::none() } else { self.close() }
    }

    fn update(&mut self, message: Message) -> Task<Message> {
        match message {
            Message::Service(Event::Connected(s)) => {
                self.service = Some(s);
                return self.start();
            }
            Message::Service(Event::Changed) => return self.start(),
            Message::Started(words, today) => {
                self.words = *words;
                self.fill_switch();
                // Asked for, a new day, or the first: the popup moves to it.
                let go = std::mem::take(&mut self.to_today) || today.iso != self.today.iso;
                self.today = today;
                if go {
                    self.selected = self.today.clone();
                    self.asked_day.clone_from(&self.today.iso);
                    return self.go_to_selected();
                }
                let iso = self.asked_day.clone();
                return Task::batch([self.ask_day(iso), self.ask_month()]);
            }
            Message::Day(iso, day) if iso == self.asked_day => self.selected = day,
            Message::Month(n, month, coming) if n == self.asked_month => {
                (self.year, self.month) = (month.year, month.month);
                self.shown = month;
                self.coming = coming;
                // A picked month: the same day of it, or its last.
                if let Some(day) = self.select_day.take() {
                    let days = self.shown.days.iter().filter(|d| d.in_month);
                    if let Some(iso) = days.take(day.into()).last().map(|d| d.iso.clone()) {
                        return self.ask_day(iso);
                    }
                }
            }
            Message::NoMonth(n) if n == self.asked_month => {
                (self.year, self.month) = (self.shown.year, self.shown.month);
                self.select_day = None;
            }
            Message::Day(..) | Message::Month(..) | Message::NoMonth(_) => {}
            Message::Failed(e) => eprintln!("Gahshomar: {e}"),
            Message::Toggle(bounds) => return if self.popup.is_some() { self.close() } else { self.show(bounds) },
            Message::Closed(id) => {
                if self.popup == Some(id) {
                    self.popup = None;
                    self.picker = None;
                }
            }
            Message::Surface(a) => return cosmic::task::message(cosmic::Action::Surface(a)),
            Message::Calendar(entity) => {
                self.switch.activate(entity);
                self.calendar = self.switch.data(entity).copied().unwrap_or_default();
                return self.go_to_selected();
            }
            Message::Today => {
                self.to_today = true;
                return self.start();
            }
            Message::Step(by) => {
                // From where the last press went, so quick presses add up.
                let m = self.year * 12 + i32::from(self.month) - 1 + by;
                (self.year, self.month) = (m.div_euclid(12), m.rem_euclid(12) as u8 + 1);
                return self.ask_month();
            }
            Message::Pick(picker) => self.picker = picker,
            Message::PickMonth(month) => {
                self.picker = None;
                self.select_day = Some(self.selected_date().d);
                self.month = month;
                return self.ask_month();
            }
            Message::PickYear(year) => {
                self.picker = None;
                self.select_day = Some(self.selected_date().d);
                self.year = year;
                return self.ask_month();
            }
            Message::Select(iso) => {
                self.to_today = false;
                return self.ask_day(iso);
            }
            Message::Open(what) => {
                open(&what);
                return self.close();
            }
        }
        Task::none()
    }

    fn view(&self) -> Element<'_, Message> {
        let applet = &self.core.applet;
        let pad = applet.suggested_padding(true).0;
        // As thick as the panel gives, also before the date is there: alone on a side panel, an
        // applet without a width leaves the panel hidden for good.
        let thick = f32::from(applet.suggested_size(true).1 + 2 * applet.suggested_padding(true).1);
        let (label, padding): (Element<_>, _) = if applet.is_horizontal() {
            (container(applet.text(self.today.text.clone())).center_y(thick).into(), [0, pad])
        } else {
            // A panel at the side: day, month and year under each other, as COSMIC's clock.
            let parts = self.today.text.split(' ').map(|p| applet.text(p.to_string()).wrapping(Wrapping::None).into());
            (Column::with_children(parts).push(space().width(thick)).align_x(Horizontal::Center).into(), [pad, 0])
        };
        let press = button::custom(label).padding(padding).class(theme::Button::AppletIcon).on_press_with_rectangle(
            |offset, bounds| Message::Toggle(Rectangle { x: bounds.x - offset.x, y: bounds.y - offset.y, ..bounds }),
        );
        let tip =
            applet.applet_tooltip::<Message>(press, self.today.title(), self.popup.is_some(), Message::Surface, None);
        autosize::autosize(tip, PANEL.clone()).into()
    }

    fn view_window(&self, _: window::Id) -> Element<'_, Message> {
        self.core.applet.popup_container(self.popup_view()).into()
    }
}
