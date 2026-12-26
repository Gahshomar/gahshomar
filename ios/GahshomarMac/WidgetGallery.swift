import GahshomarKit
import SwiftUI
import WidgetKit

/// The desktop widgets at their Mac sizes on a wallpaper, shown instead of the app with the launch
/// argument `-GahshomarWidgets YES`, so the UI tests can screenshot them for the visual review.
/// With `-GahshomarWidgetMonths YES` the large widget shows its 12 months.
struct WidgetGallery: View {
    let today: String
    /// Counts the changes of the stored widget state: WidgetKit redraws a widget after a click, here this does.
    @State private var changes = 0

    init(today: String) {
        self.today = today
        var w = WidgetMonth.start(today)
        if UserDefaults.standard.bool(forKey: "GahshomarWidgetMonths") { w.showMonths() }
        w.save(DefaultsStore(Shared.defaults))
    }

    var body: some View {
        let e = DayEntry(date: Date(), iso: today)
        HStack(alignment: .top, spacing: 24) {
            VStack(spacing: 24) {
                tile(364, 170) { TodayView(entry: e, family: .systemMedium) }
                tile(364, 382) { MonthView(entry: e).id(changes) }
            }
            VStack(spacing: 24) {
                SmallView(entry: e).frame(width: 170, height: 170)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("widgetSmall")
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(LinearGradient(colors: [.indigo.opacity(0.7), .purple.opacity(0.45)], startPoint: .top, endPoint: .bottom))
        .accessibilityElement(children: .contain) // or the days inside lose their own names
        .accessibilityIdentifier("widgetGallery")
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: RunLoop.main)) { _ in
            changes += 1
        }
    }

    private func tile(_ w: CGFloat, _ h: CGFloat, @ViewBuilder _ c: () -> some View) -> some View {
        c().padding(16).frame(width: w, height: h)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
