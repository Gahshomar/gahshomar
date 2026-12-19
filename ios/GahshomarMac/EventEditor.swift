import GahshomarKit
import SwiftUI

/// New or changed yearly event, as a sheet. Events repeat every year on a Persian date (one restored
/// from a backup may be on a Gregorian date). The core decides what is valid.
struct EventEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let original: YearlyEvent
    let isNew: Bool

    @State private var title = ""
    @State private var month: Int
    @State private var day: Int
    @State private var yearText: String
    @State private var alarm: Int8
    @State private var note: String
    @State private var error: String?
    @State private var monthsOpen = false
    @State private var confirmDelete = false
    @FocusState private var titleFocused: Bool

    init(event: YearlyEvent, isNew: Bool) {
        original = event
        self.isNew = isNew
        _month = State(initialValue: Int(event.month))
        _day = State(initialValue: Int(event.day))
        _yearText = State(initialValue: event.year.map(String.init) ?? "")
        _alarm = State(initialValue: event.alarm)
        _note = State(initialValue: event.note)
    }

    private var draft: YearlyEvent {
        var e = original
        e.title = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "-" : title
        e.month = UInt8(month)
        e.day = UInt8(min(day, maxDays))
        let digits = normalizeDigits(s: yearText).filter(\.isNumber)
        e.year = digits.isEmpty ? nil : Int32(digits.prefix(6))
        e.alarm = alarm
        e.note = note
        return e
    }

    private var maxDays: Int { Int(maxMonthLength(calendar: original.calendar, month: UInt8(month))) }

    var body: some View {
        let t = model.t, f = model.fmt
        let problem = model.validate(draft)
        VStack(alignment: .leading, spacing: 0) {
            Text(isNew ? t.newEvent : t.editEvent)
                .font(.headline)
                .padding([.horizontal, .top], 20)
            Form {
                Section {
                    TextField(t.titleLabel, text: $title, prompt: Text(t.titlePlaceholder))
                        .focused($titleFocused)
                        .accessibilityIdentifier("eventTitle")
                } footer: {
                    if let error { Text(error).foregroundStyle(.red).accessibilityIdentifier("eventError") }
                }
                Section {
                    Picker(t.dayLabel, selection: $day) {
                        ForEach(1...maxDays, id: \.self) { Text(f.num($0)).tag($0) }
                    }
                    .accessibilityIdentifier("eventDay")
                    LabeledContent(t.monthLabel) {
                        Button {
                            monthsOpen.toggle()
                        } label: {
                            HStack(spacing: 4) {
                                Text(f.monthName(original.calendar, month))
                                Image(systemName: "chevron.up.chevron.down").font(.caption2)
                            }
                        }
                        .accessibilityIdentifier("eventMonth")
                        .popover(isPresented: $monthsOpen, arrowEdge: .bottom) {
                            MonthPickerGrid(calendar: original.calendar, selected: month) { n in
                                month = n
                                monthsOpen = false
                            }
                        }
                    }
                    TextField(t.yearLabel, text: $yearText, prompt: Text(f.digits("1371")))
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("eventYear")
                } header: {
                    Text(t.repeatsOn)
                } footer: {
                    Text(problem == .badYear ? t.badYear : t.yearHint)
                        .foregroundStyle(problem == .badYear ? Color.red : Color.secondary)
                }
                Section {
                    Picker(t.reminder, selection: $alarm) {
                        ForEach([Int8(-1), 0, 1, 3, 7], id: \.self) { a in Text(t.alarms[a] ?? "").tag(a) }
                    }
                    .accessibilityIdentifier("eventReminder")
                } footer: {
                    Text(t.reminderFooter).foregroundStyle(.secondary)
                }
                Section(t.note) {
                    TextField(t.note, text: $note, axis: .vertical)
                        .lineLimit(2...4)
                        .labelsHidden()
                        .accessibilityIdentifier("eventNote")
                }
                if problem == nil || problem == .emptyTitle { preview(t, f) }
            }
            .formStyle(.grouped)
            .scrollDisabled(false)
            HStack {
                if !isNew {
                    Button(t.delete, role: .destructive) { confirmDelete = true }
                        .accessibilityIdentifier("deleteEvent")
                }
                Spacer()
                Button(t.cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("cancel")
                Button(t.save) { save(t) }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("save")
            }
            .padding(20)
        }
        .frame(width: 460, height: 620)
        .onAppear {
            if !isNew { title = model.fmt.title(original) }
            yearText = model.fmt.digits(yearText) // Persian digits in the Persian interface
            titleFocused = true
        }
        .confirmationDialog(t.delete + "?", isPresented: $confirmDelete) {
            Button(t.delete, role: .destructive) {
                model.deleteEvent(original.id)
                dismiss()
            }
            .accessibilityIdentifier("confirmDelete")
            Button(t.cancel, role: .cancel) {}
        }
    }

    private func preview(_ t: Strings, _ f: Fmt) -> some View {
        let occ = model.preview(draft)
        let g = { (o: Occurrence) in f.weekday(o.date, short: true) + " " + f.long(o.date, .gregorian) }
        return Section {
            if let first = occ.first {
                let age = f.years(first.ordinal)
                VStack(alignment: .leading, spacing: 4) {
                    Text(t.next + ": " + g(first) + (age.isEmpty ? "" : f.sep + age)).fontWeight(.semibold)
                    if occ.count > 1 {
                        Text(t.then + ": " + occ.dropFirst().map(g).joined(separator: f.sep)).foregroundStyle(.secondary)
                    }
                    if original.calendar == .persian && month == 12 && day == 30 {
                        Text(t.clamp).foregroundStyle(.secondary)
                    }
                }
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("eventPreview")
            }
        }
    }

    private func save(_ t: Strings) {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            error = t.needTitle
            titleFocused = true
            return
        }
        var e = draft
        e.title = title
        switch model.saveEvent(e, original: isNew ? nil : original) {
        case nil: dismiss()
        case .emptyTitle?: error = t.needTitle
        case .badYear?: error = t.badYear
        default: error = t.badEvent
        }
    }
}
