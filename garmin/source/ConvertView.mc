import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

//! The converter: the Persian date above, the Gregorian one below, the weekday between.
class ConvertView extends WatchUi.View {
    var conv as Converter;
    var days as DayTimer = new DayTimer();

    // Measured once per language: the font, the row height and the middle of each column.
    var _for as String? = null;
    var _font as FontType = Graphics.FONT_XTINY;
    var _rowH as Number = 0;
    var _top as Number = 0;
    var _arrow as Number = 0;
    var _gap as Number = 0;
    var _colW as Array<Number> = [0, 0, 0] as Array<Number>;
    var _colX as Array<Number> = [0, 0, 0] as Array<Number>;
    var _w as Number = 0;
    var _h as Number = 0;
    // Where the tens of a year end and its last digit starts, from the column's middle.
    var _split as Number = 0;

    function initialize() {
        View.initialize();
        conv = new Converter(days.day);
    }

    //! Looks at once too: a new day may have begun under the settings.
    function onShow() as Void {
        look();
        days.start(method(:look));
    }

    function onHide() as Void {
        days.stop();
    }

    function look() as Void {
        newDay(Cal.today());
    }

    //! A new day takes the date along only while it still stands on the old today; one that
    //! was picked stays.
    function newDay(today as Number) as Boolean {
        var was = days.day;
        if (!days.turned(today)) {
            return false;
        }
        if (conv.day == was) {
            conv.day = today;
            WatchUi.requestUpdate();
        }
        return true;
    }

    //! Space around the text of a selected part.
    function pad() as Number {
        return _w / 50;
    }

    function measure(dc as Dc) as Void {
        var key = Store.lang() + Store.afghan();
        if (key.equals(_for)) {
            return;
        }
        _for = key;
        _w = dc.getWidth();
        _h = dc.getHeight();
        _arrow = _h / 32;
        _gap = _w / 90 + 1;
        var hS = Txt.height(dc, Txt.S);
        // The largest font in which every date fits the round screen, so that the
        // columns stay where they are while the date changes.
        var fonts = candidates();
        for (var i = 0; i < fonts.size(); i++) {
            _font = fonts[i];
            _rowH = dc.getFontHeight(_font);
            _colW[0] = width(dc, Txt.num(30)) + pad() * 2;
            var widest = 0;
            for (var m = 1; m <= 12; m++) {
                var p = width(dc, Words.monthName(Cal.PERSIAN, m));
                var g = width(dc, Words.monthName(Cal.GREGORIAN, m));
                widest = p > widest ? p : widest;
                widest = g > widest ? g : widest;
            }
            _colW[1] = widest + pad() * 2;
            _colW[2] = yearWidth(dc);
            var total = height(hS);
            _top = (_h - total) / 2;
            var room = Ui.halfChord(_w, _h, _top + hS + _arrow + _gap * 2) * 2 - _gap * 4;
            if (total <= _h * 92 / 100 && _colW[0] + _colW[1] + _colW[2] + _gap * 2 <= room && clearOfStart(dc)) {
                break;
            }
        }
        var x = (_w - _colW[0] - _colW[1] - _colW[2] - _gap * 2) / 2;
        for (var i = 0; i < 3; i++) {
            // Day, month, year from the side the language starts at.
            _colX[i] = Store.isFa() ? _w - x - _colW[i] / 2 : x + _colW[i] / 2;
            x += _colW[i] + _gap;
        }
        _split = _colW[2] / 2 - onesWidth(dc);
    }

    //! Whether the up arrow of the Persian date's rightmost part (the day in Persian, the
    //! year's last digit in English) keeps off the arc beside the Start button.
    function clearOfStart(dc as Dc) as Boolean {
        var total = _colW[0] + _colW[1] + _colW[2] + _gap * 2;
        var part = Store.isFa() ? _colW[0] : onesWidth(dc);
        var x = (total - part) / 2 + _arrow;
        var y = _h / 2 - (rowTop(dc, Cal.PERSIAN) - _gap);
        var r = _w / 2 - Hints.ARC - _gap * 2;
        return x * x + y * y <= r * r;
    }

    //! Fonts to try, the largest first. English takes the watch's own narrow Roboto where it
    //! can be had in any size: "Ordibehesht" is long, and the fixed fonts have only a small
    //! one that fits.
    function candidates() as Array<FontType> {
        var out = [] as Array<FontType>;
        if (Store.isFa()) {
            for (var size = Txt.XL; size <= Txt.S; size++) {
                out.add(Txt.font(size));
            }
            return out;
        }
        if (Graphics has :getVectorFont) {
            for (var size = _h * 13 / 100; size > _h * 8 / 100; size -= _h / 200) {
                var f = Graphics.getVectorFont({:face => "RobotoCondensedRegular", :size => size});
                if (f == null) {
                    break;
                }
                out.add(f);
            }
        }
        out.addAll([Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY] as Array<FontType>);
        return out;
    }

    function width(dc as Dc, text as String) as Number {
        return dc.getTextWidthInPixels(Txt.prep(text), _font);
    }

