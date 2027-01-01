use super::*;
use serde_json::json;

fn day(s: &str) -> Day {
    Day::parse_iso(s).unwrap()
}

fn app(locale: &str) -> (App, std::path::PathBuf) {
    let dir = std::env::temp_dir().join(format!("gks-{}-{}", std::process::id(), new_id()));
    let a = App::open(Store::at(&dir), day("2026-12-18"), locale);
    (a, dir)
}

#[test]
fn first_run_persian() {
    let (a, dir) = app("fa_IR.UTF-8");
    let v = a.view();
    assert_eq!(v["lang"], "fa");
    assert_eq!(v["cal"], "persian");
    assert_eq!(v["month"]["title"], "آذر ۱۴۰۵");
    assert_eq!(v["sel"]["long"], "۲۷ آذر ۱۴۰۵");
    assert_eq!(v["sel"]["otherName"], "میلادی");
    // one example event, today, first in the list
    assert_eq!(v["hasSamples"], true);
    // only today is pinned, and stays so the next day and after the table was emptied
    let pins = |a: &App| a.view()["pins"].as_array().unwrap().iter().map(|p| p["iso"].clone()).collect::<Vec<_>>();
    assert_eq!(pins(&a), ["2026-12-18"]);
    let mut next = App::open(Store::at(&dir), day("2026-12-19"), "fa_IR.UTF-8");
    assert_eq!(pins(&next), ["2026-12-18"]);
    next.act("clearPins", &Value::Null);
    assert!(pins(&App::open(Store::at(&dir), day("2026-12-19"), "fa_IR.UTF-8")).is_empty());
    assert_eq!(v["list"][0]["when"], "امروز");
    assert_eq!(v["list"][0]["event"], true);
    // week starts on Saturday; a whole number of weeks
    assert_eq!(v["weekdays"][0]["long"], "شنبه");
    assert_eq!(v["days"].as_array().unwrap().len() % 7, 0);
    let today = v["days"].as_array().unwrap().iter().find(|d| d["today"] == true).unwrap();
    assert_eq!(today["n"], "۲۷");
    assert_eq!(today["dot"], EVENT_COLOR);
    std::fs::remove_dir_all(dir).ok();
}

#[test]
fn navigation_and_calendar_switch() {
    let (mut a, dir) = app("en_US.UTF-8");
    assert_eq!(a.view()["month"]["title"], "December 2026");
    a.act("next", &Value::Null);
    assert_eq!(a.view()["month"]["title"], "January 2027");
    a.act("setMonth", &json!(3));
    a.act("setYear", &json!(2030));
    assert_eq!(a.view()["month"]["title"], "March 2030");
    a.act("today", &Value::Null);
    a.act("setCal", &json!("persian"));
    let v = a.view();
    assert_eq!(v["month"]["title"], "Azar 1405");
    assert_eq!(v["month"]["isToday"], true);
    // the choice is saved
    let b = App::open(Store::at(&dir), day("2026-12-18"), "en");
    assert_eq!(b.view()["cal"], "persian");
    std::fs::remove_dir_all(dir).ok();
}

