import Toybox.Lang;
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Test;

//! Unit tests, run in the simulator: monkeydo gahshomar-test.prg DEVICE -t
(:test)
module Tests {
    function eq(logger as Logger, what as String, got as Object?, want as Object?) as Boolean {
        var ok = (got == null && want == null) || (got != null && got.toString().equals(want.toString()));
        if (!ok) {
            logger.error(what + ": got " + got + ", want " + want);
        }
        return ok;
    }

    //! Every golden day from the Rust core converts both ways.
    (:test)
    function persianMatchesCore(logger as Logger) as Boolean {
        var r = Golden.ROWS;
        var ok = true;
        for (var i = 0; i < r.size(); i += 4) {
            var p = Cal.toPersian(r[i]);
            if (p == null || p[0] != r[i + 1] || p[1] != r[i + 2] || p[2] != r[i + 3]) {
                logger.error("toPersian(" + r[i] + ") = " + p + ", want " + r[i + 1] + "/" + r[i + 2] + "/" + r[i + 3]);
                ok = false;
            }
            if (Cal.fromPersian(r[i + 1], r[i + 2], r[i + 3]) != r[i]) {
                logger.error("fromPersian " + r[i + 1] + "/" + r[i + 2] + "/" + r[i + 3]);
                ok = false;
            }
        }
        return ok;
    }

    (:test)
    function gregorianRoundTrip(logger as Logger) as Boolean {
        var ok = eq(logger, "1970-01-01", Cal.fromGregorian(1970, 1, 1), 0);
        ok = eq(logger, "2026-12-18", Cal.fromGregorian(2026, 12, 18), 20805) && ok;
        ok = eq(logger, "1821-03-01", Cal.toGregorian(Cal.fromGregorian(1821, 3, 1)), [1821, 3, 1]) && ok;
        for (var z = -60000; z < 60000; z += 997) {
            var g = Cal.toGregorian(z);
            if (Cal.fromGregorian(g[0], g[1], g[2]) != z) {
                logger.error("gregorian round trip " + z);
                ok = false;
            }
        }
        // 2026-12-18 was a Friday (6 from Saturday).
        ok = eq(logger, "weekday", Cal.weekday(20805), 6) && ok;
        return ok;
    }

    (:test)
    function knownDates(logger as Logger) as Boolean {
        var ok = eq(logger, "27 Azar 1405", Cal.toPersian(Cal.fromGregorian(2026, 12, 18)), [1405, 9, 27]);
        ok = eq(logger, "Nowruz 1403", Cal.toGregorian(Cal.nowruz(1403)), [2024, 3, 20]) && ok;
        ok = eq(logger, "Nowruz 1405", Cal.toGregorian(Cal.nowruz(1405)), [2026, 3, 21]) && ok;
        ok = eq(logger, "30 Esfand 1403 exists", Cal.persianMonthLength(1403, 12), 30) && ok;
        ok = eq(logger, "out of range", Cal.toPersian(Cal.fromGregorian(1700, 1, 1)), null) && ok;
        return ok;
    }

    (:test)
    function occasions(logger as Logger) as Boolean {
        // The screenshots before this leave choices made on the watch, which win over "occ".
        Store.set("occSet", null);
        Store.set("occ", true);
        Store.set("events", [] as Array<PropertyValueType>);
        Store.set("langSet", "en");
        var from = Cal.fromGregorian(2018, 3, 1);
        var l = Store.between(from, Cal.fromGregorian(2018, 3, 31));
        // Nowruz 1397 fell on a Wednesday, so Chaharshanbe Suri was a week earlier.
        var ok = eq(logger, "suri 1397", Cal.toGregorian(l[0][0] as Number), [2018, 3, 13]);
        ok = eq(logger, "nowruz 1397", l[1][1], "Nowruz") && ok;
        var y = Store.between(Cal.fromGregorian(2026, 12, 21), Cal.fromGregorian(2026, 12, 21));
        ok = eq(logger, "yalda", y.size() > 0 ? y[0][1] : null, "Yalda night") && ok;
        Store.set("occ", false);
        ok = eq(logger, "occasions off", Store.between(from, from + 30).size(), 0) && ok;
        Store.set("occ", true);
        // A choice made on the watch outlasts the phone's next message.
        Store.set("occSet", false);
        Store.receive({"occ" => true});
        ok = eq(logger, "watch choice kept", Store.occasions(), false) && ok;
        Store.set("occSet", null);
        ok = eq(logger, "back to phone", Store.occasions(), true) && ok;
        return ok;
    }

