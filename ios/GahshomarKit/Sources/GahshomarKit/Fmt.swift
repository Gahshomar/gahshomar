import Foundation
import GahshomarCore

/// Text for the screen. Every date, name and count is worded by the core; this only binds the
/// current language and month-name set, like the web app's `format.ts`.
public struct Fmt: Sendable {
    public let lang: AppLang
    public let names: MonthNames
    public var t: Strings { lang.strings }
    var l: Lang { lang.core }

    public init(lang: AppLang, names: MonthNames) {
        self.lang = lang
        self.names = names
    }

    /// Joins parts of a line. In Persian a middle dot reads as the digit zero (۰), so it is the
    /// Persian comma there. The dot sticks to the word before it, so a wrapped line never starts with one.
    public var sep: String { lang == .fa ? "، " : "\u{00A0}· " }

    public func num(_ n: Int) -> String { formatNumber(n: Int64(n), lang: l) }
    public func long(_ iso: String, _ cal: CalendarKind) -> String { date(iso, cal, .long) }
    /// What to say with a date before 1304 (1925): a document of the time may differ by a day.
    /// Nil from 1304 on. The words are the core's.
    public func dateNote(_ iso: String) -> String? { (try? GahshomarCore.dateNote(iso: iso, lang: l)) ?? nil }
    public func dayMonth(_ iso: String, _ cal: CalendarKind) -> String { date(iso, cal, .dayMonth) }
    public func year(_ iso: String, _ cal: CalendarKind) -> String {
        (try? ymdOf(iso: iso, calendar: cal)).map { num(Int($0.year)) } ?? ""
    }
    public func monthYear(_ iso: String, _ cal: CalendarKind) -> String { date(iso, cal, .monthYear) }
    /// The control's symbol for a day, "3" over "Farvardin", in the app's language and month names.
    /// Made by ios/scripts/date-symbols/generate.py, one for every day of the Persian year.
    public func dateSymbol(_ iso: String) -> String? {
        guard let p = try? ymdOf(iso: iso, calendar: .persian) else { return nil }
        return "date-\(lang == .fa ? "fa" : "en")-\(names == .afghan ? "afghan" : "iranian")-" + String(format: "%02d-%02d", Int(p.month), Int(p.day))
    }
    /// The large control's symbol: the day's number alone, from the same script.
    public func daySymbol(_ iso: String) -> String? {
        guard let p = try? ymdOf(iso: iso, calendar: .persian) else { return nil }
        return "day-\(lang == .fa ? "fa" : "en")-" + String(format: "%02d", Int(p.day))
    }
    public func monthTitle(_ m: Month) -> String { date(m.firstDay, m.calendar, .monthYear) }
    public func monthName(_ cal: CalendarKind, _ m: Int) -> String {
        GahshomarCore.monthName(calendar: cal, month: UInt8(m), lang: l, names: names)
    }
    public func weekday(_ iso: String, short: Bool = false) -> String {
        guard let w = try? weekdayOf(iso: iso) else { return "" }
        return weekdayName(w, short: short)
    }
    public func weekdayName(_ w: Weekday, short: Bool) -> String {
        GahshomarCore.weekdayName(weekday: w, lang: l, abbreviated: short)
    }
    public func calName(_ c: CalendarKind) -> String { calendarName(calendar: c, lang: l) }
    public func days(_ n: Int) -> String { daysText(n: Int32(n), lang: l) }
    /// "34 years" on an event's 34th return; empty without a start year.
    public func years(_ n: UInt32?) -> String {
        guard let n, n > 0 else { return "" }
        return yearsText(n: n, lang: l)
    }
    public func title(_ e: YearlyEvent) -> String { displayTitle(event: e, lang: l) }
    public func occasion(_ key: String) -> String { occasionName(key: key, lang: l) ?? key }
    /// Digits in the language's script (Persian digits in the Persian interface).
    public func digits(_ s: String) -> String { localizeDigits(s: s, lang: l) }

    private func date(_ iso: String, _ cal: CalendarKind, _ style: DateStyle) -> String {
        (try? formatDate(iso: iso, calendar: cal, style: style, lang: l, names: names)) ?? iso
    }
}

extension CalendarKind {
    public var other: CalendarKind { self == .persian ? .gregorian : .persian }
}

extension Weekday {
    /// 0 for Sunday up to 6 for Saturday (the settings' "week starts on" values).
    public static func from(index: Int) -> Weekday {
        [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday][((index % 7) + 7) % 7]
    }
}
