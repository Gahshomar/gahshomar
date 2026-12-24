import GahshomarKit
import SwiftUI
import WidgetKit

/// Home Screen, Lock Screen and StandBy widgets. They show only the Persian date (the system already
/// shows the Gregorian one); only the medium and large ones also list what is coming up
/// (qa/decisions.yml glance-persian-only).
@main
struct GahshomarWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        LockWidget()
        if #available(iOS 18.0, *) { PersianDateControl() }
        #if DEBUG
        if #available(iOS 18.0, *) { ProbeControls().body }
        #endif
    }
}

/// One widget at 2 x 2, 4 x 2 and 4 x 4, so that it can be resized in place: today's date, the date
/// with what is coming up, and the month. (iOS 27 also has a 4 x 6 size, which it does not use.)
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "org.gahshomar.today", provider: DayProvider()) { e in
            WidgetEnvironmentReader { HomeView(entry: e, family: $0) }.containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName(widgetName("امروز", "Today"))
        .description(widgetName("تاریخ شمسی امروز، آنچه در پیش است و ماه.", "Today’s Persian date, what’s coming up and the month."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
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
