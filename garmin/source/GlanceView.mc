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
        // Only the Persian date: the watch already shows the Gregorian one, and
        // events stay inside the app.
        // Lines start where the watch's own glances start (left). Persian lines are
        // right-aligned within the width of the longer one, but under the round edge the
        // upper line (the name) stays at the left, since the edge cuts it first.
        var fa = Store.isFa();
        var date = Words.date(Cal.PERSIAN, Cal.today(), true);
        var f = dateSize(dc, date, w, h);
        var maxW = room(w);
        var title = Txt.fit(dc, Txt.T, Words.get(:app), maxW);
        date = Txt.fit(dc, f, date, maxW);
        var textX = 2;
        var titleX = 2;
        if (fa) {
            var bw = Txt.width(dc, f, date);
            var tw = Txt.width(dc, Txt.T, title);
            if (underEdge()) {
                textX = 2 + bw;
                titleX = 2 + tw;
            } else {
                textX = 2 + (bw > tw ? bw : tw);
                titleX = textX;
            }
        }
        var just = Txt.start() | Graphics.TEXT_JUSTIFY_VCENTER;
        var hT = Txt.height(dc, Txt.T);
        var hD = Txt.height(dc, f);
        var tight = fa ? TIGHT : 100;
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, titleX, h / 2 - hD * tight / 200, Txt.T, title, just);
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, textX, h / 2 + hT * tight / 200, f, date, just);
    }

    // The Persian fonts have more room above and below their letters than the watch's
    // own, so their lines stand closer: this much of their height, in percent.
    private const TIGHT = 85;

    //! Watches with a Down button show the chosen row in the middle, where it is free of the
    //! round edge. Others show it at the top of the list, with its right part under the edge.
    private function underEdge() as Boolean {
        return (System.getDeviceSettings().inputButtons & System.BUTTON_INPUT_DOWN) == 0;
    }

    //! How wide a line may be. Under the edge that depends on the screen, not on the row,
    //! which has another width on each of those watches.
    private function room(w as Number) as Number {
        if (underEdge()) {
            var max = System.getDeviceSettings().screenWidth * 56 / 100;
            return w * 92 / 100 < max ? w * 92 / 100 : max;
        }
        // (English lines are short.)
        return w * (Store.isFa() ? 92 : 75) / 100;
    }

    //! The largest size in which the date fits the row, so that it is not cut short.
    function dateSize(dc as Dc, date as String, w as Number, h as Number) as Number {
        var sizes = Store.isFa() ? [Txt.G, Txt.K, Txt.H] : [Txt.G];
        for (var i = 0; i < sizes.size(); i++) {
            var tall = (Txt.height(dc, Txt.T) + Txt.height(dc, sizes[i])) * TIGHT / 100;
            if (Txt.width(dc, sizes[i], date) <= room(w) && (tall <= h || !Store.isFa())) {
                return sizes[i];
            }
            Txt.drop(sizes[i]);
        }
        return Txt.S;
    }
}
