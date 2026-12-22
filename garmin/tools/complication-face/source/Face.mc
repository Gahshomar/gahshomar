import Toybox.Application;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

//! Test fixture: the time, and below it Gahshomar's "Persian date" complication
//! (its icon and value) the way a watch face that takes complications shows it.
class FaceApp extends Application.AppBase {
    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        return [new FaceView()];
    }
}

class FaceView extends WatchUi.WatchFace {
    var id as Complications.Id? = null;

    function initialize() {
        WatchFace.initialize();
        var it = Complications.getComplications();
        var c = it.next();
        while (c != null) {
            if (c.longLabel != null && c.longLabel.equals("Persian date")) {
                id = c.complicationId;
                Complications.subscribeToUpdates(id);
                break;
            }
            c = it.next();
        }
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var t = System.getClockTime();
        dc.drawText(w / 2, h * 3 / 10, Graphics.FONT_NUMBER_HOT, t.hour.format("%02d") + ":" + t.min.format("%02d"), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        var value = "no complication";
        var icon = null;
        if (id != null) {
            var c = Complications.getComplication(id);
            if (c.value != null) {
                value = c.value.toString();
            }
            if (c has :getIcon) {
                icon = c.getIcon();
            }
        }
        var cy = h * 64 / 100;
        var r = w / 9;
        dc.setPenWidth(2);
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(w / 2, cy, r);
        if (icon != null) {
            var b = icon as BitmapReference;
            dc.drawBitmap(w / 2 - b.getWidth() / 2, cy - b.getHeight() / 2, b);
        }
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, cy + r + 6, Graphics.FONT_SMALL, value, Graphics.TEXT_JUSTIFY_CENTER);
    }
}
