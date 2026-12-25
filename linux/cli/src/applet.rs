//! `gahshomar applet`: the D-Bus service over standard input and output, for a panel
//! applet that can only start programs (Omarchy's shell, linux/omarchy). One JSON object a
//! line: `{"id":1,"call":"MonthGrid","args":["persian",1405,9,""]}` is answered by
//! `{"id":1,"data":{...}}` or `{"id":1,"error":"..."}`, and `{"changed":true}` comes when
//! the date, the events, the settings or the service itself changed. It lives as long as
//! the applet, and holds the name that makes the app's tray icon step aside.

use std::io::{BufRead, Write};

use serde_json::{json, Value};
use zbus::blocking::{fdo::DBusProxy, Connection, MessageIterator};
use zbus::{names::BusName, MatchRule};

use crate::service::{BUS_NAME, OBJECT_PATH};
use crate::tray::APPLET_NAME;

const INTERFACE: &str = "org.gahshomar.Gahshomar.Service1";

pub fn run() -> i32 {
    match serve() {
        Ok(()) => 0,
        Err(e) => {
            eprintln!("gahshomar applet: {e}");
            1
        }
    }
}

fn say(line: &Value) {
    // The applet is gone when its end of the pipe is closed; reading ends then too.
    let _ = writeln!(std::io::stdout().lock(), "{line}");
}

fn serve() -> zbus::Result<()> {
    let bus = Connection::session()?;
    // No flags: a second panel's applet waits for the name, and gets it when the first ends.
    DBusProxy::new(&bus)?.request_name(APPLET_NAME.try_into()?, Default::default())?;
    let signals = || MatchRule::builder().msg_type(zbus::message::Type::Signal);
    let of_service = signals().sender(BUS_NAME)?.interface(INTERFACE)?.build();
    let owner = signals().sender("org.freedesktop.DBus")?.member("NameOwnerChanged")?.arg(0, BUS_NAME)?.build();
    for (rule, only_lost) in [(of_service, false), (owner, true)] {
        let messages = MessageIterator::for_match_rule(rule, &bus, None)?;
        std::thread::spawn(move || {
            for message in messages.flatten() {
                // The service ended (an update, a crash): asking it starts it again.
                let lost = |m: &zbus::Message| {
                    m.body().deserialize::<(BusName, String, String)>().is_ok_and(|(_, _, new)| new.is_empty())
                };
                if !only_lost || lost(&message) {
                    say(&json!({"changed": true}));
                }
            }
        });
    }
    for line in std::io::stdin().lock().lines() {
        let Ok(line) = line else { break };
        let Ok(ask) = serde_json::from_str::<Value>(&line) else { continue };
        say(&match call(&bus, &ask) {
            Ok(data) => json!({"id": ask["id"], "data": data}),
            Err(e) => json!({"id": ask["id"], "error": e}),
        });
    }
    Ok(())
}

fn call(bus: &Connection, ask: &Value) -> Result<Value, String> {
    let text = |i: usize| ask["args"][i].as_str().unwrap_or_default();
    let number = |i: usize| ask["args"][i].as_i64().unwrap_or_default();
    let method = ask["call"].as_str().unwrap_or_default();
    let (path, on) = (Some(BUS_NAME), Some(INTERFACE));
    let answer = match method {
        "Today" | "Labels" => bus.call_method(path, OBJECT_PATH, on, method, &(text(0),)),
        "Day" => bus.call_method(path, OBJECT_PATH, on, method, &(text(0), text(1), text(2))),
        "ComingUp" => bus.call_method(path, OBJECT_PATH, on, method, &(number(0) as u32, text(1))),
        "MonthGrid" => {
            let (year, month) = (number(1) as i32, number(2) as u8);
            bus.call_method(path, OBJECT_PATH, on, method, &(text(0), year, month, text(3)))
        }
        _ => return Err(format!("no call {method:?}")),
    };
    let answer = answer.and_then(|m| m.body().deserialize::<String>()).map_err(|e| e.to_string())?;
    serde_json::from_str(&answer).map_err(|e| e.to_string())
}
