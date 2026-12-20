import GahshomarKit
import SwiftUI
import WidgetKit

/// The widgets at their iPhone sizes on a plain wallpaper, shown instead of the app with the
/// launch argument `-GahshomarWidgets YES` so the UI tests can screenshot them for the visual review.
struct WidgetGallery: View {
    let today: String

    var body: some View {
        let e = DayEntry(date: Date(), iso: today)
        ScrollView {
            VStack(spacing: 18) {
                HStack(spacing: 18) {
                    tile(170, 170) { TodayView(entry: e, family: .systemSmall) }.glance("glanceSmall")
                    VStack(spacing: 10) {
                        lock(76, 76) { LockView(entry: e, family: .accessoryCircular) }.glance("glanceCircular")
                        lock(170, 30) { LockView(entry: e, family: .accessoryInline) }.glance("glanceInline")
                    }
                }
                tile(364, 170) { TodayView(entry: e, family: .systemMedium) }.glance("widgetMedium")
                tile(364, 382) { MonthView(entry: e) }
                lock(172, 76) { LockView(entry: e, family: .accessoryRectangular) }.glance("glanceRectangular")
            }
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
        }
        .background(LinearGradient(colors: [.indigo.opacity(0.55), .pink.opacity(0.35)], startPoint: .top, endPoint: .bottom))
        .accessibilityIdentifier("widgetGallery")
    }

    private func tile(_ w: CGFloat, _ h: CGFloat, @ViewBuilder _ c: () -> some View) -> some View {
        c().padding(16).frame(width: w, height: h)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func lock(_ w: CGFloat, _ h: CGFloat, @ViewBuilder _ c: () -> some View) -> some View {
        c().frame(width: w, height: h).foregroundStyle(.white)
    }
}

private extension View {
    /// Lets the UI tests read one widget's texts (testWidgets checks the glance rule on them).
    func glance(_ id: String) -> some View { accessibilityElement(children: .contain).accessibilityIdentifier(id) }
}
