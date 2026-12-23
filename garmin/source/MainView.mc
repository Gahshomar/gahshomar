import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! The app's two first pages: Today and Coming up. Down from Coming up opens the month.
class MainView extends WatchUi.View {
    var page as Number = 0;

    function initialize() {
        View.initialize();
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
        var big = Txt.XL;
        var mid = Txt.L;
        var head = Sub.header();
        var next = Store.upcoming(today, 1);
        var nextH = next.size() > 0 ? hS * 3 / 2 : 0;
        var total = (head == null ? hS : 0) + Txt.height(dc, big) + Txt.height(dc, mid) + nextH;
        if (total > (h - Sub.top()) * 9 / 10) {
            // Small screens (Instinct below its sub-window): one size down.
            big = Txt.L;
            mid = Txt.M;
            total = (head == null ? hS : 0) + Txt.height(dc, big) + Txt.height(dc, mid) + nextH;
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
        Txt.draw(dc, cx, y, big, Txt.fit(dc, big, Words.date(Cal.PERSIAN, today, false), w - 20), Graphics.TEXT_JUSTIFY_CENTER);
        y += Txt.height(dc, big);
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, cx, y, mid, Txt.num(p[0]), Graphics.TEXT_JUSTIFY_CENTER);
        y += Txt.height(dc, mid) + hS / 2;
        if (next.size() > 0) {
            var it = next[0];
            var line = it[1] + (Store.isFa() ? "، " : " · ") + Words.until((it[0] as Number) - today);
            // As wide as the screen allows at this height (round screens narrow
            // towards the bottom), in the small size before anything is cut.
            var dot0 = hS / 5;
            var room = Ui.halfChord(w, h, y + hS) * 2 - dot0 * 3 - 12;
            var f = Txt.width(dc, Txt.M, line) <= room ? Txt.M : Txt.S;
            line = Txt.fit(dc, f, line, room);
            var tw = Txt.width(dc, f, line);
            var dot = hS / 5;
            var startX = cx - (tw + dot * 3) / 2;
            var fa = Store.isFa();
            dc.setColor(Ui.kindColor(it[2] as Number), Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(fa ? startX + tw + dot * 2 : startX + dot, y + hS / 2, dot);
            dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
            Txt.draw(dc, fa ? startX : startX + dot * 3, y + (hS - Txt.height(dc, f)) / 2, f, line, Graphics.TEXT_JUSTIFY_LEFT);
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
        var count = (h - y - h / 10) / rowH;
        if (count < 1) {
            count = 1;
        }
        var items = Store.upcoming(today, count);
        if (items.size() == 0) {
            dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
            Txt.draw(dc, w / 2, h / 2 - hM, Txt.M, Words.get(:nothing), Graphics.TEXT_JUSTIFY_CENTER);
            dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
            Txt.draw(dc, w / 2, h / 2, Txt.S, Words.get(:syncHint), Graphics.TEXT_JUSTIFY_CENTER);
            return;
        }
        var left = w * 3 / 20;
        var right = w - left;
        for (var i = 0; i < items.size(); i++) {
            var it = items[i];
            var z = it[0] as Number;
            var rel = Words.until(z - today);
            var relW = Txt.width(dc, Txt.M, rel);
            var dot = hM / 6;
            var titleMax = right - left - relW - dot * 4;
            var cy = y + rowH / 2;
            // Dot at the start side, countdown at the end side.
            dc.setColor(Ui.kindColor(it[2] as Number), Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(fa ? right - dot : left + dot, cy, dot);
            var tx = fa ? right - dot * 3 : left + dot * 3;
            dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
            Txt.draw(dc, tx, cy - (hM + hS) / 2, Txt.M, Txt.fit(dc, Txt.M, it[1] as String, titleMax), Txt.start());
            dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
            Txt.draw(dc, tx, cy - (hM + hS) / 2 + hM, Txt.S, Words.date(Cal.PERSIAN, z, false), Txt.start());
            dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
            Txt.draw(dc, fa ? left : right, cy - hM / 2, Txt.M, rel, fa ? Graphics.TEXT_JUSTIFY_LEFT : Graphics.TEXT_JUSTIFY_RIGHT);
            y += rowH;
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
}
