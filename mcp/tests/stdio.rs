//! The real server binary, spoken to over standard input and output by an MCP
//! client, the way Claude Desktop or an editor launches it.

use rmcp::model::{CallToolRequestParams, CallToolResult};
use rmcp::transport::TokioChildProcess;
use rmcp::ServiceExt;
use serde_json::{json, Value};

type Client = rmcp::service::RunningService<rmcp::RoleClient, ()>;

async fn start(events: Option<&std::path::Path>) -> Client {
    let mut cmd = tokio::process::Command::new(env!("CARGO_BIN_EXE_gahshomar-mcp"));
    cmd.env("GAHSHOMAR_TODAY", "2026-12-19").env("LANG", "fa_IR.UTF-8").env("XDG_DATA_HOME", "/nonexistent");
    if let Some(p) = events {
        cmd.arg("--events").arg(p);
    }
    ().serve(TokioChildProcess::new(cmd).unwrap()).await.unwrap()
}

async fn call(client: &Client, name: &'static str, args: Value) -> CallToolResult {
    let Value::Object(args) = args else { panic!("arguments are an object") };
    client.call_tool(CallToolRequestParams::new(name).with_arguments(args)).await.unwrap()
}

/// The structured result, after checking the text content says the same.
fn structured(r: &CallToolResult) -> Value {
    assert_ne!(r.is_error, Some(true), "{r:?}");
    let s = r.structured_content.clone().expect("structured content");
    let text = r.content.first().and_then(|c| c.as_text()).map(|t| t.text.clone()).expect("text content");
    assert_eq!(serde_json::from_str::<Value>(&text).unwrap(), s);
    s
}

#[tokio::test]
async fn serves_every_tool_over_stdio() {
    let client = start(None).await;

    let info = client.peer_info().expect("server info");
    assert_eq!(info.server_info.as_ref().map(|s| s.name.as_str()), Some("gahshomar"));
    assert!(info.instructions.as_deref().unwrap_or_default().contains("Persian"));

    let mut names: Vec<String> =
        client.list_all_tools().await.unwrap().into_iter().map(|t| t.name.to_string()).collect();
    names.sort();
    assert_eq!(
        names,
        [
            "add_days",
            "convert_date",
            "days_between",
            "export_ics",
            "next_occurrence",
            "occasions",
            "today_date",
            "upcoming"
        ]
    );
    for t in client.list_all_tools().await.unwrap() {
        assert!(t.output_schema.is_some(), "{} has an output schema", t.name);
        // the server only reads: it writes no files
        assert_eq!(t.annotations.as_ref().and_then(|a| a.read_only_hint), Some(true), "{} is read-only", t.name);
        assert!(t.description.as_deref().is_some_and(|d| d.len() > 40), "{} is described", t.name);
    }

    let today = structured(&call(&client, "today_date", json!({})).await);
    assert_eq!(today["persian"]["text_fa"], "۲۸ آذر ۱۴۰۵");

    let c = structured(&call(&client, "convert_date", json!({"date": "۱۴۰۵/۰۱/۰۱"})).await);
    assert_eq!(c["input_calendar"], "persian");
    assert_eq!(c["iso"], "2026-03-21");
    assert_eq!(c["weekday"], "Saturday");

    let d = structured(&call(&client, "days_between", json!({"from": "2026-12-19", "to": "1406-01-01"})).await);
    assert_eq!(d["days"], 92);

    let a = structured(&call(&client, "add_days", json!({"days": 100})).await);
    assert_eq!(a["persian"]["text"], "9 Farvardin 1406");

    let n = structured(
        &call(&client, "next_occurrence", json!({"month": 9, "day": 30, "start_year": 1400, "count": 2})).await,
    );
    assert_eq!(n["returns"][0]["date"]["iso"], "2026-12-21");
    assert_eq!(n["returns"][0]["years_since_start"], 5);
    assert_eq!(n["returns"][1]["days_from_today"], 367);

    let o = structured(&call(&client, "occasions", json!({"persian_year": 1405})).await);
    assert_eq!(o["occasions"].as_array().unwrap().len(), 13);
    // the last of the year: Chaharshanbe Suri, in Esfand 1405
    assert_eq!(o["occasions"][12]["key"], "chaharshanbe-suri");
    assert_eq!(o["occasions"][12]["date"]["iso"], "2027-03-16");
    assert_eq!(o["occasions"][12]["persian_year"], 1405);

    // a day outside the core's range is a tool error that names the range
    let out = call(&client, "convert_date", json!({"date": "1799-03-20", "calendar": "gregorian"})).await;
    assert_eq!(out.is_error, Some(true));
    assert!(out.content[0].as_text().unwrap().text.contains("1799-03-21 to 3622-03-20"));
    let far = call(&client, "add_days", json!({"days": 2147483647})).await;
    assert_eq!(far.is_error, Some(true));

    let u = structured(&call(&client, "upcoming", json!({"days": 3})).await);
    assert_eq!(u["saved_events_available"], false);
    assert_eq!(u["items"][0]["id"], "yalda");

    // the system language (LANG=fa) picks Persian titles
    let e = structured(
        &call(
            &client,
            "export_ics",
            json!({"events": [{"title": "تولد", "month": 9, "day": 28, "start_year": 1370}], "years": 2}),
        )
        .await,
    );
    assert_eq!(e["dates"], 3); // today, and the next two years up to and including their last day
    let ics = e["ics"].as_str().unwrap();
    assert!(ics.contains("SUMMARY:تولد (۳۵ سال)"));
    assert!(ics.contains("DTSTART;VALUE=DATE:20261219"));

    // bad input is a tool error the model can read, not a protocol error
    let bad = call(&client, "convert_date", json!({"date": "1404-12-30"})).await;
    assert_eq!(bad.is_error, Some(true));
    let msg = bad.content[0].as_text().unwrap().text.clone();
    assert!(msg.contains("does not exist"), "{msg}");

    // a missing argument is rejected
    let missing = call(&client, "add_days", json!({})).await;
    assert_eq!(missing.is_error, Some(true));
    assert!(missing.content[0].as_text().unwrap().text.contains("days"));

    client.cancel().await.unwrap();
}

#[tokio::test]
async fn reads_the_users_events_file() {
    let dir = std::env::temp_dir().join(format!("gahshomar-mcp-stdio-{}", std::process::id()));
    std::fs::create_dir_all(&dir).unwrap();
    let file = dir.join("events.json");
    std::fs::write(&file, r#"[{"id":"x","title":"Maman","m":10,"d":1,"y":1340,"alarm":0,"note":""}]"#).unwrap();
    let client = start(Some(&file)).await;

    let u = structured(&call(&client, "upcoming", json!({"days": 14, "occasions": false})).await);
    assert_eq!(u["saved_events_available"], true);
    assert_eq!(u["items"][0]["title"], "Maman");
    assert_eq!(u["items"][0]["date"]["iso"], "2026-12-22");
    assert_eq!(u["items"][0]["years_since_start"], 65);

    let e = structured(
        &call(&client, "export_ics", json!({"include_saved_events": true, "years": 5, "language": "en"})).await,
    );
    assert_eq!(e["events"], 1);
    assert!(e["ics"].as_str().unwrap().contains("SUMMARY:Maman (65 years)"));

    client.cancel().await.unwrap();
    std::fs::remove_dir_all(&dir).unwrap();
}
