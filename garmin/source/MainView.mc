import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! The app's two first pages: Today and Coming up. Down from Coming up opens the month.
class MainView extends WatchUi.View {
    var page as Number = 0;

    function initialize() {
        View.initialize();
    }

    //! Looks through the events before the first drawing: the watch limits how long each
    //! call may take, and drawing a long name needs most of that on a Forerunner 255.
    function onShow() as Void {
        Store.upcoming(Cal.today(), 1);
    }

    function onUpdate(dc as Dc) as Void {
        Ui.clear(dc);
        Sub.draw(dc);
        if (page == 0) {
            drawToday(dc);
        } else {
            drawUpcoming(dc);
        }
        Hints.pages(dc, page, 3);
        Hints.start(dc);
    }

    function drawToday(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var today = Cal.today();
        var p = Cal.toPersian(today);
        if (p == null) {
            return;
        }
        var hS = Txt.height(dc, Txt.M);
        var date = Words.date(Cal.PERSIAN, today, false);
        // The date is never cut: a long month name takes a smaller size.
        var top = Txt.XL;
        while (top < Txt.S && Txt.width(dc, top, date) > w * 9 / 10) {
            top += 1;
        }
        var big = top;
        var mid = big < Txt.L ? Txt.L : Txt.M;
        var head = Sub.header();
        var next = Store.upcoming(today, 1);
        var dot = hS / 5;
        var f = Txt.M;
        var lines = [] as Array<String>;
        var fixed = head == null ? hS : 0;
        var total = fixed + Txt.height(dc, big) + Txt.height(dc, mid);
        if (next.size() > 0) {
            var name = next[0][1] as String;
            var rel = Words.until((next[0][0] as Number) - today);
            var text = name + (Store.isFa() ? "، " : " · ") + rel;
            // As wide as the screen allows at the last line's height (round screens
            // narrow towards the bottom): one line, then the small size, then more
            // lines (the name, then the countdown on its own), with the date smaller to make room.
            for (var n = 1; n <= 5; n++) {
                var step = n < 3 ? Txt.XL : n == 3 ? Txt.L : Txt.M;
                if (n == 1 && total + hS * 3 / 2 > (h - Sub.top()) * 9 / 10) {
                    step = Txt.L;
                }
                big = step > top ? step : top;
                mid = big < Txt.L ? Txt.L : big < Txt.M ? Txt.M : Txt.S;
                var room = 0;
                for (var k = n == 1 ? 0 : 1; k < 2; k++) {
                    f = k == 0 ? Txt.M : Txt.S;
                    total = fixed + Txt.height(dc, big) + Txt.height(dc, mid) + hS / 2 + (n == 1 ? hS : n * Txt.height(dc, f));
                    room = Ui.halfChord(w, h, Sub.center(h, total) + total) * 2 - dot * 3 - 12;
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
        var y = Sub.center(h, total);
        var cx = w / 2;
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        if (head == null) {
            Txt.draw(dc, cx, y, Txt.M, Words.weekday(today), Graphics.TEXT_JUSTIFY_CENTER);
            y += hS;
        } else {
            Txt.draw(dc, head[0], head[1], Txt.M, Txt.fit(dc, Txt.M, Words.weekday(today), Sub.headerWidth()), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, cx, y, big, date, Graphics.TEXT_JUSTIFY_CENTER);
        y += Txt.height(dc, big);
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, cx, y, mid, Txt.num(p[0]), Graphics.TEXT_JUSTIFY_CENTER);
        y += Txt.height(dc, mid) + hS / 2;
        if (next.size() > 0) {
            var it = next[0];
            var fa = Store.isFa();
            var lh = Txt.height(dc, f);
            var tw = 0;
            for (var i = 0; i < lines.size(); i++) {
                var lw = Txt.width(dc, f, lines[i]);
                tw = lw > tw ? lw : tw;
            }
            var startX = cx - (tw + dot * 3) / 2;
            var first = lines.size() == 1 ? y + (hS - lh) / 2 : y;
            dc.setColor(Ui.kindColor(it[2] as Number), Graphics.COLOR_TRANSPARENT);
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
        var head = Sub.header();
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        var y = top + hS + hS / 3;
        if (head == null) {
            Txt.draw(dc, w / 2, top, Txt.S, Words.get(:upcoming), Graphics.TEXT_JUSTIFY_CENTER);
        } else {
            Txt.draw(dc, head[0], head[1], Txt.S, Txt.fit(dc, Txt.S, Words.get(:upcoming), Sub.headerWidth()), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            y = Sub.top();
        }
        var bottom = h - h / 10;
        var count = (bottom - y) / rowH;
        if (count < 1) {
            count = 1;
        }
        var items = Store.upcoming(today, count);
        if (items.size() == 0) {
            var hint = Wrap.lines(dc, Txt.S, Words.get(:syncHint), w * 7 / 10);
            var none = Wrap.lines(dc, Txt.M, Words.get(:nothing), w * 8 / 10);
            var ny = h / 2 - none.size() * hM;
            dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
            for (var i = 0; i < none.size(); i++) {
                Txt.draw(dc, w / 2, ny + i * hM, Txt.M, none[i], Graphics.TEXT_JUSTIFY_CENTER);
            }
            dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
            for (var i = 0; i < hint.size(); i++) {
                Txt.draw(dc, w / 2, h / 2 + i * hS, Txt.S, hint[i], Graphics.TEXT_JUSTIFY_CENTER);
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
            dc.setColor(Ui.kindColor(it[2] as Number), Graphics.COLOR_TRANSPARENT);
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

class MainDelegate extends WatchUi.BehaviorDelegate {
    var view as MainView;

    function initialize(v as MainView) {
        BehaviorDelegate.initialize();
        view = v;
    }

    function onNextPage() as Boolean {
        if (view.page == 0) {
            view.page = 1;
            WatchUi.requestUpdate();
        } else {
            MonthView.open(WatchUi.SLIDE_UP);
        }
        return true;
    }

    function onPreviousPage() as Boolean {
        if (view.page == 1) {
            view.page = 0;
            WatchUi.requestUpdate();
            return true;
        }
        return false;
    }

    function onSelect() as Boolean {
        MonthView.open(WatchUi.SLIDE_LEFT);
        return true;
    }

    function onMenu() as Boolean {
        Settings.open();
        return true;
    }

    //! A long press on the screen, for touch watches without a menu button (vivoactive6).
    function onHold(e as ClickEvent) as Boolean {
        Settings.open();
        return true;
    }
}
