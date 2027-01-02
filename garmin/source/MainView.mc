import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! The app's two first pages: Today and Coming up. Down from Coming up opens the converter.
class MainView extends WatchUi.View {
    var page as Number = 0;
    var days as DayTimer = new DayTimer();
    // Where Today last drew, for the tests: the top of the weekday, the top and the bottom of
    // the occasion's lines, and how wide they are with their dot (0 without an occasion).
    var _drawn as Array<Number> = [0, 0, 0, 0] as Array<Number>;

    function initialize() {
        View.initialize();
    }

    //! Looks up the occasions before the first drawing: the watch limits how long each
    //! call may take, and drawing a long name needs most of that on a Forerunner 255.
    function onShow() as Void {
        Occasions.upcoming(Cal.today());
        Walk.page(page.toString());
        days.start(method(:look));
    }

    function onHide() as Void {
        days.stop();
    }

    function look() as Void {
        newDay(Cal.today());
    }

    //! Draws the page again when `today` is another day: Today, or Coming up with its days left.
    function newDay(today as Number) as Boolean {
        if (!days.turned(today)) {
            return false;
        }
        Occasions.upcoming(today); // before the drawing, as in onShow
        WatchUi.requestUpdate();
        return true;
    }

    function onUpdate(dc as Dc) as Void {
        Ui.clear(dc);
        if (page == 0) {
            drawToday(dc, Cal.today());
        } else {
            drawUpcoming(dc);
        }
        Hints.pages(dc, page, 3);
        Hints.start(dc);
    }

