import GahshomarKit
import SwiftUI
import WidgetKit

/// Watch face complications and the Smart Stack widget: today's Persian day and month, days until
/// the next event or occasion, and the next items. Tapping any of them opens the app.
@main
struct GahshomarComplications: WidgetBundle {
    var body: some Widget {
        PersianDayComplication()
        CountdownComplication()
        NextComplication()
    }
}

struct WatchEntry: TimelineEntry {
    let date: Date
    let iso: String
}

struct WatchProvider: TimelineProvider {
    func placeholder(in context: Context) -> WatchEntry { entry(Date()) }
    func getSnapshot(in context: Context, completion: @escaping (WatchEntry) -> Void) { completion(entry(Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchEntry>) -> Void) {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        var entries = [entry(Date())]
        for i in 1...7 { if let d = cal.date(byAdding: .day, value: i, to: start) { entries.append(entry(d)) } }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
    func entry(_ d: Date) -> WatchEntry {
        let c = Calendar(identifier: .gregorian).dateComponents(in: .current, from: d)
        return WatchEntry(date: d, iso: String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!))
    }
}

private func name(_ fa: String, _ en: String) -> String {
    AppLang.detect(Locale.preferredLanguages).lang == .fa ? fa : en
}

struct PersianDayComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "org.gahshomar.watch.day", provider: WatchProvider()) { e in
            ComplicationReader { DayComplicationView(iso: e.iso, family: $0) }.containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName(name("تاریخ شمسی", "Persian date"))
        .description(name("روز و ماه شمسی امروز.", "Today’s Persian day and month."))
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryInline])
    }
}

struct CountdownComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "org.gahshomar.watch.countdown", provider: WatchProvider()) { e in
            ComplicationReader { CountdownComplicationView(iso: e.iso, family: $0) }.containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName(name("روزشمار", "Countdown"))
        .description(name("چند روز تا رویداد یا مناسبت بعدی.", "Days until the next event or occasion."))
        .supportedFamilies([.accessoryCircular, .accessoryCorner])
    }
}

struct NextComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "org.gahshomar.watch.next", provider: WatchProvider()) { e in
            NextView(iso: e.iso).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName(name("امروز و پیش رو", "Today and coming up"))
        .description(name("تاریخ شمسی امروز و آنچه در پیش است.", "Today’s Persian date and what’s coming up."))
        .supportedFamilies([.accessoryRectangular])
    }
}