    function tensWidth(dc as Dc) as Number {
        return width(dc, Txt.num(200)) + pad();
    }

    function onesWidth(dc as Dc) as Number {
        return width(dc, Txt.num(8)) + pad();
    }

    function yearWidth(dc as Dc) as Number {
        return tensWidth(dc) + onesWidth(dc);
    }

    //! Label, arrow, date, arrow, weekday, arrow, date, arrow, label.
    function height(hS as Number) as Number {
        return hS * 3 + (_rowH + (_arrow + _gap * 2) * 2) * 2;
    }

    //! The top of the text of a date's row.
    function rowTop(dc as Dc, cal as Number) as Number {
        var hS = Txt.height(dc, Txt.S);
        var y = _top + hS + _arrow + _gap * 2;
        return cal == Cal.PERSIAN ? y : y + _rowH + (_arrow + _gap * 2) * 2 + hS;
    }

    function onUpdate(dc as Dc) as Void {
        Ui.clear(dc);
        measure(dc);
        var hS = Txt.height(dc, Txt.S);
        var cx = _w / 2;
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, cx, _top, Txt.S, Words.calendar(Cal.PERSIAN), Graphics.TEXT_JUSTIFY_CENTER);
        var gy = rowTop(dc, Cal.GREGORIAN);
        Txt.draw(dc, cx, gy + _rowH + _arrow + _gap * 2, Txt.S, Words.calendar(Cal.GREGORIAN), Graphics.TEXT_JUSTIFY_CENTER);
        // The weekday, on a line that parts the two dates.
        var wy = middleTop(dc);
        var name = middle(dc);
        var half = Txt.width(dc, Txt.S, name) / 2 + _w / 30;
        dc.setColor(Ui.FAINT, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        if (half < cx - _w / 14) {
            dc.drawLine(_w / 14, wy + hS / 2, cx - half, wy + hS / 2);
            dc.drawLine(cx + half, wy + hS / 2, _w - _w / 14, wy + hS / 2);
        }
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, cx, wy, Txt.S, name, Graphics.TEXT_JUSTIFY_CENTER);
        drawDate(dc, Cal.PERSIAN);
        drawDate(dc, Cal.GREGORIAN);
        Hints.start(dc);
        Seen.shown("convert", conv.day, null);
    }

    //! The top of the weekday's line: above the Gregorian date and its arrow.
    function middleTop(dc as Dc) as Number {
        return rowTop(dc, Cal.GREGORIAN) - _arrow - _gap * 2 - Txt.height(dc, Txt.S);
    }

    //! The weekday, with the day's occasion when it has one: "Monday, Yalda night".
    //! When both do not fit, the occasion alone.
    function middle(dc as Dc) as String {
        var week = Words.weekday(conv.day);
        var k = Store.occasionsOn() ? Occasions.on(conv.day) : null;
        if (k == null) {
            return week;
        }
        var max = _w * 88 / 100;
        var both = week + (Store.isFa() ? "، " : ", ") + Occasions.name(dc, Txt.S, k, 0);
        return Txt.width(dc, Txt.S, both) <= max ? both : Occasions.name(dc, Txt.S, k, max);
    }

    function drawDate(dc as Dc, cal as Number) as Void {
        var d = Cal.toYmd(cal, conv.day);
        if (d == null) {
            return;
        }
        var y = rowTop(dc, cal);
        var on = conv.focus - (cal == Cal.PERSIAN ? 0 : 4);
        drawPart(dc, _colX[0], y, _colW[0], Txt.num(d[2]), on == 0);
        drawPart(dc, _colX[1], y, _colW[1], Words.monthName(cal, d[1]), on == 1);
        // The year's digits read from the left in both languages. They stand together
        // until one half of the year is selected.
        var ones = onesWidth(dc);
        var tens = tensWidth(dc);
        var left = _colX[2] - _colW[2] / 2;
        if (on == 2 || on == 3) {
            drawPart(dc, left + tens / 2, y, tens, Txt.num(d[0] / 10), on == 2);
            drawPart(dc, left + tens + ones / 2, y, ones, Txt.num(d[0] % 10), on == 3);
        } else {
            drawPart(dc, _colX[2], y, _colW[2], Txt.num(d[0]), false);
        }
        if (on >= 0 && on < 4) {
            var x = on < 2 ? _colX[on] : on == 2 ? left + tens / 2 : left + tens + ones / 2;
            dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
            drawArrow(dc, x, y - _gap - _arrow, true);
            drawArrow(dc, x, y + _rowH + _gap, false);
        }
    }

    //! One part of a date; the selected one is black on white.
    function drawPart(dc as Dc, x as Number, y as Number, w as Number, text as String, on as Boolean) as Void {
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        if (on) {
            dc.fillRoundedRectangle(x - w / 2, y, w, _rowH, _rowH / 5);
            dc.setColor(Ui.BG, Graphics.COLOR_TRANSPARENT);
        }
        dc.drawText(x, y, _font, Txt.prep(text), Graphics.TEXT_JUSTIFY_CENTER);
    }

    function drawArrow(dc as Dc, x as Number, y as Number, up as Boolean) as Void {
        var a = _arrow;
        dc.setPenWidth(_w > 300 ? 4 : 2);
        var tip = up ? y : y + a;
        var end = up ? y + a : y;
        dc.drawLine(x - a, end, x, tip);
        dc.drawLine(x, tip, x + a, end);
    }

    //! The part under a finger. Every point belongs to one: the upper half of the screen
    //! to the Persian date, the lower half to the Gregorian, sideways to the nearest part.
    function partAt(x as Number, y as Number) as Number {
        var base = y < _h / 2 ? 0 : 4;
        var best = 0;
        for (var i = 1; i < 3; i++) {
            if (edge(i, x) < edge(best, x)) {
                best = i;
            }
        }
        if (best < 2) {
            return base + best;
        }
        return base + (x < _colX[2] + _split ? 2 : 3);
    }

    //! How far `x` is outside column `i` (negative inside it).
    function edge(i as Number, x as Number) as Number {
        return (x - _colX[i]).abs() - _colW[i] / 2;
    }

    //! How far a finger moves for one step.
    function stepSize() as Number {
        return _h / 16;
    }
}

