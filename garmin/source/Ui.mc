import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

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

    //! Half the width of the screen at height y: less than w / 2 near the top
    //! and bottom of a round screen.
    function halfChord(w as Number, h as Number, y as Number) as Number {
        if (System.getDeviceSettings().screenShape != System.SCREEN_SHAPE_ROUND) {
            return w / 2;
        }
        var r = w / 2;
        var dy = (y - h / 2).abs();
        if (dy >= r) {
            return 0;
        }
        return Math.sqrt(r * r - dy * dy).toNumber();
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

//! Instinct 3 Solar sub-window (that watch is not in the manifest yet: its
//! screens still overlap there). The round window in the top-right corner shows
//! today's Persian day and month, and the app's screens start below it.
module Sub {
    //! [x, y, width, height] of the sub-window, or null on watches without one.
    function box() as Array<Number>? {
        if (!(WatchUi has :getSubscreen)) {
            return null;
        }
        var r = WatchUi.getSubscreen();
        return r == null ? null : [r.x, r.y, r.width, r.height] as Array<Number>;
    }

    //! Centre of the free space left of the sub-window, for a screen's title: [x, y], or null.
    function header() as Array<Number>? {
        var b = box();
        return b == null ? null : [b[0] / 2, b[1] + b[3] / 2] as Array<Number>;
    }

    //! Width available for a title left of the sub-window.
    function headerWidth() as Number {
        var b = box();
        return b == null ? 0 : b[0] - 16;
    }

    //! Where content may start from the top.
    function top() as Number {
        var b = box();
        return b == null ? 0 : b[1] + b[3] + 2;
    }

    //! The top y that centres a block of `total` pixels in the space left free.
    function center(h as Number, total as Number) as Number {
        var t = top();
        var y = t + (h - t - total) / 2;
        return y < t ? t : y;
    }

    function draw(dc as Dc) as Void {
        var b = box();
        if (b == null) {
            return;
        }
        var p = Cal.toPersian(Cal.today());
        if (p == null) {
            return;
        }
        var cx = b[0] + b[2] / 2;
        var cy = b[1] + b[3] / 2;
        dc.setColor(Ui.FG, Ui.BG);
        dc.fillCircle(cx, cy, b[2] / 2);
        dc.setColor(Ui.BG, Graphics.COLOR_TRANSPARENT);
        var month = Words.monthName(Cal.PERSIAN, p[1]);
        if (!Store.isFa()) {
            month = month.substring(0, 3).toUpper();
        }
        var hM = Txt.height(dc, Txt.M);
        var hS = Txt.height(dc, Txt.S);
        var y = cy - (hM + hS) / 2;
        Txt.draw(dc, cx, y, Txt.M, Txt.num(p[2]), Graphics.TEXT_JUSTIFY_CENTER);
        Txt.draw(dc, cx, y + hM, Txt.S, month, Graphics.TEXT_JUSTIFY_CENTER);
    }
}