/// As in the GTK app: 5 Dey becomes 5 Bahman, so switching calendars stays there.
#[test]
fn the_selected_day_moves_with_the_month() {
    let (mut a, dir) = app("fa");
    let at = |a: &App| {
        let v = a.view();
        let marked: Vec<_> = v["days"].as_array().unwrap().iter().filter(|d| d["sel"] == true).collect();
        assert_eq!(marked.len(), 1, "the selected day is in the month on screen");
        assert_eq!((&marked[0]["iso"], &marked[0]["inMonth"]), (&v["sel"]["iso"], &json!(true)));
        let text = |x: &Value| x.as_str().unwrap().to_string();
        (text(&v["sel"]["long"]), text(&v["month"]["title"]))
    };
    let is = |d: &str, m: &str| (d.to_string(), m.to_string());
    a.act("setPref", &json!({"key": "lang", "value": "en"}));
    a.act("select", &json!("2026-12-26"));
    assert_eq!(at(&a), is("5 Dey 1405", "Dey 1405"));
    a.act("next", &Value::Null);
    assert_eq!(at(&a), is("5 Bahman 1405", "Bahman 1405"));
    // the case of issue 347: the other calendar shows that day's month, not the old one, and back
    a.act("setCal", &json!("gregorian"));
    assert_eq!(at(&a), is("January 25, 2027", "January 2027"));
    a.act("setCal", &json!("persian"));
    assert_eq!(at(&a), is("5 Bahman 1405", "Bahman 1405"));
    a.act("prev", &Value::Null);
    a.act("setMonth", &json!(1));
    assert_eq!(at(&a), is("5 Farvardin 1405", "Farvardin 1405"));
    a.act("setYear", &json!(1400));
    assert_eq!(at(&a), is("5 Farvardin 1400", "Farvardin 1400"));
    a.act("setCal", &json!("gregorian"));
    assert_eq!(at(&a), is("March 25, 2021", "March 2021"));
    a.act("today", &Value::Null);
    assert_eq!(at(&a), is("December 18, 2026", "December 2026"));
    std::fs::remove_dir_all(dir).ok();
}

#[test]
fn the_selected_day_stays_inside_a_shorter_month() {
    let (mut a, dir) = app("en");
    a.act("setCal", &json!("persian"));
    let sel = |a: &App| a.view()["sel"]["long"].as_str().unwrap().to_string();
    let iso = |y, m, d| json!(Day::from_persian(y, m, d).unwrap().to_iso());
    a.act("select", &iso(1405, 6, 31));
    a.act("next", &Value::Null);
    assert_eq!(sel(&a), "30 Mehr 1405");
    // the 31st is not remembered, as in the GTK app
    a.act("prev", &Value::Null);
    assert_eq!(sel(&a), "30 Shahrivar 1405");
    a.act("select", &iso(1405, 1, 31));
    a.act("setMonth", &json!(12));
    assert_eq!(sel(&a), "29 Esfand 1405");
    // 30 Esfand of a leap year, in a common year
    a.act("select", &iso(1403, 12, 30));
    a.act("setYear", &json!(1404));
    assert_eq!(sel(&a), "29 Esfand 1404");
    a.act("select", &json!("2028-02-29"));
    a.act("setCal", &json!("gregorian"));
    a.act("setYear", &json!(2027));
    assert_eq!(sel(&a), "February 28, 2027");
    // at the ends of the calendar nothing moves
    a.act("select", &json!(Day::MAX.to_iso()));
    let end = sel(&a);
    a.act("next", &Value::Null);
    assert_eq!(sel(&a), end);
    a.act("setMonth", &json!(13));
    a.act("setYear", &json!(99999));
    assert_eq!(sel(&a), end);
    std::fs::remove_dir_all(dir).ok();
}

#[test]
fn coming_up_counts_from_selected_day() {
    let (mut a, dir) = app("en");
    a.act("select", &json!("2026-12-21")); // 30 Azar, Yalda
    let v = a.view();
    let l = v["list"].as_array().unwrap();
    assert_eq!(l[0]["title"], "Yalda night");
    assert_eq!(l[0]["when"], "This day");
    assert_eq!(l[0]["sub"], "Occasion");
    // each event or occasion once
    let mut keys: Vec<_> = l.iter().map(|x| x["id"].as_str().unwrap().to_string()).collect();
    let n = keys.len();
    keys.sort();
    keys.dedup();
    assert_eq!(n, keys.len());
    assert!(l.iter().any(|x| x["when"].as_str().unwrap().starts_with("in ")));
    std::fs::remove_dir_all(dir).ok();
}

#[test]
fn day_boxes_name_their_events() {
    let (a, dir) = app("fa");
    let v = a.view();
    let box_of = |iso: &str| v["days"].as_array().unwrap().iter().find(|d| d["iso"] == iso).unwrap().clone();
    assert_eq!(box_of("2026-12-21")["ev"], "شب یلدا");
    assert_eq!(box_of("2026-12-21")["more"], "");
    assert_eq!(box_of("2026-12-20")["ev"], "");
    std::fs::remove_dir_all(dir).ok();
}

