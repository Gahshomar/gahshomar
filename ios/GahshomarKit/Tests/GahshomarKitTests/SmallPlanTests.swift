import Testing
@testable import GahshomarKit

/// A letter is 0.55 of the type's size wide: near San Francisco semibold. A line of the block has 131 points.
private func lines(_ name: String, _ size: Double) -> Int? {
    let perLine = Int(131 / (size * 0.55))
    var count = 1, used = 0
    for word in name.split(separator: " ") {
        if word.count > perLine { return nil }
        if used > 0, used + 1 + word.count > perLine { count += 1; used = word.count } else { used += word.count + (used > 0 ? 1 : 0) }
    }
    return count
}

private func plan(_ names: String...) -> SmallPlan {
    SmallPlan(names.enumerated().map { .init(id: "\($0)", kind: .event, title: $1, when: "", days: $0) }, lines: lines)
}

/// The boards' cases (qa/decisions.yml small-widget-coming-up).
@Test func smallWidgetShowsAsManyEventsAsFit() {
    func shows(_ p: SmallPlan, _ blocks: Int, _ others: Int, _ style: SmallPlan.Style) -> Bool {
        p.blocks.count == blocks && p.others.count == others && p.style == style
    }
    let sara = "Sara’s birthday", short = "Tirgan", memorial = "Baba Bozorg’s memorial", wedding = "Mum and Dad’s wedding anniversary"
    #expect(shows(plan(), 0, 0, .normal))
    #expect(shows(plan(sara), 1, 0, .normal))
    #expect(shows(plan(sara, short), 2, 0, .normal))
    #expect(shows(plan(sara, sara, short), 3, 0, .tight))
    // Four: two, and "2 more"; one of the two may take two lines.
    #expect(shows(plan(sara, memorial, sara, short), 2, 2, .tight))
    #expect(plan(sara, memorial, sara, short).blocks.map(\.lines) == [1, 2])
    // Three with a long name: all of them, in smaller type. A longer one costs an event.
    #expect(shows(plan(sara, "Baba Bozorg memorial", short), 3, 0, .small))
    #expect(shows(plan(wedding, sara, short), 2, 1, .tight))
    // Two long names still both fit, in smaller type.
    #expect(shows(plan(wedding, wedding, wedding, wedding), 2, 2, .small))
}

@Test func smallWidgetNeverCutsAName() {
    let word = String(repeating: "m", count: 30), eighty = Array(repeating: "wedding", count: 10).joined(separator: " ")
    for names in [[eighty], [eighty, "Tirgan"], [eighty, "Tirgan", "Yalda", "Sadeh"], [word], [word, "Tirgan"], [eighty, eighty, eighty]] {
        let p = SmallPlan(names.enumerated().map { .init(id: "\($0)", kind: .event, title: $1, when: "", days: $0) }, lines: lines)
        #expect(!p.blocks.isEmpty && p.blocks.count + p.others.count == names.count)
        #expect(p.blocks.map(\.item.title) == Array(names.prefix(p.blocks.count)))
        // What is drawn is never higher than its room.
        let height = p.blocks.reduce(0) { $0 + $1.titleHeight + p.style.whenLine + 2 * p.style.padding }
            + Double(p.blocks.count - 1) * p.style.gap + (p.others.isEmpty ? 0 : SmallPlan.othersHeight + p.style.gap)
        #expect(height <= p.style.room)
    }
}
