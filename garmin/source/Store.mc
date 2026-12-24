import Toybox.Application.Storage;
import Toybox.Lang;

//! The settings, chosen on the watch.
(:glance, :background)
module Store {
    //! "fa" or "en".
    function lang() as String {
        var own = Storage.getValue("langSet");
        if (own instanceof String && (own.equals("fa") || own.equals("en"))) {
            return own;
        }
        return defaultLang();
    }

    //! Garmin watches have no Persian system language to follow, so the app starts in
    //! English. The Persian screenshot build (tools/ci-shots.sh) swaps this for "fa".
    (:defaultEn)
    function defaultLang() as String {
        return "en";
    }

    (:defaultFa)
    function defaultLang() as String {
        return "fa";
    }

    function isFa() as Boolean {
        return lang().equals("fa");
    }

    function occasionsOn() as Boolean {
        return Storage.getValue("occSet") != false;
    }

    //! Whether the Persian date for watch faces is kept up to date (a wake-up a day).
    function facesOn() as Boolean {
        return Storage.getValue("facesSet") != false;
    }

    function afghan() as Boolean {
        return Storage.getValue("afghanSet") == true;
    }

    //! Up to the first beta the phone app sent events and settings. The settings it chose
    //! stay, as if chosen on the watch, and its events are deleted. Does nothing the next time.
    function dropPhone() as Void {
        var keys = ["lang", "afghan", "occ"];
        try {
            for (var i = 0; i < keys.size(); i++) {
                var value = Storage.getValue(keys[i]);
                if (value != null) {
                    if (Storage.getValue(keys[i] + "Set") == null) {
                        Storage.setValue(keys[i] + "Set", value);
                    }
                    Storage.deleteValue(keys[i]);
                }
            }
            Storage.deleteValue("events");
            Storage.deleteValue("monthCal");
        } catch (e) {
            // Storage cannot be written from here (a glance on some watches): the app does it.
        }
    }
}
