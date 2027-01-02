import GahshomarKit
import OSLog
import SwiftUI
import WidgetKit

/// Watch face complications: only today's Persian date (qa/decisions.yml glance-persian-only: no event or
/// countdown). The card in the Smart Stack also has the next event. Tapping any of them opens the app,
/// which lists what is coming up.
@main
struct GahshomarComplications: WidgetBundle {
    var body: some Widget {
        PersianDayComplication()
        NextComplication()
    }
}

struct WatchEntry: TimelineEntry {
    let date: Date
    let iso: String
}

/// Today and the next seven days, each from its local midnight (DayTimeline), so that a reload that comes
/// late does not keep yesterday's date. A new timeline is asked for at each midnight all the same: these
/// midnights are the ones of the time zone the watch was in, and after a journey they are wrong.
struct WatchProvider: TimelineProvider {
    func placeholder(in context: Context) -> WatchEntry { entry(Date()) }
    func getSnapshot(in context: Context, completion: @escaping (WatchEntry) -> Void) { completion(entry(Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchEntry>) -> Void) {
        let days = DayTimeline.days()
        // Only the day: shows in the watch's log when watchOS asked.
        Logger(subsystem: "org.gahshomar.Gahshomar", category: "midnight").notice("timeline \(days[0].iso, privacy: .public)")
        completion(Timeline(entries: days.map { WatchEntry(date: $0.date, iso: $0.iso) },
                            policy: days.count > 1 ? .after(days[1].date) : .atEnd))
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
        .description(name("تاریخ شمسی امروز.", "Today’s Persian date."))
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryInline])
    }
}

/// The Smart Stack draws a background behind its cards, a watch face does not.
private struct DateCard: View {
    let iso: String
    @Environment(\.showsWidgetContainerBackground) private var inStack
    var body: some View { NextView(iso: iso, inStack: inStack) }
}

struct NextComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "org.gahshomar.watch.next", provider: WatchProvider()) { e in
            DateCard(iso: e.iso).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName(name("امروز", "Today"))
        .description(name("روز هفته و تاریخ شمسی امروز.", "Today’s weekday and Persian date."))
        .supportedFamilies([.accessoryRectangular])
    }
}
