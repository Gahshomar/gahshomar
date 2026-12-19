import Toybox.Graphics;
import Toybox.Lang;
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
        // Lines start where the watch's own glances start (left): the right part
        // of the row can sit under the screen's edge or a bezel window. Persian
        // lines are right-aligned within the width of the longer one.
        var maxW = w * 3 / 4;
        var title = Txt.fit(dc, Txt.S, Words.get(:app), maxW);
        // The date drops to the small size before it is ever cut short.
        var date = Words.date(Cal.PERSIAN, Cal.today(), true);
        var f = Txt.width(dc, Txt.M, date) <= maxW ? Txt.M : Txt.S;
        date = Txt.fit(dc, f, date, maxW);
        var textX = 2;
        if (Store.isFa()) {
            var bw = Txt.width(dc, f, date);
            var tw = Txt.width(dc, Txt.S, title);
            textX = 2 + (bw > tw ? bw : tw);
        }
        var just = Txt.start() | Graphics.TEXT_JUSTIFY_VCENTER;
        var hS = Txt.height(dc, Txt.S);
        var hM = Txt.height(dc, f);
        var y = h / 2 - (hS + hM) / 2;
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, textX, y + hS / 2, Txt.S, title, just);
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, textX, y + hS + hM / 2, f, date, just);
    }
}