#[test]
fn occasions_switch_hides_them() {
    let (mut a, dir) = app("en");
    a.act("setPref", &json!({"key": "occasions", "value": false}));
    let v = a.view();
    assert!(v["list"].as_array().unwrap().iter().all(|x| x["event"] == true));
    std::fs::remove_dir_all(dir).ok();
}

#[test]
fn pins_table() {
    let (mut a, dir) = app("fa");
    // after today, which the first run pins
    a.act("togglePin", &json!("2026-12-21"));
    a.act("togglePin", &json!("2027-03-21"));
    let v = a.view();
    let p = v["pins"].as_array().unwrap();
    assert_eq!(p.len(), 3);
    assert_eq!(p[0]["main"], "۲۷ آذر ۱۴۰۵");
    assert_eq!(p[0]["other"], "۱۸ دسامبر ۲۰۲۶");
    assert_eq!(p[0]["gap"], "");
    assert_eq!(p[1]["gap"], "۳ روز");
    assert_eq!(p[2]["ev"], "نوروز");
    // both calendars named in the merged header
    assert_eq!(v["pinHead"]["both"], "شمسی، میلادی");
    a.act("movePin", &json!({"from": 2, "to": 0}));
    let v = a.view();
    assert_eq!(v["pins"][1]["earlier"], true);
    assert!(v["pins"][1]["gap"].as_str().unwrap().ends_with("پیش‌تر"));
    a.act("unpin", &json!("2027-03-21"));
    assert_eq!(a.view()["pins"].as_array().unwrap().len(), 2);
    a.act("clearPins", &Value::Null);
    assert_eq!(a.view()["pins"].as_array().unwrap().len(), 0);
    std::fs::remove_dir_all(dir).ok();
}

#[test]
fn editor_and_saving() {
    let (mut a, dir) = app("en");
    let e = a.editor("");
    assert_eq!(e["isNew"], true);
    assert_eq!((e["m"].as_u64(), e["d"].as_u64()), (Some(9), Some(27)));
    let draft = json!({"id": "", "title": "Sara’s birthday", "cal": "persian", "m": 9, "d": 28, "y": "1371", "alarm": 1, "note": ""});
    let c = a.editor_check(&draft);
    assert_eq!(c["problem"], "");
    assert_eq!(c["next"], "Next: Sat December 19, 2026 · 34 years (Tomorrow)");
    let bad = a.editor_check(&json!({"title": "x", "m": 9, "d": 28, "y": "99999"}));
    assert_eq!(bad["badYear"], true);
    assert_eq!(a.act("saveEvent", &json!({"title": "  ", "m": 1, "d": 1}))["field"], "title");
    let r = a.act("saveEvent", &draft);
    assert_eq!(r["ok"], true, "{r}");
    assert_eq!(a.book.events().len(), 2);
    let saved = a.book.events().iter().find(|e| e.title == "Sara’s birthday").unwrap().clone();
    assert_eq!(saved.year, Some(1371));
    // Persian digits in the year field are fine
    let r = a.act(
        "saveEvent",
        &json!({"id": saved.id, "title": "Sara", "cal": "persian", "m": 9, "d": 28, "y": "۱۳۷۱", "alarm": 7}),
    );
    assert_eq!(r["ok"], true);
    assert_eq!(a.book.get(&saved.id).unwrap().alarm, 7);
    assert_eq!(a.act("deleteEvent", &json!(saved.id))["ok"], true);
    assert_eq!(a.book.events().len(), 1);
    std::fs::remove_dir_all(dir).ok();
}

#[test]
fn sample_becomes_users_own() {
    let (mut a, dir) = app("en");
    let s = a.book.events()[0].clone();
    let r = a.act(
        "saveEvent",
        &json!({"id": s.id, "title": "Mine", "cal": "persian", "m": s.month, "d": s.day, "alarm": 1}),
    );
    assert_eq!(r["ok"], true);
    assert!(!a.book.has_samples());
    assert_ne!(a.book.events()[0].id, s.id);
    std::fs::remove_dir_all(dir).ok();
}

