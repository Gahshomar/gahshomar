/// Which events the 2 x 2 widget shows, and in which type (qa/decisions.yml small-widget-coming-up): as many
/// as fit whole, three at most, and the others counted in a line above them. A name that is too long costs an
/// event, never letters. All lengths are for a widget of 170 points.
public struct SmallPlan {
    /// The type and the spaces of the widget.
    public struct Style: Equatable, Sendable {
        /// The names' and the dates' size, and the height of their lines.
        public let title, titleLine, when, whenLine: Double
        /// Inside a block, over and under its text; between two blocks; its corners.
        public let padding, gap, corner: Double
        /// Inside a block, before and after its text. San Francisco's small letters stand wider apart, so
        /// the smallest type gets more of the block ("Baba Bozorg’s memorial" needs 131 to 137 points).
        public let inset: Double
        /// The widget's margins, and the heights of the weekday and of the date under it.
        public let top, bottom, weekday, date: Double

        /// What the margins and the date leave for the events.
        var room: Double { 170 - top - bottom - weekday - date }
        /// The width of a line in a block.
        var width: Double { 150 - 2 * inset }

        public static let normal = Style(title: 13, titleLine: 16, when: 11, whenLine: 14, padding: 4, gap: 4, corner: 9, inset: 9,
                                         top: 13, bottom: 10, weekday: 16, date: 38)
        public static let tight = Style(title: 12, titleLine: 14, when: 11, whenLine: 13, padding: 2, gap: 3, corner: 8, inset: 9,
                                        top: 10, bottom: 8, weekday: 15, date: 35)
        public static let small = Style(title: 11, titleLine: 12.5, when: 10, whenLine: 11.5, padding: 1.5, gap: 2, corner: 8, inset: 6,
                                        top: 10, bottom: 8, weekday: 15, date: 35)
    }

    public struct Block: Identifiable {
        public let item: GlanceData.Upcoming
        public let size: Double
        public let lines: Int
        public let titleHeight: Double
        public var id: String { item.id }
    }

    /// The height of the line that counts the others.
    public static let othersHeight = 18.0

    public private(set) var style = Style.normal
    public private(set) var blocks: [Block] = []
    public private(set) var others: [GlanceData.Upcoming] = []

    /// `lines`: how many lines a name takes in a type size and a width, or nil when one of its words is wider than a line.
    public init(_ items: [GlanceData.Upcoming], lines: (String, Double, Double) -> Int?) {
        guard let next = items.first else { return }
        for count in stride(from: min(items.count, 3), through: 1, by: -1) {
            let all = count == items.count
            for style in all && count < 3 ? [Style.normal, .tight, .small] : [.tight, .small] {
                let blocks = items.prefix(count).compactMap { item in
                    lines(item.title, style.title, style.width).map {
                        Block(item: item, size: style.title, lines: $0, titleHeight: Double($0) * style.titleLine)
                    }
                }
                guard blocks.count == count else { continue }
                // Three blocks in the smallest type would be too much to read with a name in two lines.
                if count == 3, blocks.contains(where: { $0.lines > 1 }) { continue }
                let height = blocks.reduce(0) { $0 + $1.titleHeight + style.whenLine + 2 * style.padding }
                    + Double(count - 1) * style.gap + (all ? 0 : Self.othersHeight + style.gap)
                if height <= style.room {
                    self.style = style
                    self.blocks = blocks
                    others = Array(items.dropFirst(count))
                    return
                }
            }
        }
        // The next event alone has no room, or a word that is wider than the widget: its type gets smaller.
        style = items.count == 1 ? .normal : .tight
        let size = [10.0, 9].first { (lines(next.title, $0, style.width) ?? 5) <= 4 } ?? 9
        let count = min(lines(next.title, size, style.width) ?? 4, 4)
        blocks = [Block(item: next, size: size, lines: count, titleHeight: Double(count) * (size + 3))]
        others = Array(items.dropFirst())
    }
}
