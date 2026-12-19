import GahshomarKit
import SwiftUI
import WidgetKit

/// Home Screen, Lock Screen and StandBy widgets. They show only the Persian date (the system already
/// shows the Gregorian one), with what is coming up from the app's events and occasions.
@main
struct GahshomarWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        MonthWidget()
        LockWidget()
        CountdownWidget()
        if #available(iOS 18.0, *) { PersianDateControl() }
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "org.gahshomar.today", provider: DayProvider()) { e in
            WidgetEnvironmentReader { TodayView(entry: e, family: $0) }.containerBackground(.fill.tertiary, for: .widget)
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

struct LockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "org.gahshomar.lock", provider: DayProvider()) { e in
            WidgetEnvironmentReader { LockView(entry: e, family: $0) }.containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName(widgetName("تاریخ شمسی", "Persian date"))
        .description(widgetName("تاریخ شمسی امروز روی صفحهٔ قفل.", "Today’s Persian date on the Lock Screen."))
        .supportedFamilies([.accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

struct CountdownWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "org.gahshomar.countdown", provider: DayProvider()) { e in
            CountdownView(entry: e).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName(widgetName("روزشمار", "Countdown"))
        .description(widgetName("چند روز تا رویداد یا مناسبت بعدی.", "Days until the next event or occasion."))
        .supportedFamilies([.accessoryCircular])
    }
}

/// Hands the widget family to views that also show in the app's widget gallery (for screenshots).
struct WidgetEnvironmentReader<Content: View>: View {
    @Environment(\.widgetFamily) private var family
    let content: (WidgetFamily) -> Content
    init(@ViewBuilder _ content: @escaping (WidgetFamily) -> Content) { self.content = content }
    var body: some View { content(family) }
}

func widgetName(_ fa: String, _ en: String) -> String {
    AppLang.detect(Locale.preferredLanguages).lang == .fa ? fa : en
}
