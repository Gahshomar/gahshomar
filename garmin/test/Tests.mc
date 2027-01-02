import Toybox.Lang;
import Toybox.Application.Storage;
import Toybox.Background;
import Toybox.Graphics;
import Toybox.System;
import Toybox.Test;
import Toybox.Time;
import Toybox.WatchUi;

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

    //! 1290 to 1303: the months of the time, 29 to 32 days, as the core has them.
    (:test)
    function oldMonths(logger as Logger) as Boolean {
        // The coup of 3 Esfand 1299 was on 21 February 1921.
        var ok = eq(logger, "3 Esfand 1299", Cal.toGregorian(Cal.fromPersian(1299, 12, 3)), [1921, 2, 21]);
        ok = eq(logger, "21 February 1921", Cal.toPersian(Cal.fromGregorian(1921, 2, 21)), [1299, 12, 3]) && ok;
        ok = eq(logger, "32 Khordad 1302", Cal.toPersian(Cal.fromGregorian(1923, 6, 22)), [1302, 3, 32]) && ok;
        ok = eq(logger, "Khordad 1302", Cal.persianMonthLength(1302, 3), 32) && ok;
        ok = eq(logger, "Farvardin 1290", Cal.persianMonthLength(1290, 1), 30) && ok;
        ok = eq(logger, "30 Esfand 1303", Cal.toPersian(Cal.fromGregorian(1925, 3, 20)), [1303, 12, 30]) && ok;
        ok = eq(logger, "Nowruz 1304", Cal.toPersian(Cal.fromGregorian(1925, 3, 21)), [1304, 1, 1]) && ok;
        ok = eq(logger, "Esfand 1289", Cal.toPersian(Cal.fromGregorian(1911, 3, 21)), [1289, 12, 29]) && ok;
        ok = eq(logger, "Nowruz 1290", Cal.toPersian(Cal.fromGregorian(1911, 3, 22)), [1290, 1, 1]) && ok;
        // Every year of the table: its months fill it, day after day.
        for (var y = CoreTables.OLD_FIRST_YEAR; y <= CoreTables.OLD_LAST_YEAR; y++) {
            var z = Cal.nowruz(y);
            for (var m = 1; m <= 12; m++) {
                var len = Cal.persianMonthLength(y, m);
                if (len < 29 || len > 32 || Cal.fromPersian(y, m, 1) != z) {
                    logger.error("month " + y + "/" + m);
                    ok = false;
                }
                z += len;
            }
            ok = eq(logger, "year " + y, z, Cal.nowruz(y + 1)) && ok;
        }
        // The converter's day goes round a month of 32 days, and 32 becomes 31 a month on.
        var c = at(1302, 3, 31, 0);
        c.turn(1);
        ok = eq(logger, "day 32", persian(c), [1302, 3, 32]) && ok;
        c.turn(1);
        ok = eq(logger, "32 to 1", persian(c), [1302, 3, 1]) && ok;
        c = at(1302, 3, 32, 1);
        c.turn(1);
        ok = eq(logger, "32 to 31", persian(c), [1302, 4, 31]) && ok;
        // Yalda, 30 Azar, in a year whose Azar had 29 days.
        ok = eq(logger, "Yalda 1299", Cal.toPersian(Occasions.day(9, 1299)), [1299, 9, 29]) && ok;
        return ok;
    }

    //! Days since 1970 of a Persian date, and the converter opened on it.
    function at(y as Number, m as Number, d as Number, part as Number) as Converter {
        var c = new Converter(Cal.fromPersian(y, m, d));
        c.focus = part;
        return c;
    }

    function persian(c as Converter) as Array<Number>? {
        return Cal.toYmd(Cal.PERSIAN, c.day);
    }

    function gregorian(c as Converter) as Array<Number>? {
        return Cal.toYmd(Cal.GREGORIAN, c.day);
    }

    (:test)
    function converterParts(logger as Logger) as Boolean {
        // Start goes through all eight parts and back to the first.
        var c = at(1405, 10, 3, 0);
        var ok = eq(logger, "opens", gregorian(c), [2026, 12, 24]);
        for (var i = 0; i < 8; i++) {
            ok = eq(logger, "part", c.focus, i) && ok;
            c.next();
        }
        ok = eq(logger, "round", c.focus, 0) && ok;
        // Entering 12 Mordad 1366 gives 3 August 1987.
        c.turn(9);
        c.next();
        c.turn(-5);
        c.next();
        c.turn(-4);
        c.next();
        c.turn(1);
        ok = eq(logger, "entered", persian(c), [1366, 5, 12]) && ok;
        ok = eq(logger, "converted", gregorian(c), [1987, 8, 3]) && ok;
        // And the other way: the Gregorian month changes the Persian date.
        c.focus = 5;
        c.turn(1);
        ok = eq(logger, "gregorian month", gregorian(c), [1987, 9, 3]) && ok;
        ok = eq(logger, "persian follows", persian(c), [1366, 6, 12]) && ok;
        return ok;
    }

    (:test)
    function converterEdges(logger as Logger) as Boolean {
        // Days go round inside their month, months inside their year.
        var c = at(1405, 12, 29, 0);
        c.turn(1);
        var ok = eq(logger, "day round", persian(c), [1405, 12, 1]);
        c.turn(-1);
        ok = eq(logger, "day back", persian(c), [1405, 12, 29]) && ok;
        c.focus = 1;
        c.turn(1);
        ok = eq(logger, "month round", persian(c), [1405, 1, 29]) && ok;
        c.turn(-13);
        ok = eq(logger, "month back", persian(c), [1405, 12, 29]) && ok;
        // A day the new month or year lacks becomes its last day.
        c = at(1405, 6, 31, 1);
        c.turn(1);
        ok = eq(logger, "31 to 30", persian(c), [1405, 7, 30]) && ok;
        c = at(1403, 12, 30, 3);
        c.turn(1);
        ok = eq(logger, "leap to common", persian(c), [1404, 12, 29]) && ok;
        c = new Converter(Cal.fromGregorian(2024, 2, 29));
        c.focus = 7;
        c.turn(1);
        ok = eq(logger, "29 February", gregorian(c), [2025, 2, 28]) && ok;
        // The years stop where one of the calendars would run out.
        for (var part = 2; part < 8; part += part == 3 ? 3 : 1) {
            var cal = Converter.calendar(part);
            for (var dir = -1; dir <= 1; dir += 2) {
                c = at(1405, 1, 1, part);
                for (var i = 0; i < 60; i++) {
                    c.turn(dir * 10);
                }
                var want = cal == Cal.PERSIAN ? (dir < 0 ? 1201 : 1599) : (dir < 0 ? 1823 : 2220);
                var y = Cal.toYmd(cal, c.day);
                ok = eq(logger, "end of years", y == null ? null : y[0], want) && ok;
                ok = eq(logger, "persian exists", persian(c) != null, true) && ok;
                // Every month and day of the last year still converts.
                c.focus = part < 4 ? 1 : 5;
                for (var m = 0; m < 12; m++) {
                    c.turn(1);
                    ok = eq(logger, "persian in every month", persian(c) != null, true) && ok;
                }
            }
        }
        return ok;
    }

    //! The converter's screen and what its buttons and touches go to, on a drawing the size of the watch.
    function screen(lang as String) as ConvertDelegate {
        Storage.setValue("langSet", lang);
        Txt.release();
        var w = System.getDeviceSettings().screenWidth;
        var dc = (Graphics.createBufferedBitmap({:width => w, :height => w}).get() as Graphics.BufferedBitmap).getDc();
        var v = new ConvertView();
        v.conv = at(1405, 10, 3, 0);
        v.onUpdate(dc);
        return new ConvertDelegate(v);
    }

    function drag(d as ConvertDelegate, x as Number, from as Number, to as Number) as Void {
        d.drag(true, x, from);
        d.drag(false, x, (from + to) / 2);
        d.drag(false, x, to);
    }

    //! No arrow of the converter touches the arc beside the Start button.
    (:test)
    function arrowsClearOfStart(logger as Logger) as Boolean {
        var ok = true;
        var langs = ["en", "fa"];
        for (var i = 0; i < 2; i++) {
            var d = screen(langs[i]);
            var w = System.getDeviceSettings().screenWidth;
            var dc = (Graphics.createBufferedBitmap({:width => w, :height => w}).get() as Graphics.BufferedBitmap).getDc();
            ok = eq(logger, langs[i], d.view.clearOfStart(dc), true) && ok;
        }
        return ok;
    }

    (:test)
    function buttonsAndTouch(logger as Logger) as Boolean {
        var ok = true;
        var langs = ["en", "fa"];
        for (var i = 0; i < 2; i++) {
            var fa = i == 1;
            var d = screen(langs[i]);
            var c = d.view.conv;
            var w = d.view._w;
            var y = w * 3 / 10;
            // A tap or a swipe also calls these. They must stay unanswered, or the
            // watch never calls onTap and onSwipe (the first beta's fault).
            ok = eq(logger, "select left alone", d.onSelect(), false) && ok;
            ok = eq(logger, "next left alone", d.onNextPage(), false) && ok;
            ok = eq(logger, "previous left alone", d.onPreviousPage(), false) && ok;
            d.key(WatchUi.KEY_UP);
            ok = eq(logger, "up", persian(c), [1405, 10, 4]) && ok;
            d.key(WatchUi.KEY_ENTER);
            d.key(WatchUi.KEY_DOWN);
            ok = eq(logger, "start, down", persian(c), [1405, 9, 4]) && ok;
            ok = eq(logger, "back leaves", d.key(WatchUi.KEY_ESC), false) && ok;
            // Taps select the part under the finger; the year is on the left in Persian.
            var ys = [y, w - y];
            for (var k = 0; k < 2; k++) {
                d.tap(fa ? w - 20 : 20, ys[k]);
                ok = eq(logger, "tap day", c.focus, k * 4) && ok;
                d.tap(d.view._colX[1], ys[k]);
                ok = eq(logger, "tap month", c.focus, k * 4 + 1) && ok;
                d.tap(d.view._colX[2] - d.view._colW[2] / 4, ys[k]);
                ok = eq(logger, "tap tens", c.focus, k * 4 + 2) && ok;
                d.tap(d.view._colX[2] + d.view._colW[2] / 2 - 2, ys[k]);
                ok = eq(logger, "tap ones", c.focus, k * 4 + 3) && ok;
            }
            ok = eq(logger, "taps change nothing", persian(c), [1405, 9, 4]) && ok;
            // Moving a finger up over the Persian month, three steps; its swipe adds nothing.
            var three = d.view.stepSize() * 3;
            drag(d, d.view._colX[1], y, y - three);
            d.swipe(WatchUi.SWIPE_UP);
            ok = eq(logger, "drag up", persian(c), [1405, 12, 4]) && ok;
            drag(d, d.view._colX[1], y, y + three);
            ok = eq(logger, "drag down", persian(c), [1405, 9, 4]) && ok;
            d.swipe(WatchUi.SWIPE_DOWN);
            // A flick shorter than a step moves one step.
            drag(d, d.view._colX[1], y, y - 3);
            d.swipe(WatchUi.SWIPE_UP);
            ok = eq(logger, "flick", persian(c), [1405, 10, 4]) && ok;
            // A swipe without a drag moves the selected part.
            d.swipe(WatchUi.SWIPE_DOWN);
            ok = eq(logger, "swipe", persian(c), [1405, 9, 4]) && ok;
            // The end of the swipe that opened the converter is not a drag of its own.
            d.drag(false, d.view._colX[1], y);
            ok = eq(logger, "a drag from another page", persian(c), [1405, 9, 4]) && ok;
            ok = eq(logger, "swipe right goes back", d.swipe(WatchUi.SWIPE_RIGHT), false) && ok;
        }
        Storage.deleteValue("langSet");
        Txt.release();
        return ok;
    }

    (:test)
    function occasions(logger as Logger) as Boolean {
        // Nowruz 1397 fell on a Wednesday, so Chaharshanbe Suri was a week earlier.
        var suri = Occasions.on(Cal.fromGregorian(2018, 3, 13));
        var ok = eq(logger, "suri 1396", suri == null ? null : CoreTables.OCC_MONTH[suri], 0);
        ok = eq(logger, "not a day before Nowruz", Occasions.on(Cal.fromGregorian(2018, 3, 20)), null) && ok;
        var yalda = Occasions.on(Cal.fromGregorian(2026, 12, 21));
        ok = eq(logger, "yalda", yalda == null ? null : CoreTables.OCC_EN[yalda], "Yalda night") && ok;
        ok = eq(logger, "an ordinary day", Occasions.on(Cal.fromGregorian(2026, 12, 24)), null) && ok;
        // Every occasion once, within a year, in order; the list on each day of the year.
        var from = Cal.fromPersian(1404, 12, 1);
        for (var z = from; z < from + 366; z += 5) {
            var l = Occasions.next(z);
            ok = eq(logger, "all", l.size(), CoreTables.OCC_MONTH.size()) && ok;
            for (var i = 0; i < l.size(); i++) {
                var fine = l[i][0] >= z && l[i][0] <= z + 372 && (i == 0 || l[i][0] >= l[i - 1][0]) && Occasions.on(l[i][0]) == l[i][1];
                ok = eq(logger, "next " + z + " " + i, fine, true) && ok;
            }
        }
        return ok;
    }

    //! Coming up: 60 days ahead, none when occasions are off, names in the language chosen.
    (:test)
    function comingUp(logger as Logger) as Boolean {
        Storage.deleteValue("occSet");
        Storage.setValue("langSet", "en");
        var z = Cal.fromGregorian(2026, 12, 18);
        var l = Occasions.upcoming(z);
        var ok = eq(logger, "two in 60 days", l.size(), 2);
        ok = eq(logger, "first", l[0], [Cal.fromGregorian(2026, 12, 21), "Yalda night"]) && ok;
        ok = eq(logger, "the 60th day counts", Occasions.upcoming(l[1][0] as Number - 60).size() > 1, true) && ok;
        ok = eq(logger, "the 61st does not", Occasions.upcoming(Cal.fromGregorian(2026, 12, 21) - 61).size(), 0) && ok;
        Storage.setValue("langSet", "fa");
        ok = eq(logger, "in Persian", Occasions.upcoming(z)[0][1], "شب یلدا") && ok;
        Settings.change(:occasions);
        ok = eq(logger, "turned off", Occasions.upcoming(z).size(), 0) && ok;
        Settings.change(:occasions);
        ok = eq(logger, "on again", Occasions.upcoming(z).size(), 2) && ok;
        Storage.deleteValue("langSet");
        Storage.deleteValue("occSet");
        Txt.release();
        return ok;
    }

    //! Today and Coming up draw in both languages, with and without occasions, and Down and Up turn them.
    (:test)
    function pages(logger as Logger) as Boolean {
        var w = System.getDeviceSettings().screenWidth;
        var dc = (Graphics.createBufferedBitmap({:width => w, :height => w}).get() as Graphics.BufferedBitmap).getDc();
        var ok = true;
        for (var i = 0; i < 4; i++) {
            Storage.setValue("langSet", i % 2 == 0 ? "en" : "fa");
            Storage.setValue("occSet", i < 2);
            Txt.release();
            var v = new MainView();
            var d = new MainDelegate(v);
            v.onUpdate(dc);
            ok = eq(logger, "up from Today", d.onPreviousPage(), false) && ok;
            ok = eq(logger, "down", d.onNextPage() && v.page == 1, true) && ok;
            v.onUpdate(dc);
            ok = eq(logger, "up", d.onPreviousPage() && v.page == 0, true) && ok;
        }
        Storage.deleteValue("langSet");
        Storage.deleteValue("occSet");
        Txt.release();
        return ok;
    }

    //! The date in the glance is whole in both languages and every month, with Iran's names of
    //! the months and with Afghanistan's, and in Persian large, not half as large as the English one.
    (:test)
    function glanceDateWhole(logger as Logger) as Boolean {
        var w = System.getDeviceSettings().screenWidth;
        var dc = (Graphics.createBufferedBitmap({:width => w, :height => w}).get() as Graphics.BufferedBitmap).getDc();
        var g = new DateGlance();
        // The row is a quarter of the screen high and about three quarters wide, on the
        // Venu 3S two thirds.
        var row = w * 2 / 3;
        var ok = true;
        for (var i = 0; i < 4; i++) {
            Storage.setValue("langSet", i % 2 == 0 ? "en" : "fa");
            Storage.setValue("afghanSet", i > 1);
            Txt.release();
            // The last day of each month, and the widest date of this century: 23 Ordibehesht 1433.
            for (var m = 0; m <= 12; m++) {
                var day = m == 0 ? Cal.fromPersian(1433, 2, 23) : Cal.fromPersian(1405, m, m <= 6 ? 31 : 29);
                var date = Words.date(Cal.PERSIAN, day, true);
                var size = g.dateSize(dc, date, row, w / 4);
                ok = eq(logger, date + " whole", Txt.width(dc, size, date) <= g.limit(row), true) && ok;
                if (i % 2 == 1) {
                    // In Persian never the smallest size, under the round edge too (watches without
                    // a Down button), and so at least about 70% of the largest: its line is at
                    // least two thirds as high (the smallest size's is 0.57 to 0.66).
                    ok = eq(logger, date + " large", size != Txt.N, true) && ok;
                    var high = Txt.height(dc, size) * 100 >= Txt.height(dc, Txt.G) * 67;
                    ok = eq(logger, date + " 70% of the largest", high, true) && ok;
                }
            }
        }
        Storage.deleteValue("langSet");
        Storage.deleteValue("afghanSet");
        Txt.release();
        return ok;
    }

    //! The names of the months: Iran's, or Afghanistan's when the settings say so, in both
    //! languages. The Gregorian months stay, and watch faces get the chosen names in Latin letters.
    (:test)
    function afghanNames(logger as Logger) as Boolean {
        Storage.deleteValue("afghanSet");
        var ok = true;
        var langs = ["en", "fa"];
        for (var i = 0; i < 4; i++) {
            var fa = i % 2 == 1;
            var af = i > 1;
            Storage.setValue("langSet", langs[i % 2]);
            if (i == 2) {
                // Chosen the way the settings do it.
                Settings.change(:afghan);
            }
            ok = eq(logger, "setting", Store.afghan(), af) && ok;
            var iran = fa ? CoreTables.MONTHS_FA : CoreTables.MONTHS_EN;
            var afghan = fa ? CoreTables.MONTHS_AF_FA : CoreTables.MONTHS_AF_EN;
            var want = af ? afghan : iran;
            var faces = af ? CoreTables.MONTHS_AF_EN : CoreTables.MONTHS_EN;
            var other = fa ? CoreTables.GMONTHS_FA : CoreTables.GMONTHS_EN;
            for (var m = 1; m <= 12; m++) {
                var z = Cal.fromPersian(1405, m, 1);
                ok = eq(logger, "month " + m, Words.monthName(Cal.PERSIAN, m), want[m - 1]) && ok;
                ok = eq(logger, "date " + m, Words.date(Cal.PERSIAN, z, true), Txt.num(1) + " " + want[m - 1] + " " + Txt.num(1405)) && ok;
                ok = eq(logger, "watch faces " + m, Publish.dates(z), ["1 " + faces[m - 1], "1", "1 " + faces[m - 1] + " 1405"]) && ok;
                ok = eq(logger, "gregorian " + m, Words.monthName(Cal.GREGORIAN, m), other[m - 1]) && ok;
            }
        }
        Settings.change(:afghan);
        ok = eq(logger, "off again", Words.monthName(Cal.PERSIAN, 1), CoreTables.MONTHS_FA[0]) && ok;
        Storage.deleteValue("afghanSet");
        Storage.deleteValue("langSet");
        Txt.release();
        return ok;
    }

    //! Updating from the beta that got its settings from the phone.
    (:test)
    function phoneSettingsStay(logger as Logger) as Boolean {
        Storage.deleteValue("langSet");
        Storage.deleteValue("occSet");
        Storage.setValue("afghanSet", false);
        Storage.setValue("lang", "fa");
        Storage.setValue("occ", false);
        Storage.setValue("afghan", true);
        Storage.setValue("events", ["x"]);
        Store.dropPhone();
        var ok = eq(logger, "language stays", Store.lang(), "fa");
        ok = eq(logger, "occasions stay off", Store.occasionsOn(), false) && ok;
        ok = eq(logger, "the watch's own choice wins", Store.afghan(), false) && ok;
        ok = eq(logger, "events are gone", Storage.getValue("events"), null) && ok;
        // Changed on the watch later: the next start keeps that.
        Storage.setValue("langSet", "en");
        Store.dropPhone();
        ok = eq(logger, "later choice stays", Store.lang(), "en") && ok;
        Storage.deleteValue("langSet");
        Storage.deleteValue("occSet");
        Storage.deleteValue("afghanSet");
        return ok;
    }

    //! The date for watch faces, and its one wake-up a day.
    (:test)
    function watchFaces(logger as Logger) as Boolean {
        Storage.deleteValue("facesSet");
        Storage.setValue("afghanSet", false);
        var z = Cal.fromGregorian(2026, 12, 24);
        var ok = eq(logger, "dates", Publish.dates(z), ["3 Dey", "3", "3 Dey 1405"]);
        ok = eq(logger, "short", Publish.short3("3 Dey"), "3 DEY") && ok;
        ok = eq(logger, "short day", Publish.short3("3"), "3") && ok;
        ok = eq(logger, "short with year", Publish.short3("30 Ordibehesht 1405"), "30 ORD 1405") && ok;
        // Three texts, in the order of the ids in complications.xml: day and month; day; day,
        // month, year. In Latin letters also when the app is in Persian, with the names of the
        // months chosen in the settings, and in capitals never longer than "31 ORD 1405".
        Storage.setValue("langSet", "fa");
        var names = [CoreTables.MONTHS_EN, CoreTables.MONTHS_AF_EN];
        for (var a = 0; a < 2; a++) {
            Storage.setValue("afghanSet", a == 1);
            for (var m = 1; m <= 12; m++) {
                var day = m <= 6 ? "31" : "29";
                var name = names[a][m - 1];
                var d = Publish.dates(Cal.fromPersian(1405, m, m <= 6 ? 31 : 29));
                ok = eq(logger, "three dates", d, [day + " " + name, day, day + " " + name + " 1405"]) && ok;
                ok = eq(logger, name + " in Latin letters", latin(d[0] + d[1] + d[2]), true) && ok;
                var cut = day + " " + (name.substring(0, 3) as String).toUpper();
                ok = eq(logger, name + " short", [Publish.short3(d[0]), Publish.short3(d[1]), Publish.short3(d[2])], [cut, day, cut + " 1405"]) && ok;
                ok = eq(logger, name + " short length", cut.length() <= 6, true) && ok;
            }
        }
        ok = eq(logger, "afghan names", Publish.dates(z), ["3 Jadi", "3", "3 Jadi 1405"]) && ok;
        Storage.setValue("afghanSet", false);
        Storage.deleteValue("langSet");
        ok = eq(logger, "no date", Publish.dates(Cal.fromGregorian(1700, 1, 1)), ["--", "--", "--"]) && ok;
        ok = eq(logger, "short of no date", Publish.short3("--"), "--") && ok;
        var wait = Publish.nextMidnight().subtract(Time.now()).value();
        ok = eq(logger, "once a day", wait > 0 && wait <= 25 * 3600 + 60, true) && ok;
        // 24 hours after midnight: an ordinary day, clocks forward, back an hour, back half an hour.
        ok = eq(logger, "ordinary day", Publish.short(0, 0), 0) && ok;
        ok = eq(logger, "clocks forward", Publish.short(1, 0), 0) && ok;
        ok = eq(logger, "clocks back", Publish.short(23, 0), 3600) && ok;
        ok = eq(logger, "clocks back half an hour", Publish.short(23, 30), 1800) && ok;
        Publish.update();
        ok = eq(logger, "wake-up set", Background.getTemporalEventRegisteredTime() != null, true) && ok;
        Settings.change(:faces);
        ok = eq(logger, "turned off", Background.getTemporalEventRegisteredTime(), null) && ok;
        // Opening the app must not turn it on again.
        Publish.update();
        ok = eq(logger, "stays off", Background.getTemporalEventRegisteredTime(), null) && ok;
        Settings.change(:faces);
        ok = eq(logger, "on again", Background.getTemporalEventRegisteredTime() != null, true) && ok;
        Storage.deleteValue("facesSet");
        Storage.deleteValue("afghanSet");
        return ok;
    }

    //! The three columns stay apart and inside the round screen, whatever the language and names.
    (:test)
    function columnsFit(logger as Logger) as Boolean {
        var ok = true;
        var langs = ["en", "fa"];
        for (var i = 0; i < 4; i++) {
            Storage.setValue("afghanSet", i > 1);
            var v = screen(langs[i % 2]).view;
            var a = i % 2 == 0 ? 0 : 2;
            ok = eq(logger, "day and month apart", v._colX[a] + v._colW[a] / 2 < v._colX[1] - v._colW[1] / 2 + 1, true) && ok;
            ok = eq(logger, "month and year apart", v._colX[1] + v._colW[1] / 2 < v._colX[2 - a] - v._colW[2 - a] / 2 + 1, true) && ok;
            ok = eq(logger, "inside", v._colX[a] - v._colW[a] / 2 > 0 && v._colX[2 - a] + v._colW[2 - a] / 2 < v._w, true) && ok;
            ok = eq(logger, "tall enough", v._top >= 0, true) && ok;
        }
        Storage.deleteValue("afghanSet");
        Storage.deleteValue("langSet");
        Txt.release();
        return ok;
    }

    //! The converter's line between the two dates: the weekday with the day's occasion beside
    //! it ("Monday, Yalda night"), or the occasion alone where both are too wide. Whatever it
    //! says, it stays between the dates and inside the round screen, in both languages.
    (:test)
    function occasionBesideWeekday(logger as Logger) as Boolean {
        Storage.deleteValue("occSet");
        var w = System.getDeviceSettings().screenWidth;
        var dc = (Graphics.createBufferedBitmap({:width => w, :height => w}).get() as Graphics.BufferedBitmap).getDc();
        var ok = true;
        var langs = ["en", "fa"];
        var yalda = ["Monday, Yalda night", "دوشنبه، شب یلدا"];
        for (var i = 0; i < 2; i++) {
            var v = screen(langs[i]).view;
            var hS = Txt.height(dc, Txt.S);
            var top = v.middleTop(dc);
            ok = eq(logger, "under the Persian date", top >= v.rowTop(dc, Cal.PERSIAN) + v._rowH + v._gap + v._arrow, true) && ok;
            ok = eq(logger, "over the Gregorian date", top + hS <= v.rowTop(dc, Cal.GREGORIAN) - v._gap - v._arrow, true) && ok;
            for (var k = 0; k < CoreTables.OCC_MONTH.size(); k++) {
                v.conv = new Converter(Occasions.day(k, 1405));
                var text = v.middle(dc);
                var both = Words.weekday(v.conv.day) + (i == 0 ? ", " : "، ") + Occasions.name(dc, Txt.S, k, 0);
                var alone = Occasions.name(dc, Txt.S, k, v._w * 88 / 100);
                ok = eq(logger, text + ": beside the weekday, or alone", text.equals(both) || text.equals(alone), true) && ok;
                var half = Txt.width(dc, Txt.S, text) / 2;
                ok = eq(logger, text + " inside", half <= Ui.halfChord(v._w, v._h, top) && half <= Ui.halfChord(v._w, v._h, top + hS), true) && ok;
            }
            v.conv = new Converter(Cal.fromGregorian(2026, 12, 21));
            // Both words where the line has room for them (the loop above covers the narrow case).
            if (Txt.width(dc, Txt.S, yalda[i]) <= v._w * 88 / 100) {
                ok = eq(logger, "yalda", v.middle(dc), yalda[i]) && ok;
            }
            // The weekday alone: on an ordinary day, and on every day when occasions are off.
            Storage.setValue("occSet", false);
            ok = eq(logger, "occasions off", v.middle(dc), Words.weekday(v.conv.day)) && ok;
            Storage.deleteValue("occSet");
            v.conv = new Converter(Cal.fromGregorian(2026, 12, 24));
            ok = eq(logger, "ordinary day", v.middle(dc), Words.weekday(v.conv.day)) && ok;
        }
        Storage.deleteValue("langSet");
        Txt.release();
        return ok;
    }

    //! Today on the day of an occasion and on the day before one with a long name: the weekday
    //! at the top and the occasion's lines at the bottom are inside the round screen, and the
    //! occasion is under the date.
    (:test)
    function occasionOnToday(logger as Logger) as Boolean {
        Storage.deleteValue("occSet");
        var w = System.getDeviceSettings().screenWidth;
        var dc = (Graphics.createBufferedBitmap({:width => w, :height => w}).get() as Graphics.BufferedBitmap).getDc();
        // Yalda, Nowruz, the day before Chaharshanbe Suri, Ferdowsi Day.
        var days = [Occasions.day(9, 1405), Cal.nowruz(1406), Occasions.day(12, 1405) - 1, Occasions.day(3, 1405)];
        var ok = true;
        var langs = ["en", "fa"];
        for (var i = 0; i < 2; i++) {
            Storage.setValue("langSet", langs[i]);
            Txt.release();
            var v = new MainView();
            var under = Txt.height(dc, Txt.M) + Txt.height(dc, Txt.S) * 2;
            for (var k = 0; k < days.size(); k++) {
                var what = langs[i] + " " + Words.date(Cal.PERSIAN, days[k], false);
                v.drawToday(dc, days[k]);
                var d = v._drawn;
                ok = eq(logger, what + " has its occasion", d[3] > 0, true) && ok;
                var half = Txt.width(dc, Txt.M, Words.weekday(days[k])) / 2;
                ok = eq(logger, what + " weekday inside", d[0] >= 0 && half <= Ui.halfChord(w, w, d[0]), true) && ok;
                ok = eq(logger, what + " occasion under the date", d[1] >= d[0] + under, true) && ok;
                ok = eq(logger, what + " occasion inside", d[2] <= w && d[3] / 2 <= Ui.halfChord(w, w, d[2]), true) && ok;
            }
            Storage.setValue("occSet", false);
            v.drawToday(dc, days[0]);
            ok = eq(logger, "no occasion when they are off", v._drawn[3], 0) && ok;
            Storage.deleteValue("occSet");
        }
        Storage.deleteValue("langSet");
        Txt.release();
        return ok;
    }

    //! The settings: the Persian row for the names of the months says "Afghanistan", like the
    //! other apps, and fits its room in the size the menu picks for all rows; so does every
    //! value, in both languages. The widths of the other names are logged.
    (:test)
    function settingsFit(logger as Logger) as Boolean {
        var w = System.getDeviceSettings().screenWidth;
        var dc = (Graphics.createBufferedBitmap({:width => w, :height => w}).get() as Graphics.BufferedBitmap).getDc();
        var max = Settings.room(w);
        var rows = [:faces, :occasions, :afghan, :language] as Array<Symbol>;
        var values = [:facesOn, :on, :off, :persianLang, :englishLang] as Array<Symbol>;
        var ok = true;
        var langs = ["en", "fa"];
        for (var i = 0; i < 2; i++) {
            Storage.setValue("langSet", langs[i]);
            Txt.release();
            var size = Settings.labelSize(dc, max);
            for (var k = 0; k < rows.size(); k++) {
                var name = Words.get(rows[k]);
                var wide = Txt.width(dc, size, name);
                // The other rows and the English one are as they were: their widths go to the log
                // only (on the Venu 3S "Afghan month names" is 261 of 257 and still whole on screen).
                logger.debug(name + ": " + wide + " of " + max);
                if (rows[k] == :afghan && i == 1) {
                    ok = eq(logger, name + " fits", wide <= max, true) && ok;
                }
            }
            for (var k = 0; k < values.size(); k++) {
                var value = Words.get(values[k]);
                ok = eq(logger, value + " fits", Txt.width(dc, Txt.S, value) <= max, true) && ok;
            }
        }
        ok = eq(logger, "the other apps' word", Words.get(:afghan), "نام ماه‌های افغانستان") && ok;
        Storage.deleteValue("langSet");
        Txt.release();
        return ok;
    }

    //! Whether a text has nothing but Latin letters, digits and spaces.
    function latin(s as String) as Boolean {
        var c = codes(s);
        for (var i = 0; i < c.size(); i++) {
            if (c[i] < 0x20 || c[i] > 0x7E) {
                return false;
            }
        }
        return true;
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

    (:test)
    function wrapping(logger as Logger) as Boolean {
        var dc = (Graphics.createBufferedBitmap({:width => 50, :height => 50}).get() as Graphics.BufferedBitmap).getDc();
        var ok = true;
        var names = {"en" => "Mum and Dad's wedding anniversary", "fa" => "سالگرد ازدواج مامان و بابا"};
        var langs = ["en", "fa"];
        for (var i = 0; i < 2; i++) {
            Storage.setValue("langSet", langs[i]);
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
        Storage.deleteValue("langSet");
        Txt.release();
        return ok;
    }

    //! A line put together from shaped words is the same as the line shaped at once.
    (:test)
    function lineShaping(logger as Logger) as Boolean {
        Storage.setValue("langSet", "fa");
        var ok = true;
        var texts = ["سالگرد ازدواج مامان و بابا", "تولد دخترخالهٔ عزیزم", "نام ماه‌های (افغانی) ما", "کلاس ۱۲ تا ۱۴ امروز", "تولد Sara Ahmadi امروز"];
        for (var i = 0; i < texts.size(); i++) {
            Txt._shaped = {} as Dictionary<String, String>;
            var l = Wrap.line(Wrap.words(texts[i]));
            ok = eq(logger, "line", l, texts[i]) && ok;
            ok = eq(logger, "shaped", codes(Txt.prep(l)), codes(Fa.visual(texts[i]))) && ok;
        }
        Storage.deleteValue("langSet");
        return ok;
    }

    //! Issue #379: a view that is left open turns to the new day. Each asks for one drawing when
    //! the day is another one, also an earlier one (a flight to the west), and for none otherwise.
    (:test)
    function newDayOnTheScreen(logger as Logger) as Boolean {
        var main = new MainView();
        var glance = new DateGlance();
        var was = main.days.day;
        var ok = eq(logger, "today at first", was, Cal.today());
        var steps = [0, 1, 1, 2, 1] as Array<Number>;
        for (var i = 0; i < steps.size(); i++) {
            var want = i > 0 && steps[i] != steps[i - 1];
            ok = eq(logger, "Today and Coming up, look " + i, main.newDay(was + steps[i]), want) && ok;
            ok = eq(logger, "glance, look " + i, glance.newDay(was + steps[i]), want) && ok;
        }
        // Worked out before the drawing, which has little time for it.
        main.newDay(was + 5);
        ok = eq(logger, "coming up is the new day's", Occasions._for, (was + 5) + Store.lang() + Store.occasionsOn()) && ok;
        return ok;
    }

    //! The converter follows the new day only from the old today; a day that was picked stays.
    (:test)
    function newDayInTheConverter(logger as Logger) as Boolean {
        var v = new ConvertView();
        var was = v.days.day;
        var ok = eq(logger, "opens on today", v.conv.day, was);
        v.newDay(was);
        ok = eq(logger, "the same day", v.conv.day, was) && ok;
        v.newDay(was + 1);
        ok = eq(logger, "goes along", v.conv.day, was + 1) && ok;
        v.newDay(was);
        ok = eq(logger, "and back", v.conv.day, was) && ok;
        v.conv.focus = 2;
        v.conv.turn(1);
        var picked = v.conv.day;
        v.newDay(was + 1);
        ok = eq(logger, "picked stays", v.conv.day, picked) && ok;
        ok = eq(logger, "the part stays selected", v.conv.focus, 2) && ok;
        v.newDay(was + 2);
        ok = eq(logger, "picked stays the next day", v.conv.day, picked) && ok;
        // Over midnight under the settings: right when it is shown again.
        v = new ConvertView();
        v.conv.day = was - 1;
        v.days.day = was - 1;
        v.onShow();
        v.onHide();
        ok = eq(logger, "shown again", v.conv.day, Cal.today()) && ok;
        return ok;
    }

    //! The timer runs only between onShow and onHide (rule garmin-battery).
    (:test)
    function noTimerOffTheScreen(logger as Logger) as Boolean {
        var main = new MainView();
        var conv = new ConvertView();
        var glance = new DateGlance();
        var ok = eq(logger, "before", main.days.running() || conv.days.running() || glance.days.running(), false);
        // One after the other, as on the watch, which has three timers for an app.
        for (var i = 0; i < 2; i++) {
            main.onShow();
            ok = eq(logger, "Today shown", main.days.running(), true) && ok;
            main.onHide();
            conv.onShow();
            ok = eq(logger, "converter shown", conv.days.running(), true) && ok;
            conv.onHide();
            glance.onShow();
            ok = eq(logger, "glance shown", glance.days.running(), true) && ok;
            glance.onHide();
            ok = eq(logger, "hidden", main.days.running() || conv.days.running() || glance.days.running(), false) && ok;
        }
        return ok;
    }
}
