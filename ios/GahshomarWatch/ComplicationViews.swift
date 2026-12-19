import GahshomarKit
import SwiftUI
import WidgetKit

// The complications' views, also compiled into the watch app for its screenshot gallery.

struct ComplicationReader<Content: View>: View {
    @Environment(\.widgetFamily) private var family
    let content: (WidgetFamily) -> Content
    init(@ViewBuilder _ content: @escaping (WidgetFamily) -> Content) { self.content = content }
    var body: some View { content(family) }
}

private func glanceData() -> GlanceData { GlanceData(store: DefaultsStore(Shared.defaults)) }

struct DayComplicationView: View {
    let iso: String
    let family: WidgetFamily

    var body: some View {
        let data = glanceData(), f = data.fmt
        let p = (try? ymdOf(iso: iso, calendar: .persian)) ?? Ymd(year: 1405, month: 1, day: 1)
        let month = f.monthName(.persian, Int(p.month))
        Group {
            switch family {
            case .accessoryCorner:
                Text(f.num(Int(p.day))).font(.title2.weight(.semibold))
                    .widgetLabel { Text(data.lang == .en ? month.uppercased() : month) }
            case .accessoryInline:
                Text(f.long(iso, .persian))
            default:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: -2) {
                        Text(f.num(Int(p.day))).font(.title3.weight(.semibold))
                        Text(data.lang == .en ? month.uppercased() : month).font(.system(size: 10, weight: .semibold))
                            .lineLimit(1).minimumScaleFactor(0.6).widgetAccentable()
                    }
                    .padding(3)
                }
            }
        }
        .environment(\.layoutDirection, data.lang.isRTL ? .rightToLeft : .leftToRight)
    }
}

struct CountdownComplicationView: View {
    let iso: String
    let family: WidgetFamily

    var body: some View {
        let data = glanceData(), f = data.fmt
        // A countdown to the next one however far (up to a year), not only Coming up's 60 days.
        let next = data.upcoming(from: iso, count: 1, days: 366).first
        let unit = data.lang == .fa ? "روز" : "DAYS"
        Group {
            if let u = next {
                if family == .accessoryCorner {
                    Text(f.num(u.days)).font(.title2.weight(.semibold))
                        .widgetLabel { Text(data.lang == .fa ? "روز تا " + u.title : "TO " + u.title.uppercased()) }
                } else {
                    Gauge(value: Double(max(0, 30 - min(u.days, 30))), in: 0...30) {
                        Text(u.title)
                    } currentValueLabel: {
                        Text(f.num(u.days))
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                    .widgetAccentable()
                    .overlay(alignment: .bottom) { Text(unit).font(.system(size: 8, weight: .semibold)).offset(y: -4) }
                }
            } else {
                Image(systemName: "calendar")
            }
        }
        .environment(\.layoutDirection, data.lang.isRTL ? .rightToLeft : .leftToRight)
    }
}

/// Rectangular: "Gahshomar", today ("Friday 27 Azar"), and the next two items.
struct NextView: View {
    let iso: String

    var body: some View {
        let data = glanceData(), f = data.fmt
        VStack(alignment: .leading, spacing: 0) {
            Text(f.weekday(iso) + " " + f.dayMonth(iso, .persian)).font(.headline).widgetAccentable().lineLimit(1)
            ForEach(data.upcoming(from: iso, count: 2)) { u in
                HStack(spacing: 4) {
                    Circle().fill(u.kind == .event ? Color.orange : Color.purple).frame(width: 5, height: 5)
                    Text(u.title + data.fmt.sep + u.when).font(.caption2).lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.layoutDirection, data.lang.isRTL ? .rightToLeft : .leftToRight)
    }
}

/// All complications on one screen, for screenshots (launch argument -GahshomarPage complications).
struct ComplicationGallery: View {
    let today: String

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    DayComplicationView(iso: today, family: .accessoryCircular).frame(width: 52, height: 52)
                    CountdownComplicationView(iso: today, family: .accessoryCircular).frame(width: 52, height: 52)
                }
                DayComplicationView(iso: today, family: .accessoryInline).font(.footnote)
                NextView(iso: today).padding(6).background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.12)))
            }
        }
    }
}
