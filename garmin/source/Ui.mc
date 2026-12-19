import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

//! Shared look: Garmin's own dark system style, white on black, no colours of our own.
(:glance)
module Ui {
    const FG = Graphics.COLOR_WHITE;
    const BG = Graphics.COLOR_BLACK;
    const DIM = 0xAAAAAA;
    const FAINT = 0x555555;
    const CARD = 0x1C1C1C;
    // Event dots: palette colours that also exist on 64-colour MIP screens.
    const PERSONAL = 0xFF5500;
    const OCCASION = 0xAA00FF;

    function kindColor(kind as Number) as Number {
        return kind == Store.KIND_OCCASION ? OCCASION : PERSONAL;
    }

    function clear(dc as Dc) as Void {
        dc.setColor(FG, BG);
        dc.clear();
    }
}

//! Edge hints in Garmin's style, for full-screen views.
module Hints {
    //! The arc next to the Start button (2 o'clock) when Start does something here.
    function start(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        dc.setColor(Ui.FG, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(w > 300 ? 6 : 4);
        dc.drawArc(w / 2, h / 2, w / 2 - 4, Graphics.ARC_CLOCKWISE, 38, 22);
    }

    //! Page dots on the left edge.
    function pages(dc as Dc, page as Number, count as Number) as Void {
        var w = dc.getWidth();
        var r = w / 2 - (w > 300 ? 14 : 9);
        var dotR = w > 300 ? 4 : 3;
        for (var i = 0; i < count; i++) {
            var a = Math.toRadians(180 + (i - (count - 1) / 2.0) * 7);
            var x = (w / 2 + r * Math.cos(a)).toNumber();
            var y = (dc.getHeight() / 2 - r * Math.sin(a)).toNumber();
            dc.setColor(i == page ? Ui.FG : Ui.FAINT, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x, y, dotR);
        }
    }
}
