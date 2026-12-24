//! Gahshomar for KDE Plasma. The app is a Kirigami window (qml/) over the shared model
//! (gahshomar-kde-model), which uses the Rust core for every date.
//!
//! `gahshomar-kde [YYYY-MM-DD]` opens on that day; `gahshomar-kde --new[=YYYY-MM-DD]` opens the
//! editor for a new yearly event, `--settings` the settings; `--krunner` is Plasma search's runner
//! (runner.cpp), started by D-Bus. A running window takes the argument instead (start.cpp).

mod bridge;

use std::ffi::{c_char, CString};

extern "C" {
    fn gahshomar_kde_start(argc: i32, argv: *mut *mut c_char, rtl: *const c_char, qml: *const c_char) -> i32;
    fn gahshomar_kde_runner(argc: i32, argv: *mut *mut c_char) -> i32;
}

/// KRunner's search (runner.cpp): the results for `query` as JSON. Free with `gahshomar_kde_free`.
///
/// # Safety
/// `query` must be a NUL-terminated string that stays valid during the call.
#[no_mangle]
pub unsafe extern "C" fn gahshomar_kde_search(query: *const c_char) -> *mut c_char {
    // SAFETY: runner.cpp passes a NUL-terminated UTF-8 string that outlives the call.
    let q = unsafe { std::ffi::CStr::from_ptr(query) }.to_string_lossy();
    let store = gahshomar_kde_model::store::Store::from_env();
    let hits = gahshomar_kde_model::search::search(&store, &bridge::locale(), bridge::today(), &q);
    CString::new(serde_json::to_string(&hits).unwrap_or_default()).unwrap_or_default().into_raw()
}

/// Frees a string from `gahshomar_kde_search`.
///
/// # Safety
/// `s` must come from `gahshomar_kde_search` and be freed only once.
#[no_mangle]
pub unsafe extern "C" fn gahshomar_kde_free(s: *mut c_char) {
    if !s.is_null() {
        // SAFETY: `s` came from CString::into_raw in gahshomar_kde_search and is freed once.
        drop(unsafe { CString::from_raw(s) });
    }
}

fn main() {
    let args: Vec<CString> = std::env::args().map(|a| CString::new(a).unwrap_or_default()).collect();
    let mut ptrs: Vec<*mut c_char> = args.iter().map(|a| a.as_ptr() as *mut c_char).collect();
    ptrs.push(std::ptr::null_mut());
    if std::env::args().nth(1).as_deref() == Some("--krunner") {
        // SAFETY: as below.
        std::process::exit(unsafe { gahshomar_kde_runner(args.len() as i32, ptrs.as_mut_ptr()) });
    }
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
