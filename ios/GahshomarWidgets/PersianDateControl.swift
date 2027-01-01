import AppIntents
import GahshomarKit
import SwiftUI
import WidgetKit
import os

// Control Center, Lock Screen and Action button controls (iOS 18): they say today's Persian date, and
// tapping one opens the app. iOS shows the icon at every size, and the two lines of text only beside or
// under it at the wider ones, in its own text sizes (qa/decisions.yml control-day-and-month).

/// Day and month, "3 Farvardin", as the icon, which is all that the smallest size shows; with the
/// weekday and the year as text.
@available(iOS 18.0, *)
struct PersianDateControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "org.gahshomar.control", provider: DateProvider()) { v in
            DateButton(symbol: v.date, first: v.weekday, second: v.year, spoken: v.spoken)
        }
        .displayName(LocalizedStringResource(stringLiteral: widgetName("تاریخ شمسی", "Persian date")))
        .description(LocalizedStringResource(stringLiteral: widgetName("تاریخ شمسی امروز.", "Today’s Persian date.")))
    }
}

/// For the 2 x 2 size: only the day as the icon, larger, with the weekday, the month and the year as text.
@available(iOS 18.0, *)
struct LargePersianDateControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "org.gahshomar.control.large", provider: DateProvider()) { v in
            DateButton(symbol: v.day, first: v.weekday, second: v.monthYear, spoken: v.spoken)
        }
        .displayName(LocalizedStringResource(stringLiteral: widgetName("تاریخ شمسی، بزرگ", "Persian date, large")))
        .description(LocalizedStringResource(stringLiteral: widgetName(
            "تاریخ شمسی امروز با روز بزرگ، برای اندازهٔ ۲ در ۲.", "Today’s Persian date with a large day, for the 2 by 2 size.")))
    }
}

@available(iOS 18.0, *)
private struct DateButton: ControlWidgetTemplate {
    let symbol: String, first: String, second: String, spoken: String

    var body: some ControlWidgetTemplate {
        ControlWidgetButton(action: OpenGahshomarIntent()) {
            Label {
                Text(first)
                Text(second)
            } icon: {
                Image(symbol)
            }
            .accessibilityLabel(spoken)
        }
    }
}

@available(iOS 18.0, *)
private struct DateProvider: ControlValueProvider {
    struct Value {
        /// In DateSymbols.xcassets: one for every day of the year, and one for every day of a month.
        let date: String, day: String
        let weekday: String, year: String, monthYear: String
        /// The whole date, for VoiceOver.
        let spoken: String
    }

    var previewValue: Value { today() }
    func currentValue() async throws -> Value {
        // As in DayProvider: only the day.
        Logger(subsystem: "org.gahshomar.Gahshomar", category: "midnight").notice("control \(AppModel.localToday(), privacy: .public)")
        return today()
    }

    private func today() -> Value {
        let iso = AppModel.localToday(), f = GlanceData().fmt
        return Value(date: f.dateSymbol(iso) ?? "", day: f.daySymbol(iso) ?? "", weekday: f.weekday(iso),
                     year: f.year(iso, .persian), monthYear: f.monthYear(iso, .persian),
                     spoken: f.weekday(iso) + " " + f.long(iso, .persian))
    }
}
