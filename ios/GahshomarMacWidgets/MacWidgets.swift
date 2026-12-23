import GahshomarKit
import SwiftUI
import WidgetKit

/// Desktop and Notification Center widgets on the Mac: the same views as the iPhone's
/// (GahshomarWidgets/Views). Only the Persian date: the menu bar clock already shows the Gregorian one.
@main
struct GahshomarMacWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        MonthWidget()
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "org.gahshomar.today", provider: DayProvider()) { e in
            FamilyReader { TodayView(entry: e, family: $0) }.containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName(widgetName("امروز", "Today"))
        .description(widgetName("تاریخ شمسی امروز و آنچه در پیش است.", "Today’s Persian date and what’s coming up."))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct MonthWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "org.gahshomar.month", provider: DayProvider()) { e in
            MonthView(entry: e).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName(widgetName("ماه شمسی", "Persian month"))
        .description(widgetName("ماه شمسی جاری با امروز و آنچه در پیش است.", "This Persian month, with today and what’s coming up."))
        .supportedFamilies([.systemLarge])
    }
}

struct FamilyReader<Content: View>: View {
    @Environment(\.widgetFamily) private var family
    let content: (WidgetFamily) -> Content
    init(@ViewBuilder _ content: @escaping (WidgetFamily) -> Content) { self.content = content }
    var body: some View { content(family) }
}

func widgetName(_ fa: String, _ en: String) -> String {
    AppLang.detect(Locale.preferredLanguages).lang == .fa ? fa : en
}