#[test]
fn a_failed_edit_keeps_the_sample() {
    let (mut a, dir) = app("en");
    let s = a.book.events()[0].clone();
    let r = a.act(
        "saveEvent",
        &json!({"id": s.id, "title": "Mine", "cal": "persian", "m": s.month, "d": s.day, "y": "1500", "alarm": 1}),
    );
    assert_eq!(r["ok"], false);
    assert_eq!(r["field"], "year");
    assert!(a.book.get(&s.id).is_some());
    std::fs::remove_dir_all(dir).ok();
}

#[test]
fn export_and_backup() {
    let (mut a, dir) = app("en");
    let id = a.book.events()[0].id.clone();
    assert_eq!(a.export_summary(&json!({"ids": []})), "Pick at least one event.");
    let s = a.export_summary(&json!({"ids": [id], "years": 20, "reminders": true}));
    assert!(s.starts_with("1 events, 21 dates, until "), "{s}");
    let text = a.export_text(&json!({"ids": [id], "years": 5}), "20261218T120000Z").unwrap();
    assert!(text.starts_with("BEGIN:VCALENDAR") && text.contains("VALARM"));
    let backup = a.backup_text();
    a.act("removeSamples", &Value::Null);
    assert_eq!(a.book.events().len(), 0);
    assert_eq!(a.restore(&backup)["msg"], "1 events added");
    assert_eq!(a.restore("{}")["ok"], false);
    std::fs::remove_dir_all(dir).ok();
}

#[test]
fn new_day_and_outside_changes() {
    let (mut a, dir) = app("en");
    assert!(a.set_today(day("2026-12-19")));
    assert_eq!(a.view()["sel"]["iso"], "2026-12-19");
    assert!(!a.reload_if_changed());
    // the GTK app changes the settings
    std::thread::sleep(std::time::Duration::from_millis(20));
    let st = Store::at(&dir);
    let mut p = a.prefs.clone();
    p.lang = Lang::Fa;
    st.save_prefs(&p).unwrap();
    assert!(a.reload_if_changed());
    assert_eq!(a.view()["lang"], "fa");
    // the GTK app adds an event; a change made here right after must not lose it
    std::thread::sleep(std::time::Duration::from_millis(20));
    let mut b = st.read_events().unwrap().unwrap();
    b.upsert(
        YearlyEvent {
            id: "gtk".into(),
            title: "From GTK".into(),
            title_en: None,
            calendar: CalendarKind::Persian,
            month: 1,
            day: 1,
            year: None,
            alarm: 1,
            note: String::new(),
            sample: false,
        },
        day("2026-12-19"),
    )
    .unwrap();
    st.save_events(&b).unwrap();
    a.act("removeSamples", &Value::Null);
    assert!(st.read_events().unwrap().unwrap().get("gtk").is_some());
    // a file that does not read is not moved by a reload or a search, only kept aside on save
    std::thread::sleep(std::time::Duration::from_millis(20));
    std::fs::write(dir.join("events.json"), "{not json").unwrap();
    assert!(a.reload_if_changed());
    assert!(a.book.get("gtk").is_some());
    assert!(search::search(&st, "en", day("2026-12-19"), "from").is_empty());
    assert!(dir.join("events.json").exists());
    let r = a.act("saveEvent", &json!({"id": "", "title": "Here", "cal": "persian", "m": 2, "d": 2, "alarm": 1}));
    assert_eq!(r["ok"], true);
    assert!(st.read_events().unwrap().unwrap().get("gtk").is_some());
    assert!(std::fs::read_dir(&dir).unwrap().any(|e| e.unwrap().file_name().to_string_lossy().contains("unreadable")));
    std::fs::remove_dir_all(dir).ok();
}

