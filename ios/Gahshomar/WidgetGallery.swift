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
                    tile(170, 170) { TodayView(entry: e, family: .systemSmall) }
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            lock(76, 76) { LockView(entry: e, family: .accessoryCircular) }
                            lock(76, 76) { CountdownView(entry: e) }
                        }
                        lock(170, 30) { LockView(entry: e, family: .accessoryInline) }
                    }
                }
                tile(364, 170) { TodayView(entry: e, family: .systemMedium) }
                tile(364, 382) { MonthView(entry: e) }
                lock(172, 76) { LockView(entry: e, family: .accessoryRectangular) }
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
