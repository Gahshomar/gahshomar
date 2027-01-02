//! The date after a change of the computer's time zone. A test program of its own: the time zone
//! belongs to the whole process.

use gahshomar_linux::clock;

/// jiff keeps the time zone for five minutes, and the apps stayed on the old zone's day that long (issue #379).
#[test]
fn a_changed_time_zone_counts_at_once() {
    std::env::remove_var("GAHSHOMAR_TODAY");
    // 25 hours apart: it is never the same day in both.
    std::env::set_var("TZ", "Pacific/Pago_Pago");
    let (west, left) = (clock::today(), clock::seconds_to_midnight());
    std::env::set_var("TZ", "Pacific/Kiritimati");
    let (east, left_east) = (clock::today(), clock::seconds_to_midnight());
    assert!(east > west, "still {} after a journey over the date line", west.to_iso());
    // An hour less to midnight there, or 23 more.
    assert_ne!(left / 60, left_east / 60, "midnight is still the old zone's");
}
