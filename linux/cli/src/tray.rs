//! `gahshomar tray`: a StatusNotifierItem (the tray of KDE, Waybar, Xfce,
//! LXQt, Cinnamon, Budgie, GNOME with the AppIndicator extension...).
//!
//! The icon is today's Persian day number on a calendar page, drawn with the
//! desktop's own font (found through fontconfig); the label and the tooltip
//! title are the Persian date; the tooltip and the menu add the Gregorian date
//! and what is coming up. Clicking opens the app. Redrawn at midnight, on
//! resume and on a time-zone change, and when the app's settings or events change.

use ab_glyph::{Font, FontVec, PxScale, ScaleFont, VariableFont};
use gahshomar_core::{Day, EventBook, Lang};
use gahshomar_linux::i18n::strings;
use gahshomar_linux::panel::coming_lines;
use gahshomar_linux::view::{today_view, Ctx};
use gahshomar_linux::{clock, Prefs, Store};
use ksni::blocking::TrayMethods;
use std::time::{Duration, SystemTime};

/// Icon sizes offered; the tray picks the closest.
const SIZES: [u32; 6] = [16, 22, 24, 32, 48, 64];
/// Items of "Coming up" in the menu.
const COMING_SHOWN: usize = 4;
/// How far "Coming up" looks ahead, in days.
const COMING_DAYS: u32 = gahshomar_core::events::COMING_UP_DAYS;

struct Tray {
    store: Store,
    today: Day,
    prefs: Prefs,
    book: EventBook,
    icons: Vec<ksni::Icon>,
    /// Font files already looked up, by language.
    fonts: Vec<(Lang, Option<FontVec>)>,
}

impl Tray {
    fn new() -> Self {
        let mut t = Tray {
            store: Store::new(),
            today: clock::today(),
            prefs: Prefs::default(),
            book: EventBook::new(),
            icons: vec![],
            fonts: vec![],
        };
        t.reload();
        t
    }

    fn ctx(&self) -> Ctx {
        Ctx::new(&self.prefs)
    }

    /// Reads today, the settings and the events again, and redraws the icon.
    fn reload(&mut self) {
        self.today = clock::today();
        self.prefs = self.store.load_prefs().0;
        self.book = self.store.load_book(self.today, false);
        let ctx = self.ctx();
        let label = ctx.num(self.today.persian().day as i64);
        let lang = ctx.lang;
        let icons = match self.font(lang) {
            Some(font) => SIZES.iter().map(|&s| calendar_icon(font, &label, s)).collect(),
            None => vec![],
        };
        self.icons = icons;
    }

    fn font(&mut self, lang: Lang) -> Option<&FontVec> {
        if !self.fonts.iter().any(|(l, _)| *l == lang) {
            self.fonts.push((lang, system_font(lang)));
        }
        self.fonts.iter().find(|(l, _)| *l == lang).and_then(|(_, f)| f.as_ref())
    }
}

impl ksni::Tray for Tray {
    fn id(&self) -> String {
        "org.gahshomar.Gahshomar".into()
    }

    fn category(&self) -> ksni::Category {
        ksni::Category::ApplicationStatus
    }

    /// The Persian date only (panels that show a text label show this).
    fn title(&self) -> String {
        today_view(&self.ctx(), self.today).text
    }

    fn icon_name(&self) -> String {
        // Only when no font could be found to draw the day.
        if self.icons.is_empty() {
            "x-office-calendar".into()
        } else {
            String::new()
        }
    }

    fn icon_pixmap(&self) -> Vec<ksni::Icon> {
        self.icons.clone()
    }

    fn text_direction(&self) -> ksni::TextDirection {
        if self.prefs.rtl() {
            ksni::TextDirection::RightToLeft
        } else {
            ksni::TextDirection::LeftToRight
        }
    }

    fn tool_tip(&self) -> ksni::ToolTip {
        let ctx = self.ctx();
        let t = today_view(&ctx, self.today);
        let mut lines = vec![t.other.clone()];
        let coming = coming_lines(&ctx, &self.book, self.today, COMING_DAYS);
        if !coming.is_empty() {
            lines.push(String::new());
            lines.push(strings(ctx.lang).coming.to_string());
            lines.extend(coming.into_iter().take(COMING_SHOWN).map(|(_, l)| l));
        }
        ksni::ToolTip {
            title: t.long,
            description: gahshomar_linux::panel::escape_markup(&lines.join("\n")),
            ..Default::default()
        }
    }

    fn activate(&mut self, _x: i32, _y: i32) {
        open_or_log(None);
    }

