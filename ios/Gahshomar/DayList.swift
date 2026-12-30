import GahshomarKit
import SwiftUI

/// The selected day in both calendars, then one list: that day's events and occasions, then what
/// follows it in the next 60 days, counted in days from the selected day.
struct DayList: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour
    let edit: (YearlyEvent) -> Void

    var body: some View {
        let t = model.t, f = model.fmt, sel = model.selected, cal = model.cal
        let rows = model.dayRows
        VStack(spacing: 0) {
            header(t, f, sel, cal)
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 2)
            if let note = model.dateNote {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .accessibilityIdentifier("dateNote")
            }
            ScrollViewReader { proxy in
                List {
                    Section {
                        if rows.isEmpty {
                            Text(t.noUpcoming).foregroundStyle(.secondary)
                        }
                        ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                            DayRowView(row: r, edit: edit)
                                .id(i == 0 ? "first" : r.id)
                            // The first-run example explains itself right under its row.
                            if let id = r.eventId, model.event(id)?.sample == true {
                                SampleNote()
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
                // A new list after a language change: reused rows otherwise keep the old
                // direction and draw mirrored text.
                .id(model.prefs.lang)
                .contentMargins(.top, 6, for: .scrollContent)
                .onChange(of: sel) { _, _ in proxy.scrollTo("first", anchor: .top) }
                .accessibilityIdentifier("dayList")
                .tourTarget(.events, tour)
            }
        }
    }

    /// The selected date, the other calendar's date and Pin on one line; when they do not fit (large
    /// text, narrow windows) Pin moves under the dates and the dates wrap instead of being cut.
    /// One copy of each view (a layout, not ViewThatFits), so the tour points at the one on screen.
    private func header(_ t: Strings, _ f: Fmt, _ sel: String, _ cal: CalendarKind) -> some View {
        DayHeaderLayout {
            dates(t, f, sel, cal, oneLine: false)
            pin(t)
        }
    }

    private func dates(_ t: Strings, _ f: Fmt, _ sel: String, _ cal: CalendarKind, oneLine: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(f.weekday(sel) + f.sep + f.long(sel, cal))
                .font(.headline)
                .lineLimit(oneLine ? 1 : nil)
                .fixedSize(horizontal: false, vertical: !oneLine)
                .foregroundStyle(.primary)
                .accessibilityIdentifier("selectedDay")
                .tourTarget(.day, tour)
            Button {
                withAnimation { model.setCalendar(cal.other) }
            } label: {
                Text(f.long(sel, cal.other))
                    .font(.subheadline)
                    .lineLimit(oneLine ? 1 : nil)
                    .multilineTextAlignment(.leading)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(f.calName(cal.other) + f.sep + f.long(sel, cal.other))
            .accessibilityIdentifier("otherDate")
            .tourTarget(.other, tour)
        }
    }

    private func pin(_ t: Strings) -> some View {
        Button {
            model.togglePin()
        } label: {
            Label(model.isPinned ? t.unpin : t.pin, systemImage: model.isPinned ? "pin.slash" : "pin")
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .accessibilityIdentifier("pinButton")
        .tourTarget(.pin, tour)
    }
}

/// One row of the selected day's list: a colour dot, title, dates, and the count of days.
struct DayRowView: View {
    @Environment(AppModel.self) private var model
    let row: DayRow
    let edit: (YearlyEvent) -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let r = row
        let count = Text(r.countdown)
            .font(.caption.weight(r.soon ? .semibold : .regular))
            .foregroundStyle(r.soon ? Color.accentColor : .secondary)
        let content = HStack(spacing: 10) {
            Circle()
                .fill(r.kind == .event ? Color.orange : Color.purple)
                .frame(width: 8, height: 8)
            DayRowLayout(countUnder: textSize.isAccessibilitySize) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(r.title).foregroundStyle(.primary)
                    if !r.subtitle.isEmpty {
                        Text(r.subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
                count
                // Only measured: the title's words, one under the other.
                VStack {
                    ForEach(Array(r.title.split(separator: " ").enumerated()), id: \.offset) { Text($0.element).lineLimit(1) }
                }
                .hidden()
            }
        }
        if let id = r.eventId, let ev = model.event(id) {
            Button { edit(ev) } label: { content.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("row-\(id)")
        } else {
            content
        }
    }
}

/// Under the first-run example event: what it is for, and a way to remove it.
struct SampleNote: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.t.sample).font(.footnote).foregroundStyle(.secondary)
            Button(model.t.removeSample) { withAnimation { model.removeSamples() } }
                .font(.footnote)
                .buttonStyle(.borderless)
                .accessibilityIdentifier("removeSample")
        }
    }
}

