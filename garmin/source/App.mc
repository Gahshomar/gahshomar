import Toybox.Application;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Complications;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

//! Gahshomar on Garmin: a glance, the app (Today, Coming up, month), and a
//! "Persian date" complication that watch faces (incl. Face It) can show.
//! Events and the language come from the Gahshomar phone app.
(:glance, :background)
class GahshomarApp extends Application.AppBase {
    function initialize() {
        AppBase.initialize();
    }

    function onStart(state as Dictionary?) as Void {
        if (Background has :registerForPhoneAppMessageEvent) {
            // Phone messages that arrive while the app is closed go to Refresh.
            Background.registerForPhoneAppMessageEvent();
        }
        if (Background has :registerForTemporalEvent) {
            // Keeps the complication right across midnight.
            Background.registerForTemporalEvent(new Time.Duration(30 * 60));
        }
        Publish.persianDate();
    }

    function onPhone(msg as Communications.PhoneAppMessage) as Void {
        if (Store.receive(msg.data)) {
            Txt.release();
            // Looked through here, not while drawing (see MainView.onShow).
            Store.upcoming(Cal.today(), 1);
            WatchUi.requestUpdate();
        }
    }

    function getServiceDelegate() as [System.ServiceDelegate] {
        return [new Refresh()];
    }

    // The screenshot build leaves the glance out (excludeAnnotations = withGlance)
    // so the simulator opens the app's screens directly.
    (:typecheck(disableGlanceCheck), :withGlance)
    function getGlanceView() as [WatchUi.GlanceView] or [WatchUi.GlanceView, WatchUi.GlanceViewDelegate] or Null {
        return [new DateGlance()];
    }

    (:typecheck([disableBackgroundCheck, disableGlanceCheck]))
    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        // While the app is open (not in the background process, which has no Txt).
        if (Communications has :registerForPhoneAppMessages) {
            Communications.registerForPhoneAppMessages(method(:onPhone));
        }
        var v = new MainView();
        return [v, new MainDelegate(v)];
    }
}

//! Publishes the complication values.
(:glance, :background)
module Publish {
    //! "27 Azar": Latin letters, as watch faces draw complications with their own fonts.
    function persianDate() as Void {
        if (!(Toybox has :Complications) || !(Complications has :updateComplication)) {
            return;
        }
        var p = Cal.toPersian(Cal.today());
        if (p == null) {
            return;
        }
        var names = Store.afghan() ? CoreTables.MONTHS_AF_EN : CoreTables.MONTHS_EN;
        try {
            Complications.updateComplication(0, {
                :value => p[2].toString() + " " + names[p[1] - 1],
                :shortLabel => p[2].toString() + " " + names[p[1] - 1].substring(0, 3).toUpper()
            });
        } catch (e) {
            // The watch does not take complications from apps.
        }
    }
}

(:background)
class Refresh extends System.ServiceDelegate {
    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
        Publish.persianDate();
        Background.exit(null);
    }

    function onPhoneAppMessage(msg as Communications.PhoneAppMessage) as Void {
        Store.receive(msg.data);
        Publish.persianDate();
        Background.exit(null);
    }
}
