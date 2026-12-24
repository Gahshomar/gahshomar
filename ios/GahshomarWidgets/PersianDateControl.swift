import AppIntents
import GahshomarKit
import SwiftUI
import WidgetKit

/// Control Center, Lock Screen and Action button control (iOS 18): it says today's Persian day and
/// month, "3 Farvardin", and tapping it opens the app. At its smallest size iOS shows only the icon,
/// so the icon says it too (qa/decisions.yml control-day-and-month).
@available(iOS 18.0, *)
struct PersianDateControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "org.gahshomar.control", provider: Provider()) { v in
            ControlWidgetButton(action: OpenGahshomarIntent()) {
                Label(v.title, image: v.symbol)
            }
        }
        .displayName(LocalizedStringResource(stringLiteral: widgetName("تاریخ شمسی", "Persian date")))
        .description(LocalizedStringResource(stringLiteral: widgetName("روز و ماه شمسی امروز.", "Today’s Persian day and month.")))
    }

    struct Value {
        let title: String
        /// In DateSymbols.xcassets, one for every day of the year (Fmt.dateSymbol).
        let symbol: String

        static func today() -> Value {
            let iso = AppModel.localToday()
            let data = GlanceData()
            return Value(title: data.fmt.dayMonth(iso, .persian), symbol: data.fmt.dateSymbol(iso) ?? "")
        }
    }

    struct Provider: ControlValueProvider {
        var previewValue: Value { Value.today() }
        func currentValue() async throws -> Value { Value.today() }
    }
}
