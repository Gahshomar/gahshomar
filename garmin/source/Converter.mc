import Toybox.Lang;

//! One day, shown in both calendars, and the part of it that is being changed.
//! Changing a part of either date moves the day, so the other date always follows.
class Converter {
    // The parts of a date, in the order Start goes through them. The Persian date has
    // parts 0 to 3, the Gregorian one 4 to 7.
    const DAY = 0;
    const MONTH = 1;
    const TENS = 2; // the year in steps of ten
    const ONES = 3; // the year in steps of one

    var day as Number;
    var focus as Number = 0;

    function initialize(z as Number) {
        day = z;
    }

    static function calendar(part as Number) as Number {
        return part < 4 ? Cal.PERSIAN : Cal.GREGORIAN;
    }

    function next() as Void {
        focus = (focus + 1) % 8;
    }

    //! Moves the selected part by `n`. Days and months go round, the year stops at the
    //! ends of the table, and a day its new month lacks becomes the month's last day.
    function turn(n as Number) as Void {
        var cal = calendar(focus);
        var t = Cal.toYmd(cal, day);
        if (t == null) {
            return;
        }
        var y = t[0];
        var m = t[1];
        var d = t[2];
        switch (focus % 4) {
            case DAY:
                d = around(d + n, Cal.monthLength(cal, y, m));
                break;
            case MONTH:
                m = around(m + n, 12);
                break;
            case TENS:
                y = within(cal, y + n * 10);
                break;
            case ONES:
                y = within(cal, y + n);
                break;
        }
        var len = Cal.monthLength(cal, y, m);
        day = Cal.fromYmd(cal, y, m, d > len ? len : d);
    }

    //! `v` kept in 1..max by going round.
    static function around(v as Number, max as Number) as Number {
        var r = (v - 1) % max;
        return (r < 0 ? r + max : r) + 1;
    }

    //! The years both calendars can show in full.
    static function within(cal as Number, y as Number) as Number {
        var first = cal == Cal.PERSIAN ? CoreTables.FIRST_YEAR + 1 : CoreTables.FIRST_YEAR + 623;
        var last = cal == Cal.PERSIAN ? CoreTables.LAST_YEAR - 1 : CoreTables.LAST_YEAR + 620;
        return y < first ? first : y > last ? last : y;
    }
}
