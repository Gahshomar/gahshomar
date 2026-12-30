import Toybox.Graphics;
import Toybox.Lang;

//! The Persian cultural occasions, from the core's table.
module Occasions {
    //! The day of occasion `k` in Persian year `py`. In a year whose month is too short for
    //! the day (Azar had 29 days in some of 1290 to 1303) it is the month's last day, as in
    //! the core.
    function day(k as Number, py as Number) as Number {
        var m = CoreTables.OCC_MONTH[k];
        if (m != 0) {
            var d = CoreTables.OCC_DAY[k];
            var len = Cal.persianMonthLength(py, m);
            return Cal.fromPersian(py, m, d > len ? len : d);
        }
        // Chaharshanbe Suri: the evening (Tuesday) before the year's last Wednesday (4).
        var nowruz = Cal.nowruz(py + 1);
        var back = (Cal.weekday(nowruz) - 4 + 7) % 7;
        return nowruz - (back == 0 ? 7 : back) - 1;
    }

    //! The occasion on a day, or null.
    function on(z as Number) as Number? {
        var p = Cal.toPersian(z);
        if (p != null) {
            for (var k = 0; k < CoreTables.OCC_MONTH.size(); k++) {
                if (day(k, p[0]) == z) {
                    return k;
                }
            }
        }
        return null;
    }

    //! Each occasion's next day from `z` on, the soonest first: [[day, occasion], ...].
    function next(z as Number) as Array<Array<Number>> {
        var out = [] as Array<Array<Number>>;
        var p = Cal.toPersian(z);
        if (p == null) {
            return out;
        }
        for (var k = 0; k < CoreTables.OCC_MONTH.size(); k++) {
            var d = day(k, p[0]);
            if (d < z) {
                d = day(k, p[0] + 1);
            }
            // Insertion: the list is short.
            var i = out.size();
            out.add([d, k]);
            while (i > 0 && out[i - 1][0] > d) {
                out[i] = out[i - 1];
                i--;
            }
            out[i] = [d, k];
        }
        return out;
    }

    //! An occasion's name within `max` pixels: a name too wide loses the note in
    //! brackets at its end, "(evening)", and nothing else.
    function name(dc as Dc, size as Number, k as Number, max as Number) as String {
        var s = (Store.isFa() ? CoreTables.OCC_FA : CoreTables.OCC_EN)[k];
        var note = s.find(" (");
        return note != null && Txt.width(dc, size, s) > max ? s.substring(0, note) as String : s;
    }

    //! How far ahead Coming up looks, in days (the core's COMING_UP_DAYS).
    const COMING_UP_DAYS = 60;

    // Coming up as last worked out, and for which day and language.
    var _coming as Array<Array> = [] as Array<Array>;
    var _for as String? = null;

    //! The occasions from `z` on, COMING_UP_DAYS ahead, the soonest first: [[day, name], ...].
    //! None when they are turned off.
    function upcoming(z as Number) as Array<Array> {
        var key = z + Store.lang() + Store.occasionsOn();
        if (!key.equals(_for)) {
            _for = key;
            _coming = [] as Array<Array>;
            var names = Store.isFa() ? CoreTables.OCC_FA : CoreTables.OCC_EN;
            var l = Store.occasionsOn() ? next(z) : [] as Array<Array<Number>>;
            for (var i = 0; i < l.size() && l[i][0] <= z + COMING_UP_DAYS; i++) {
                _coming.add([l[i][0], names[l[i][1]]]);
            }
        }
        return _coming;
    }
}
