import GahshomarKit
import SwiftUI
import TipKit

/// The first-run tour: TipKit tips, one per step, each pointing at exactly the control its text
/// names (the same steps as the web app's tour). It opens once on the first launch and again from
/// Settings > Help.
@MainActor
@Observable
final class Tour {
    private(set) var step: TourStep?
    /// A new run gets new tip ids, so tips TipKit already closed can show again.
    private(set) var run = 0

    /// On the iPhone's layout "Add to My Calendar" is in the ⋯ menu.
    var exportInMenu = false

    func text(_ s: TourStep, _ t: Strings) -> TourText {
        s == .export && exportInMenu ? TourText(title: t.tour(s).title, body: t.tourExportInMenu) : t.tour(s)
    }

    /// Set by end(), so a step still on its way does not open after the tour was skipped.
    private var ended = false

    func start() {
        run += 1
        ended = false
        step = TourStep.allCases.first
    }

    /// Closes this step's tip, then opens the next one once the closing popover is gone: iOS 18
    /// silently drops a popover presented while another is still going away, and the tour stopped.
    func next() {
        guard let s = step else { return }
        step = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            // Skipped or restarted meanwhile: leave it.
            guard step == nil, !ended else { return }
            step = TourStep(rawValue: s.rawValue + 1)
        }
    }

    func end() {
        ended = true
        step = nil
    }

    /// The tip to show on the control for `s`, or nil while another step is showing.
    func tip(_ s: TourStep, _ t: Strings) -> TourTip? {
        step == s ? TourTip(step: s, run: run, t: t, tour: self, text: text(s, t)) : nil
    }
}

struct TourTip: Tip {
    let step: TourStep
    let run: Int
    let t: Strings
    let tour: Tour

    var id: String { "tour.\(run).\(step.rawValue)" }
    let text: TourText
    var title: Text { Text(text.title) }
    var message: Text? { Text(text.body) }
    var actions: [Action] {
        let last = step == TourStep.allCases.last
        let tour = tour
        let next = Action(id: "next", title: last ? t.tourDone : t.tourNext) { Task { @MainActor in tour.next() } }
        let skip = Action(id: "skip", title: t.tourSkip) { Task { @MainActor in tour.end() } }
        if last { return [next] }
        // iOS 26 stacks the buttons and fills the first one: that has to be Next, not Skip.
        if #available(iOS 26, *) { return [next, skip] }
        return [skip, next]
    }
}

extension View {
    /// Shows the tour's tip for `step` on this view while that step is current.
    @ViewBuilder
    func tourTip(_ step: TourStep, _ tour: Tour, _ t: Strings, arrow: Edge = .top) -> some View {
        let tip = tour.tip(step, t)
        Group {
            if #available(iOS 18.4, *) {
                popoverTip(tip, arrowEdge: arrow)
            } else {
                // Before iOS 18.4: the same tip in a plain popover. Closing it (tapping outside)
                // ends the tour.
                let shown = Binding(get: { tip != nil }, set: { if !$0, tour.step == step { tour.end() } })
                popover(isPresented: shown, arrowEdge: arrow) {
                    // The adaptation sits outside the `if`: inside it, iOS showed the tip as a sheet.
                    Group { if let tip { TipView(tip).frame(width: 320) } }
                        .presentationCompactAdaptation(.popover)
                }
            }
        }
        .task(id: tip?.id) { await endWhenClosed(tip, step, tour) }
    }
}

/// The tour's tip for `step` in the layout (not a popover), with its arrow pointing up at the
/// view above it (or down, with `arrow: .bottom`), while that step is current.
struct InlineTourTip: View {
    let step: TourStep
    let tour: Tour
    let t: Strings
    var arrow: Edge = .top

    var body: some View {
        let tip = tour.tip(step, t)
        Group { if let tip { TipView(tip, arrowEdge: arrow) } }
            .task(id: tip?.id) { await endWhenClosed(tip, step, tour) }
    }
}

/// The tip's X closes it in TipKit; then the tour ends too instead of waiting on a step that no
/// longer shows.
@MainActor
private func endWhenClosed(_ tip: TourTip?, _ step: TourStep, _ tour: Tour) async {
    guard let tip else { return }
    var seen = false
    for await show in tip.shouldDisplayUpdates {
        if show { seen = true } else if seen {
            if tour.step == step { tour.end() }
            return
        }
    }
}
