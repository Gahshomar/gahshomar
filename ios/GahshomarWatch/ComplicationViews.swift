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
                    // The day alone, as large as fits: a month's name would be too small to read here.
                    Text(f.num(Int(p.day))).font(.system(size: 30, weight: .semibold)).minimumScaleFactor(0.5).lineLimit(1)
                        .widgetAccentable().padding(6)
                }
            }
        }
        .environment(\.layoutDirection, data.lang.isRTL ? .rightToLeft : .leftToRight)
    }
}

/// Rectangular: "Friday" over "27 Azar 1405". In the Smart Stack the next event stands under them; on a
/// watch face it is only the date (glance-persian-only).
struct NextView: View {
    let iso: String
    let inStack: Bool
    /// Another event than the next one, for the screenshots.
    var event: GlanceData.Upcoming?

    var body: some View {
        let data = glanceData(), f = data.fmt
        VStack(alignment: .leading, spacing: 0) {
            Group {
                Text(f.weekday(iso)).font(.headline).widgetAccentable()
                Text(f.long(iso, .persian)).font(.body.weight(.semibold)).minimumScaleFactor(0.7)
            }
            .lineLimit(1).layoutPriority(1)
            if inStack, let next = event ?? data.upcoming(from: iso, count: 1).first {
                // "Sara's birthday · Tomorrow": a long name wraps, and gets smaller where the card is too low for it.
                let text = next.title + f.sep + data.left(next.days)
                ViewThatFits(in: .vertical) {
                    Text(text).font(.footnote)
                    Text(text).font(.system(size: 11))
                    Text(text).font(.system(size: 9)).minimumScaleFactor(0.7)
                }
                .foregroundStyle(.secondary)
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
                DayComplicationView(iso: today, family: .accessoryCircular).frame(width: 52, height: 52)
                DayComplicationView(iso: today, family: .accessoryInline).font(.footnote)
                NextView(iso: today, inStack: false).padding(6)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.12)))
            }
        }
    }
}

/// The Smart Stack's card with the next event, and with two longer names, at the height that a small watch
/// gives it, for screenshots (launch argument -GahshomarPage stack).
struct StackGallery: View {
    let today: String

    var body: some View {
        let fa = glanceData().lang == .fa
        let names = fa ? ["چهارشنبه‌سوری (شب)", "سالگرد ازدواج مادربزرگ و پدربزرگ و مهمانی بزرگ خانواده در باغ"]
            : ["Chaharshanbe Suri (evening)", "Grandmother and Grandfather’s golden wedding anniversary party in the old garden"]
        let left = 12 // the days on the longest of the usual lines
        let long = names.map { GlanceData.Upcoming(id: $0, kind: .event, title: $0, when: "", days: left) }
        ScrollView {
            VStack(spacing: 4) {
                card(nil)
                ForEach(long) { card($0) }
            }
        }
    }

    private func card(_ event: GlanceData.Upcoming?) -> some View {
        NextView(iso: today, inStack: true, event: event).frame(height: 62).padding(.horizontal, 6)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.12)))
    }
}
