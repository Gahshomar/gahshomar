import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Timer;

//! The new day for a view that stays on the screen: nothing else asks it to draw again at
//! midnight, or after a change of the time zone. Every half minute it compares the local day
//! with the one before, and the view draws again only when that is another one. It runs from
//! onShow to onHide, so never in the background (rule garmin-battery).
(:glance)
class DayTimer {
    //! The day the view stands on.
    var day as Number;
    private var _timer as Timer.Timer? = null;

    function initialize() {
        day = Cal.today();
    }

    //! `look` is the view's own: it asks turned(Cal.today()).
    function start(look as Method() as Void) as Void {
        stop();
        var t = new Timer.Timer();
        t.start(look, 30 * 1000, true);
        _timer = t;
    }

    //! Also lets go of the view, which could not be freed otherwise.
    function stop() as Void {
        var t = _timer;
        if (t != null) {
            t.stop();
            _timer = null;
        }
    }

    function running() as Boolean {
        return _timer != null;
    }

    //! Whether `today` is another day than `day`, which then becomes `today`.
    function turned(today as Number) as Boolean {
        if (today == day) {
            return false;
        }
        day = today;
        Seen.turned(today);
        return true;
    }
}

//! The builds with a trace print each day they draw and the time on the watch, for
//! tools/ci-midnight.sh: "shown=today 29 Azar 1405 next=1 at=23:58:31".
(:glance)
module Seen {
    (:trace)
    function at() as String {
        var t = System.getClockTime();
        return " at=" + t.hour.format("%02d") + ":" + t.min.format("%02d") + ":" + t.sec.format("%02d");
    }

    //! `next`: the days left to the first occasion shown, or null.
    (:trace)
    function shown(view as String, z as Number, next as Number?) as Void {
        System.println("shown=" + view + " " + Words.date(Cal.PERSIAN, z, true) + (next == null ? "" : " next=" + next) + at());
    }

    (:trace)
    function turned(z as Number) as Void {
        System.println("turned=" + Words.date(Cal.PERSIAN, z, true) + at());
    }

    (:noTrace)
    function shown(view as String, z as Number, next as Number?) as Void {
    }

    (:noTrace)
    function turned(z as Number) as Void {
    }
}
