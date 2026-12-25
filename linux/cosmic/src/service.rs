//! The app's D-Bus service (`gahshomar service`): every date and word in the applet comes
//! from it, as JSON (linux/common/src/view.rs).
use cosmic::iced::futures::channel::mpsc;
use cosmic::iced::{Subscription, stream};
use futures_util::{SinkExt, StreamExt};
use serde::Deserialize;
use serde::de::DeserializeOwned;
use std::time::Duration;
use zbus::zvariant::DynamicType;
use zbus::{Connection, fdo};

const NAME: &str = "org.gahshomar.Gahshomar.Service";
const PATH: &str = "/org/gahshomar/Gahshomar/Service";
const INTERFACE: &str = "org.gahshomar.Gahshomar.Service1";
/// Owned while a panel shows the date: the tray icon steps aside (linux/cli/src/tray.rs).
const APPLET: &str = "org.gahshomar.Gahshomar.Applet";
const COMING_DAYS: u32 = 60;

#[derive(Clone, Copy, Debug, Default, Deserialize)]
pub struct Date {
    pub y: i32,
    pub m: u8,
    pub d: u8,
}

/// Today or another day, in both calendars.
#[derive(Clone, Debug, Default, Deserialize)]
pub struct Day {
    pub iso: String,
    pub persian: Date,
    pub gregorian: Date,
    /// The panel's text; only for today.
    #[serde(default)]
    pub text: String,
    pub weekday: String,
    /// Has the weekday only for today.
    pub long: String,
    pub other: String,
}

impl Day {
    pub fn title(&self) -> String {
        if self.long.starts_with(&self.weekday) { self.long.clone() } else { format!("{} {}", self.weekday, self.long) }
    }
}

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Words {
    pub rtl: bool,
    pub today: String,
    pub persian: String,
    pub gregorian: String,
    pub month: String,
    pub year: String,
    pub previous_month: String,
    pub next_month: String,
    pub coming_up: String,
    pub nothing_coming_up: String,
    pub open_app: String,
    pub new_event: String,
    pub separator: String,
}

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Cell {
    pub iso: String,
    pub label: String,
    pub in_month: bool,
    pub events: u32,
    pub occasions: u32,
    pub other: String,
}

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Month {
    pub year: i32,
    pub month: u8,
    pub title: String,
    pub month_name: String,
    pub year_label: String,
    pub months: Vec<String>,
    pub weekdays_narrow: Vec<String>,
    pub days: Vec<Cell>,
}

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Item {
    pub kind: String,
    pub title: String,
    pub date: String,
    pub in_days: i32,
    pub in_text: String,
}

#[derive(Clone, Debug)]
pub struct Service(Connection);

impl Service {
    async fn call<T: DeserializeOwned>(
        &self,
        method: &str,
        args: impl serde::Serialize + DynamicType,
    ) -> zbus::Result<T> {
        let reply = self.0.call_method(Some(NAME), PATH, Some(INTERFACE), method, &args).await?;
        let text: String = reply.body().deserialize()?;
        serde_json::from_str(&text).map_err(|e| zbus::Error::Failure(format!("{method}: {e}")))
    }

    pub async fn start(&self) -> zbus::Result<(Words, Day)> {
        Ok((self.call("Labels", ("",)).await?, self.call("Today", ("",)).await?))
    }

    pub async fn day(&self, iso: String) -> zbus::Result<Day> {
        self.call("Day", (iso, "persian", "")).await
    }

    pub async fn month(&self, calendar: &str, year: i32, month: u8) -> zbus::Result<(Month, Vec<Item>)> {
        Ok((
            self.call("MonthGrid", (calendar, year, month, "")).await?,
            self.call("ComingUp", (COMING_DAYS, "")).await?,
        ))
    }
}

#[derive(Clone, Debug)]
pub enum Event {
    Connected(Service),
    /// A new day, other events or settings, or the service was started again.
    Changed,
}

async fn listen(output: &mut mpsc::Sender<Event>) -> zbus::Result<()> {
    let bus = Connection::session().await?;
    // Several applets may run; the first owns the name.
    bus.request_name_with_flags(APPLET, fdo::RequestNameFlags::DoNotQueue.into()).await.ok();
    let rule =
        zbus::MatchRule::builder().msg_type(zbus::message::Type::Signal).path(PATH)?.interface(INTERFACE)?.build();
    let mut changes = zbus::MessageStream::for_match_rule(rule, &bus, None).await?;
    let dbus = fdo::DBusProxy::new(&bus).await?;
    let mut owners = dbus.receive_name_owner_changed_with_args(&[(0, NAME)]).await?;
    output.send(Event::Connected(Service(bus.clone()))).await.ok();
    loop {
        tokio::select! {
            Some(_) = changes.next() => { output.send(Event::Changed).await.ok(); }
            Some(signal) = owners.next() => {
                // It ended (an update, say): asking starts it again.
                if signal.args().is_ok_and(|a| a.new_owner().is_none()) {
                    tokio::time::sleep(Duration::from_secs(2)).await;
                    output.send(Event::Changed).await.ok();
                }
            }
            else => return Ok(()),
        }
    }
}

pub fn subscription() -> Subscription<Event> {
    Subscription::run_with("gahshomar-service", |_| {
        stream::channel(4, |mut output: mpsc::Sender<Event>| async move {
            loop {
                if let Err(e) = listen(&mut output).await {
                    eprintln!("Gahshomar: {e}");
                }
                tokio::time::sleep(Duration::from_secs(5)).await;
            }
        })
    })
}
