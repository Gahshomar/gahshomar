import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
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
        // Persian lines end at the right, where a round screen's edge cuts in
        // above and below the middle of the row.
        var inset = 2;
        var screen = System.getDeviceSettings();
        if (fa && screen.screenShape == System.SCREEN_SHAPE_ROUND) {
            var r = screen.screenWidth / 2.0;
            inset += (r - Math.sqrt(r * r - (h / 2.0) * (h / 2.0))).toNumber() + 4;
        }
        var textX = fa ? w - inset : 2;
        var maxW = w - inset - 2;
        var just = Txt.start() | Graphics.TEXT_JUSTIFY_VCENTER;
        var next = Store.upcoming(today + 1, 1);
        var hS = Txt.height(dc, Txt.S);
        var hM = Txt.height(dc, Txt.M);
        var lines = next.size() > 0 && h >= hS * 2 + hM ? 3 : 2;
        var y = h / 2 - (hS + hM + (lines == 3 ? hS : 0)) / 2;
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, textX, y + hS / 2, Txt.S, Txt.fit(dc, Txt.S, Words.get(:app), maxW), just);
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
