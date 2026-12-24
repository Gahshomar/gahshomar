import AppKit
import GahshomarKit
import SwiftUI

/// The first-run tour: one popover at a time, each on exactly the control its text names (the same
/// steps as the other apps). On the Mac, Settings is in the app menu (⌘,) rather than a button, so
/// the tour ends at the pinned dates. It opens once on the first launch and again from
/// Help > Show the tour again.
///
/// The tour opens and closes AppKit's popovers itself. With TipKit's popovers, whether the next one
/// opened was up to SwiftUI, and on the iPhone it sometimes never did, so the tour stopped there.
@MainActor
@Observable
final class Tour {
    nonisolated static let steps: [TourStep] = TourStep.allCases.filter { $0 != .settings }

    private(set) var step: TourStep?
    @ObservationIgnored private var popover: TourPopover?
    /// The view behind each step's control, to point the popover at.
    @ObservationIgnored private var anchors: [TourStep: Weak] = [:]

    private struct Weak { weak var view: NSView? }

    func start() { show(Self.steps.first) }

    func next() {
        guard let s = step, let i = Self.steps.firstIndex(of: s) else { return }
        show(i + 1 < Self.steps.count ? Self.steps[i + 1] : nil)
    }

    func end() { show(nil) }

    fileprivate func setAnchor(_ view: NSView, for s: TourStep) { anchors[s] = Weak(view: view) }

    private func show(_ s: TourStep?) {
        step = s
        popover?.dismiss()
        popover = nil
        guard let s, let model = AppDelegate.model else { return }
        let new = TourPopover(TourCard(step: s, tour: self, model: model)) { [weak self] in self?.end() }
        popover = new
        Task {
            // The main window can still be opening (from Settings, or after it was closed).
            for _ in 0..<40 {
                guard popover === new else { return } // skipped or restarted meanwhile
                if let v = anchors[s]?.view, v.window?.isVisible == true, !v.bounds.isEmpty {
                    v.scrollToVisible(v.bounds)
                    new.show(at: v.bounds, of: v)
                    return
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard popover === new else { return }
            // Its control is not in the window (a toolbar too narrow for it): the middle of the window.
            let window = anchors.values.lazy.compactMap { $0.view?.window }.first { $0.isVisible }
            if let v = window?.contentView {
                new.show(at: NSRect(x: v.bounds.midX, y: v.bounds.midY, width: 1, height: 1), of: v)
            } else {
                end()
            }
        }
    }
}

/// One step's popover. It stays open while the person tries the control it points at.
@MainActor
private final class TourPopover: NSObject, NSPopoverDelegate {
    private let popover = NSPopover()
    private var closed: (() -> Void)?
    private var keys: Any?

    /// `closed` runs when Escape is pressed, and when the popover goes away with its window.
    init(_ card: TourCard, closed: @escaping () -> Void) {
        self.closed = closed
        super.init()
        let content = NSHostingController(rootView: card)
        content.sizingOptions = .preferredContentSize
        popover.contentViewController = content
        popover.contentSize = content.sizeThatFits(in: NSSize(width: 300, height: 1000))
        popover.behavior = .applicationDefined
        popover.delegate = self
    }

    func show(at rect: NSRect, of view: NSView) {
        popover.appearance = view.effectiveAppearance
        popover.show(relativeTo: rect, of: view, preferredEdge: view.isFlipped ? .maxY : .minY)
        // Return presses its button, which needs its window to be the key one.
        let own = popover.contentViewController?.view.window, main = view.window
        own?.makeKey()
        // Escape ends the tour on every step, also after a click in the main window. (As a button's
        // shortcut it did nothing on the last step, which has no Skip.)
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak own, weak main] event in
            guard event.keyCode == 53, let w = event.window, w === own || w === main else { return event }
            self?.closed?()
            return nil
        }
    }

    func dismiss() {
        closed = nil
        if let keys { NSEvent.removeMonitor(keys) }
        keys = nil
        popover.animates = false // gone before the next one opens
        popover.close()
    }

    func popoverDidClose(_ notification: Notification) { closed?() }
}

private struct TourCard: View {
    let step: TourStep
    let tour: Tour
    let model: AppModel

    var body: some View {
        let t = model.t, text = MacWords.tour(step, t)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(text.title).font(.headline)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("tour-\(step.rawValue)")
                Text(text.body).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                if step == Tour.steps.last {
                    Button(t.tourDone) { tour.next() }
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("tourDone")
                } else {
                    Button(t.tourSkip) { tour.end() }
                        .accessibilityIdentifier("tourSkip")
                    Button(t.tourNext) { tour.next() }
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("tourNext")
                }
            }
        }
        .padding(16)
        .frame(width: 300)
        .environment(\.layoutDirection, model.prefs.lang.isRTL ? .rightToLeft : .leftToRight)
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
    /// Marks this view as the control that the tour's `step` names.
    func tourTarget(_ step: TourStep, _ tour: Tour) -> some View {
        background(TourAnchor(step: step, tour: tour))
    }
}

/// An empty view the size of the control, which AppKit can point a popover at.
private struct TourAnchor: NSViewRepresentable {
    let step: TourStep
    let tour: Tour

    func makeNSView(context: Context) -> Anchor {
        let v = Anchor()
        v.appeared = { [weak v] in if let v { tour.setAnchor(v, for: step) } }
        return v
    }

    func updateNSView(_ v: Anchor, context: Context) {}

    final class Anchor: NSView {
        var appeared: (() -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { appeared?() }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
