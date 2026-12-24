import GahshomarKit
import SwiftUI

/// The first-run tour: one card at a time, each at exactly the control its text names, which is
/// ringed and left undimmed (the same steps as the web app's tour). It opens once on the first launch
/// and again from Settings > Help.
///
/// The card is a view of the app's own over the screen, not a popover: with TipKit's popovers a step
/// sometimes never opened after Next, on iOS 18 and iOS 27, and the tour stopped there.
@MainActor
@Observable
final class Tour {
    private(set) var step: TourStep?

    /// Where each step's control is on the screen, in global coordinates (see `tourTarget`).
    fileprivate(set) var frames: [TourStep: CGRect] = [:]
    /// The same for the rows of the iPad's Coming up, which has no view of its own around them.
    fileprivate var rows: [Int: CGRect] = [:]
    fileprivate var rowCount = 0

    fileprivate func frame(_ s: TourStep) -> CGRect? {
        if let f = frames[s] { return f }
        guard s == .events else { return nil }
        // The rows' own padding belongs to the list.
        return (0..<rowCount).compactMap { rows[$0] }
            .reduce(nil as CGRect?) { $0?.union($1) ?? $1 }?.insetBy(dx: -10, dy: -6)
    }

    /// On the iPhone's layout "Add to My Calendar" and Settings are in the ⋯ menu.
    var inMenu = false

    func text(_ s: TourStep, _ t: Strings) -> TourText {
        t.tour(s, inMenu: inMenu)
    }

    func start() { step = TourStep.allCases.first }

    func next() { step = step.flatMap { TourStep(rawValue: $0.rawValue + 1) } }

    func end() { step = nil }
}

extension View {
    /// Marks this view as the control that the tour's `step` names.
    func tourTarget(_ step: TourStep, _ tour: Tour) -> some View {
        onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { frame in
            if tour.frames[step] != frame { tour.frames[step] = frame }
        }
    }

    /// Marks this view as one of the rows that together are the control of the step about what's coming.
    func tourEventRow(_ i: Int, of count: Int, _ tour: Tour) -> some View {
        onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { frame in
            if tour.rows[i] != frame { tour.rows[i] = frame }
            if tour.rowCount != count { tour.rowCount = count }
            // Left by the iPhone's layout, before the window grew.
            if tour.frames[.events] != nil { tour.frames[.events] = nil }
        }
    }
}

/// The current step over the whole window: everything dimmed but its control, and the card at it.
struct TourOverlay: View {
    let t: Strings
    @Environment(Tour.self) private var tour
    @Environment(\.colorScheme) private var scheme
    @Environment(\.layoutDirection) private var direction
    @State private var cardHeight: CGFloat = 180
    /// A step's control can appear a moment after the step (the Pinned tab opens for its own).
    @State private var waited = false
    @AccessibilityFocusState private var focused: Bool

    private static let margin: CGFloat = 16
    private static let arrow = CGSize(width: 22, height: 11)

    var body: some View {
        if let step = tour.step {
            GeometryReader { geo in
                let area = geo.frame(in: .global)
                let target = spot(step, area)
                let place = placement(target, geo.size)
                ZStack(alignment: .topLeading) {
                    // Nothing under the tour reacts until it is finished or skipped.
                    Color.black.opacity(0.001).ignoresSafeArea().onTapGesture {}
                    Dimming(hole: target, inside: step == .month ? spot(.today, area) : nil)
                        .fill(.black.opacity(scheme == .dark ? 0.6 : 0.3), style: FillStyle(eoFill: true))
                        .allowsHitTesting(false)
                    if let target {
                        RoundedRectangle(cornerRadius: Dimming.radius(target), style: .continuous)
                            .strokeBorder(Color.accentColor, lineWidth: 2)
                            .frame(width: target.width, height: target.height)
                            .offset(x: target.minX, y: target.minY)
                            .allowsHitTesting(false)
                    }
                    if target != nil || waited {
                        if let x = place.arrowX {
                            Triangle()
                                .fill(Self.cardColor)
                                .frame(width: Self.arrow.width, height: Self.arrow.height)
                                .rotationEffect(.degrees(place.below ? 0 : 180))
                                .offset(x: x - Self.arrow.width / 2,
                                        y: place.below ? place.card.minY - Self.arrow.height : place.card.maxY)
                                .allowsHitTesting(false)
                        }
                        card(step)
                            .environment(\.layoutDirection, direction)
                            .frame(width: place.card.width)
                            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { cardHeight = $0 }
                            .offset(x: place.card.minX, y: place.card.minY)
                    }
                }
                // Screen coordinates run from the left in Persian too.
                .environment(\.layoutDirection, .leftToRight)
            }
            .task(id: step) {
                waited = false
                focused = true
                try? await Task.sleep(for: .milliseconds(600))
                waited = true
            }
        }
    }

