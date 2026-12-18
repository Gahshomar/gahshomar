import Foundation
import GahshomarCore

/// Example events for screenshots and UI tests (launch argument `-GahshomarDemo YES`): the
/// same people as the design mockups. Never used for real users.
public enum Demo {
    public static func events(_ lang: AppLang) -> [YearlyEvent] {
        func ev(_ id: String, _ fa: String, _ en: String, _ m: UInt8, _ d: UInt8, _ y: Int32?) -> YearlyEvent {
            YearlyEvent(id: id, title: lang == .fa ? fa : en, titleEn: nil, calendar: .persian, month: m, day: d, year: y,
                        alarm: 1, note: "", sample: false)
        }
        return [
            ev("demo-sara", "تولد سارا", "Sara’s birthday", 9, 28, 1371),
            ev("demo-baba", "سالگرد پدربزرگ", "Baba Bozorg’s memorial", 11, 3, 1380),
            ev("demo-maman", "تولد مامان", "Maman’s birthday", 12, 5, 1338),
        ]
    }

    public static func seed(_ store: AppStore, lang: AppLang) {
        let json = "[" + events(lang).map(json).joined(separator: ",") + "]"
        store.set(json, forKey: AppModel.Keys.events)
    }

    static func json(_ e: YearlyEvent) -> String {
        var o: [String: Any] = ["id": e.id, "title": e.title, "cal": "persian", "m": Int(e.month), "d": Int(e.day),
                                "alarm": Int(e.alarm), "note": e.note]
        if let y = e.year { o["y"] = Int(y) }
        let d = try! JSONSerialization.data(withJSONObject: o, options: [.sortedKeys])
        return String(decoding: d, as: UTF8.self)
    }
}
