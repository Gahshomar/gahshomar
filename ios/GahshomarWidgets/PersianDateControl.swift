import AppIntents
import GahshomarKit
import SwiftUI
import WidgetKit

/// Control Center, Lock Screen and Action button control (iOS 18): its icon is today's Persian
/// day number, its title the Persian date; tapping it opens the app.
@available(iOS 18.0, *)
struct PersianDateControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "org.gahshomar.control", provider: Provider()) { v in
            ControlWidgetButton(action: OpenGahshomarIntent()) {
                Label(v.title, systemImage: v.symbol)
            }
        }
        .displayName(LocalizedStringResource(stringLiteral: widgetName("تاریخ شمسی", "Persian date")))
        .description(LocalizedStringResource(stringLiteral: widgetName("روز شمسی امروز روی نماد.", "Today’s Persian day on the icon.")))
    }

    struct Value {
        let title: String
        /// SF Symbols has a numbered square for every day of the month (1.square … 31.square).
        let symbol: String

        static func today() -> Value {
            let iso = AppModel.localToday()
            let data = GlanceData()
            let day = (try? ymdOf(iso: iso, calendar: .persian))?.day ?? 0
            return Value(title: data.fmt.long(iso, .persian), symbol: day > 0 ? "\(day).square" : "calendar")
        }
    }

    struct Provider: ControlValueProvider {
        var previewValue: Value { Value.today() }
        func currentValue() async throws -> Value { Value.today() }
    }
}
