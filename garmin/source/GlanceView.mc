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
        // right-aligned within the width of the longer one.
        var fa = Store.isFa();
        var date = Words.date(Cal.PERSIAN, Cal.today(), true);
        var f = dateSize(dc, date, w, h);
        var maxW = room(w);
        var title = Txt.fit(dc, Txt.T, Words.get(:app), maxW);
        date = Txt.fit(dc, f, date, maxW);
        var textX = 2;
        if (fa) {
            var bw = Txt.width(dc, f, date);
            var tw = Txt.width(dc, Txt.T, title);
            textX = 2 + (bw > tw ? bw : tw);
        }
        var just = Txt.start() | Graphics.TEXT_JUSTIFY_VCENTER;
        var hT = Txt.height(dc, Txt.T);
        var hD = Txt.height(dc, f);
        var tight = fa ? TIGHT : 100;
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, textX, h / 2 - hD * tight / 200, Txt.T, title, just);
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, textX, h / 2 + hT * tight / 200, f, date, just);
    }

    // The Persian fonts have more room above and below their letters than the watch's
    // own, so their lines stand closer: this much of their height, in percent.
    private const TIGHT = 85;

    //! How wide a line may be. Watches with a Down button show the chosen row in the middle,
    //! where it is free of the round edge. Others show it at the top of the list, with the
    //! right part of the row under the edge. (English lines are short.)
    private function room(w as Number) as Number {
        if (!Store.isFa()) {
            return w * 75 / 100;
        }
        var buttons = System.getDeviceSettings().inputButtons;
        return w * ((buttons & System.BUTTON_INPUT_DOWN) != 0 ? 92 : 69) / 100;
    }

    //! The largest size in which the date fits the row, so that it is not cut short.
    function dateSize(dc as Dc, date as String, w as Number, h as Number) as Number {
        var sizes = Store.isFa() ? [Txt.G, Txt.L, Txt.H] : [Txt.G];
        for (var i = 0; i < sizes.size(); i++) {
            var tall = (Txt.height(dc, Txt.T) + Txt.height(dc, sizes[i])) * TIGHT / 100;
            if (Txt.width(dc, sizes[i], date) <= room(w) && (tall <= h || !Store.isFa())) {
                return sizes[i];
            }
        }
        return Txt.S;
    }
}