    fn menu(&self) -> Vec<ksni::MenuItem<Self>> {
        use ksni::menu::StandardItem;
        let ctx = self.ctx();
        let s = strings(ctx.lang);
        let t = today_view(&ctx, self.today);
        let label = |text: String| -> ksni::MenuItem<Self> {
            StandardItem { label: text, enabled: false, ..Default::default() }.into()
        };
        let mut items = vec![label(t.long), label(t.other), ksni::MenuItem::Separator];
        let coming = coming_lines(&ctx, &self.book, self.today, COMING_DAYS);
        if !coming.is_empty() {
            items.push(label(s.coming.to_string()));
            for (it, _) in coming.into_iter().take(COMING_SHOWN) {
                let iso = it.iso.clone();
                items.push(
                    StandardItem {
                        label: format!("{} {} {}", it.title, s.sep(), it.in_text),
                        activate: Box::new(move |_: &mut Self| open_or_log(Some(&iso))),
                        ..Default::default()
                    }
                    .into(),
                );
            }
            items.push(ksni::MenuItem::Separator);
        }
        items.push(
            StandardItem {
                label: s.open_app.to_string(),
                activate: Box::new(|_: &mut Self| open_or_log(None)),
                ..Default::default()
            }
            .into(),
        );
        items.push(
            StandardItem {
                label: s.quit.to_string(),
                activate: Box::new(|_: &mut Self| std::process::exit(0)),
                ..Default::default()
            }
            .into(),
        );
        items
    }

    /// No tray host yet (a desktop still starting, or none): keep waiting for one.
    fn watcher_offline(&self, _reason: ksni::OfflineReason) -> bool {
        true
    }
}

/// Opens the app through `gahshomar open`, on a day if given. The error is the
/// caller's to report: the GNOME extension starts the app itself after one.
pub fn open(iso: Option<&str>) -> std::io::Result<()> {
    // After an update this program's own file can be gone: then the one on PATH.
    let me = std::env::current_exe().ok().filter(|p| p.exists()).unwrap_or_else(|| "gahshomar".into());
    let mut c = std::process::Command::new(me);
    c.arg("open");
    if let Some(d) = iso {
        c.arg(d);
    }
    // It hands over to the app and exits; reap it so no zombie stays.
    let mut child = c.spawn()?;
    std::thread::spawn(move || child.wait());
    Ok(())
}

/// [`open`] where nobody waits for an answer (the tray, a search result).
pub fn open_or_log(iso: Option<&str>) {
    if let Err(e) = open(iso) {
        eprintln!("gahshomar: cannot open the app: {e}");
    }
}

/// Runs the tray until it is quit.
pub fn run() -> i32 {
    // In a Flatpak the tray cannot own its usual bus name; hosts find it without one.
    let sandboxed = std::path::Path::new("/.flatpak-info").exists();
    let handle = match Tray::new().assume_sni_available(true).disable_dbus_name(sandboxed).spawn() {
        Ok(h) => h,
        Err(e) => {
            eprintln!("gahshomar: cannot show the tray icon: {e}");
            return 1;
        }
    };
    // Every 30 s, cheaply: has the date changed (midnight, resume, time zone)
    // or the app's settings or events? Then everything is read again.
    let store = Store::new();
    let mut seen = (clock::today(), stamps(&store));
    loop {
        std::thread::sleep(Duration::from_secs(30));
        let now = (clock::today(), stamps(&store));
        if now != seen {
            seen = now;
            if handle.update(|t: &mut Tray| t.reload()).is_none() {
                return 0;
            }
        }
        if handle.is_closed() {
            return 0;
        }
    }
}

/// When the settings and events files last changed.
fn stamps(store: &Store) -> Vec<Option<SystemTime>> {
    store
        .dirs()
        .into_iter()
        .flat_map(|d| [d.join("prefs.json"), d.join("events.json")])
        .map(|p| std::fs::metadata(p).and_then(|m| m.modified()).ok())
        .collect()
}

/// The desktop's bold sans-serif font, with Persian digits for Persian: the first of
/// fontconfig's candidates that has them (a font set by hand may not).
pub fn system_font(lang: Lang) -> Option<FontVec> {
    let (pattern, digit) = match lang {
        Lang::Fa => ("sans-serif:weight=bold:lang=fa", '۳'),
        _ => ("sans-serif:weight=bold", '3'),
    };
    let out = std::process::Command::new("fc-match").args(["-s", "-f", "%{index} %{file}\n", pattern]).output().ok()?;
    String::from_utf8(out.stdout).ok()?.lines().find_map(|line| {
        let (index, file) = line.split_once(' ')?;
        let font = open_font(std::fs::read(file).ok()?, index.parse().unwrap_or(0))?;
        (font.glyph_id(digit).0 != 0).then_some(font)
    })
}

/// The bold font at fontconfig's `index`: the face, and for a variable font (such as
/// GNOME's Adwaita Sans) the number of a named style in the upper 16 bits.
fn open_font(bytes: Vec<u8>, index: u32) -> Option<FontVec> {
    let mut font = FontVec::try_from_vec_and_index(bytes, index & 0xFFFF).ok()?;
    font.set_variation(b"wght", 700.0); // no effect on a font with fixed weights
    Some(font)
}

