import GahshomarKit
import SwiftUI
import WidgetKit

/// Home Screen, Lock Screen and StandBy widgets. They show the Persian date (the system already shows the
/// Gregorian one), and the large one the selected day in both calendars; those on the Home Screen also list
/// what is coming up (qa/decisions.yml glance-persian-only, selected-day-both-calendars, small-widget-coming-up).
@main
struct GahshomarWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        LockWidget()
        if #available(iOS 18.0, *) { PersianDateControl(); LargePersianDateControl() }
    }
}

/// One widget at 2 x 2, 4 x 2 and 4 x 4, so that it can be resized in place: the date over what is
/// coming up, the two side by side, and the month. (iOS 27 also has a 4 x 6 size, which it does not use.)
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "org.gahshomar.today", provider: DayProvider()) { e in
            HomeWidget(entry: e).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName(widgetName("امروز", "Today"))
        .description(widgetName("تاریخ شمسی امروز، آنچه در پیش است و ماه.", "Today’s Persian date, what’s coming up and the month."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled() // HomeWidget has them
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
