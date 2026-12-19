//! Gahshomar for KDE Plasma. The app is a Kirigami window (qml/) over the shared model
//! (gahshomar-kde-model), which uses the Rust core for every date.
//!
//! `gahshomar-kde [YYYY-MM-DD]` opens on that day.

mod bridge;

use std::ffi::{c_char, CString};

extern "C" {
    fn gahshomar_kde_start(argc: i32, argv: *mut *mut c_char, rtl: *const c_char, qml: *const c_char) -> i32;
}

fn main() {
    let args: Vec<CString> = std::env::args().map(|a| CString::new(a).unwrap_or_default()).collect();
    let mut ptrs: Vec<*mut c_char> = args.iter().map(|a| a.as_ptr() as *mut c_char).collect();
    ptrs.push(std::ptr::null_mut());
    // The first frame is already in the right direction; later language changes flip it in bridge.rs.
    let store = gahshomar_kde_model::store::Store::from_env();
    let (prefs, _) = store.load_prefs(&bridge::locale());
    let rtl = CString::new(if prefs.lang == gahshomar_core::Lang::Fa { "1" } else { "0" }).unwrap();
    let qml = CString::new("qrc:/qt/qml/org/gahshomar/kde/qml/Main.qml").unwrap();
    // SAFETY: argv outlives the call (Qt keeps a reference to argc/argv for the app's lifetime,
    // and `args`/`ptrs` live until main returns).
    let code = unsafe { gahshomar_kde_start(args.len() as i32, ptrs.as_mut_ptr(), rtl.as_ptr(), qml.as_ptr()) };
    std::process::exit(code);
}
