import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;
import Toybox.System;
import Toybox.Application.Storage;

//! Settings as Garmin's own scrolling menu (CustomMenu, so Persian draws with our fonts).
//! Start on an item changes its value in place.
module Settings {
    function open() as Void {
        var h = System.getDeviceSettings().screenHeight;
        var menu = new WatchUi.CustomMenu(h / 4, Ui.BG, {:title => new SettingsTitle(), :focusItemHeight => h * 3 / 10});
        menu.addItem(new SettingsItem(:monthCal));
        menu.addItem(new SettingsItem(:occasions));
        menu.addItem(new SettingsItem(:afghan));
        menu.addItem(new SettingsItem(:language));
        WatchUi.pushView(menu, new SettingsDelegate(), WatchUi.SLIDE_UP);
    }

    function value(id as Symbol) as String {
        switch (id) {
            case :monthCal:
                return Words.calendar(Store.monthCalendar());
            case :occasions:
                return Words.get(Store.occasions() ? :on : :off);
            case :afghan:
                return Words.get(Store.afghan() ? :on : :off);
            case :language: {
                var own = Storage.getValue("langSet");
                if (own == null) {
                    return Words.get(:samePhone);
                }
                return Words.get(own.equals("fa") ? :persianLang : :englishLang);
            }
        }
        return "";
    }

    function change(id as Symbol) as Void {
        switch (id) {
            case :monthCal:
                Store.set("monthCal", Store.monthCalendar() == Cal.PERSIAN ? Cal.GREGORIAN : Cal.PERSIAN);
                break;
            case :occasions:
                Store.set("occSet", !Store.occasions());
                break;
            case :afghan:
                Store.set("afghanSet", !Store.afghan());
                break;
            case :language: {
                // Same as phone -> Persian -> English -> Same as phone
                var own = Storage.getValue("langSet");
                Store.set("langSet", own == null ? "fa" : own.equals("fa") ? "en" : null);
                Txt.release();
                break;
            }
        }
        WatchUi.requestUpdate();
    }
}

class SettingsTitle extends WatchUi.Drawable {
    function initialize() {
        Drawable.initialize({});
    }

    function draw(dc as Dc) as Void {
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        // Beside the sub-window on watches that have one.
        var head = Sub.header();
        var x = head == null ? dc.getWidth() / 2 : head[0];
        var y = dc.getHeight() / 2;
        if (head == null && Application.loadResource(Rez.Strings.TitleLines).equals("1")) {
            // Instinct AMOLED: the app's icon sits beside the title and leaves room for one line.
            Txt.draw(dc, x, y, Txt.S, Words.get(:app), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        if (head == null) {
            // The app's full name, on two lines: "Gahshomar", "Persian Calendar".
            var hS = Txt.height(dc, Txt.S);
            Txt.draw(dc, x, y - hS, Txt.S, Words.get(:app), Graphics.TEXT_JUSTIFY_CENTER);
            Txt.draw(dc, x, y, Txt.S, Words.get(:subtitle), Graphics.TEXT_JUSTIFY_CENTER);
            return;
        }
        Txt.draw(dc, x, y, Txt.S, Txt.fit(dc, Txt.S, Words.get(:app), Sub.headerWidth()), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}

class SettingsItem extends WatchUi.CustomMenuItem {
    function initialize(id as Symbol) {
        CustomMenuItem.initialize(id, {});
    }

    function draw(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var focus = isFocused();
        var id = getId() as Symbol;
        var label = Words.get(id);
        // Room inside the round screen, at the side the text starts from.
        var max = w * 66 / 100;
        // One size for every row: medium when all the labels fit, else small.
        var big = Txt.M;
        var all = [:monthCal, :occasions, :afghan, :language] as Array<Symbol>;
        for (var i = 0; i < all.size(); i++) {
            if (Txt.width(dc, Txt.M, Words.get(all[i])) > max) {
                big = Txt.S;
            }
        }
        var hb = Txt.height(dc, big);
        var hs = Txt.height(dc, Txt.S);
        var y = (h - hb - hs) / 2;
        var x = Store.isFa() ? w * 82 / 100 : w * 18 / 100;
        dc.setColor(focus ? Ui.FG : Ui.DIM, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, x, y, big, label, Txt.start());
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, x, y + hb, Txt.S, Txt.fit(dc, Txt.S, Settings.value(id), max), Txt.start());
        dc.setColor(Ui.FAINT, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawLine(w / 8, h - 1, w * 7 / 8, h - 1);
    }
}

class SettingsDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as MenuItem) as Void {
        Settings.change(item.getId() as Symbol);
    }
}
