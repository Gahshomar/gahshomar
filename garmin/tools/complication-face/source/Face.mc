import Toybox.Application;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

//! Test fixture: the time, and below it Gahshomar's three dates (icon and value) the way a
//! watch face that takes complications shows them.
class FaceApp extends Application.AppBase {
    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        return [new FaceView()];
    }
}

class FaceView extends WatchUi.WatchFace {
    const LABELS = ["Persian day", "Persian day and month", "Persian day, month, year"];
    var ids as Array<Complications.Id?> = [null, null, null] as Array<Complications.Id?>;
    // What was printed last, for tools/ci-midnight.sh: "face=30 Azar 1405".
    var _said as String = "";

    function initialize() {
        WatchFace.initialize();
        var it = Complications.getComplications();
        var c = it.next();
        while (c != null) {
            for (var i = 0; i < LABELS.size(); i++) {
                if (c.longLabel != null && c.longLabel.equals(LABELS[i])) {
                    ids[i] = c.complicationId;
                    Complications.subscribeToUpdates(c.complicationId as Complications.Id);
                }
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
        dc.drawText(w / 2, h * 27 / 100, Graphics.FONT_NUMBER_HOT, t.hour.format("%02d") + ":" + t.min.format("%02d"), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        for (var i = 0; i < ids.size(); i++) {
            var y = h * (52 + 12 * i) / 100;
            var value = "no complication";
            var id = ids[i];
            if (id != null) {
                var c = Complications.getComplication(id);
                if (c.value != null) {
                    value = c.value.toString();
                }
                // Gahshomar's icon is empty: whatever shows here is a fault.
                var icon = c has :getIcon ? c.getIcon() : null;
                if (icon != null) {
                    var b = icon as BitmapReference;
                    dc.drawBitmap(w / 8, y - b.getHeight() / 2, b);
                }
            }
            if (i == 2 && !value.equals(_said)) {
                _said = value;
                System.println("face=" + value);
            }
            // The longest date does not fit the round screen in the larger sizes.
            var fonts = [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY] as Array<FontDefinition>;
            var f = 0;
            while (f < 2 && dc.getTextWidthInPixels(value, fonts[f]) > w * 3 / 4) {
                f++;
            }
            dc.drawText(w / 2, y, fonts[f], value, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }
}
