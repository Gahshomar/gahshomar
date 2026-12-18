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

    func start() {
        run += 1
        step = TourStep.allCases.first
    }

    func next() {
        guard let s = step else { return }
        step = TourStep(rawValue: s.rawValue + 1)
    }

    func end() { step = nil }

    /// The tip to show on the control for `s`, or nil while another step is showing.
    func tip(_ s: TourStep, _ t: Strings) -> TourTip? {
        step == s ? TourTip(step: s, run: run, t: t) : nil
    }
}

struct TourTip: Tip {
    let step: TourStep
    let run: Int
    let t: Strings

    var id: String { "tour.\(run).\(step.rawValue)" }
    var title: Text { Text(t.tour(step).title) }
    var message: Text? { Text(t.tour(step).body) }
    var actions: [Action] {
        let last = step == TourStep.allCases.last
        return last
            ? [Action(id: "next", title: t.tourDone)]
            : [Action(id: "skip", title: t.tourSkip), Action(id: "next", title: t.tourNext)]
    }
}

extension View {
    /// Shows the tour's tip for `step` on this view while that step is current.
    func tourTip(_ step: TourStep, _ tour: Tour, _ t: Strings, arrow: Edge = .top) -> some View {
        popoverTip(tour.tip(step, t), arrowEdge: arrow) { action in
            if action.id == "next" { tour.next() } else { tour.end() }
        }
    }
}
