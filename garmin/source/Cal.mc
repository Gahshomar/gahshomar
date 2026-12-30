import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;

//! Calendar arithmetic. A day is a Number: days since 1970-01-01.
//! Persian dates walk CoreTables, which the Rust core generates: the years' lengths, and
//! the months of 1290 to 1303, which had 29 to 32 days (CoreTables.OLD_MONTHS). Every
//! other year has today's months.
(:glance, :background)
module Cal {
    const PERSIAN = 0;
    const GREGORIAN = 1;

    var _nowruz as Array<Number>? = null;
    var _oldMonths as Array<Char>? = null;

    //! The day in the simulator's pictures (tools/ci-shots.sh): 31 Ordibehesht 1405, which
    //! takes the most room. Only builds for those pictures have it.
    (:pictureDay)
    function today() as Number {
        return fromGregorian(2026, 5, 21);
    }

    //! Today in the watch's local time zone.
    (:realDay)
    function today() as Number {
        var i = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        return fromGregorian(i.year as Number, i.month as Number, i.day as Number);
    }

    //! Days since 1970-01-01 of a Gregorian date (proleptic, any year).
    function fromGregorian(y as Number, m as Number, d as Number) as Number {
        if (m <= 2) {
            y -= 1;
        }
        var era = (y >= 0 ? y : y - 399) / 400;
        var yoe = y - era * 400;
        var mp = (m + 9) % 12;
        var doy = (153 * mp + 2) / 5 + d - 1;
        var doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
        return era * 146097 + doe - 719468;
    }

    //! [year, month, day] of a day in the Gregorian calendar.
    function toGregorian(z as Number) as Array<Number> {
        z += 719468;
        var era = (z >= 0 ? z : z - 146096) / 146097;
        var doe = z - era * 146097;
        var yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
        var doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
        var mp = (5 * doy + 2) / 153;
        var d = doy - (153 * mp + 2) / 5 + 1;
        var m = mp < 10 ? mp + 3 : mp - 9;
        var y = yoe + era * 400 + (m <= 2 ? 1 : 0);
        return [y, m, d];
    }

    //! Weekday index from Saturday (0) to Friday (6).
    function weekday(z as Number) as Number {
        // 1970-01-01 was a Thursday (5).
        var w = (z + 5) % 7;
        return w < 0 ? w + 7 : w;
    }

    function inRange(py as Number) as Boolean {
        return py >= CoreTables.FIRST_YEAR && py <= CoreTables.LAST_YEAR;
    }

    function isLeap(py as Number) as Boolean {
        return inRange(py) && CoreTables.LEAPS.substring(py - CoreTables.FIRST_YEAR, py - CoreTables.FIRST_YEAR + 1).equals("1");
    }

    //! The day of 1 Farvardin of a Persian year in range.
    function nowruz(py as Number) as Number {
        var t = _nowruz;
        if (t == null) {
            var n = CoreTables.LAST_YEAR - CoreTables.FIRST_YEAR + 2;
            t = new Array<Number>[n];
            var chars = CoreTables.LEAPS.toCharArray();
            var z = CoreTables.FIRST_NOWRUZ;
            for (var i = 0; i < n; i++) {
                t[i] = z;
                if (i < chars.size()) {
                    z += chars[i] == '1' ? 366 : 365;
                }
            }
            _nowruz = t;
        }
        return t[py - CoreTables.FIRST_YEAR];
    }

    //! Whether the months of a Persian year are in CoreTables.OLD_MONTHS: 1290 to 1303,
    //! when a month began as the sun entered its sign.
    function hasOldMonths(py as Number) as Boolean {
        return py >= CoreTables.OLD_FIRST_YEAR && py <= CoreTables.OLD_LAST_YEAR;
    }

    //! The length of month `m` of a year with old months: one character a month in the
    //! table, "0" for 29 days to "3" for 32.
    function oldMonthLength(py as Number, m as Number) as Number {
        var t = _oldMonths;
        if (t == null) {
            t = CoreTables.OLD_MONTHS.toCharArray();
            _oldMonths = t;
        }
        return t[(py - CoreTables.OLD_FIRST_YEAR) * 12 + m - 1].toNumber() - 48 + 29;
    }

    function persianMonthLength(py as Number, m as Number) as Number {
        if (hasOldMonths(py)) {
            return oldMonthLength(py, m);
        }
        if (m <= 6) {
            return 31;
        }
        if (m <= 11) {
            return 30;
        }
        return isLeap(py) ? 30 : 29;
    }

    function gregorianMonthLength(y as Number, m as Number) as Number {
        if (m == 2) {
            return (y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)) ? 29 : 28;
        }
        return (m == 4 || m == 6 || m == 9 || m == 11) ? 30 : 31;
    }

    function monthLength(cal as Number, y as Number, m as Number) as Number {
        return cal == PERSIAN ? persianMonthLength(y, m) : gregorianMonthLength(y, m);
    }

    function fromPersian(py as Number, m as Number, d as Number) as Number {
        var before = m <= 7 ? (m - 1) * 31 : 186 + (m - 7) * 30;
        if (hasOldMonths(py)) {
            before = 0;
            for (var i = 1; i < m; i++) {
                before += oldMonthLength(py, i);
            }
        }
        return nowruz(py) + before + d - 1;
    }

    //! [year, month, day] of a day in the Persian calendar, or null out of range.
    function toPersian(z as Number) as Array<Number>? {
        if (z < CoreTables.FIRST_NOWRUZ || z >= nowruz(CoreTables.LAST_YEAR + 1)) {
            return null;
        }
        var py = CoreTables.FIRST_YEAR + ((z - CoreTables.FIRST_NOWRUZ) * 1000) / 365242;
        while (py > CoreTables.FIRST_YEAR && nowruz(py) > z) {
            py -= 1;
        }
        while (py < CoreTables.LAST_YEAR && nowruz(py + 1) <= z) {
            py += 1;
        }
        var doy = z - nowruz(py);
        if (hasOldMonths(py)) {
            var m = 1;
            var len = oldMonthLength(py, m);
            while (doy >= len && m < 12) {
                doy -= len;
                m++;
                len = oldMonthLength(py, m);
            }
            return [py, m, doy + 1];
        }
        if (doy < 186) {
            return [py, doy / 31 + 1, doy % 31 + 1];
        }
        doy -= 186;
        return [py, doy / 30 + 7, doy % 30 + 1];
    }

    function fromYmd(cal as Number, y as Number, m as Number, d as Number) as Number {
        return cal == PERSIAN ? fromPersian(y, m, d) : fromGregorian(y, m, d);
    }

    function toYmd(cal as Number, z as Number) as Array<Number>? {
        return cal == PERSIAN ? toPersian(z) : toGregorian(z);
    }
}
