import Toybox.Application;
import Toybox.Background;
import Toybox.Complications;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

//! Gahshomar on Garmin: a glance with today's Persian date, Today, Coming up, a converter
//! between Persian and Gregorian dates, and the Persian date in three lengths as
//! complications that watch faces (incl. Face It) can show. It needs nothing from the phone.
(:glance, :background)
class GahshomarApp extends Application.AppBase {
    function initialize() {
        AppBase.initialize();
    }

    //! Runs for the app, its glance and the nightly wake-up alike.
    function onStart(state as Dictionary?) as Void {
        Store.dropPhone();
        Publish.update();
    }

    function getServiceDelegate() as [System.ServiceDelegate] {
        return [new Midnight()];
    }

    // The walk-through build leaves the glance out (excludeAnnotations = withGlance)
    // so the simulator opens the app's own screen directly.
    (:typecheck(disableGlanceCheck), :withGlance)
    function getGlanceView() as [WatchUi.GlanceView] or [WatchUi.GlanceView, WatchUi.GlanceViewDelegate] or Null {
        return [new DateGlance()];
    }

    (:typecheck([disableBackgroundCheck, disableGlanceCheck]))
    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        var v = new MainView();
        return [v, new MainDelegate(v)];
    }
}

//! The Persian date for watch faces. This is the app's only background work: one
//! wake-up just after midnight, and none when it is turned off in the settings.
(:glance, :background)
module Publish {
    function update() as Void {
        if (!(Toybox has :Complications) || !(Complications has :updateComplication)) {
            return;
        }
        if (Store.facesOn()) {
            publish(dates(Cal.today()));
            Background.registerForTemporalEvent(nextMidnight());
            traceWake();
        } else {
            Background.deleteTemporalEvent();
            // A date that no longer moves would be wrong tomorrow.
            publish(["--", "--", "--"]);
        }
    }

    //! A minute after the coming midnight, whatever the clocks do that night.
    function nextMidnight() as Time.Moment {
        var t = Time.today().add(new Time.Duration(24 * 60 * 60));
        var i = Gregorian.info(t, Time.FORMAT_SHORT);
        return t.add(new Time.Duration(short(i.hour as Number, i.min as Number) + 60));
    }

    //! Seconds still missing to midnight, 24 hours after the last one. When the clocks go back
    //! that is late in the evening of the same day: without them the wake-up would come before
    //! midnight and ask for itself again, which Garmin refuses. When they go forward it is
    //! an hour past midnight, which does no harm.
    function short(hour as Number, min as Number) as Number {
        return hour < 12 ? 0 : (24 * 60 - hour * 60 - min) * 60;
    }

    //! ["4 Dey", "4", "4 Dey 1405"], by the ids in complications.xml. Latin letters, as
    //! watch faces draw complications with their own fonts.
    function dates(z as Number) as Array<String> {
        var p = Cal.toPersian(z);
        if (p == null) {
            return ["--", "--", "--"];
        }
        var day = p[2].toString();
        var month = day + " " + (Store.afghan() ? CoreTables.MONTHS_AF_EN : CoreTables.MONTHS_EN)[p[1] - 1];
        return [month, day, month + " " + p[0]];
    }

    function publish(texts as Array<String>) as Void {
        trace("published=" + texts[2]);
        try {
            for (var i = 0; i < texts.size(); i++) {
                // The short label is for faces that write in capitals around a dial: "4 DEY 1405".
                Complications.updateComplication(i, {:value => texts[i], :shortLabel => short3(texts[i])});
            }
        } catch (e) {
            // The watch does not take complications from apps.
        }
    }

    //! The month cut to three capitals: "30 Ordibehesht 1405" to "30 ORD 1405".
    function short3(text as String) as String {
        var i = text.find(" ");
        if (i == null) {
            return text;
        }
        var month = text.substring(i + 1, text.length()) as String;
        var j = month.find(" ");
        var name = (j == null ? month : month.substring(0, j)) as String;
        return text.substring(0, i + 1) + (name.substring(0, 3) as String).toUpper() + (j == null ? "" : month.substring(j, month.length()));
    }

    //! The walk-through build prints what it published and its wake-up, so that ci-shots.sh
    //! and ci-midnight.sh can tell whether the simulator's wake-up reached the app.
    (:trace)
    function trace(what as String) as Void {
        System.println(what);
    }

    //! The wake-up as the watch has it: "wake=2026-12-21 00:01", in local time.
    (:trace)
    function traceWake() as Void {
        var t = Background.getTemporalEventRegisteredTime();
        if (t instanceof Time.Moment) {
            var i = Gregorian.info(t, Time.FORMAT_SHORT);
            trace("wake=" + i.year + "-" + (i.month as Number).format("%02d") + "-" + i.day.format("%02d") + " " + i.hour.format("%02d") + ":" + i.min.format("%02d"));
        }
    }

    (:noTrace)
    function trace(what as String) as Void {
    }

    (:noTrace)
    function traceWake() as Void {
    }
}

(:background)
class Midnight extends System.ServiceDelegate {
    function initialize() {
        ServiceDelegate.initialize();
    }

    //! The date was published in onStart.
    function onTemporalEvent() as Void {
        Publish.trace("midnight=woke");
        Background.exit(null);
    }
}
