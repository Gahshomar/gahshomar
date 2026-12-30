import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

//! The row in the glance list: today's Persian date. The watch
//! draws the launcher icon beside it, so the row has no icon of its own.
(:glance)
class DateGlance extends WatchUi.GlanceView {
    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        // Only the Persian date, in one line: the watch already shows the Gregorian one and
        // the app's icon, and events stay inside the app.
        // It starts where the watch's own glances start (left), in Persian too.
        var date = Words.date(Cal.PERSIAN, Cal.today(), true);
        var f = dateSize(dc, date, w, h);
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        // The smallest size may come a little closer to the round edge: its letters are low.
        Txt.draw(dc, 2, h / 2, f, Txt.fit(dc, f, date, room(w) * 104 / 100),
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    //! Watches with a Down button show the chosen row in the middle, where it is free of the
    //! round edge. Others show it at the top of the list, with its right part under the edge.
    private function underEdge() as Boolean {
        return (System.getDeviceSettings().inputButtons & System.BUTTON_INPUT_DOWN) == 0;
    }

    //! How wide the date may be. Under the edge that depends on the screen, not on the row,
    //! which has another width on each of those watches.
    function room(w as Number) as Number {
        var max = w * 92 / 100;
        if (underEdge()) {
            var free = System.getDeviceSettings().screenWidth * 54 / 100;
            return max < free ? max : free;
        }
        return max;
    }

    //! The largest size in which the date fits the row, so that it is not cut short.
    function dateSize(dc as Dc, date as String, w as Number, h as Number) as Number {
        var sizes = [Txt.G, Txt.K, Txt.H];
        for (var i = 0; i < sizes.size(); i++) {
            if (Txt.width(dc, sizes[i], date) <= room(w) && Txt.height(dc, sizes[i]) <= h) {
                return sizes[i];
            }
            Txt.drop(sizes[i]);
        }
        return Txt.N;
    }
}