//! Buttons: Start selects the next part, Up and Down change it, Menu (hold Up) opens the
//! settings, Back leaves. Touch: a tap selects a part, moving a finger up or down changes it.
//!
//! The behaviours onSelect, onNextPage and onPreviousPage are left alone on purpose: the
//! watch also calls them for taps and swipes, and answering them hides onTap and onSwipe.
class ConvertDelegate extends WatchUi.BehaviorDelegate {
    var view as ConvertView;
    // Where the finger went down and how many steps it has made so far.
    var _x as Number = 0;
    var _y as Number = 0;
    var _steps as Number = 0;
    // The touch in progress, or the last one, came as a drag. Its swipe says nothing new.
    var _dragged as Boolean = false;

    function initialize(v as ConvertView) {
        BehaviorDelegate.initialize();
        view = v;
    }

    function changed(input as String) as Boolean {
        Walk.input(input, view.conv);
        WatchUi.requestUpdate();
        return true;
    }

    // Tests cannot make input events, so what they hold goes to key, tap, drag and swipe.
    function onKey(e as KeyEvent) as Boolean {
        return key(e.getKey());
    }

    function key(k as Number) as Boolean {
        switch (k) {
            case WatchUi.KEY_ENTER:
            case WatchUi.KEY_START:
                view.conv.next();
                return changed("start");
            case WatchUi.KEY_UP:
                view.conv.turn(1);
                return changed("up");
            case WatchUi.KEY_DOWN:
                view.conv.turn(-1);
                return changed("down");
        }
        return false;
    }

    function onTap(e as ClickEvent) as Boolean {
        var c = e.getCoordinates();
        return tap(c[0], c[1]);
    }

    function tap(x as Number, y as Number) as Boolean {
        view.conv.focus = view.partAt(x, y);
        return changed("tap");
    }

    function onDrag(e as DragEvent) as Boolean {
        var c = e.getCoordinates();
        return drag(e.getType() == WatchUi.DRAG_TYPE_START, c[0], c[1]);
    }

    function drag(start as Boolean, x as Number, y as Number) as Boolean {
        if (start) {
            _x = x;
            _y = y;
            _steps = 0;
            _dragged = true;
            return true;
        }
        if (!_dragged) {
            return true; // it began on the page before, such as the swipe that opened this one
        }
        var dy = _y - y;
        var steps = dy / view.stepSize();
        if (_steps == 0 && dy.abs() <= (x - _x).abs()) {
            return true; // sideways, such as the swipe that goes back
        }
        if (steps != _steps) {
            view.conv.focus = view.partAt(_x, _y);
            view.conv.turn(steps - _steps);
            _steps = steps;
            return changed("drag");
        }
        return true;
    }

    //! For watches that report a swipe without the drag before it, and for short flicks.
    function onSwipe(e as SwipeEvent) as Boolean {
        return swipe(e.getDirection());
    }

    function swipe(dir as Number) as Boolean {
        if (dir != WatchUi.SWIPE_UP && dir != WatchUi.SWIPE_DOWN) {
            _dragged = false;
            return false; // a swipe to the right goes back
        }
        var counted = _dragged && _steps != 0;
        if (!counted) {
            if (_dragged) {
                // A flick shorter than one step: the finger says which part it means.
                view.conv.focus = view.partAt(_x, _y);
            }
            view.conv.turn(dir == WatchUi.SWIPE_UP ? 1 : -1);
        }
        _dragged = false;
        return counted ? true : changed("swipe");
    }

    function onMenu() as Boolean {
        Walk.input("menu", view.conv);
        Settings.open();
        return true;
    }

    //! A long press on the screen, for touch watches without a menu button (vivoactive6).
    //! The others keep it for a finger that rests before it moves.
    function onHold(e as ClickEvent) as Boolean {
        var hasUp = (System.getDeviceSettings().inputButtons & System.BUTTON_INPUT_UP) != 0;
        return hasUp ? false : onMenu();
    }
}