/// A calendar page with `text` (the day number) on it, `size` pixels square,
/// as ARGB32 in network byte order. Neutral greys, like the desktop's own
/// calendar icons: a white page with a dark band at the top, readable on light
/// and dark panels alike.
pub fn calendar_icon(font: &FontVec, text: &str, size: u32) -> ksni::Icon {
    let s = size as f32;
    let mut px = vec![[0f32; 4]; (size * size) as usize]; // premultiplied RGBA
    let inset = (s / 16.0).max(1.0) * 0.5;
    let (x0, y0, x1, y1) = (inset, inset + s * 0.04, s - inset, s - inset);
    let radius = s * 0.18;
    let border = (s / 22.0).max(1.0);
    let band = y0 + (y1 - y0) * 0.27;
    const PAGE: [f32; 3] = [0.98, 0.98, 0.98];
    const EDGE: [f32; 3] = [0.37, 0.36, 0.39]; // #5e5c64
    const INK: [f32; 3] = [0.14, 0.12, 0.19]; // #241f31
    for y in 0..size {
        for x in 0..size {
            let (cx, cy) = (x as f32 + 0.5, y as f32 + 0.5);
            let d = rounded_rect_distance(cx, cy, x0, y0, x1, y1, radius);
            let outer = (0.5 - d).clamp(0.0, 1.0);
            if outer <= 0.0 {
                continue;
            }
            let inner = (0.5 - (d + border)).clamp(0.0, 1.0);
            // Inside the border: the band at the top, the page below it.
            let fill = if cy < band { EDGE } else { PAGE };
            let c = mix(EDGE, fill, inner);
            px[(y * size + x) as usize] = [c[0] * outer, c[1] * outer, c[2] * outer, outer];
        }
    }
    // The day number, as large as fits under the band.
    let area_h = (y1 - band) - border * 2.0;
    let area_w = (x1 - x0) - border * 2.0 - s * 0.04;
    let mut scale = PxScale::from(area_h * 1.25);
    let measure = |scale: PxScale| {
        let f = font.as_scaled(scale);
        let w: f32 = text.chars().map(|c| f.h_advance(f.glyph_id(c))).sum();
        (w, f.ascent())
    };
    // Digits are about as tall as capital letters: fit their height, then the width.
    let digit_h = |scale: PxScale| {
        let f = font.as_scaled(scale);
        let g = f.scaled_glyph('8');
        font.outline_glyph(g).map(|o| o.px_bounds().height()).unwrap_or(scale.y * 0.7)
    };
    let h = digit_h(scale);
    scale = PxScale::from(scale.y * (area_h * 0.78) / h);
    let (w, _) = measure(scale);
    if w > area_w {
        scale = PxScale::from(scale.y * area_w / w);
    }
    let f = font.as_scaled(scale);
    let (w, _) = measure(scale);
    let h = digit_h(scale);
    let mut pen = x0 + (x1 - x0 - w) / 2.0;
    let baseline = band + (y1 - band + h) / 2.0 - border * 0.5;
    for c in text.chars() {
        let mut g = f.scaled_glyph(c);
        g.position = ab_glyph::point(pen, baseline);
        pen += f.h_advance(g.id);
        if let Some(o) = font.outline_glyph(g) {
            let b = o.px_bounds();
            o.draw(|gx, gy, cov| {
                let (x, y) = (b.min.x as i32 + gx as i32, b.min.y as i32 + gy as i32);
                if x < 0 || y < 0 || x >= size as i32 || y >= size as i32 {
                    return;
                }
                let p = &mut px[(y as u32 * size + x as u32) as usize];
                let a = cov.clamp(0.0, 1.0) * p[3];
                for i in 0..3 {
                    p[i] = p[i] * (1.0 - a) + INK[i] * a;
                }
            });
        }
    }
    let mut data = Vec::with_capacity(px.len() * 4);
    for p in px {
        let a = p[3];
        let un = |c: f32| if a > 0.0 { (c / a * 255.0).round().clamp(0.0, 255.0) as u8 } else { 0 };
        data.extend_from_slice(&[(a * 255.0).round() as u8, un(p[0]), un(p[1]), un(p[2])]);
    }
    ksni::Icon { width: size as i32, height: size as i32, data }
}

fn mix(a: [f32; 3], b: [f32; 3], t: f32) -> [f32; 3] {
    [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t]
}

/// Signed distance from a point to a rounded rectangle (negative inside).
fn rounded_rect_distance(x: f32, y: f32, x0: f32, y0: f32, x1: f32, y1: f32, r: f32) -> f32 {
    let (cx, cy) = ((x0 + x1) / 2.0, (y0 + y1) / 2.0);
    let (hx, hy) = ((x1 - x0) / 2.0 - r, (y1 - y0) / 2.0 - r);
    let (dx, dy) = ((x - cx).abs() - hx, (y - cy).abs() - hy);
    let ox = dx.max(0.0);
    let oy = dy.max(0.0);
    (ox * ox + oy * oy).sqrt() + dx.max(dy).min(0.0) - r
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Fontconfig numbers a variable font's named styles in the upper half of the index:
    /// Adwaita Sans Bold is 7 << 16. The day number was missing with such a font.
    #[test]
    fn opens_a_named_style() {
        let out = std::process::Command::new("fc-match").args(["-f", "%{file}", "sans-serif"]).output();
        let Some(bytes) = out.ok().and_then(|o| std::fs::read(String::from_utf8(o.stdout).ok()?).ok()) else {
            return; // no fonts on this machine
        };
        assert!(open_font(bytes, 7 << 16).is_some());
    }
}
