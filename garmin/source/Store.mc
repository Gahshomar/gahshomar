import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Lang;

//! What the phone app sent (events and preferences) and what falls on which day.
//!
//! The phone sends one dictionary: {"lang": "fa"|"en", "afghan": Boolean,
//! "occ": Boolean, "events": [{"t": title, "c": 0 Persian | 1 Gregorian,
//! "m": month, "d": day, "y": start year or null}]}. Unknown keys are ignored.
(:glance, :background)
module Store {
    const KIND_PERSONAL = 0;
    const KIND_OCCASION = 1;

    function _get(key as String) as PropertyValueType {
        return Storage.getValue(key);
    }

    //! "fa" or "en". The phone app sends its language; the watch can be set to either.
    function lang() as String {
        var own = _get("langSet");
        if (own instanceof String && (own.equals("fa") || own.equals("en"))) {
            return own;
        }
        var phone = _get("lang");
        if (phone instanceof String && (phone.equals("fa") || phone.equals("en"))) {
            return phone;
        }
        return defaultLang();
    }

    //! Before the phone app has said: English. The Persian screenshot build
    //! (tools/ci-shots.sh) swaps this for "fa".
    (:defaultEn)
    function defaultLang() as String {
        return "en";
    }

    (:defaultFa)
    function defaultLang() as String {
        return "fa";
    }

    function isFa() as Boolean {
        return lang().equals("fa");
    }

    //! A choice made on the watch ("afghanSet", "occSet") wins over the phone's.
    function afghan() as Boolean {
        var own = _get("afghanSet");
        return own instanceof Boolean ? own : _get("afghan") == true;
    }

    function occasions() as Boolean {
        var own = _get("occSet");
        return own instanceof Boolean ? own : _get("occ") != false;
    }

    //! The month grid's calendar: Persian unless the user switched it.
    function monthCalendar() as Number {
        return _get("monthCal") == Cal.GREGORIAN ? Cal.GREGORIAN : Cal.PERSIAN;
    }

    // Coming up as last worked out, for the day it starts from. Anything stored clears it.
    var _next as Array<Array>? = null;
    var _nextFrom as Number = 0;
    // Counts the changes, so that a page knows when what it kept is old.
    var version as Number = 0;

    function _changed() as Void {
        _next = null;
        version += 1;
    }

    function set(key as String, value as PropertyValueType) as Void {
        _changed();
        if (value == null) {
            Storage.deleteValue(key);
        } else {
            Storage.setValue(key, value);
        }
    }

    // Storage values and glance memory are small: the phone's list is capped.
    const MAX_EVENTS = 200;
    const MAX_TITLE = 60;

    //! Keeps what the phone sent. Returns false when the message is not ours.
    function receive(data as Object?) as Boolean {
        if (!(data instanceof Dictionary)) {
            return false;
        }
        _changed();
        var evs = data.get("events");
        if (evs instanceof Array) {
            var keep = [] as Array<Dictionary>;
            for (var i = 0; i < evs.size() && keep.size() < MAX_EVENTS; i++) {
                var e = evs[i];
                if (e instanceof Dictionary && e.get("t") instanceof String && e.get("m") instanceof Number && e.get("d") instanceof Number) {
                    var t = e.get("t") as String;
                    if (t.length() > MAX_TITLE) {
                        t = t.substring(0, MAX_TITLE);
                    }
                    keep.add({"t" => t, "c" => e.get("c") == 1 ? 1 : 0, "m" => e.get("m"), "d" => e.get("d"), "y" => e.get("y") instanceof Number ? e.get("y") : null});
                }
            }
            try {
                Storage.setValue("events", keep as Array<PropertyValueType>);
            } catch (ex) {
                // Too big for the watch: keep the previous list.
            }
        }
        var l = data.get("lang");
        if (l instanceof String) {
            Storage.setValue("lang", l);
        }
        var a = data.get("afghan");
        if (a instanceof Boolean) {
            Storage.setValue("afghan", a);
        }
        var o = data.get("occ");
        if (o instanceof Boolean) {
            Storage.setValue("occ", o);
        }
        return true;
    }

    (:realEvents)
    function events() as Array<Dictionary> {
        var e = _get("events");
        return e instanceof Array ? e as Array<Dictionary> : [] as Array<Dictionary>;
    }

    //! For the screenshots of long names only (tools/ci-shots.sh): a long name tomorrow,
    //! and as many and as long events as the watch keeps, the most work it can get.
    (:demoEvents)
    var _demo as Array<Dictionary>? = null;

