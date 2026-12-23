import Foundation
import GahshomarCore

/// What the iPhone sends to the Gahshomar app on Garmin watches (garmin/source/Store.mc reads it;
/// Android's GarminSync.kt sends the same).
public enum Garmin {
    /// The watch app's id (garmin/manifest.xml).
    public static let appId = "4a1f6c0e-9b3d-4e57-8a2c-6d1e0f5b7c93"
    /// The private beta of the watch app: Garmin gives a beta an id of its own.
    public static let betaAppId = "3cb8784e-b74d-430a-b185-60c18885ebde"
    /// The watch keeps at most this many events, titles cut to `maxTitle` characters.
    public static let maxEvents = 200
    public static let maxTitle = 60

    /// The message: language, Afghan month names, occasions on or off, and the events.
    public static func message(store: AppStore, languages: [String] = Locale.preferredLanguages) -> [String: Any] {
        let g = GlanceData(store: store, languages: languages)
        return message(events: g.book.events(), lang: g.lang, afghan: g.fmt.names == .afghan, occasions: g.occasions)
    }

    public static func message(events: [YearlyEvent], lang: AppLang, afghan: Bool, occasions: Bool) -> [String: Any] {
        let fmt = Fmt(lang: lang, names: afghan ? .afghan : .iranian)
        let list: [[String: Any]] = events.prefix(maxEvents).map { e in
            var d: [String: Any] = [
                "t": String(fmt.title(e).prefix(maxTitle)),
                "c": e.calendar == .gregorian ? 1 : 0,
                "m": Int(e.month),
                "d": Int(e.day),
            ]
            if let y = e.year { d["y"] = Int(y) }
            return d
        }
        return ["lang": lang.rawValue, "afghan": afghan, "occ": occasions, "events": list]
    }
}