#[test]
fn tour_has_every_step() {
    let (a, dir) = app("fa");
    let t = a.tour();
    assert_eq!(t.as_array().unwrap().len(), strings::TOUR.len());
    assert_eq!(t[0]["count"], "۱ از ۱۳");
    std::fs::remove_dir_all(dir).ok();
}

/// 1290 to 1303: the months of the time. A month of 32 days has all its days in the grid,
/// the selected day says that a document may differ by a day, and a new event starts on a
/// day a yearly event can have.
#[test]
fn the_months_of_1290_to_1303() {
    let (mut a, dir) = app("en");
    a.act("setCal", &json!("persian"));
    a.act("select", &json!("1923-06-22"));
    let v = a.view();
    assert_eq!(
        (v["month"]["title"].as_str(), v["sel"]["long"].as_str()),
        (Some("Khordad 1302"), Some("32 Khordad 1302"))
    );
    let in_month: Vec<&Value> = v["days"].as_array().unwrap().iter().filter(|d| d["inMonth"] == true).collect();
    assert_eq!((in_month.len(), &in_month[31]["n"]), (32, &json!("32")));
    let note = v["sel"]["note"].as_str().unwrap();
    assert!(note.contains("1290 to 1303") && note.contains("may differ by a day"), "{note}");
    let e = a.editor("");
    assert_eq!((e["m"].as_u64(), e["d"].as_u64()), (Some(3), Some(31)));
    // The coup of 3 Esfand 1299 was on Monday 21 February 1921.
    a.act("select", &json!("1921-02-21"));
    let v = a.view();
    assert_eq!((v["sel"]["long"].as_str(), v["sel"]["wday"].as_str()), (Some("3 Esfand 1299"), Some("Monday")));
    // Before 1290 the note says the date is counted back; from 1304 on there is none.
    a.act("select", &json!("1906-08-05"));
    assert!(a.view()["sel"]["note"].as_str().unwrap().contains("counted back"));
    a.act("select", &json!("1925-03-21"));
    assert_eq!(a.view()["sel"]["note"], "");
    a.act("today", &Value::Null);
    assert_eq!(a.view()["sel"]["note"], "");
    std::fs::remove_dir_all(dir).ok();
}

/// A day pinned before the app stopped at 21 March 1799 is left out, and the saved file is copied
/// once before the app saves over it.
#[test]
fn pins_left_out_are_copied() {
    let (_, dir) = app("en_US.UTF-8");
    let store = Store::at(&dir);
    let copies = || {
        let all = std::fs::read_dir(&dir).unwrap().map(|e| e.unwrap().path());
        all.filter(|p| p.file_name().unwrap().to_string_lossy().starts_with("kde.unreadable.")).collect::<Vec<_>>()
    };
    let pins = |a: &App| a.view()["pins"].as_array().unwrap().iter().map(|p| p["iso"].clone()).collect::<Vec<_>>();
    // The first and the last day the app has: nothing is left out, nothing is copied.
    let ends = WindowState { pins: vec!["1799-03-21".into(), "3622-03-20".into()], ..Default::default() };
    store.save_state(&ends).unwrap();
    assert_eq!(pins(&App::open(Store::at(&dir), day("2026-12-18"), "en_US.UTF-8")), ["1799-03-21", "3622-03-20"]);
    assert!(copies().is_empty());
    let old = WindowState {
        pins: vec!["1789-07-14".into(), "2026-12-25".into(), "3622-03-21".into(), "soon".into()],
        side: 380.0,
        ..Default::default()
    };
    store.save_state(&old).unwrap();
    let saved = std::fs::read(dir.join("kde.json")).unwrap();
    for _ in 0..2 {
        assert_eq!(pins(&App::open(Store::at(&dir), day("2026-12-18"), "en_US.UTF-8")), ["2026-12-25"]);
    }
    let kept = copies();
    assert_eq!(kept.len(), 1);
    assert_eq!(std::fs::read(&kept[0]).unwrap(), saved);
    let now = store.load_state().unwrap();
    assert_eq!((now.pins, now.side), (vec!["2026-12-25".to_string()], 380.0));
    let _ = std::fs::remove_dir_all(&dir);
}
