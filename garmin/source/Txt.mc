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
    // Only for the date in the glance. In Persian G, K, H and J hold just the letters of dates
    // (tools/fonts.py).
    const G = 4;
    const K = 5; // a long date
    const H = 6; // the longest dates
    // Persian only, for the longest dates in a row under the round edge: about 70% of G, and
    // lighter, which is narrower.
    const J = 7;
    const N = 8; // where even those do not fit: narrower than any English font of the watch

    var _fa as Array<FontResource?> = [null, null, null, null, null, null, null, null, null] as Array<FontResource?>;

    function font(size as Number) as FontType {
        if (!Store.isFa() && size != N) {
            return [Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL, Graphics.FONT_XTINY,
                Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY, Graphics.FONT_XTINY][size];
        }
        var f = _fa[size];
        if (f == null) {
            var ids = [Rez.Fonts.FaXL, Rez.Fonts.FaL, Rez.Fonts.FaM, Rez.Fonts.FaS, Rez.Fonts.FaG, Rez.Fonts.FaK,
                Rez.Fonts.FaH, Rez.Fonts.FaJ, Rez.Fonts.FaS]; // (FaS has the Latin letters too)
            f = WatchUi.loadResource(ids[size]) as FontResource;
            _fa[size] = f;
        }
        return f;
    }

    // Shaped Persian text by its original: shaping is slow, and a watch stops an
    // app that computes for too long (fr255 allows half of what newer ones do).
    var _shaped as Dictionary<String, String> = {} as Dictionary<String, String>;

    function known(s as String) as Boolean {
        return _shaped.hasKey(s);
    }

    function remember(s as String, visual as String) as Void {
        if (_shaped.size() >= 100) {
            _shaped = {} as Dictionary<String, String>;
        }
        _shaped.put(s, visual);
    }

    //! Drops the Persian fonts (the glance and the app share little memory).
    function release() as Void {
        _fa = [null, null, null, null, null, null, null, null, null] as Array<FontResource?>;
    }

    //! Drops one Persian font that turned out not to be needed.
    function drop(size as Number) as Void {
        _fa[size] = null;
    }

    function prep(s as String) as String {
        if (!Store.isFa()) {
            return s;
        }
        var v = _shaped.get(s);
        if (v == null) {
            v = Fa.visual(s);
            remember(s, v);
        }
        return v;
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

    //! A line of words. In Persian its shaped form is put together from the shaped
    //! words (they do not join across spaces), unless digits or Latin letters are in it.
    function line(parts as Array<String>) as String {
        var s = parts[0];
        for (var i = 1; i < parts.size(); i++) {
            s += " " + parts[i];
        }
        if (parts.size() == 1 || !Store.isFa() || Txt.known(s)) {
            return s;
        }
        var visual = "";
        for (var i = 0; i < parts.size(); i++) {
            if (hasLtr(parts[i])) {
                return s;
            }
            visual = i == 0 ? Txt.prep(parts[i]) : Txt.prep(parts[i]) + " " + visual;
        }
        Txt.remember(s, visual);
        return s;
    }

    function hasLtr(word as String) as Boolean {
        var c = Txt.prep(word).toCharArray();
        for (var i = 0; i < c.size(); i++) {
            if (Fa._dir(c[i].toNumber()) == 0) {
                return true;
            }
        }
        return false;
    }

    //! `s` in lines of at most `max` pixels, broken between words. Only a single
    //! word wider than a whole line is broken inside.
    function lines(dc as Dc, size as Number, s as String, max as Number) as Array<String> {
        var out = [] as Array<String>;
        var parts = [] as Array<String>;
        var used = 0;
        var space = Txt.width(dc, size, " ");
        var all = words(s);
        for (var i = 0; i < all.size(); i++) {
            var word = all[i];
            // Words are measured one by one: shaping every longer line again takes too long.
            var ww = Txt.width(dc, size, word);
            if (parts.size() > 0 && used + space + ww <= max) {
                parts.add(word);
                used += space + ww;
                continue;
            }
            if (parts.size() > 0) {
                out.add(line(parts));
            }
            while (word.length() > 1 && ww > max) {
                // Longest part that fits, by halving.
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
                ww = Txt.width(dc, size, word);
            }
            parts = [word] as Array<String>;
            used = ww;
        }
        if (parts.size() > 0) {
            out.add(line(parts));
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

    //! "Tomorrow", "3d" style countdowns, short.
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
            case :nothing: return fa ? "مناسبتی نیست" : "Nothing coming up";
            case :afghan: return fa ? "نام ماه‌های افغانستان" : "Afghan month names";
            case :language: return fa ? "زبان" : "Language";
            case :occasions: return fa ? "مناسبت‌ها" : "Occasions";
            case :faces: return fa ? "همگام‌سازی صفحه‌ساعت" : "Watch face sync";
            case :facesOn: return fa ? "تاریخ، روزی یک بار" : "Date, once a day";
            case :on: return fa ? "روشن" : "On";
            case :off: return fa ? "خاموش" : "Off";
            case :persianLang: return fa ? "فارسی" : "Persian";
            case :englishLang: return fa ? "انگلیسی" : "English";
        }
        return "";
    }
}
