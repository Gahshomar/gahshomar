//! Persian for terminals that lay text out cell by cell, left to right, without the Unicode
//! bidirectional algorithm: the Windows console and Windows Terminal. There a Persian word
//! comes out with its letters in reverse order. Each line is put in display order here, as a
//! terminal with bidi support shows it: a line that starts with a Persian letter reads right to
//! left; the upcoming and month lines, built of isolates, keep their columns.
//!
//! The letters stay the ordinary ones (U+0600 to U+06FF). Windows joins neighbouring letters in
//! that order too, with the terminal's own font. Ready-made joined forms (U+FE70 to U+FEFF) are
//! missing in Windows Terminal's font; it takes them from a wider one, and letters collide.
//! Lam and alef get a joining line between them (لـا): the terminal pulls their single joined
//! shape (لا) apart over its two cells. The half-space (ZWNJ) becomes a space: the old console
//! drops the letter next to it, and a program can't tell for sure which of the two it runs in.
//!
//! Only for output to such a terminal; output to a pipe or file stays in logical order.
//! English lines with a Persian event title in them get the same treatment.

use unicode_bidi::BidiInfo;

/// Bidi controls the terminal would print as boxes or blanks once the line is in display order.
fn is_control(c: char) -> bool {
    matches!(c, '\u{200E}' | '\u{200F}' | '\u{202A}'..='\u{202E}' | '\u{2066}'..='\u{2069}')
}

/// Marks drawn on the letter before them (Arabic vowel signs and shadda, Latin accents).
fn is_mark(c: char) -> bool {
    matches!(c, '\u{0300}'..='\u{036F}' | '\u{0610}'..='\u{061A}' | '\u{064B}'..='\u{065F}' | '\u{0670}')
}

/// How many cells of the terminal the text takes: marks, joiners and bidi controls take none.
pub fn cells(text: &str) -> usize {
    text.chars().filter(|&c| !is_control(c) && !is_mark(c) && !matches!(c, '\u{200B}'..='\u{200D}')).count()
}

const TATWEEL: char = '\u{0640}';
const ZWNJ: char = '\u{200C}';

/// The text with what these terminals draw wrong written another way: a joining line between
/// each lam and the alef after it, a space for the half-space.
fn plainer(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut lam = false;
    for c in text.chars() {
        if lam && matches!(c, 'ا' | 'آ' | 'أ' | 'إ') {
            out.push(TATWEEL);
        }
        lam = c == 'ل' || (lam && is_mark(c));
        out.push(if c == ZWNJ { ' ' } else { c });
    }
    out
}

/// How many cells the text takes once [`line`] has put it in display order.
pub fn cells_shown(text: &str) -> usize {
    cells(&plainer(text))
}

/// A bracket or quotation mark as it looks in text that runs right to left.
fn mirrored(c: char) -> char {
    match c {
        '(' => ')',
        ')' => '(',
        '[' => ']',
        ']' => '[',
        '{' => '}',
        '}' => '{',
        '<' => '>',
        '>' => '<',
        '«' => '»',
        '»' => '«',
        '‹' => '›',
        '›' => '‹',
        _ => c,
    }
}

/// One line (no newline) in display order.
pub fn line(text: &str) -> String {
    if !text.chars().any(|c| matches!(c, '\u{0600}'..='\u{06FF}')) {
        return text.to_string();
    }
    let text = &plainer(text);
    // Each line's direction from its first strong letter outside isolates (upcoming rows and
    // month rows, built of isolates, stay left to right).
    let info = BidiInfo::new(text, None);
    let mut out = String::with_capacity(text.len());
    for para in &info.paragraphs {
        let (levels, runs) = info.visual_runs(para, para.range.clone());
        for run in runs {
            if levels[run.start].is_ltr() {
                out.push_str(&text[run]);
                continue;
            }
            // Last letter first, each with its marks still after it.
            let mut marks = Vec::new();
            for c in text[run].chars().rev() {
                if is_mark(c) {
                    marks.push(c);
                } else {
                    out.push(mirrored(c));
                    out.extend(marks.drain(..).rev());
                }
            }
            out.extend(marks.drain(..).rev());
        }
    }
    out.chars().filter(|&c| !is_control(c)).collect()
}

