import GahshomarKit
import SwiftUI
import WidgetKit

#if canImport(UIKit)
import UIKit
private typealias PlatformFont = UIFont
#else
import AppKit
private typealias PlatformFont = NSFont
#endif

/// The Home Screen and desktop widget at the size the system asks for, with its margins. The widget
/// switches the system's own margins off, as the 2 x 2 size has narrower ones.
/// StandBy and the iPad's Lock Screen take the 2 x 2 size too, without its background.
struct HomeWidget: View {
    let entry: DayEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetContentMargins) private var margins
    @Environment(\.widgetRenderingMode) private var rendering

    var body: some View {
        if family == .systemSmall {
            SmallView(entry: entry, flat: rendering != .fullColor)
        } else {
            HomeView(entry: entry, family: family).padding(margins)
        }
    }
}

/// The 2 x 2 widget (qa/decisions.yml small-widget-coming-up): the weekday, the day with its month and
/// year, and under them the events of Coming up as coloured blocks: as many as fit whole, under a line
/// that counts the others (SmallPlan).
struct SmallView: View {
    let data: GlanceData
    let iso: String
    let items: [GlanceData.Upcoming]
    /// The Tinted and Clear appearances, and a Mac desktop behind windows, keep no colours: the
    /// blocks are then see-through, so that their text stays readable.
    let flat: Bool

    init(entry: DayEntry, flat: Bool = false) {
        let data = GlanceData()
        self.init(data: data, iso: entry.iso, items: data.upcoming(from: entry.iso, count: .max), flat: flat)
    }

    init(data: GlanceData, iso: String, items: [GlanceData.Upcoming], flat: Bool) {
        self.data = data
        self.iso = iso
        self.items = items
        self.flat = flat
    }

    var body: some View {
        GeometryReader { geo in
            // Drawn for 170 points; the widget is 141 to 170 points wide, depending on the device.
            let s = min(geo.size.width, geo.size.height) / 170
            let plan = SmallPlan(items) { nameLines($0, $1, $2, scale: s) }
            let k = plan.style
            VStack(alignment: .leading, spacing: 0) {
                date(s, k).padding(.horizontal, 6 * s)
                Spacer(minLength: 0)
                VStack(spacing: k.gap * s) {
                    if !plan.others.isEmpty { others(plan.others, s) }
                    ForEach(plan.blocks) { block($0, s, k) }
                }
            }
            .padding(.horizontal, 10 * s)
            .padding(.top, k.top * s)
            .padding(.bottom, k.bottom * s)
            // Without events the date alone is narrower than the widget: it stays at the edge.
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .environment(\.layoutDirection, data.lang.isRTL ? .rightToLeft : .leftToRight)
    }

    private func date(_ s: CGFloat, _ k: SmallPlan.Style) -> some View {
        let f = data.fmt
        let p = (try? ymdOf(iso: iso, calendar: .persian)) ?? Ymd(year: 1405, month: 1, day: 1)
        return VStack(alignment: .leading, spacing: 0) {
            Text(f.weekday(iso))
                .font(.system(size: 12 * s, weight: .medium))
                .textCase(data.lang == .en ? .uppercase : nil)
                .foregroundStyle(Color.primary.opacity(0.62))
                .frame(height: k.weekday * s)
            // fixedSize: the lines are lower than the system's, which would make the text smaller.
            HStack(spacing: 6 * s) {
                Text(f.num(Int(p.day))).font(.system(size: 35 * s)).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(f.monthName(.persian, Int(p.month))).fixedSize(horizontal: false, vertical: true).frame(height: 16 * s)
                    Text(f.num(Int(p.year))).fixedSize(horizontal: false, vertical: true).frame(height: 16 * s)
                }
                .font(.system(size: 14 * s, weight: .semibold))
            }
            .frame(height: k.date * s)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }

    private func block(_ b: SmallPlan.Block, _ s: CGFloat, _ k: SmallPlan.Style) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(b.item.title)
                .font(.system(size: b.size * s, weight: .semibold))
                .lineLimit(b.lines)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
                .frame(height: b.titleHeight * s)
            Text(b.item.when)
                .font(.system(size: k.when * s))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
                .frame(height: k.whenLine * s)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, k.inset * s)
        .padding(.vertical, k.padding * s)
        .foregroundStyle(flat ? Color.primary : Color.white)
        .background {
            RoundedRectangle(cornerRadius: k.corner * s, style: .continuous)
                .fill(flat ? Color.primary.opacity(0.2) : color(b.item))
                .widgetAccentable()
        }
        .accessibilityElement(children: .combine)
    }

    /// "2 more", with a dot in the colour of each (five at most).
    private func others(_ list: [GlanceData.Upcoming], _ s: CGFloat) -> some View {
        HStack(spacing: 6 * s) {
            HStack(spacing: -3 * s) {
                ForEach(list.prefix(5)) { u in
                    Circle()
                        .fill(flat ? Color.primary.opacity(0.7) : color(u))
                        .frame(width: 9 * s, height: 9 * s)
                        .padding(s)
                        .background(Circle().fill(ring))
                        .padding(-s)
                }
            }
            Text(data.lang.strings.moreEvents(data.fmt.num(list.count)))
                .font(.system(size: 11 * s, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9 * s)
        .frame(height: SmallPlan.othersHeight * s)
        .background(Capsule().fill(flat ? Color.primary.opacity(0.12) : ring))
        .accessibilityElement(children: .combine)
    }

    @Environment(\.colorScheme) private var scheme

    /// The grey of that line, also around its dots.
    private var ring: Color {
        if flat { return .clear }
        return scheme == .dark ? Color(red: 0.227, green: 0.227, blue: 0.235) : Color(red: 0.914, green: 0.914, blue: 0.929)
    }

    /// Dark enough for white text.
    private func color(_ u: GlanceData.Upcoming) -> Color {
        u.kind == .event ? Color(red: 0.784, green: 0.314, blue: 0) : Color(red: 0.569, green: 0.255, blue: 0.675)
    }
}

/// How many lines a name takes in a block of the 2 x 2 widget, or nil when a word is wider than a line:
/// measured in the size it is drawn in, as iOS spaces small letters wider.
private func nameLines(_ name: String, _ size: Double, _ line: Double, scale: CGFloat) -> Int? {
    // Less a point for rounding.
    let width = CGFloat(line) * scale - 1
    let font = PlatformFont.systemFont(ofSize: CGFloat(size) * scale, weight: .semibold)
    func box(_ text: String, _ width: CGFloat) -> CGRect {
        NSAttributedString(string: text, attributes: [.font: font]).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
    }
    let far = CGFloat(100_000)
    guard name.split(separator: " ").allSatisfy({ box(String($0), far).width <= width }) else { return nil }
    let one = box(name, far)
    if one.width <= width { return 1 }
    return max(2, Int((box(name, width).height / max(one.height, 1)).rounded()))
}