    function drawToday(dc as Dc, today as Number) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var p = Cal.toPersian(today);
        if (p == null) {
            return;
        }
        var hS = Txt.height(dc, Txt.M);
        var date = Words.date(Cal.PERSIAN, today, false);
        // The date is never cut and stays clear of the page dots at the left edge: a long
        // month name takes a smaller size.
        var free = w - (w > 300 ? 72 : 44);
        var top = Txt.XL;
        while (top < Txt.S && Txt.width(dc, top, date) > free) {
            top += 1;
        }
        var big = top;
        var mid = big < Txt.L ? Txt.L : Txt.M;
        var next = Occasions.upcoming(today);
        Seen.shown("today", today, next.size() > 0 ? (next[0][0] as Number) - today : null);
        var dot = hS / 5;
        var f = Txt.M;
        var lines = [] as Array<String>;
        var total = hS + Txt.height(dc, big) + Txt.height(dc, mid);
        if (next.size() > 0) {
            var name = next[0][1] as String;
            var rel = Words.until((next[0][0] as Number) - today);
            var text = name + (Store.isFa() ? "، " : " · ") + rel;
            // As wide as the screen allows at the last line's height (round screens
            // narrow towards the bottom): one line, then the small size, then more
            // lines (the name, then the countdown on its own), with the date smaller to make room.
            for (var n = 1; n <= 5; n++) {
                var step = n < 3 ? Txt.XL : n == 3 ? Txt.L : Txt.M;
                if (n == 1 && total + hS * 3 / 2 > h * 9 / 10) {
                    step = Txt.L;
                }
                big = step > top ? step : top;
                mid = big < Txt.L ? Txt.L : big < Txt.M ? Txt.M : Txt.S;
                var room = 0;
                for (var k = n == 1 ? 0 : 1; k < 2; k++) {
                    f = k == 0 ? Txt.M : Txt.S;
                    total = hS + Txt.height(dc, big) + Txt.height(dc, mid) + hS / 2 + (n == 1 ? hS : n * Txt.height(dc, f));
                    room = Ui.halfChord(w, h, (h + total) / 2) * 2 - dot * 3 - 12;
                    if (room < w / 3) {
                        room = w / 3;
                    }
                    if (n == 1) {
                        lines = Wrap.lines(dc, f, text, room);
                    } else {
                        lines = Wrap.lines(dc, f, name, room);
                        lines.add(rel);
                    }
                    if (lines.size() <= n) {
                        break;
                    }
                }
                if (lines.size() <= n) {
                    break;
                }
            }
        }
        var y = (h - total) / 2;
        var cx = w / 2;
        _drawn = [y, 0, 0, 0] as Array<Number>;
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, cx, y, Txt.M, Words.weekday(today), Graphics.TEXT_JUSTIFY_CENTER);
        y += hS;
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, cx, y, big, date, Graphics.TEXT_JUSTIFY_CENTER);
        y += Txt.height(dc, big);
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, cx, y, mid, Txt.num(p[0]), Graphics.TEXT_JUSTIFY_CENTER);
        y += Txt.height(dc, mid) + hS / 2;
        if (next.size() > 0) {
            var fa = Store.isFa();
            var lh = Txt.height(dc, f);
            var tw = 0;
            for (var i = 0; i < lines.size(); i++) {
                var lw = Txt.width(dc, f, lines[i]);
                tw = lw > tw ? lw : tw;
            }
            var startX = cx - (tw + dot * 3) / 2;
            var first = lines.size() == 1 ? y + (hS - lh) / 2 : y;
            _drawn = [_drawn[0], first, first + lines.size() * lh, tw + dot * 3] as Array<Number>;
            dc.setColor(Ui.OCCASION, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(fa ? startX + tw + dot * 2 : startX + dot, first + lh / 2, dot);
            dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
            for (var i = 0; i < lines.size(); i++) {
                if (i > 0 && i == lines.size() - 1) {
                    dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT); // the countdown
                }
                Txt.draw(dc, fa ? startX + tw : startX + dot * 3, first + i * lh, f, lines[i], Txt.start());
            }
        }
    }

    function drawUpcoming(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var today = Cal.today();
        var fa = Store.isFa();
        var hS = Txt.height(dc, Txt.S);
        var hM = Txt.height(dc, Txt.M);
        var rowH = hM + hS + hS / 2;
        var top = h / 12;
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        var y = top + hS + hS / 3;
        Txt.draw(dc, w / 2, top, Txt.S, Words.get(:upcoming), Graphics.TEXT_JUSTIFY_CENTER);
        var bottom = h - h / 10;
        var count = (bottom - y) / rowH;
        if (count < 1) {
            count = 1;
        }
        var items = Occasions.upcoming(today);
        Seen.shown("coming", today, items.size() > 0 ? (items[0][0] as Number) - today : null);
        if (items.size() > count) {
            items = items.slice(0, count);
        }
        if (items.size() == 0) {
            var none = Wrap.lines(dc, Txt.M, Words.get(:nothing), w * 8 / 10);
            dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
            for (var i = 0; i < none.size(); i++) {
                Txt.draw(dc, w / 2, (h - none.size() * hM) / 2 + i * hM, Txt.M, none[i], Graphics.TEXT_JUSTIFY_CENTER);
            }
            return;
        }
        var left = w * 3 / 20;
        var right = w - left;
        var dot = hM / 6;
        // Beside its countdown each name gets one line in the medium size or up to two
        // in the small one. When a name needs more, every row puts the countdown after
        // the date instead, and the names use the whole width.
        var size = Txt.M;
        var beside = true;
        for (var i = 0; i < items.size(); i++) {
            var name = items[i][1] as String;
            var z = items[i][0] as Number;
            var u = Txt.width(dc, Txt.M, Words.until(z - today));
            var room = right - left - u - dot * 5;
            if (Txt.width(dc, Txt.M, name) > room) {
                size = Txt.S;
                if (!Wrap.fits(dc, Txt.S, name, room, 2)) {
                    beside = false;
                }
            }
            if (Txt.width(dc, Txt.S, Words.date(Cal.PERSIAN, z, false)) > room) {
                beside = false;
            }
        }
        var hN = Txt.height(dc, size);
        for (var i = 0; i < items.size(); i++) {
            var it = items[i];
            var z = it[0] as Number;
            var rel = Words.until(z - today);
            var when = Words.date(Cal.PERSIAN, z, false);
            var room = right - left - dot * 3;
            if (beside) {
                room -= Txt.width(dc, Txt.M, rel) + dot * 2;
            }
            var names = Wrap.lines(dc, size, it[1] as String, room);
            var dates = [when] as Array<String>;
            if (!beside) {
                // After the date, or under it where the two don't fit on one line.
                var both = when + (fa ? "، " : " · ") + rel;
                dates = Txt.width(dc, Txt.S, both) <= room ? [both] as Array<String> : [when, rel] as Array<String>;
            }
            var textH = names.size() * hN + dates.size() * hS;
            var rh = textH + hS / 2 > rowH ? textH + hS / 2 : rowH;
            if (i > 0 && y + rh > bottom) {
                break;
            }
            var cy = y + rh / 2;
            // Dot at the start side, countdown at the end side.
            dc.setColor(Ui.OCCASION, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(fa ? right - dot : left + dot, cy, dot);
            var tx = fa ? right - dot * 3 : left + dot * 3;
            var ty = cy - textH / 2;
            dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
            for (var k = 0; k < names.size(); k++) {
                Txt.draw(dc, tx, ty, size, names[k], Txt.start());
                ty += hN;
            }
            dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
            for (var k = 0; k < dates.size(); k++) {
                Txt.draw(dc, tx, ty, Txt.S, dates[k], Txt.start());
                ty += hS;
            }
            if (beside) {
                dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
                Txt.draw(dc, fa ? left : right, cy - hM / 2, Txt.M, rel, fa ? Graphics.TEXT_JUSTIFY_LEFT : Graphics.TEXT_JUSTIFY_RIGHT);
            }
            y += rh;
            dc.setColor(Ui.FAINT, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(1);
            dc.drawLine(left, y, right, y);
        }
    }
}

//! A tap comes as onSelect and a swipe as onNextPage or onPreviousPage. Here that is right:
//! a swipe turns the page and a tap opens the converter, wherever the finger is.
class MainDelegate extends WatchUi.BehaviorDelegate {
    var view as MainView;

    function initialize(v as MainView) {
        BehaviorDelegate.initialize();
        view = v;
    }

    function show(page as Number) as Boolean {
        view.page = page;
        Walk.page(page.toString());
        WatchUi.requestUpdate();
        return true;
    }

    function convert(slide as WatchUi.SlideType) as Boolean {
        var v = new ConvertView();
        Walk.page("convert");
        WatchUi.pushView(v, new ConvertDelegate(v), slide);
        return true;
    }

    function onNextPage() as Boolean {
        return view.page == 0 ? show(1) : convert(WatchUi.SLIDE_UP);
    }

    function onPreviousPage() as Boolean {
        return view.page == 1 ? show(0) : false;
    }

    function onSelect() as Boolean {
        return convert(WatchUi.SLIDE_LEFT);
    }

    function onMenu() as Boolean {
        Settings.open();
        return true;
    }

    //! A long press on the screen, for touch watches without a menu button (vivoactive6).
    function onHold(e as ClickEvent) as Boolean {
        return onMenu();
    }
}
