import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! One month as a grid, Persian unless switched. Up/Down change month, Start
//! opens the 3x4 month grid, Menu (hold Up) or a tap on the switch flips the calendar.
class MonthView extends WatchUi.View {
    var cal as Number;
    var year as Number;
    var month as Number;
    // The month's events, and the first day and Store.version they were looked up for.
    var items as Array<Array> = [] as Array<Array>;
    var itemsFrom as Number? = null;
    var itemsVersion as Number = 0;
    // Touch targets, set while drawing: [x0, y0, x1, y1]
    var titleBox as Array<Number> = [0, 0, 0, 0];
    var switchBox as Array<Number> = [0, 0, 0, 0];

    static function open(transition as SlideType) as Void {
        var v = new MonthView();
        WatchUi.pushView(v, new MonthDelegate(v), transition);
    }

    function initialize() {
        View.initialize();
        cal = Store.monthCalendar();
        year = 0;
        month = 0;
        goToday();
    }

    function goToday() as Void {
        var d = Cal.toYmd(cal, Cal.today());
        if (d == null) {
            d = [CoreTables.FIRST_YEAR, 1, 1];
        }
        year = d[0];
        month = d[1];
    }

    //! Looks up the month's events, before the drawing where possible: the watch limits
    //! how long each call may take.
    function load() as Void {
        var first = Cal.fromYmd(cal, year, month, 1);
        if (itemsFrom != first || itemsVersion != Store.version) {
            items = Store.between(first, first + Cal.monthLength(cal, year, month) - 1);
            itemsFrom = first;
            itemsVersion = Store.version;
        }
    }

    function onShow() as Void {
        load();
    }

    function step(n as Number) as Void {
        var m = month + n;
        var y = year;
        while (m > 12) {
            m -= 12;
            y += 1;
        }
        while (m < 1) {
            m += 12;
            y -= 1;
        }
        if (cal == Cal.PERSIAN && !Cal.inRange(y)) {
            return;
        }
        year = y;
        month = m;
        load();
        WatchUi.requestUpdate();
    }

