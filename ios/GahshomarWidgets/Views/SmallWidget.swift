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
struct HomeWidget: View {
    let entry: DayEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetContentMargins) private var margins
    @Environment(\.widgetRenderingMode) private var rendering
    @Environment(\.showsWidgetContainerBackground) private var hasBackground

    var body: some View {
        if family == .systemSmall, !dateOnly {
            SmallView(entry: entry, flat: rendering != .fullColor)
        } else {
            HomeView(entry: entry, family: family).padding(margins)
        }
    }

    /// StandBy and the iPad's Lock Screen take the same size without a background: there only the date.
    private var dateOnly: Bool {
        #if os(iOS)
        return !hasBackground && rendering != .accented
        #else
        return false
        #endif
    }
}

/// The 2 x 2 widget (qa/decisions.yml small-widget-coming-up): the weekday, the day with its month and
/// year, and under them the events of Coming up as coloured blocks. When not all of them fit, only
/// the next one, under a line that counts the others.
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
            let plan = SmallPlan(items, scale: s)
            VStack(alignment: .leading, spacing: 0) {
                date(s, tight: plan.tight).padding(.horizontal, 6 * s)
                Spacer(minLength: 0)
                VStack(spacing: (plan.tight ? 3 : 4) * s) {
                    if !plan.others.isEmpty { others(plan.others, s) }
                    ForEach(plan.blocks) { block($0, s, tight: plan.tight) }
                }
            }
            .padding(.horizontal, 10 * s)
            .padding(.top, (plan.tight ? 10 : 13) * s)
            .padding(.bottom, (plan.tight ? 8 : 10) * s)
            // Without events the date alone is narrower than the widget: it stays at the edge.
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .environment(\.layoutDirection, data.lang.isRTL ? .rightToLeft : .leftToRight)
    }

    private func date(_ s: CGFloat, tight: Bool) -> some View {
        let f = data.fmt
        let p = (try? ymdOf(iso: iso, calendar: .persian)) ?? Ymd(year: 1405, month: 1, day: 1)
        return VStack(alignment: .leading, spacing: 0) {
            Text(f.weekday(iso))
                .font(.system(size: 12 * s, weight: .medium))
                .textCase(data.lang == .en ? .uppercase : nil)
                .foregroundStyle(Color.primary.opacity(0.62))
                .frame(height: (tight ? 15 : 16) * s)
            // fixedSize: the lines are lower than the system's, which would make the text smaller.
            HStack(spacing: 6 * s) {
                Text(f.num(Int(p.day))).font(.system(size: 35 * s)).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(f.monthName(.persian, Int(p.month))).fixedSize(horizontal: false, vertical: true).frame(height: 16 * s)
                    Text(f.num(Int(p.year))).fixedSize(horizontal: false, vertical: true).frame(height: 16 * s)
                }
                .font(.system(size: 14 * s, weight: .semibold))
            }
            .frame(height: (tight ? 35 : 38) * s)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }

    private func block(_ b: SmallPlan.Block, _ s: CGFloat, tight: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(b.item.title)
                .font(.system(size: b.size * s, weight: .semibold))
                .lineLimit(b.lines)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
                .frame(height: b.titleHeight * s)
            Text(b.item.when)
                .font(.system(size: 11 * s))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
                .frame(height: (tight ? 13 : 14) * s)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9 * s)
        .padding(.vertical, (tight ? 2 : 4) * s)
        .foregroundStyle(flat ? Color.primary : Color.white)
        .background {
            RoundedRectangle(cornerRadius: (tight ? 8 : 9) * s, style: .continuous)
                .fill(flat ? Color.primary.opacity(0.2) : color(b.item))
                .widgetAccentable()
        }
        .accessibilityElement(children: .combine)
    }

    /// "3 more", with a dot in the colour of each (five at most).
    private func others(_ list: [GlanceData.Upcoming], _ s: CGFloat) -> some View {
        HStack(spacing: 7 * s) {
            HStack(spacing: -4 * s) {
                ForEach(list.prefix(5)) { u in
                    Circle()
                        .fill(flat ? Color.primary.opacity(0.7) : color(u))
                        .frame(width: 11 * s, height: 11 * s)
                        .padding(1.5 * s)
                        .background(Circle().fill(ring))
                        .padding(-1.5 * s)
                }
            }
            Text(data.lang.strings.moreEvents(data.fmt.num(list.count)))
                .font(.system(size: 12 * s, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9 * s)
        .frame(height: 24 * s)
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

/// Which events the 2 x 2 widget shows, and how large their names are. Heights are for a widget of
/// 170 points; the names are measured in the size they are drawn in, as iOS spaces small letters wider.
private struct SmallPlan {
    struct Block: Identifiable {
        let item: GlanceData.Upcoming
        let size: CGFloat
        let lines: Int
        var id: String { item.id }
        var titleHeight: CGFloat { CGFloat(lines) * (size < 11 ? size + 3 : size < 13 ? 14 : 16) }
    }

    private(set) var tight = false
    private(set) var blocks: [Block] = []
    private(set) var others: [GlanceData.Upcoming] = []

    init(_ items: [GlanceData.Upcoming], scale: CGFloat) {
        guard let next = items.first else { return }
        if items.count <= 2 {
            let all = items.map { Self.fit($0, scale) }
            // 170 less the date (54), the margins (23) and what is between two blocks.
            if all.reduce(0, { $0 + $1.titleHeight + 22 }) + CGFloat(all.count - 1) * 4 <= 93 {
                blocks = all
                return
            }
        }
        if items.count == 3 {
            let all = items.compactMap { item in
                Self.size(item.title, [12, 11.5, 11], lines: 1, scale).map { Block(item: item, size: $0, lines: 1) }
            }
            if all.count == 3 {
                blocks = all
                tight = true
                return
            }
        }
        blocks = [Self.fit(next, scale)]
        tight = blocks[0].lines > 3 // the room for its fourth line
        others = Array(items.dropFirst())
    }

    /// One line, or two, smaller if needed; three or four only for a name that is still longer. A name
    /// has at most 80 characters; if they are wide, minimumScaleFactor makes them smaller still.
    private static func fit(_ item: GlanceData.Upcoming, _ scale: CGFloat) -> Block {
        if size(item.title, [13], lines: 1, scale) != nil { return Block(item: item, size: 13, lines: 1) }
        if let s = size(item.title, [13, 12, 11, 10], lines: 2, scale) { return Block(item: item, size: s, lines: 2) }
        if let s = size(item.title, [11, 10, 9], lines: 3, scale) { return Block(item: item, size: s, lines: 3) }
        return Block(item: item, size: 9, lines: 4)
    }

    /// The first of the sizes at which the name fits in the lines without breaking a word.
    private static func size(_ name: String, _ sizes: [CGFloat], lines: Int, _ scale: CGFloat) -> CGFloat? {
        // The block's inside, less a point for rounding.
        let width = 132 * scale - 1
        return sizes.first { size in
            let font = PlatformFont.systemFont(ofSize: size * scale, weight: .semibold)
            func box(_ text: String, _ width: CGFloat) -> CGRect {
                NSAttributedString(string: text, attributes: [.font: font]).boundingRect(
                    with: CGSize(width: width, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            }
            let far = CGFloat(100_000)
            guard name.split(separator: " ").allSatisfy({ box(String($0), far).width <= width }) else { return false }
            let one = box(name, far)
            if lines == 1 { return one.width <= width }
            return (box(name, width).height / max(one.height, 1)).rounded() <= CGFloat(lines)
        }
    }
}
