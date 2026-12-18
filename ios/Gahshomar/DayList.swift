import GahshomarKit
import SwiftUI

/// The selected day in both calendars, then one list: that day's events and occasions, then what
/// follows it in the next year, counted in days from the selected day.
struct DayList: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour
    let edit: (YearlyEvent) -> Void

    var body: some View {
        let t = model.t, f = model.fmt, sel = model.selected, cal = model.cal
        let rows = model.dayRows
        ScrollViewReader { proxy in
            List {
                Section {
                    if rows.isEmpty {
                        Text(t.noUpcoming).foregroundStyle(.secondary)
                    }
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                        row(r)
                            .id(i == 0 ? "top" : r.id)
                            .modifier(FirstRowTip(isFirst: i == 0, tour: tour, t: t))
                    }
                } header: {
                    header(t, f, sel, cal)
                        .id("header")
                } footer: {
                    if model.hasSamples {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(t.sample)
                            Button(t.removeSample) { withAnimation { model.removeSamples() } }
                                .font(.footnote)
                                .accessibilityIdentifier("removeSample")
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .contentMargins(.top, 4, for: .scrollContent)
            .onChange(of: sel) { _, _ in proxy.scrollTo("header", anchor: .top) }
            .accessibilityIdentifier("dayList")
        }
    }

    private func header(_ t: Strings, _ f: Fmt, _ sel: String, _ cal: CalendarKind) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(f.weekday(sel) + " · " + f.long(sel, cal))
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .accessibilityIdentifier("selectedDay")
                    .tourTip(.day, tour, t)
                Button {
                    withAnimation { model.setCalendar(cal.other) }
                } label: {
                    Text(f.calName(cal.other) + " · " + f.long(sel, cal.other))
                        .font(.subheadline)
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("otherDate")
                .tourTip(.other, tour, t)
            }
            Spacer(minLength: 4)
            Button {
                model.togglePin()
            } label: {
                Label(model.isPinned ? t.unpin : t.pin, systemImage: model.isPinned ? "pin.slash" : "pin")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .accessibilityIdentifier("pinButton")
            .tourTip(.pin, tour, t)
        }
        .textCase(nil)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private func row(_ r: DayRow) -> some View {
        let content = HStack(spacing: 10) {
            Circle()
                .fill(r.kind == .event ? Color.orange : Color.purple)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(r.title).foregroundStyle(.primary)
                if !r.subtitle.isEmpty {
                    Text(r.subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 6)
            Text(r.countdown)
                .font(.caption.weight(r.soon ? .semibold : .regular))
                .foregroundStyle(r.soon ? Color.accentColor : .secondary)
                .multilineTextAlignment(.trailing)
        }
        if let id = r.eventId, let ev = model.event(id) {
            Button { edit(ev) } label: { content }
                .accessibilityIdentifier("row-\(id)")
        } else {
            content
        }
    }
}

/// The "What's coming" step points at the first row of the list.
private struct FirstRowTip: ViewModifier {
    let isFirst: Bool
    let tour: Tour
    let t: Strings

    func body(content: Content) -> some View {
        if isFirst { content.tourTip(.events, tour, t) } else { content }
    }
}
