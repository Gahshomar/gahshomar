//! GNOME's Activities search (`org.gnome.Shell.SearchProvider2`), answered by the D-Bus
//! service: the shell starts it when something is typed. The file that tells GNOME about it
//! is `linux/data/org.gahshomar.Gahshomar.search-provider.ini`; people can turn it off in
//! GNOME's Settings, Search. Each result's icon is its day's Persian number on a calendar page.

use std::collections::HashMap;
use std::sync::{Arc, Mutex};

use ab_glyph::FontVec;
use gahshomar_core::{Day, Lang};
use gahshomar_linux::search;
use zbus::interface;
use zbus::zvariant::{OwnedValue, Structure, Value};

use crate::service::State;
use crate::tray::{calendar_icon, open_or_log, system_font};

pub const OBJECT_PATH: &str = "/org/gahshomar/Gahshomar/SearchProvider";
/// The shell draws results' icons at 24 px, at twice that on dense screens.
const ICON_SIZE: u32 = 48;

pub struct SearchProvider {
    state: Arc<Mutex<State>>,
    font: Option<(Lang, Option<FontVec>)>,
}

impl SearchProvider {
    pub fn new(state: Arc<Mutex<State>>) -> Self {
        SearchProvider { state, font: None }
    }

    fn find(&self, terms: &[String]) -> Vec<String> {
        let s = self.state.lock().unwrap();
        search::find(&s.ctx(""), &s.book, s.today, &terms.join(" "))
    }

    /// The `icon-data` of a result: a GdkPixbuf's fields and its RGBA pixels.
    fn icon(&mut self, lang: Lang, label: &str) -> Option<OwnedValue> {
        if self.font.as_ref().is_none_or(|(l, _)| *l != lang) {
            self.font = Some((lang, system_font(lang)));
        }
        let font = self.font.as_ref()?.1.as_ref()?;
        let argb = calendar_icon(font, label, ICON_SIZE);
        let rgba: Vec<u8> = argb.data.as_chunks::<4>().0.iter().flat_map(|&[a, r, g, b]| [r, g, b, a]).collect();
        let icon = Structure::from((argb.width, argb.height, argb.width * 4, true, 8i32, 4i32, rgba));
        Value::from(icon).try_to_owned().ok()
    }
}

#[interface(name = "org.gnome.Shell.SearchProvider2")]
impl SearchProvider {
    async fn get_initial_result_set(&self, terms: Vec<String>) -> Vec<String> {
        self.find(&terms)
    }

    async fn get_subsearch_result_set(&self, _previous: Vec<String>, terms: Vec<String>) -> Vec<String> {
        self.find(&terms)
    }

    async fn get_result_metas(&mut self, ids: Vec<String>) -> Vec<HashMap<String, OwnedValue>> {
        let (lang, hits) = {
            let s = self.state.lock().unwrap();
            let ctx = s.ctx("");
            let hits: Vec<_> = ids
                .into_iter()
                .filter_map(|id| search::hit(&ctx, &s.book, s.today, &id).map(|h| (id, h)))
                .map(|(id, h)| (id, ctx.num(h.day.persian().day as i64), h))
                .collect();
            (ctx.lang, hits)
        };
        let text = |s: String| Value::from(s).try_to_owned().ok();
        hits.into_iter()
            .map(|(id, label, h)| {
                [
                    ("id", text(id)),
                    ("name", text(h.title)),
                    ("description", text(h.sub)),
                    ("icon-data", self.icon(lang, &label)),
                ]
                .into_iter()
                .filter_map(|(k, v)| Some((k.to_string(), v?)))
                .collect()
            })
            .collect()
    }

    async fn activate_result(&self, id: &str, _terms: Vec<String>, _timestamp: u32) {
        let day: Option<Day> = {
            let s = self.state.lock().unwrap();
            search::hit(&s.ctx(""), &s.book, s.today, id).map(|h| h.day)
        };
        open_or_log(day.map(|d| d.to_iso()).as_deref());
    }

    /// The app's own row in the results: the app has no search page, so it opens on today.
    async fn launch_search(&self, _terms: Vec<String>, _timestamp: u32) {
        open_or_log(None);
    }
}