    (:test)
    function events(logger as Logger) as Boolean {
        Store.set("langSet", "en");
        Store.set("occ", false);
        Store.receive({"lang" => "fa", "events" => [
            {"t" => "Sara", "c" => 0, "m" => 9, "d" => 28, "y" => 1380},
            {"t" => "Leap", "c" => 0, "m" => 12, "d" => 30},
            {"t" => "Feb 29", "c" => 1, "m" => 2, "d" => 29},
            {"bad" => 1}
        ]});
        var ok = eq(logger, "kept", Store.events().size(), 3);
        var today = Cal.fromGregorian(2026, 12, 18);
        // Coming up looks 60 days ahead: only Sara (tomorrow), not 28 Feb (72 days) or 29 Esfand.
        var next = Store.upcoming(today, 3);
        ok = eq(logger, "coming up 60 days", next.size(), 1) && ok;
        ok = eq(logger, "first", next[0][1], "Sara") && ok;
        ok = eq(logger, "first day", Cal.toGregorian(next[0][0] as Number), [2026, 12, 19]) && ok;
        var up = Store.between(today, today + 100);
        // 29 February falls on the 28th in a common year (2027-02-28 = 9 Esfand 1405) ...
        ok = eq(logger, "feb 29 clamp", Cal.toGregorian(up[1][0] as Number), [2027, 2, 28]) && ok;
        // ... and 30 Esfand on 29 Esfand.
        ok = eq(logger, "leap clamp", Cal.toPersian(up[2][0] as Number), [1405, 12, 29]) && ok;
        // What is kept of Coming up goes when the phone or the watch changes something.
        Store.set("occ", true);
        ok = eq(logger, "occasions on", Store.upcoming(today, 9).size() > 1, true) && ok;
        Store.set("occ", false);
        ok = eq(logger, "occasions off again", Store.upcoming(today, 9).size(), 1) && ok;
        // Before its start year an event does not happen.
        var early = Store.between(Cal.fromPersian(1379, 1, 1), Cal.fromPersian(1379, 12, 29));
        var sara = false;
        for (var i = 0; i < early.size(); i++) {
            sara = sara || early[i][1].equals("Sara");
        }
        ok = eq(logger, "start year", sara, false) && ok;
        ok = eq(logger, "language from phone", Store.receive({"lang" => "fa"}) && Store.lang().equals("en"), true) && ok;
        Store.set("langSet", null);
        ok = eq(logger, "phone language used", Store.lang(), "fa") && ok;
        ok = eq(logger, "not ours", Store.receive("hello"), false) && ok;
        return ok;
    }

    function codes(s as String) as Array<Number> {
        var c = s.toCharArray();
        var out = [] as Array<Number>;
        for (var i = 0; i < c.size(); i++) {
            out.add(c[i].toNumber());
        }
        return out;
    }

    function form(letter as Number, which as Number) as Number {
        var f = FaGlyphs.FORMS;
        for (var i = 0; i < f.size(); i += 5) {
            if (f[i] == letter) {
                return f[i + 1 + which];
            }
        }
        return -1;
    }

    (:test)
    function shaping(logger as Logger) as Boolean {
        // "بد": beh initial, dal final; in visual order dal comes first.
        var ok = eq(logger, "join", codes(Fa.visual("بد")), [form(0x062F, 1), form(0x0628, 2)]);
        // A non-joining letter breaks the join: "دب" = dal isolated, beh isolated.
        ok = eq(logger, "break", codes(Fa.visual("دب")), [form(0x0628, 0), form(0x062F, 0)]) && ok;
        // Lam-alef is one glyph.
        ok = eq(logger, "lam-alef", codes(Fa.visual("لا")), [FaGlyphs.LAM_ALEF[10]]) && ok;
        // Zero-width non-joiner stops joining and is not drawn.
        ok = eq(logger, "zwnj", Fa.visual("ه‌ش").length(), 2) && ok;
        // Persian digits keep left-to-right order and come first (right side) in RTL text.
        var v = codes(Fa.visual("ب ۱۲"));
        ok = eq(logger, "digits", v, [FaGlyphs.DIGIT_0 + 1, FaGlyphs.DIGIT_0 + 2, 0x20, form(0x0628, 0)]) && ok;
        // Latin inside Persian stays left to right.
        v = codes(Fa.visual("ب ab"));
        ok = eq(logger, "latin", v, [0x61, 0x62, 0x20, form(0x0628, 0)]) && ok;
        // Brackets mirror in right-to-left text.
        v = codes(Fa.visual("(ب)"));
        ok = eq(logger, "mirror", v, [0x28, form(0x0628, 0), 0x29]) && ok;
        ok = eq(logger, "fa digits", Fa.digits(1405), "۱۴۰۵") && ok;
        // A tashdid is dropped and the letters around it still join: "بّد" = "بد".
        ok = eq(logger, "harakat", codes(Fa.visual("بّد")), codes(Fa.visual("بد"))) && ok;
        return ok;
    }

