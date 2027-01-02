import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

//! The row in the glance list: today's Persian date. The watch
//! draws the launcher icon beside it, so the row has no icon of its own.
(:glance)
class DateGlance extends WatchUi.GlanceView {
    var days as DayTimer = new DayTimer();

    function initialize() {
        GlanceView.initialize();
    }

    //! A glance that stays on the screen turns to the new day. Watches with little memory draw
    //! it once and close it: there the watch alone decides when it is drawn again.
    function onShow() as Void {
        days.start(method(:look));
    }

    function onHide() as Void {
        days.stop();
    }

    function look() as Void {
        newDay(Cal.today());
    }

    function newDay(today as Number) as Boolean {
        if (!days.turned(today)) {
            return false;
        }
        WatchUi.requestUpdate();
        return true;
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        // Only the Persian date, in one line: the watch already shows the Gregorian one and
        // the app's icon, and events stay inside the app.
        // It starts where the watch's own glances start (left), in Persian too.
        var today = Cal.today();
        var date = Words.date(Cal.PERSIAN, today, true);
        var f = dateSize(dc, date, w, h);
        var whole = Txt.fit(dc, f, date, limit(w));
        if (!whole.equals(date)) {
            cut();
        }
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, 2, h / 2, f, whole, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        Seen.shown("glance", today, null);
    }

    //! In the builds for pictures, a date that does not fit fails the run (ci-shots.sh).
    (:pictureDay)
    private function cut() as Void {
        System.println("glance: the date is cut");
    }

    (:realDay)
    private function cut() as Void {
    }

    //! Watches with a Down button show the chosen row in the middle, where it is free of the
    //! round edge. Others show it at the top of the list, with its right part under the edge.
    private function underEdge() as Boolean {
        return (System.getDeviceSettings().inputButtons & System.BUTTON_INPUT_DOWN) == 0;
    }

    //! How wide the date may be. Under the edge that depends on the screen, not on the row,
    //! which has another width on each of those watches.
    function room(w as Number) as Number {
        var max = w - 4;
        if (underEdge()) {
            var free = System.getDeviceSettings().screenWidth * 54 / 100;
            return max < free ? max : free;
        }
        return max;
    }

    //! The same for the smallest size, which may come a little closer to the round edge: its
    //! letters are low.
    function limit(w as Number) as Number {
        var wide = room(w) * 104 / 100;
        return wide < w - 4 ? wide : w - 4;
    }

    //! The largest size in which the date fits the row, so that it is not cut short.
    //! Persian has one more size before the smallest: without it the longest dates would be
    //! little more than half as large as the others on watches whose row is under the edge.
    function dateSize(dc as Dc, date as String, w as Number, h as Number) as Number {
        var sizes = Store.isFa() ? [Txt.G, Txt.K, Txt.H, Txt.J] : [Txt.G, Txt.K, Txt.H];
        for (var i = 0; i < sizes.size(); i++) {
            // That size's letters are low, so it may be as wide as the smallest may (limit).
            var max = sizes[i] == Txt.J ? limit(w) : room(w);
            if (Txt.width(dc, sizes[i], date) <= max && Txt.height(dc, sizes[i]) <= h) {
                return sizes[i];
            }
            Txt.drop(sizes[i]);
        }
        return Txt.N;
    }
}
