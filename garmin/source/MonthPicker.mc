import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! The 12 months as a 3x4 grid. Up/Down move the focus (past the ends they
//! change the year), Start opens the month, a tap opens it directly; the
//! chevrons change the year and Today jumps back.
class MonthPicker extends WatchUi.View {
    var month as MonthView;
    var year as Number;
    var focus as Number; // 0..11 = months, 12 = Today
    var cells as Array<Array<Number> > = [] as Array<Array<Number> >;
    var prevBox as Array<Number> = [0, 0, 0, 0];
    var nextBox as Array<Number> = [0, 0, 0, 0];

    static function open(m as MonthView) as Void {
        var v = new MonthPicker(m);
        WatchUi.pushView(v, new MonthPickerDelegate(v), WatchUi.SLIDE_IMMEDIATE);
    }

    function initialize(m as MonthView) {
        View.initialize();
        month = m;
        year = m.year;
        focus = m.month - 1;
    }

    function onUpdate(dc as Dc) as Void {
        Ui.clear(dc);
        Sub.draw(dc);
        var w = dc.getWidth();
        var h = dc.getHeight();
        var fa = Store.isFa();
        var hL = Txt.height(dc, Txt.L);
        var hS = Txt.height(dc, Txt.S);
        var cellH = hS * 2 + hS / 3;
        var gap = w / 60 + 2;
        var gridW = w * (Sub.header() == null ? 76 : 90) / 100;
        var cellW = (gridW - gap * 2) / 3;
        // With a sub-window (Instinct) the year sits beside it.
        var head = Sub.header();
        var yearH = head == null ? hL + gap * 2 : 0;
        var total = yearH + 4 * cellH + 3 * gap + gap * 2 + cellH;
        var avail = (h - Sub.top()) * 88 / 100;
        if (total > avail) {
            // Lower cells where the grid would run off the round screen.
            cellH = hS + hS * 2 / 3;
            gap = 2 + w / 120;
            total = yearH + 4 * cellH + 3 * gap + gap * 2 + cellH;
        }
        if (total > avail) {
            // Instinct: five rows in what is left below the sub-window.
            cellH = (avail - yearH - 5 * gap) / 5;
            if (cellH < hS) {
                cellH = hS;
            }
            total = yearH + 4 * cellH + 3 * gap + gap * 2 + cellH;
        }
        var y = Sub.center(h, total);
        // Year with chevrons: the one pointing back sits at the start side.
        var ys = Txt.num(year);
        var yearSize = head == null ? Txt.L : Txt.M;
        var yw = Txt.width(dc, yearSize, ys);
        var yh = Txt.height(dc, yearSize);
        var ycx = head == null ? w / 2 : head[0];
        var yTop = head == null ? y : head[1] - yh / 2;
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, ycx, yTop, yearSize, ys, Graphics.TEXT_JUSTIFY_CENTER);
        var ch = yh / 4;
        var lx = ycx - yw / 2 - ch * 3;
        var rx = ycx + yw / 2 + ch * 3;
        var cy = yTop + yh / 2;
        dc.setPenWidth(w > 300 ? 3 : 2);
        drawChevron(dc, lx, cy, ch, true);
        drawChevron(dc, rx, cy, ch, false);
        var backX = fa ? rx : lx;
        var fwdX = fa ? lx : rx;
        prevBox = [backX - ch * 3, yTop, backX + ch * 3, yTop + yh];
        nextBox = [fwdX - ch * 3, yTop, fwdX + ch * 3, yTop + yh];
        y += yearH;
        var x0 = (w - gridW) / 2;
        var current = Cal.toYmd(month.cal, Cal.today());
        cells = [] as Array<Array<Number> >;
        for (var i = 0; i < 12; i++) {
            var col = i % 3;
            if (fa) {
                col = 2 - col;
            }
            var x = x0 + col * (cellW + gap);
            var cy2 = y + (i / 3) * (cellH + gap);
            var isNow = current != null && current[0] == year && current[1] == i + 1;
            var sel = i == focus;
            if (isNow) {
                dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(x, cy2, cellW, cellH, cellH / 2);
            } else {
                dc.setColor(Ui.CARD, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(x, cy2, cellW, cellH, cellH / 2);
            }
            if (sel) {
                dc.setColor(isNow ? Ui.DIM : Ui.FG, Graphics.COLOR_TRANSPARENT);
                dc.setPenWidth(w > 300 ? 3 : 2);
                dc.drawRoundedRectangle(x - 3, cy2 - 3, cellW + 6, cellH + 6, cellH / 2 + 3);
            }
            dc.setColor(isNow ? Ui.BG : Ui.FG, Graphics.COLOR_TRANSPARENT);
            var name = Words.monthName(month.cal, i + 1);
            if (!Store.isFa() && Txt.width(dc, Txt.S, name) > cellW - 6) {
                // Three letters, as Garmin's own month pickers do ("Sep", "Far").
                name = name.substring(0, 3);
            }
            name = Txt.fit(dc, Txt.S, name, cellW - 2);
            Txt.draw(dc, x + cellW / 2, cy2 + cellH / 2, Txt.S, name, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            cells.add([x, cy2, x + cellW, cy2 + cellH]);
        }
        y += 4 * cellH + 3 * gap + gap * 2;
        var t = Words.get(:today);
        var tw = Txt.width(dc, Txt.S, t) + hS * 2;
        dc.setColor(focus == 12 ? Ui.FG : Ui.DIM, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(focus == 12 ? 3 : 1);
        dc.drawRoundedRectangle(w / 2 - tw / 2, y, tw, cellH, cellH / 2);
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, w / 2, y + cellH / 2, Txt.S, t, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        cells.add([w / 2 - tw / 2, y, w / 2 + tw / 2, y + cellH]);
        Hints.start(dc);
    }

    function drawChevron(dc as Dc, x as Number, y as Number, s as Number, left as Boolean) as Void {
        var d = left ? s : -s;
        dc.drawLine(x + d / 2, y - s, x - d / 2, y);
        dc.drawLine(x - d / 2, y, x + d / 2, y + s);
    }

    function move(n as Number) as Void {
        var f = focus + n;
        if (f > 12) {
            f = 0;
            changeYear(1);
        } else if (f < 0) {
            f = 11;
            changeYear(-1);
        }
        focus = f;
        WatchUi.requestUpdate();
    }

    function changeYear(n as Number) as Void {
        var y = year + n;
        if (month.cal == Cal.PERSIAN && !Cal.inRange(y)) {
            return;
        }
        year = y;
        WatchUi.requestUpdate();
    }

    function choose(i as Number) as Void {
        if (i == 12) {
            month.goToday();
        } else {
            month.year = year;
            month.month = i + 1;
        }
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        WatchUi.requestUpdate();
    }

    function tap(x as Number, y as Number) as Void {
        if (month.hit(prevBox, x, y)) {
            changeYear(-1);
            return;
        }
        if (month.hit(nextBox, x, y)) {
            changeYear(1);
            return;
        }
        for (var i = 0; i < cells.size(); i++) {
            if (month.hit(cells[i], x, y)) {
                choose(i);
                return;
            }
        }
    }
}

class MonthPickerDelegate extends WatchUi.BehaviorDelegate {
    var view as MonthPicker;

    function initialize(v as MonthPicker) {
        BehaviorDelegate.initialize();
        view = v;
    }

    function onNextPage() as Boolean {
        view.move(1);
        return true;
    }

    function onPreviousPage() as Boolean {
        view.move(-1);
        return true;
    }

    function onSelect() as Boolean {
        view.choose(view.focus);
        return true;
    }

    function onTap(e as ClickEvent) as Boolean {
        var c = e.getCoordinates();
        view.tap(c[0], c[1]);
        return true;
    }
}
