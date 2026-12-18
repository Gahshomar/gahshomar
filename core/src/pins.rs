//! Date maths through the pinned-dates table: the days between each pinned date
//! and the one above it, and from the first to the last. The order is the
//! user's own (pins are appended and reordered by hand), never sorted.

use serde::{Deserialize, Serialize};

use crate::day::Day;

/// One row of the pinned-dates table.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub struct PinRow {
    pub date: Day,
    /// Days from the row above to this one: negative when this date is earlier.
    /// Absent on the first row.
    #[cfg_attr(feature = "wasm", tsify(optional))]
    pub from_previous: Option<i32>,
}

/// The rows of the table, in the order given.
pub fn pin_rows(pins: &[Day]) -> Vec<PinRow> {
    pins.iter()
        .enumerate()
        .map(|(i, &date)| PinRow { date, from_previous: i.checked_sub(1).map(|p| pins[p].days_until(date)) })
        .collect()
}

/// Days from the first pinned date to the last, without sign. `None` with fewer than two pins.
pub fn pin_span(pins: &[Day]) -> Option<u32> {
    match pins {
        [first, .., last] => Some(first.days_until(*last).unsigned_abs()),
        _ => None,
    }
}

/// Pins `day`, or unpins it when it is already pinned. New pins go to the end.
pub fn toggle_pin(pins: &mut Vec<Day>, day: Day) {
    if let Some(i) = pins.iter().position(|&p| p == day) {
        pins.remove(i);
    } else {
        pins.push(day);
    }
}

/// Moves the pin at `from` to position `to` (drag and drop, or Alt+Up/Down).
pub fn move_pin(pins: &mut Vec<Day>, from: usize, to: usize) {
    if from < pins.len() {
        let p = pins.remove(from);
        pins.insert(to.min(pins.len()), p);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn d(s: &str) -> Day {
        Day::parse_iso(s).unwrap()
    }

    #[test]
    fn rows_follow_user_order() {
        let pins = [d("2026-12-18"), d("2027-03-21"), d("2026-01-01")];
        let r = pin_rows(&pins);
        assert_eq!(r[0].from_previous, None);
        assert_eq!(r[1].from_previous, Some(93));
        assert_eq!(r[2].from_previous, Some(-444));
        assert_eq!(pin_span(&pins), Some(351));
        assert_eq!(pin_span(&pins[..1]), None);
    }

    #[test]
    fn toggle_and_move() {
        let mut p = vec![];
        toggle_pin(&mut p, d("2026-01-01"));
        toggle_pin(&mut p, d("2026-01-02"));
        toggle_pin(&mut p, d("2026-01-03"));
        toggle_pin(&mut p, d("2026-01-02"));
        assert_eq!(p, [d("2026-01-01"), d("2026-01-03")]);
        move_pin(&mut p, 1, 0);
        assert_eq!(p, [d("2026-01-03"), d("2026-01-01")]);
        move_pin(&mut p, 0, 9);
        assert_eq!(p, [d("2026-01-01"), d("2026-01-03")]);
    }
}