    //! Long names wrap between words: nothing is lost and no line is too wide.
    (:test)
    function wrapping(logger as Logger) as Boolean {
        var dc = (Graphics.createBufferedBitmap({:width => 50, :height => 50}).get() as Graphics.BufferedBitmap).getDc();
        var ok = true;
        var names = {"en" => "Mum and Dad's wedding anniversary", "fa" => "سالگرد ازدواج مامان و بابا"};
        var langs = ["en", "fa"];
        for (var i = 0; i < 2; i++) {
            Store.set("langSet", langs[i]);
            Txt.release();
            var name = names[langs[i]] as String;
            var max = Txt.width(dc, Txt.S, name) / 2;
            var l = Wrap.lines(dc, Txt.S, name, max);
            var joined = "";
            for (var k = 0; k < l.size(); k++) {
                joined += (k == 0 ? "" : " ") + l[k];
                ok = eq(logger, "line fits", Txt.width(dc, Txt.S, l[k]) <= max, true) && ok;
            }
            ok = eq(logger, "all words kept", joined, name) && ok;
            ok = eq(logger, "needs lines", Wrap.fits(dc, Txt.S, name, max, 1), false) && ok;
            ok = eq(logger, "fits", Wrap.fits(dc, Txt.S, name, max, l.size()), true) && ok;
            // A word wider than the line is broken, not lost; spaces at the end are ignored.
            ok = eq(logger, "wide word", Wrap.fits(dc, Txt.S, name, 5, 99), false) && ok;
            ok = eq(logger, "end space", Wrap.words(name + "  ").size(), Wrap.words(name).size()) && ok;
        }
        Store.set("langSet", null);
        Txt.release();
        return ok;
    }

    //! A line put together from shaped words is the same as the line shaped at once.
    (:test)
    function lineShaping(logger as Logger) as Boolean {
        Store.set("langSet", "fa");
        var ok = true;
        var texts = ["سالگرد ازدواج مامان و بابا", "تولد دخترخالهٔ عزیزم", "نام ماه‌های (افغانی) ما", "کلاس ۱۲ تا ۱۴ امروز", "تولد Sara Ahmadi امروز"];
        for (var i = 0; i < texts.size(); i++) {
            Txt._shaped = {} as Dictionary<String, String>;
            var l = Wrap.line(Wrap.words(texts[i]));
            ok = eq(logger, "line", l, texts[i]) && ok;
            ok = eq(logger, "shaped", codes(Txt.prep(l)), codes(Fa.visual(texts[i]))) && ok;
        }
        Store.set("langSet", null);
        return ok;
    }

    //! Skipping events by month and day loses none that falls in the days asked for.
    (:test)
    function eventsInRange(logger as Logger) as Boolean {
        Store.set("langSet", "en");
        Store.set("occ", false);
        var ok = true;
        var dates = [[0, 12, 30], [0, 1, 1], [0, 9, 28], [1, 2, 30], [1, 12, 31], [1, 1, 1], [1, 2, 31]];
        for (var i = 0; i < dates.size(); i++) {
            var d = dates[i];
            Store.receive({"events" => [{"t" => "x", "c" => d[0], "m" => d[1], "d" => d[2]}]});
            // Every day it falls on over two years, one long look (nothing is skipped) ...
            var from = Cal.fromGregorian(2026, 1, 1);
            var all = Store.between(from, from + 800);
            for (var k = 0; k < all.size(); k++) {
                var z = all[k][0] as Number;
                // ... is found by the 60-day look from that day, a week and 60 days before.
                var back = [0, 7, 60];
                for (var b = 0; b < 3; b++) {
                    ok = eq(logger, d + " -" + back[b], Store.upcoming(z - back[b], 1).size(), 1) && ok;
                }
                ok = eq(logger, d + " too late", Store.upcoming(z + 1, 1).size(), 0) && ok;
                ok = eq(logger, d + " too early", Store.upcoming(z - 61, 1).size(), 0) && ok;
            }
            ok = eq(logger, d + " found", all.size() >= 2, true) && ok;
        }
        Store.receive({"events" => [{"t" => "x", "c" => 1, "m" => 1, "d" => 2}]});
        ok = eq(logger, "one event", Store.upcoming(Cal.fromGregorian(2027, 1, 1), 1).size(), 1) && ok;
        Store.receive({"events" => []});
        ok = eq(logger, "phone removed it", Store.upcoming(Cal.fromGregorian(2027, 1, 1), 1).size(), 0) && ok;
        Store.set("occ", true);
        Store.set("langSet", null);
        return ok;
    }
}
