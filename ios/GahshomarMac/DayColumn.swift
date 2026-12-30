import GahshomarKit
import SwiftUI

/// The selected day: weekday, the date in the month's calendar, the same day in the other one
/// (click it to switch), Pin, then what is on that day and coming up after it, and at the bottom
/// New Yearly Event and Add to My Calendar.
struct DayColumn: View {
    @Environment(AppModel.self) private var model
    @Environment(Tour.self) private var tour
    @Environment(WindowState.self) private var ui

    var body: some View {
        let t = model.t, f = model.fmt, sel = model.selected, cal = model.cal
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.weekday(sel)).foregroundStyle(.secondary)
                        Text(f.long(sel, cal))
                            .font(.title.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("selectedDay")
                    }
                    .tourTarget(.day, tour)
                    Button {
                        withAnimation { model.setCalendar(cal.other) }
                    } label: {
                        Text(f.long(sel, cal.other))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .buttonStyle(.plain)
                    .help(f.calName(cal.other))
                    .accessibilityLabel(f.calName(cal.other) + f.sep + f.long(sel, cal.other))
                    .accessibilityIdentifier("otherDate")
                    .tourTarget(.other, tour)
                    if let note = model.dateNote {
                        Text(note)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("dateNote")
                    }
                    Button {
                        withAnimation { model.togglePin() }
                    } label: {
                        Label(model.isPinned ? t.unpin : t.pin, systemImage: model.isPinned ? "pin.slash" : "pin")
                    }
                    .accessibilityIdentifier("pinButton")
                    .tourTarget(.pin, tour)

                    Text(t.comingUp).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .padding(.top, 8)
                    let rows = model.dayRows
                    if rows.isEmpty {
                        Text(t.noUpcoming).foregroundStyle(.secondary)
                            .tourTarget(.events, tour)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                            DayRowView(row: r)
                                .modifier(TourTargetIf(on: i == 0, step: .events, tour: tour))
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("dayRows")
                    if model.listsSample {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(t.sample).font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Button(t.removeSample) { withAnimation { model.removeSamples() } }
                                .buttonStyle(.link)
                                .font(.caption)
                                .accessibilityIdentifier("removeSample")
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    ui.sheet = .editor(model.draftEvent(), isNew: true)
                } label: {
                    Label(t.newEvent, systemImage: "plus")
                }
                .accessibilityIdentifier("newEventSide")
                .tourTarget(.new, tour)
                Button {
                    ui.sheet = .export
                } label: {
                    Label(t.addToCalendar + "…", systemImage: "calendar.badge.plus")
                }
                .accessibilityIdentifier("export")
                .tourTarget(.export, tour)
            }
            .padding(16)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dayColumn")
    }
}

/// One row of what is coming: a coloured dot, the title, when, and the countdown. Click one of your
/// events to change it, or an occasion to show its day.
struct DayRowView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var ui
    let row: DayRow

    var body: some View {
        Button {
            if let id = row.eventId, let e = model.event(id) {
                ui.sheet = .editor(e, isNew: false)
            } else {
                withAnimation { model.select(row.date) }
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle().fill(row.kind == .event ? Color.orange : Color.purple).frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.title)
                    if !row.subtitle.isEmpty {
                        Text(row.subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                Text(row.countdown)
                    .font(.caption)
                    .foregroundStyle(row.soon ? Color.accentColor : Color.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("row-\(row.eventId ?? row.id)")
    }
}

struct TourTargetIf: ViewModifier {
    let on: Bool
    let step: TourStep
    let tour: Tour

    func body(content: Content) -> some View {
        if on { content.tourTarget(step, tour) } else { content }
    }
}
