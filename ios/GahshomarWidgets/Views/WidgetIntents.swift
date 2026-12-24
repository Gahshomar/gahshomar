import AppIntents
import GahshomarKit
import WidgetKit

// The large widget's buttons. Each changes the shown month in the shared store; WidgetKit then
// redraws the widget. Built into the app too, which runs them for its widget gallery.

private func change(_ f: (inout WidgetMonth, String) -> Void) {
    // The UI tests' fixed day (a launch argument of the app; never set in the widget itself).
    let today = UserDefaults.standard.string(forKey: "GahshomarToday") ?? AppModel.localToday()
    let store = DefaultsStore(Shared.defaults)
    var w = WidgetMonth.load(store, today: today)
    f(&w, today)
    w.save(store)
}

struct WidgetStepIntent: AppIntent {
    static let title: LocalizedStringResource = "Previous or next month"
    static let isDiscoverable = false
    @Parameter(title: "Step") var delta: Int
    init() {}
    init(_ delta: Int) { self.delta = delta }
    func perform() async throws -> some IntentResult { change { w, _ in w.step(delta) }; return .result() }
}

struct WidgetTodayIntent: AppIntent {
    static let title: LocalizedStringResource = "Today"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult { change { w, today in w.goToday(today) }; return .result() }
}

struct WidgetCalendarIntent: AppIntent {
    static let title: LocalizedStringResource = "Persian or Gregorian"
    static let isDiscoverable = false
    @Parameter(title: "Persian") var persian: Bool
    init() {}
    init(persian: Bool) { self.persian = persian }
    func perform() async throws -> some IntentResult { change { w, _ in w.setCalendar(persian: persian) }; return .result() }
}

struct WidgetDayIntent: AppIntent {
    static let title: LocalizedStringResource = "Show a day"
    static let isDiscoverable = false
    @Parameter(title: "Day") var day: String
    init() {}
    init(_ day: String) { self.day = day }
    func perform() async throws -> some IntentResult { change { w, _ in w.select(day) }; return .result() }
}

struct WidgetMonthsIntent: AppIntent {
    static let title: LocalizedStringResource = "Show the months"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult { change { w, _ in w.showMonths() }; return .result() }
}

struct WidgetPickMonthIntent: AppIntent {
    static let title: LocalizedStringResource = "Show a month"
    static let isDiscoverable = false
    @Parameter(title: "Month") var month: Int
    init() {}
    init(_ month: Int) { self.month = month }
    func perform() async throws -> some IntentResult { change { w, _ in w.pick(month) }; return .result() }
}
