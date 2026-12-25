import GahshomarKit
import SwiftUI

/// New or changed yearly event. Events repeat every year on a Persian date (one restored from a
/// backup may be on a Gregorian date). The core decides what is valid.
struct EventEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let original: YearlyEvent
    let isNew: Bool

    @State private var title: String
    @State private var month: Int
    @State private var day: Int
    @State private var yearText: String
    @State private var alarm: Int8
    @State private var note: String
    @State private var error: String?
    @State private var monthsOpen = false
    @FocusState private var titleFocused: Bool

    init(event: YearlyEvent, isNew: Bool) {
        original = event
        self.isNew = isNew
        _title = State(initialValue: "")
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

    /// Puts the keyboard away first: above it there is no room for all twelve months.
    private func openMonths() {
        let typing = UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        Task { @MainActor in
            if typing { try? await Task.sleep(for: .milliseconds(400)) }
            monthsOpen = true
        }
    }

    var body: some View {
        let t = model.t, f = model.fmt
        let problem = model.validate(draft)
        NavigationStack {
            Form {
                Section {
                    TextField(t.titlePlaceholder, text: $title)
                        .focused($titleFocused)
                        .accessibilityIdentifier("eventTitle")
                } footer: {
                    if let error { Text(error).foregroundStyle(.red) }
                }

                Section {
                    Picker(t.dayLabel, selection: $day) {
                        ForEach(1...maxDays, id: \.self) { Text(f.num($0)).tag($0) }
                    }
                    .accessibilityIdentifier("eventDay")
                    LabeledContent(t.monthLabel) {
                        Button {
                            openMonths()
                        } label: {
                            HStack(spacing: 4) {
                                Text(f.monthName(original.calendar, month))
                                Image(systemName: "chevron.up.chevron.down").font(.caption)
                            }
                        }
                        .accessibilityIdentifier("eventMonth")
                        .popover(isPresented: $monthsOpen, arrowEdge: .top) {
                            MonthPickerGrid(calendar: original.calendar, selected: month) { n in
                                month = n
                                monthsOpen = false
                            }
                            .presentationCompactAdaptation(.popover)
                            .inLanguage(model.prefs.lang)
                        }
                    }
                    LabeledContent(t.yearLabel) {
                        TextField(f.digits("1371"), text: $yearText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("eventYear")
                    }
                } header: {
                    Text(t.repeatsOn)
                } footer: {
                    Text(problem == .badYear ? t.badYear : t.yearHint)
                        .foregroundStyle(problem == .badYear ? Color.red : Color.secondary)
                }

                Section {
                    Picker(t.reminder, selection: $alarm) {
                        ForEach([Int8(-1), 0, 1, 3, 7], id: \.self) { a in
                            Text(t.alarms[a] ?? "").tag(a)
                        }
                    }
                    .accessibilityIdentifier("eventReminder")
                } footer: {
                    Text(t.reminderFooter)
                }

                Section(t.note) {
                    TextField(t.note, text: $note, axis: .vertical)
                        .lineLimit(2...5)
                        .accessibilityIdentifier("eventNote")
                }

                if problem == nil || problem == .emptyTitle {
                    preview(t, f)
                }

                if !isNew {
                    Section {
                        Button(t.delete, role: .destructive) {
                            model.deleteEvent(original.id)
                            dismiss()
                        }
                        .accessibilityIdentifier("deleteEvent")
                    }
                }
            }
            .navigationTitle(isNew ? t.newEvent : t.editEvent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Shrinks between the buttons at large text sizes, where iOS cuts its own title with "…".
                ToolbarItem(placement: .principal) {
                    Text(isNew ? t.newEvent : t.editEvent).font(.headline).lineLimit(1).minimumScaleFactor(0.5)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(t.cancel) { dismiss() }.accessibilityIdentifier("cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(t.save) { save(t) }
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("save")
                }
            }
            .onAppear {
                if !isNew { title = model.fmt.title(original) }
                yearText = model.fmt.digits(yearText) // Persian digits in the Persian UI
                if isNew { titleFocused = true }
            }
        }
    }

    private func preview(_ t: Strings, _ f: Fmt) -> some View {
        let occ = model.preview(draft)
        let g = { (o: Occurrence) in f.weekday(o.date, short: true) + " " + f.long(o.date, .gregorian) }
        return Section {
            if let first = occ.first {
                let age = f.years(first.ordinal)
                VStack(alignment: .leading, spacing: 4) {
                    Text(t.next + ": " + g(first) + (age.isEmpty ? "" : f.sep + age))
                        .font(.footnote.weight(.semibold))
                    if occ.count > 1 {
                        Text(t.then + ": " + occ.dropFirst().map(g).joined(separator: f.sep))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    if original.calendar == .persian && month == 12 && day == 30 {
                        Text(t.clamp).font(.footnote).foregroundStyle(.secondary)
                    }
                }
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
