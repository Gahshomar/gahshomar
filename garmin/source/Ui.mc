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
    // The occasions' dots: a palette colour that also exists on 64-colour MIP screens.
    const OCCASION = 0xAA00FF;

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

//! Edge hints in Garmin's style.
module Hints {
    // How far from the edge of the screen the arc reaches, at most.
    const ARC = 7;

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

//! The walk-through build prints what every press and touch did, so that ci-shots.sh can check it.
module Walk {
    (:trace)
    function page(name as String) as Void {
        System.println("page=" + name);
    }

    (:noTrace)
    function page(name as String) as Void {
    }

    (:trace)
    function input(name as String, conv as Converter) as Void {
        System.println("input=" + name + " part=" + conv.focus + " persian=" + Cal.toYmd(Cal.PERSIAN, conv.day) + " gregorian=" + Cal.toYmd(Cal.GREGORIAN, conv.day));
    }

    (:noTrace)
    function input(name as String, conv as Converter) as Void {
    }

    //! All the settings, after one of them was changed.
    (:trace)
    function setting() as Void {
        System.println("setting faces=" + Store.facesOn() + " occasions=" + Store.occasionsOn() + " afghan=" + Store.afghan() + " lang=" + Store.lang());
    }

    (:noTrace)
    function setting() as Void {
    }
}