/// Three subviews: a title with its dates, the count of days, and the title's words, which are not shown.
/// The count is beside the title where the title's longest word has room, else under it: a narrow column
/// split "Sepandarmazgan" (iPad, 2026-12-25). At the accessibility text sizes it is always under it.
private struct DayRowLayout: Layout {
    let countUnder: Bool
    private let gap: CGFloat = 16

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        frames(proposal.width, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let f = frames(bounds.width, subviews)
        for (view, r) in zip(subviews, f.rects) {
            view.place(at: CGPoint(x: bounds.minX + r.minX, y: bounds.minY + r.minY), proposal: ProposedViewSize(r.size))
        }
        subviews.last?.place(at: bounds.origin, proposal: .unspecified)
    }

    private func frames(_ proposed: CGFloat?, _ s: Subviews) -> (size: CGSize, rects: [CGRect]) {
        guard s.count == 3 else { return (.zero, []) }
        let count = s[1].sizeThatFits(.unspecified)
        let ideal = s[0].sizeThatFits(.unspecified)
        var width = ideal.width + gap + count.width
        if let proposed, proposed.isFinite { width = proposed }
        let word = s[2].sizeThatFits(.unspecified).width
        if !countUnder, word + gap + count.width <= width {
            let text = s[0].sizeThatFits(ProposedViewSize(width: width - gap - count.width, height: nil))
            let h = max(text.height, count.height)
            return (CGSize(width: width, height: h), [
                CGRect(x: 0, y: (h - text.height) / 2, width: width - gap - count.width, height: text.height),
                CGRect(x: width - count.width, y: (h - count.height) / 2, width: count.width, height: count.height),
            ])
        }
        let text = s[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let under = s[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
        return (CGSize(width: width, height: text.height + 1 + under.height), [
            CGRect(x: 0, y: 0, width: width, height: text.height),
            CGRect(x: 0, y: text.height + 1, width: under.width, height: under.height),
        ])
    }
}

/// Two subviews, the dates and Pin: side by side when the dates fit whole on the line beside Pin,
/// else Pin under the dates (leading), the dates wrapping to the full width.
private struct DayHeaderLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        frames(proposal.width, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, r) in zip(subviews, frames(bounds.width, subviews).rects) {
            view.place(at: CGPoint(x: bounds.minX + r.minX, y: bounds.minY + r.minY), proposal: ProposedViewSize(r.size))
        }
    }

    private func frames(_ width: CGFloat?, _ s: Subviews) -> (size: CGSize, rects: [CGRect]) {
        guard s.count == 2 else { return (.zero, []) }
        let pin = s[1].sizeThatFits(.unspecified)
        let ideal = s[0].sizeThatFits(.unspecified)
        let w = width ?? (ideal.width + 12 + pin.width)
        if ideal.width + 12 + pin.width <= w {
            let h = max(ideal.height, pin.height)
            return (CGSize(width: w, height: h), [
                CGRect(x: 0, y: (h - ideal.height) / 2, width: ideal.width, height: ideal.height),
                CGRect(x: w - pin.width, y: (h - pin.height) / 2, width: pin.width, height: pin.height),
            ])
        }
        let d = s[0].sizeThatFits(ProposedViewSize(width: w, height: nil))
        return (CGSize(width: w, height: d.height + 6 + pin.height), [
            CGRect(x: 0, y: 0, width: w, height: d.height),
            CGRect(x: 0, y: d.height + 6, width: pin.width, height: pin.height),
        ])
    }
}
