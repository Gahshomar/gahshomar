import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! Drawing text in the user's language: Persian through the Fa* bitmap
//! fonts (shaped and in visual order), English with the watch's own fonts.
(:glance)
module Txt {
    const XL = 0;
    const L = 1;
    const M = 2;
    const S = 3;

    var _fa as Array<FontResource?> = [null, null, null, null] as Array<FontResource?>;

    function font(size as Number) as FontType {
        if (!Store.isFa()) {
            return [Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL, Graphics.FONT_XTINY][size];
        }
        var f = _fa[size];
        if (f == null) {
            var ids = [Rez.Fonts.FaXL, Rez.Fonts.FaL, Rez.Fonts.FaM, Rez.Fonts.FaS];
            f = WatchUi.loadResource(ids[size]) as FontResource;
            _fa[size] = f;
        }
        return f;
    }

    //! Drops the Persian fonts (the glance and the app share little memory).
    function release() as Void {
        _fa = [null, null, null, null] as Array<FontResource?>;
    }

    function prep(s as String) as String {
        return Store.isFa() ? Fa.visual(s) : s;
    }

    function draw(dc as Dc, x as Number, y as Number, size as Number, s as String, justify as Number) as Void {
        dc.drawText(x, y, font(size), prep(s), justify);
    }

    function width(dc as Dc, size as Number, s as String) as Number {
        return dc.getTextWidthInPixels(prep(s), font(size));
    }

    function height(dc as Dc, size as Number) as Number {
        return dc.getFontHeight(font(size));
    }

    //! Shortens `s` with an ellipsis until it fits `max` pixels.
    function fit(dc as Dc, size as Number, s as String, max as Number) as String {
        if (width(dc, size, s) <= max) {
            return s;
        }
        // Longest prefix that fits, by halving: each width shapes the text again.
        var lo = 0;
        var hi = s.length() - 1;
        while (lo < hi) {
            var mid = (lo + hi + 1) / 2;
            if (width(dc, size, s.substring(0, mid) + "…") <= max) {
                lo = mid;
            } else {
                hi = mid - 1;
            }
        }
        return s.substring(0, lo > 0 ? lo : 1) + "…";
    }

    //! "start" justification follows the reading direction.
    function start() as Number {
        return Store.isFa() ? Graphics.TEXT_JUSTIFY_RIGHT : Graphics.TEXT_JUSTIFY_LEFT;
    }

    function num(n as Number) as String {
        return Store.isFa() ? Fa.digits(n) : n.toString();
    }
}

//! Names are never shortened: they wrap between words, like in the other apps.
module Wrap {
    function words(s as String) as Array<String> {
        var out = [] as Array<String>;
        var rest = s;
        while (rest.length() > 0) {
            var space = rest.find(" ");
            if (space == null) {
                out.add(rest);
                break;
            }
            if (space > 0) {
                out.add(rest.substring(0, space) as String);
            }
            rest = space + 1 < rest.length() ? rest.substring(space + 1, rest.length()) as String : "";
        }
        return out;
    }

    //! `s` in lines of at most `max` pixels, broken between words. Only a single
    //! word wider than a whole line is broken inside.
    function lines(dc as Dc, size as Number, s as String, max as Number) as Array<String> {
        var out = [] as Array<String>;
        var line = "";
        var all = words(s);
        for (var i = 0; i < all.size(); i++) {
            var word = all[i];
            var joined = line.length() == 0 ? word : line + " " + word;
            if (Txt.width(dc, size, joined) <= max) {
                line = joined;
                continue;
            }
            if (line.length() > 0) {
                out.add(line);
            }
            while (word.length() > 1 && Txt.width(dc, size, word) > max) {
                // Longest part that fits, by halving: each width shapes the text again.
                var lo = 1;
                var hi = word.length() - 1;
                while (lo < hi) {
                    var mid = (lo + hi + 1) / 2;
                    if (Txt.width(dc, size, word.substring(0, mid) as String) <= max) {
                        lo = mid;
                    } else {
                        hi = mid - 1;
                    }
                }
                out.add(word.substring(0, lo) as String);
                word = word.substring(lo, word.length()) as String;
            }
            line = word;
        }
        if (line.length() > 0) {
            out.add(line);
        }
        return out;
    }

    //! Whether `s` fits in `count` lines of `max` pixels without breaking a word.
    function fits(dc as Dc, size as Number, s as String, max as Number, count as Number) as Boolean {
        var all = words(s);
        for (var i = 0; i < all.size(); i++) {
            if (Txt.width(dc, size, all[i]) > max) {
                return false;
            }
        }
        return lines(dc, size, s, max).size() <= count;
    }
}

//! Words and dates in the user's language.
(:glance)
module Words {
    function monthName(cal as Number, m as Number) as String {
        var fa = Store.isFa();
        if (cal == Cal.GREGORIAN) {
            return (fa ? CoreTables.GMONTHS_FA : CoreTables.GMONTHS_EN)[m - 1];
        }
        if (Store.afghan()) {
            return (fa ? CoreTables.MONTHS_AF_FA : CoreTables.MONTHS_AF_EN)[m - 1];
        }
        return (fa ? CoreTables.MONTHS_FA : CoreTables.MONTHS_EN)[m - 1];
    }

    function weekday(z as Number) as String {
        return (Store.isFa() ? CoreTables.WEEKDAYS_FA : CoreTables.WEEKDAYS_EN)[Cal.weekday(z)];
    }

    function calendar(cal as Number) as String {
        return (Store.isFa() ? CoreTables.CAL_FA : CoreTables.CAL_EN)[cal];
    }

    //! "27 Azar" / "27 Azar 1405" in a calendar.
    function date(cal as Number, z as Number, withYear as Boolean) as String {
        var d = Cal.toYmd(cal, z);
        if (d == null) {
            return "";
        }
        var s = Txt.num(d[2]) + " " + monthName(cal, d[1]);
        return withYear ? s + " " + Txt.num(d[0]) : s;
    }

    //! "Tomorrow", "in 3 days" style countdowns, short.
    function until(days as Number) as String {
        var fa = Store.isFa();
        if (days == 0) {
            return fa ? "امروز" : "Today";
        }
        if (days == 1) {
            return fa ? "فردا" : "Tomorrow";
        }
        return fa ? Fa.digits(days) + " روز" : days.toString() + "d";
    }

    function get(key as Symbol) as String {
        var fa = Store.isFa();
        switch (key) {
            case :app: return fa ? "گاه‌شمار" : "Gahshomar";
            case :subtitle: return fa ? "تقویم شمسی" : "Persian Calendar";
            case :upcoming: return fa ? "پیش رو" : "Coming up";
            case :today: return fa ? "امروز" : "Today";
            case :nothing: return fa ? "رویدادی نیست" : "Nothing coming up";
            case :monthCal: return fa ? "تقویم ماه" : "Month calendar";
            case :occasions: return fa ? "مناسبت‌ها" : "Occasions";
            case :afghan: return fa ? "نام ماه‌های افغانی" : "Afghan month names";
            case :language: return fa ? "زبان" : "Language";
            case :on: return fa ? "روشن" : "On";
            case :off: return fa ? "خاموش" : "Off";
            case :samePhone: return fa ? "مانند گوشی" : "Same as phone";
            case :persianLang: return fa ? "فارسی" : "Persian";
            case :englishLang: return fa ? "انگلیسی" : "English";
            case :syncHint: return fa ? "رویدادها از برنامهٔ گوشی می‌آیند" : "Events come from the phone app";
        }
        return "";
    }
}