#[cfg(test)]
mod tests {
    use super::{cells, cells_shown, line};

    /// The letters of `s`, last first: what a terminal without bidi must be given.
    fn reversed(s: &str) -> String {
        s.chars().rev().collect()
    }

    #[test]
    fn latin_and_digits_unchanged() {
        assert_eq!(line("27 Azar 1405"), "27 Azar 1405");
        assert_eq!(line("۱۴۰۵/۰۹/۲۷"), "۱۴۰۵/۰۹/۲۷");
    }

    #[test]
    fn persian_words_last_letter_first_in_ordinary_letters() {
        assert_eq!(line("آذر"), "\u{0631}\u{0630}\u{0622}");
        for word in ["دسامبر", "مارس", "سالگرد"] {
            assert_eq!(line(word), reversed(word));
            // No ready-made joined forms: Windows Terminal's font lacks them.
            assert!(!line(word).chars().any(|c| c >= '\u{FB50}'));
        }
    }

    #[test]
    fn date_reads_right_to_left_and_keeps_numbers() {
        // "۲۷ آذر": the number stays to the right of the month name when shown.
        assert_eq!(line("۲۷ آذر"), format!("{} ۲۷", reversed("آذر")));
    }

    #[test]
    fn english_line_with_a_persian_title() {
        // Left to right as a whole; only the Persian title is reversed in place.
        let azar = reversed("آذر");
        assert_eq!(line("Tomorrow  28 Azar  آذر"), format!("Tomorrow  28 Azar  {azar}"));
        // Styles of an English line stay around their words.
        assert_eq!(line("\x1b[1mTomorrow\x1b[0m  آذر"), format!("\x1b[1mTomorrow\x1b[0m  {azar}"));
    }

    #[test]
    fn isolates_keep_columns_and_are_dropped() {
        // Upcoming row: padded columns, each field in a right-to-left isolate.
        let row = "\u{2067}آذر\u{2069}  \u{2067}۲ روز\u{2069}";
        // Each field reversed in place; the fields keep their order and the gap.
        assert_eq!(line(row), format!("{}  {} ۲", reversed("آذر"), reversed("روز")));
        assert_eq!(cells(&line(row)), cells(row));
    }

    #[test]
    fn marks_stay_after_their_letter_and_brackets_turn() {
        // Shadda belongs to the lam.
        assert_eq!(line("تولّد"), "دل\u{0651}وت");
        assert_eq!(line("سارا (مادر)"), "(ردام) اراس");
    }

    #[test]
    fn lam_and_alef_stay_joined_over_their_own_cells() {
        assert_eq!(line("خلاصه"), reversed("خلـاصه"));
        assert_eq!((cells("خلاصه"), cells_shown("خلاصه")), (5, 6));
        assert_eq!(cells(&line("سلام")), cells_shown("سلام"));
        // Alef before lam is no pair.
        assert_eq!(line("سالگرد"), reversed("سالگرد"));
    }

    #[test]
    fn half_space_becomes_a_space() {
        assert_eq!(line("گاه\u{200C}شمار"), reversed("گاه شمار"));
        assert_eq!((cells("گاه\u{200C}شمار"), cells_shown("گاه\u{200C}شمار")), (7, 8));
    }

    #[test]
    fn cells_leave_out_what_takes_no_space() {
        assert_eq!(cells("آذر"), 3);
        assert_eq!(cells("گاه\u{200C}شمار"), 7);
        assert_eq!(cells("\u{2067}تولّد\u{2069}"), 4);
    }
}
