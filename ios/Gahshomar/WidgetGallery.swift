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
                    plate(170) { SmallView(entry: e) }.glance("widgetSmall")
                    VStack(spacing: 10) {
                        lock(76, 76) { LockView(entry: e, family: .accessoryCircular) }.glance("glanceCircular")
                        lock(170, 30) { LockView(entry: e, family: .accessoryInline, systemRTL: false) }.glance("glanceInline")
                        // The same line on an iPhone whose own screens run from right to left (Arabic, say).
                        lock(170, 30) { LockView(entry: e, family: .accessoryInline, systemRTL: true) }.glance("glanceInlineRTL")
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

    /// Without the margins, which the 2 x 2 widget has itself.
    private func plate(_ size: CGFloat, @ViewBuilder _ c: () -> some View) -> some View {
        c().frame(width: size, height: size)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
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

/// The 2 x 2 widget with no event, one, two, three and more, with long names and one of 80 characters,
/// on the day with the longest names, and without colours at the smallest size (`-GahshomarWidgetStates YES`).
struct SmallWidgetStates: View {
    private struct Sample { let id: String, iso: String, items: [GlanceData.Upcoming], size: CGFloat, flat: Bool }

    private func samples(_ data: GlanceData) -> [Sample] {
        let f = data.fmt, t = data.lang.strings, fa = data.lang == .fa
        func item(_ kind: ItemKind, _ title: String, _ iso: String, _ days: Int) -> GlanceData.Upcoming {
            .init(id: title, kind: kind, title: title,
                  when: f.dayMonth(iso, .persian) + f.sep + (days == 1 ? t.tomorrow : t.inDays(f.days(days))), days: days)
        }
        let sara = item(.event, fa ? "تولد سارا" : "Sara’s birthday", "2026-12-19", 1)
        let long = item(.event, fa ? "سالگرد ازدواج مامان و بابا در اصفهان" : "Mum and Dad’s wedding anniversary", "2026-12-19", 1)
        let longest = item(.event, fa ? "سالگرد ازدواج مادربزرگ و پدربزرگ و مهمانی بزرگ خانواده در باغ قدیمی کنار رودخانه"
            : "Grandmother and Grandfather’s golden wedding anniversary party in the old garden", "2026-12-19", 1)
        let yalda = item(.occasion, fa ? "شب یلدا" : "Yalda night", "2026-12-21", 3)
        let baba = item(.event, fa ? "سالگرد پدربزرگ" : "Baba Bozorg’s memorial", "2027-01-23", 36)
        let sadeh = item(.occasion, fa ? "جشن سده" : "Sadeh", "2027-01-30", 43)
        let maman = item(.event, fa ? "تولد مامان" : "Maman’s birthday", "2026-05-23", 3)
        let day = "2026-12-18"
        return [
            Sample(id: "none", iso: day, items: [], size: 170, flat: false),
            Sample(id: "one", iso: day, items: [yalda], size: 170, flat: false),
            Sample(id: "two", iso: day, items: [sara, yalda], size: 170, flat: false),
            Sample(id: "three", iso: day, items: [sara, yalda, sadeh], size: 170, flat: false),
            Sample(id: "smaller", iso: day, items: [sara, baba, sadeh], size: 170, flat: false),
            Sample(id: "more", iso: day, items: [sara, yalda, baba, sadeh], size: 170, flat: false),
            Sample(id: "long", iso: day, items: [long, yalda, sadeh], size: 170, flat: false),
            Sample(id: "longest", iso: day, items: [longest, yalda, baba, sadeh], size: 170, flat: false),
            Sample(id: "names", iso: "2026-05-20", items: [maman], size: 170, flat: false),
            Sample(id: "flat", iso: day, items: [sara, yalda, baba, sadeh], size: 141, flat: true),
            Sample(id: "smaller-141", iso: day, items: [sara, baba, sadeh], size: 141, flat: false), // the smallest iPhone's
        ]
    }

    var body: some View {
        let data = GlanceData()
        ScrollView {
            LazyVGrid(columns: [GridItem(.fixed(170), spacing: 12), GridItem(.fixed(170))], spacing: 12) {
                ForEach(samples(data), id: \.id) { s in
                    SmallView(data: data, iso: s.iso, items: s.items, flat: s.flat)
                        .frame(width: s.size, height: s.size)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .glance("small-" + s.id)
                }
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
        }
        .background(LinearGradient(colors: [.indigo.opacity(0.55), .pink.opacity(0.35)], startPoint: .top, endPoint: .bottom))
        .accessibilityIdentifier("widgetGallery")
    }
}
