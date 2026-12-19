import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! The row in the glance list: the Persian date and the next event. The watch
//! draws the launcher icon beside it, so the row has no icon of its own.
(:glance)
class DateGlance extends WatchUi.GlanceView {
    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        var w = dc.getWidth();
        var h = dc.getHeight();
        var today = Cal.today();
        var fa = Store.isFa();
        // Lines start where the watch's own glances start (left): the right part
        // of the row can sit under the screen's edge or a bezel window. Persian
        // lines are right-aligned within the width of the longest one.
        var maxW = w * 3 / 4;
        var next = Store.upcoming(today + 1, 1);
        var title = Txt.fit(dc, Txt.S, Words.get(:app), maxW);
        var date = Txt.fit(dc, Txt.M, Words.date(Cal.PERSIAN, today, true), maxW);
        var line = "";
        if (next.size() > 0) {
            var it = next[0];
            line = Txt.fit(dc, Txt.S, it[1] + (fa ? "، " : " · ") + Words.until((it[0] as Number) - today), maxW);
        }
        var textX = 2;
        if (fa) {
            var bw = Txt.width(dc, Txt.M, date);
            var tw = Txt.width(dc, Txt.S, title);
            var lw = line.length() > 0 ? Txt.width(dc, Txt.S, line) : 0;
            textX = 2 + (bw > tw ? (bw > lw ? bw : lw) : (tw > lw ? tw : lw));
        }
        var just = Txt.start() | Graphics.TEXT_JUSTIFY_VCENTER;
        var hS = Txt.height(dc, Txt.S);
        var hM = Txt.height(dc, Txt.M);
        var lines = line.length() > 0 && h >= hS * 2 + hM ? 3 : 2;
        var y = h / 2 - (hS + hM + (lines == 3 ? hS : 0)) / 2;
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, textX, y + hS / 2, Txt.S, title, just);
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, textX, y + hS + hM / 2, Txt.M, date, just);
        if (lines == 3) {
            dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
            Txt.draw(dc, textX, y + hS + hM + hS / 2, Txt.S, line, just);
        }
    }
}
