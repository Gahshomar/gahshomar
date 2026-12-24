import GahshomarKit
import SwiftUI
import TipKit

/// The first-run tour: TipKit tips, one per step, each on exactly the control its text names (the
/// same steps as the other apps). On the Mac, Settings is in the app menu (⌘,) rather than a
/// button, so the tour ends at the pinned dates. It opens once on the first launch and again from
/// Help > Show the tour again.
@MainActor
@Observable
final class Tour {
    nonisolated static let steps: [TourStep] = TourStep.allCases.filter { $0 != .settings }

    private(set) var step: TourStep?
    /// A new run gets new tip ids, so tips TipKit already closed can show again.
    private(set) var run = 0

    func start() {
        run += 1
        step = Self.steps.first
    }

    func next() {
        guard let s = step, let i = Self.steps.firstIndex(of: s) else { return }
        step = i + 1 < Self.steps.count ? Self.steps[i + 1] : nil
    }

    func end() { step = nil }

    func tip(_ s: TourStep, _ t: Strings) -> TourTip? {
        step == s ? TourTip(step: s, run: run, t: t, tour: self) : nil
    }
}

struct TourTip: Tip {
    let step: TourStep
    let run: Int
    let t: Strings
    let tour: Tour

    var id: String { "tour.\(run).\(step.rawValue)" }
    var title: Text { Text(MacWords.tour(step, t).title) }
    var message: Text? { Text(MacWords.tour(step, t).body) }
    var actions: [Action] {
        let last = step == Tour.steps.last
        let tour = tour
        let next = Action(id: "next", title: last ? t.tourDone : t.tourNext) { Task { @MainActor in tour.next() } }
        let skip = Action(id: "skip", title: t.tourSkip) { Task { @MainActor in tour.end() } }
        return last ? [next] : [next, skip] // macOS 26 fills the first button
    }
}

/// Where the Mac words a step differently: you click rather than tap, and there is no swiping a month.
enum MacWords {
    /// The steps after saving the file. On a Mac there is nothing to share or tap for Apple Calendar.
    static func exportSteps(_ t: Strings) -> [(String, String)] {
        let apple = t.app == AppLang.fa.strings.app
            ? "فایل ذخیره‌شده را باز کنید و تقویمی برگزینید."
            : "Open the saved file and choose a calendar."
        return [(t.exportSteps[0].0, apple)] + t.exportSteps.dropFirst()
    }

    static func tour(_ s: TourStep, _ t: Strings) -> (title: String, body: String) {
        let fa = t.app == AppLang.fa.strings.app
        switch s {
        case .month:
            return fa
                ? (title: t.tour(s).title, body: "روی ماه یا سال کلیک کنید تا یک‌راست به هر ماه یا سالی بروید.")
                : (title: t.tour(s).title, body: "Click the month or the year to jump straight to any month or year.")
        case .grid:
            return fa
                ? (title: t.tour(s).title, body: "روی هر روزی کلیک کنید تا برگزیده شود. کلیدهای پیکان هم روز را جابه‌جا می‌کنند.")
                : (title: t.tour(s).title, body: "Click any day to select it. The arrow keys move the selection too.")
        case .other:
            return fa
                ? (title: t.tour(s).title, body: "همین روز در تقویم دیگر. روی آن کلیک کنید تا ماه به همان تقویم نشان داده شود.")
                : (title: t.tour(s).title, body: "The same day in the other calendar. Click it to switch the month to that calendar.")
        case .events:
            return fa
                ? (title: t.tour(s).title, body: "رویدادهای همین روز و سپس آنچه در پیش است: رویدادهای سالانهٔ شما و مناسبت‌ها، با شمار روزها تا هر کدام. برای ویرایش، روی رویداد خودتان کلیک کنید.")
                : (title: t.tour(s).title, body: "This day’s events, then what comes next: your yearly events and cultural occasions, counted in days. Click one of your events to change it.")
        default:
            return (t.tour(s).title, t.tour(s).body)
        }
    }
}

extension View {
    /// Shows the tour's tip for `step` on this view while that step is current. Closing the tip
    /// with its × ends the tour.
    func tourTip(_ step: TourStep, _ tour: Tour, _ t: Strings, arrow: Edge = .top) -> some View {
        let tip = tour.tip(step, t)
        return Group {
            if #available(macOS 15.4, *) {
                popoverTip(tip, arrowEdge: arrow)
            } else {
                // Before macOS 15.4: the same tip in a plain popover. Closing it ends the tour.
                let shown = Binding(get: { tip != nil }, set: { if !$0, tour.step == step { tour.end() } })
                popover(isPresented: shown, arrowEdge: arrow) {
                    if let tip { TipView(tip).frame(width: 320) }
                }
            }
        }
        .task(id: tip?.id) {
            guard let tip else { return }
            var seen = false
            for await show in tip.shouldDisplayUpdates {
                if show { seen = true } else if seen {
                    if tour.step == step { tour.end() }
                    return
                }
            }
        }
    }
}