    //! Shows the same day in the other calendar, keeping today's month in view.
    function flip() as Void {
        var first = Cal.fromYmd(cal, year, month, 1);
        var mid = first + 14;
        cal = cal == Cal.PERSIAN ? Cal.GREGORIAN : Cal.PERSIAN;
        Store.set("monthCal", cal);
        var d = Cal.toYmd(cal, mid);
        if (d == null) {
            goToday();
        } else {
            year = d[0];
            month = d[1];
        }
        load();
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        Ui.clear(dc);
        Sub.draw(dc);
        var w = dc.getWidth();
        var h = dc.getHeight();
        var fa = Store.isFa();
        var today = Cal.today();
        var first = Cal.fromYmd(cal, year, month, 1);
        var len = Cal.monthLength(cal, year, month);
        // Persian weeks start on Saturday; Gregorian ones on Monday for English, Saturday for Persian.
        var weekStart = (cal == Cal.GREGORIAN && !fa) ? 2 : 0;
        var lead = (Cal.weekday(first) - weekStart + 7) % 7;
        var rows = (lead + len + 6) / 7;
        var hT = Txt.height(dc, Txt.L);
        var hS = Txt.height(dc, Txt.S);
        // With a sub-window (Instinct) the title sits beside it, the grid fills
        // the space below and the calendar switch stays on the Menu button.
        var head = Sub.header();
        var gridW = w * (head == null ? 68 : 92) / 100;
        var cellW = gridW / 7;
        var titleH = head == null ? hT : 0;
        var switchH = head == null ? hS * 2 : 0;
        // Day numbers in the medium size when two digits fit a cell and the
        // month fits the screen, otherwise small (English system fonts run wide).
        var day = Txt.M;
        var pad = hS / 3;
        var cellH = Txt.height(dc, day) + pad;
        var avail = (h - Sub.top()) * 86 / 100;
        var total = titleH + hS + rows * cellH + switchH;
        if (Txt.width(dc, day, Txt.num(28)) > cellW * 4 / 5 || total > avail) {
            day = Txt.S;
            cellH = Txt.height(dc, day) + pad;
            total = titleH + hS + rows * cellH + switchH;
        }
        if (total > avail) {
            // Rows closer than the font's line height: the digits themselves are shorter.
            cellH = (avail - titleH - hS - switchH) / rows;
            var least = Txt.height(dc, day) * 2 / 3;
            if (cellH < least) {
                cellH = least;
            }
            total = titleH + hS + rows * cellH + switchH;
        }
        var titleF = Txt.L;
        if (head == null) {
            // On a round screen the switch under the grid must fit the screen's
            // width at its lower edge. First the rows come closer (not below the
            // digits' own height), then the title gets smaller, and only then do
            // the rows come closer still.
            var half = switchWidth(dc, hS) / 2 + 4;
            var dayH = Txt.height(dc, day);
            var floors = [dayH * 4 / 5, dayH * 4 / 5, dayH * 2 / 3] as Array<Number>;
            for (var stage = 0; stage < 3; stage++) {
                if (stage == 1) {
                    titleF = Txt.M;
                    titleH = Txt.height(dc, titleF);
                    total = titleH + hS + rows * cellH + switchH;
                }
                for (var n = 0; n < 60; n++) {
                    var bottom = Sub.center(h, total) + titleH + hS + rows * cellH + hS / 2 + hS + hS / 4;
                    if (Ui.halfChord(w, h, bottom) >= half || cellH <= floors[stage]) {
                        break;
                    }
                    cellH -= 1;
                    total = titleH + hS + rows * cellH + switchH;
                }
                var end = Sub.center(h, total) + titleH + hS + rows * cellH + hS / 2 + hS + hS / 4;
                if (Ui.halfChord(w, h, end) >= half) {
                    break;
                }
            }
        }
        var y = Sub.center(h, total);
        var title = Words.monthName(cal, month) + " " + Txt.num(year);
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        if (head == null) {
            Txt.draw(dc, w / 2, y, titleF, title, Graphics.TEXT_JUSTIFY_CENTER);
            var tw = Txt.width(dc, titleF, title);
            titleBox = [w / 2 - tw / 2 - 10, y, w / 2 + tw / 2 + 10, y + titleH];
            y += titleH;
        } else {
            var hm = Txt.height(dc, Txt.M);
            Txt.draw(dc, head[0], head[1], Txt.M, Txt.fit(dc, Txt.M, title, Sub.headerWidth()), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            titleBox = [0, head[1] - hm / 2, head[0] * 2, head[1] + hm / 2];
        }
        var x0 = (w - cellW * 7) / 2;
        // Week day initials, from the week's first day.
        var heads = fa ? ["ش", "ی", "د", "س", "چ", "پ", "ج"] : ["S", "S", "M", "T", "W", "T", "F"];
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        for (var c = 0; c < 7; c++) {
            var col = fa ? 6 - c : c;
            Txt.draw(dc, x0 + col * cellW + cellW / 2, y, Txt.S, heads[(c + weekStart) % 7], Graphics.TEXT_JUSTIFY_CENTER);
        }
        // A little air between the letters and today's mark in the first week, taken
        // from the space above the switch.
        var gap = hS / 8;
        y += hS + gap;
        load();
        var r = cellH / 2 - 1;
        if (r > cellW / 2 - 1) {
            r = cellW / 2 - 1;
        }
        // Today's mark is a pill at least as wide as two digits: with rows closer
        // than the font's line height a circle would be narrower than "28".
        var markW = Txt.width(dc, day, Txt.num(28)) + 6;
        if (markW < r * 2) {
            markW = r * 2;
        }
        if (markW > cellW - 2) {
            markW = cellW - 2;
        }
        for (var i = 0; i < rows * 7; i++) {
            var dayIdx = i - lead; // 0-based day of this month
            var z = first + dayIdx;
            var col = i % 7;
            if (fa) {
                col = 6 - col;
            }
            var cx = x0 + col * cellW + cellW / 2;
            var cy = y + (i / 7) * cellH + cellH / 2;
            var outside = dayIdx < 0 || dayIdx >= len;
            var d = Cal.toYmd(cal, z);
            if (d == null) {
                continue;
            }
            if (z == today) {
                dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(cx - markW / 2, cy - 1 - r, markW, r * 2, r);
                dc.setColor(Ui.BG, Graphics.COLOR_TRANSPARENT);
            } else {
                dc.setColor(outside ? Ui.FAINT : Ui.FG, Graphics.COLOR_TRANSPARENT);
            }
            Txt.draw(dc, cx, cy - 1, day, Txt.num(d[2]), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            if (!outside) {
                for (var k = 0; k < items.size(); k++) {
                    if (items[k][0] == z) {
                        dc.setColor(Ui.kindColor(items[k][2] as Number), Graphics.COLOR_TRANSPARENT);
                        dc.fillCircle(cx, cy + r + 1, w > 300 ? 3 : 2);
                        break;
                    }
                }
            }
        }
        y += rows * cellH + hS / 2 - gap;
        if (head == null) {
            drawSwitch(dc, w / 2, y, hS, fa);
        }
        Hints.pages(dc, 2, 3);
        Hints.start(dc);
    }

    function switchWidth(dc as Dc, hS as Number) as Number {
        return Txt.width(dc, Txt.S, Words.calendar(Cal.PERSIAN)) + Txt.width(dc, Txt.S, Words.calendar(Cal.GREGORIAN)) + hS * 2;
    }

    //! The Persian / Gregorian switch, the current calendar filled.
    function drawSwitch(dc as Dc, cx as Number, y as Number, hS as Number, fa as Boolean) as Void {
        var a = Words.calendar(Cal.PERSIAN);
        var b = Words.calendar(Cal.GREGORIAN);
        var pad = hS / 2;
        var wa = Txt.width(dc, Txt.S, a) + pad * 2;
        var wb = Txt.width(dc, Txt.S, b) + pad * 2;
        var h = hS + pad / 2;
        var x = cx - (wa + wb) / 2;
        // Persian first in reading order.
        var xa = fa ? x + wb : x;
        var xb = fa ? x : x + wa;
        dc.setPenWidth(1);
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawRoundedRectangle(x, y, wa + wb, h, h / 2);
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        var selX = cal == Cal.PERSIAN ? xa : xb;
        var selW = cal == Cal.PERSIAN ? wa : wb;
        dc.fillRoundedRectangle(selX, y, selW, h, h / 2);
        dc.setColor(cal == Cal.PERSIAN ? Ui.BG : Ui.FG, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, xa + wa / 2, y + h / 2, Txt.S, a, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(cal == Cal.GREGORIAN ? Ui.BG : Ui.FG, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, xb + wb / 2, y + h / 2, Txt.S, b, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        switchBox = [x - 6, y - 6, x + wa + wb + 6, y + h + 6];
    }

    function hit(box as Array<Number>, x as Number, y as Number) as Boolean {
        return x >= box[0] && x <= box[2] && y >= box[1] && y <= box[3];
    }
}

class MonthDelegate extends WatchUi.BehaviorDelegate {
    var view as MonthView;

    function initialize(v as MonthView) {
        BehaviorDelegate.initialize();
        view = v;
    }

    function onNextPage() as Boolean {
        view.step(1);
        return true;
    }

    function onPreviousPage() as Boolean {
        view.step(-1);
        return true;
    }

    function onSelect() as Boolean {
        MonthPicker.open(view);
        return true;
    }

    function onMenu() as Boolean {
        view.flip();
        return true;
    }

    function onTap(e as ClickEvent) as Boolean {
        var c = e.getCoordinates();
        if (view.hit(view.switchBox, c[0], c[1])) {
            view.flip();
        } else if (view.hit(view.titleBox, c[0], c[1])) {
            MonthPicker.open(view);
        }
        return true;
    }
}