    private static let cardColor = Color(.secondarySystemGroupedBackground)

    private func card(_ step: TourStep) -> some View {
        let text = tour.text(step, t)
        let last = step == TourStep.allCases.last
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(text.title).font(.headline)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focused)
                Text(text.body).font(.subheadline).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            // Side by side; one above the other when large text needs the width.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { buttons(last) }
                VStack(spacing: 8) { buttons(last) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Self.cardColor, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.2), radius: 16, y: 4)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    @ViewBuilder
    private func buttons(_ last: Bool) -> some View {
        if !last {
            Button { tour.end() } label: { Text(t.tourSkip).lineLimit(1).frame(maxWidth: .infinity) }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .accessibilityIdentifier("tourSkip")
        }
        Button { tour.next() } label: { Text(last ? t.tourDone : t.tourNext).lineLimit(1).frame(maxWidth: .infinity) }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .accessibilityIdentifier("tourNext")
    }

    /// The step's control in the overlay's coordinates, with a little air around it; nil while it is
    /// not on the screen.
    private func spot(_ step: TourStep, _ area: CGRect) -> CGRect? {
        guard let f = tour.frame(step), f.width > 0, f.height > 0 else { return nil }
        let air = f.offsetBy(dx: -area.minX, dy: -area.minY).insetBy(dx: -6, dy: -6)
        let seen = air.intersection(CGRect(origin: .zero, size: area.size).insetBy(dx: 2, dy: 2))
        return seen.isNull || seen.width < 16 || seen.height < 16 ? nil : seen
    }

    /// Under the control when the card fits there, else over it, else beside it (the iPad's full-height
    /// table of pinned dates); always whole on the screen.
    private func placement(_ target: CGRect?, _ size: CGSize) -> (card: CGRect, below: Bool, arrowX: CGFloat?) {
        let w = min(size.width - 2 * Self.margin, 360)
        guard let target else {
            return (CGRect(x: (size.width - w) / 2, y: max((size.height - cardHeight) / 2, Self.margin), width: w, height: cardHeight), true, nil)
        }
        let gap = Self.arrow.height + 4
        let under = size.height - target.maxY - gap - Self.margin
        let over = target.minY - gap - Self.margin
        let left = target.minX - 2 * Self.margin, right = size.width - target.maxX - 2 * Self.margin
        if max(under, over) < cardHeight, max(left, right) >= w {
            let y = min(max(target.midY - cardHeight / 2, Self.margin), max(size.height - Self.margin - cardHeight, Self.margin))
            let x = right >= left ? target.maxX + Self.margin : target.minX - Self.margin - w
            return (CGRect(x: x, y: y, width: w, height: cardHeight), true, nil)
        }
        let below = under >= cardHeight || under >= over
        let y = below ? target.maxY + gap : target.minY - gap - cardHeight
        let x = min(max(target.midX - w / 2, Self.margin), size.width - Self.margin - w)
        let top = min(max(y, Self.margin), max(size.height - Self.margin - cardHeight, Self.margin))
        // Pushed onto its control by lack of room, the card has no arrow.
        let arrowX = abs(top - y) < 1 ? min(max(target.midX, x + 32), x + w - 32) : nil
        return (CGRect(x: x, y: top, width: w, height: cardHeight), below, arrowX)
    }
}

/// The whole window and more (the status bar too), except the control. `inside`: a control between its
/// parts that the step does not name stays dimmed (the iPad's Today, between ‹ and ›).
private struct Dimming: Shape {
    let hole: CGRect?
    let inside: CGRect?

    static func radius(_ r: CGRect) -> CGFloat { min(r.height / 2, 16) }

    func path(in rect: CGRect) -> Path {
        var p = Path(rect.insetBy(dx: -2000, dy: -2000))
        if let hole {
            p.addRoundedRect(in: hole, cornerSize: CGSize(width: Self.radius(hole), height: Self.radius(hole)), style: .continuous)
            if let inside, hole.contains(inside.insetBy(dx: 6, dy: 6)) {
                let r = inside.insetBy(dx: 3, dy: 6)
                p.addRoundedRect(in: r, cornerSize: CGSize(width: Self.radius(r), height: Self.radius(r)), style: .continuous)
            }
        }
        return p
    }
}

private struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
        }
    }
}
