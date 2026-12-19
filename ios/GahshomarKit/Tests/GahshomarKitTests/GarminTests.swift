import Foundation
import Testing
@testable import GahshomarKit
import GahshomarCore

/// The message for the Garmin watch app must match what garmin/source/Store.mc reads.
struct GarminTests {
    func event(_ title: String, en: String? = nil, cal: CalendarKind = .persian, m: UInt8 = 9, d: UInt8 = 30, y: Int32? = nil, sample: Bool = false) -> YearlyEvent {
        YearlyEvent(id: title, title: title, titleEn: en, calendar: cal, month: m, day: d, year: y, alarm: 1, note: "", sample: sample)
    }

    // Only a sample event shows its English title in English (core display_title).
    @Test func fields() {
        let msg = Garmin.message(events: [event("یلدا", en: "Yalda", sample: true), event("Birthday", cal: .gregorian, m: 2, d: 29, y: 1990)],
                                 lang: .en, afghan: true, occasions: false)
        #expect(msg["lang"] as? String == "en")
        #expect(msg["afghan"] as? Bool == true)
        #expect(msg["occ"] as? Bool == false)
        let evs = msg["events"] as? [[String: Any]] ?? []
        #expect(evs.count == 2)
        #expect(evs[0]["t"] as? String == "Yalda")
        #expect(evs[0]["c"] as? Int == 0)
        #expect(evs[0]["m"] as? Int == 9)
        #expect(evs[0]["d"] as? Int == 30)
        #expect(evs[0]["y"] == nil)
        #expect(evs[1]["c"] as? Int == 1)
        #expect(evs[1]["y"] as? Int == 1990)
    }

    @Test func persianTitlesAndLimits() {
        let long = String(repeating: "ب", count: 80)
        let many = (0..<250).map { i in event(i == 0 ? long : "e\(i)", en: "English") }
        let msg = Garmin.message(events: many, lang: .fa, afghan: false, occasions: true)
        #expect(msg["lang"] as? String == "fa")
        let evs = msg["events"] as? [[String: Any]] ?? []
        #expect(evs.count == Garmin.maxEvents)
        #expect((evs[0]["t"] as? String)?.count == Garmin.maxTitle)
        #expect(evs[1]["t"] as? String == "e1")
    }

    @MainActor @Test func fromStore() {
        let store = MemoryStore()
        let m = AppModel(store: store, languages: ["fa-AF"], clock: { "2026-12-18" })
        _ = m
        let msg = Garmin.message(store: store, languages: ["fa-AF"])
        #expect(msg["lang"] as? String == "fa")
        #expect(msg["afghan"] as? Bool == true)
    }
}
