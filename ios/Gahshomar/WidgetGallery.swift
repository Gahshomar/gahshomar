import GahshomarKit
import SwiftUI
import WidgetKit

/// The widgets at their iPhone sizes on a plain wallpaper, shown instead of the app with the
/// launch argument `-GahshomarWidgets YES` so the UI tests can screenshot them for the visual review.
struct WidgetGallery: View {
    let today: String
    /// Counts the changes of the stored widget state: WidgetKit redraws a widget after a tap, here this does.
    @State private var changes = 0

    var body: some View {
        let e = DayEntry(date: Date(), iso: today)
        ScrollView {
            VStack(spacing: 18) {
                HStack(spacing: 18) {
                    tile(170, 170) { HomeView(entry: e, family: .systemSmall) }.glance("glanceSmall")
                    VStack(spacing: 10) {
                        lock(76, 76) { LockView(entry: e, family: .accessoryCircular) }.glance("glanceCircular")
                        lock(170, 30) { LockView(entry: e, family: .accessoryInline) }.glance("glanceInline")
                    }
                }
                tile(364, 170) { HomeView(entry: e, family: .systemMedium) }.glance("widgetMedium")
                tile(364, 382) { HomeView(entry: e, family: .systemLarge).id(changes) }.glance("widgetLarge")
                controls
                lock(172, 76) { LockView(entry: e, family: .accessoryRectangular) }.glance("glanceRectangular")
            }
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
        }
        .background(LinearGradient(colors: [.indigo.opacity(0.55), .pink.opacity(0.35)], startPoint: .top, endPoint: .bottom))
        .accessibilityIdentifier("widgetGallery")
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: RunLoop.main)) { _ in
            changes += 1
        }
    }

    /// The Control Center controls' icons, from the widgets' own assets: today, the longest month name
    /// and an Afghan one, and the day alone. Control Center itself is in testControlCenter.
    private var controls: some View {
        let fmt = GlanceData().fmt, afghan = Fmt(lang: fmt.lang, names: .afghan)
        let names = [fmt.dateSymbol(today), fmt.dateSymbol("2026-05-18"), afghan.dateSymbol("2026-09-22"), fmt.daySymbol(today)].compactMap { $0 }
        let widgets = Bundle.main.builtInPlugInsURL.flatMap { Bundle(url: $0.appendingPathComponent("GahshomarWidgets.appex")) }
        return HStack(spacing: 18) {
            ForEach(names, id: \.self) { name in
                Group {
                    if UIImage(named: name, in: widgets, compatibleWith: nil) != nil {
                        Image(name, bundle: widgets).font(.title2).accessibilityIdentifier(name)
                    } else {
                        Text(verbatim: "No \(name)").font(.caption2).accessibilityIdentifier("controlMissing")
                    }
                }
                .frame(width: 66, height: 66).background(.regularMaterial, in: Circle())
            }
        }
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
