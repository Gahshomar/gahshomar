//! Persian for terminals that lay text out cell by cell, left to right, without the Unicode
//! bidirectional algorithm: the Windows console and Windows Terminal. There a Persian word
//! comes out with its letters in reverse order. Each line is shaped here (letters in their
//! joined forms, so the terminal has nothing left to join) and put in display order, as a
//! terminal with bidi support shows it: a line that starts with a Persian letter reads right to
//! left; the upcoming and month lines, built of isolates, keep their columns.
//!
//! Only for output to such a terminal; output to a pipe or file stays in logical order.
//! English lines with a Persian event title in them get the same treatment.

use ar_reshaper::{config::Ligatures, ArabicReshaper, ReshaperConfig};
use unicode_bidi::BidiInfo;

/// Bidi controls the terminal would print as boxes or blanks once the line is in display order.
fn is_control(c: char) -> bool {
    matches!(c, '\u{200E}' | '\u{200F}' | '\u{202A}'..='\u{202E}' | '\u{2066}'..='\u{2069}')
}

/// One line (no newline) in display order with joined letter forms.
pub fn line(text: &str) -> String {
    if !text.chars().any(|c| matches!(c, '\u{0600}'..='\u{06FF}')) {
        return text.to_string();
    }
    // No ligatures: every letter keeps its own cell, so columns padded by character count
    // stay aligned.
    let config = ReshaperConfig { support_ligatures: false, ligatures: Ligatures::empty(), ..Default::default() };
    let shaped = ArabicReshaper::new(config).reshape(text);
    // Each line's direction from its first strong letter outside isolates (upcoming rows and
    // month rows, built of isolates, stay left to right).
    let info = BidiInfo::new(&shaped, None);
    let mut out = String::with_capacity(shaped.len());
    for para in &info.paragraphs {
        out.push_str(&info.reorder_line(para, para.range.clone()));
    }
    out.chars().filter(|&c| !is_control(c)).collect()
}

#[cfg(test)]
mod tests {
    use super::line;

    #[test]
    fn latin_and_digits_unchanged() {
        assert_eq!(line("27 Azar 1405"), "27 Azar 1405");
        assert_eq!(line("۱۴۰۵/۰۹/۲۷"), "۱۴۰۵/۰۹/۲۷");
    }

    #[test]
    fn persian_word_in_display_order_with_joined_forms() {
        // آذر: alef with madda (isolated), dhal (isolated: alef doesn't join left), reh (isolated).
        // Displayed left to right: reh, dhal, alef.
        assert_eq!(line("آذر"), "\u{FEAD}\u{FEAB}\u{FE81}");
        // جمعه: jeem initial, meem medial, ain medial, heh final; shown last letter first.
        assert_eq!(line("جمعه"), "\u{FEEA}\u{FECC}\u{FEE4}\u{FE9F}");
    }

    #[test]
    fn date_reads_right_to_left_and_keeps_numbers() {
        // "۲۷ آذر": the number stays to the right of the month name when shown.
        let shown = line("۲۷ آذر");
        assert_eq!(shown, "\u{FEAD}\u{FEAB}\u{FE81} ۲۷");
    }

    #[test]
    fn english_line_with_a_persian_title() {
        // Left to right as a whole; only the Persian title is reversed in place.
        assert_eq!(line("Tomorrow  28 Azar  آذر"), "Tomorrow  28 Azar  \u{FEAD}\u{FEAB}\u{FE81}");
        // Styles of an English line stay around their words.
        assert_eq!(line("\x1b[1mTomorrow\x1b[0m  آذر"), "\x1b[1mTomorrow\x1b[0m  \u{FEAD}\u{FEAB}\u{FE81}");
    }

    #[test]
    fn isolates_keep_columns_and_are_dropped() {
        // Upcoming row: padded columns, each field in a right-to-left isolate.
        let row = "\u{2067}آذر\u{2069}  \u{2067}۲ روز\u{2069}";
        let shown = line(row);
        assert!(!shown.chars().any(|c| matches!(c, '\u{2066}'..='\u{2069}')));
        // Each field reversed in place; the fields keep their order and the gap.
        assert_eq!(shown, "\u{FEAD}\u{FEAB}\u{FE81}  \u{FEAF}\u{FEED}\u{FEAD} ۲");
        assert_eq!(shown.chars().count(), row.chars().count() - 4);
    }
}
