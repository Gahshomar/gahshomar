import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! The row in the glance list: live day icon, the Persian date, the next event.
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
        var r = h * 4 / 10;
        if (r > 34) {
            r = 34;
        }
        var iconX = fa ? w - r - 2 : r + 2;
        Ui.dayIcon(dc, iconX, h / 2, r, today);
        var textX = fa ? w - 2 * r - 12 : 2 * r + 12;
        var maxW = w - 2 * r - 14;
        var just = Txt.start() | Graphics.TEXT_JUSTIFY_VCENTER;
        var next = Store.upcoming(today + 1, 1);
        var hS = Txt.height(dc, Txt.S);
        var hM = Txt.height(dc, Txt.M);
        var lines = next.size() > 0 && h >= hS * 2 + hM ? 3 : 2;
        var y = h / 2 - (hS + hM + (lines == 3 ? hS : 0)) / 2;
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, textX, y + hS / 2, Txt.S, Words.get(:app), just);
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, textX, y + hS + hM / 2, Txt.M, Txt.fit(dc, Txt.M, Words.date(Cal.PERSIAN, today, true), maxW), just);
        if (lines == 3) {
            var it = next[0];
            var line = it[1] + (fa ? "، " : " · ") + Words.until((it[0] as Number) - today);
            dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
            Txt.draw(dc, textX, y + hS + hM + hS / 2, Txt.S, Txt.fit(dc, Txt.S, line, maxW), just);
        }
    }
}