    (:demoEvents)
    function events() as Array<Dictionary> {
        var out = _demo;
        if (out == null) {
            var first = Cal.today() + 1;
            var d = Cal.toGregorian(first);
            var t = isFa() ? "سالگرد ازدواج مامان و بابا" : "Mum and Dad's wedding anniversary";
            var more = isFa() ? "تولد دخترخالهٔ عزیزم که در شهر شیراز زندگی می‌کند و معلم است" : "Birthday of my dear cousin who lives and teaches in Shiraz";
            out = [{"t" => t, "c" => 1, "m" => d[1], "d" => d[2]}] as Array<Dictionary>;
            for (var i = 1; i < MAX_EVENTS; i++) {
                d = Cal.toGregorian(first + i * 2);
                out.add({"t" => more, "c" => 1, "m" => d[1], "d" => d[2]});
            }
            _demo = out;
        }
        return out;
    }

    //! The day an event falls on in `year` of its calendar, or null.
    function _occurrence(cal as Number, m as Number, d as Number, start as Number?, year as Number) as Number? {
        if (start != null && year < start) {
            return null;
        }
        if (cal == Cal.PERSIAN && !Cal.inRange(year)) {
            return null;
        }
        if (m < 1 || m > 12 || d < 1) {
            return null;
        }
        var len = Cal.monthLength(cal, year, m);
        return Cal.fromYmd(cal, year, m, d > len ? len : d);
    }

    //! Chaharshanbe Suri of Persian year `py`: the evening (Tuesday) before the last Wednesday before Nowruz.
    function _suri(py as Number) as Number? {
        if (!Cal.inRange(py)) {
            return null;
        }
        var nz = Cal.nowruz(py);
        var back = (Cal.weekday(nz) - 4 + 7) % 7; // days since Wednesday (4)
        return nz - (back == 0 ? 7 : back) - 1;
    }

    //! Items from `from` to `to` (both included), sorted by day: [[day, title, kind], ...].
    function between(from as Number, to as Number) as Array<Array> {
        var fa = isFa();
        var out = [] as Array<Array>;
        var pf = Cal.toPersian(from);
        var pt = Cal.toPersian(to);
        var gf = Cal.toGregorian(from);
        var gt = Cal.toGregorian(to);
        var evs = events();
        for (var i = 0; i < evs.size(); i++) {
            var e = evs[i];
            var cal = e.get("c") as Number;
            var a = cal == Cal.PERSIAN ? pf : gf;
            var b = cal == Cal.PERSIAN ? pt : gt;
            if (a == null || b == null) {
                continue;
            }
            // Up to 200 events: most are ruled out by month and day alone. A day that
            // its month lacks moves to the month's end (31 to 28 at most), hence the - 3.
            var k = (e.get("m") as Number) * 32 + (e.get("d") as Number);
            var late = k >= a[1] * 32 + a[2];
            var early = k - 3 <= b[1] * 32 + b[2];
            if ((a[0] == b[0] && !(late && early)) || (a[0] + 1 == b[0] && !late && !early)) {
                continue;
            }
            var y0 = a[0];
            var y1 = b[0];
            for (var y = y0; y <= y1; y++) {
                var z = _occurrence(cal, e.get("m") as Number, e.get("d") as Number, e.get("y") as Number?, y);
                if (z != null && z >= from && z <= to) {
                    out.add([z, e.get("t") as String, KIND_PERSONAL]);
                }
            }
        }
        if (occasions() && pf != null && pt != null) {
            var names = fa ? CoreTables.OCC_FA : CoreTables.OCC_EN;
            for (var y = pf[0]; y <= pt[0] + 1; y++) {
                for (var k = 0; k < CoreTables.OCC_MONTH.size(); k++) {
                    var m = CoreTables.OCC_MONTH[k];
                    var z = m == 0 ? _suri(y) : _occurrence(Cal.PERSIAN, m, CoreTables.OCC_DAY[k], null, y);
                    if (z != null && z >= from && z <= to) {
                        out.add([z, names[k], KIND_OCCASION]);
                    }
                }
            }
        }
        // Insertion sort: the lists are short.
        for (var i = 1; i < out.size(); i++) {
            var x = out[i];
            var j = i - 1;
            while (j >= 0 && (out[j][0] as Number) > (x[0] as Number)) {
                out[j + 1] = out[j];
                j -= 1;
            }
            out[j + 1] = x;
        }
        return out;
    }

    //! How far ahead Coming up looks, in days (the core's COMING_UP_DAYS).
    const COMING_UP_DAYS = 60;

    //! The next `count` items from `from` on, looking COMING_UP_DAYS ahead.
    function upcoming(from as Number, count as Number) as Array<Array> {
        var l = _next;
        if (l == null || _nextFrom != from) {
            l = between(from, from + COMING_UP_DAYS);
            _next = l;
            _nextFrom = from;
        }
        return l.size() > count ? l.slice(0, count) : l;
    }
}
