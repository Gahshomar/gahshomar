import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

//! Settings as Garmin's own scrolling menu (CustomMenu, so Persian draws with our fonts).
//! Start on an item changes its value in place.
module Settings {
    function open() as Void {
        var h = System.getDeviceSettings().screenHeight;
        var menu = new WatchUi.CustomMenu(h / 4, Ui.BG, {:title => new SettingsTitle(), :focusItemHeight => h * 3 / 10});
        if (Toybox has :Complications) {
            menu.addItem(new SettingsItem(:faces));
        }
        menu.addItem(new SettingsItem(:occasions));
        menu.addItem(new SettingsItem(:afghan));
        menu.addItem(new SettingsItem(:language));
        WatchUi.pushView(menu, new SettingsDelegate(), WatchUi.SLIDE_UP);
    }

    function value(id as Symbol) as String {
        switch (id) {
            case :occasions:
                return Words.get(Store.occasionsOn() ? :on : :off);
            case :afghan:
                return Words.get(Store.afghan() ? :on : :off);
            case :language:
                return Words.get(Store.isFa() ? :persianLang : :englishLang);
        }
        return Words.get(Store.facesOn() ? :facesOn : :off);
    }

    function change(id as Symbol) as Void {
        switch (id) {
            case :faces:
                Storage.setValue("facesSet", !Store.facesOn());
                Publish.update();
                break;
            case :occasions:
                Storage.setValue("occSet", !Store.occasionsOn());
                break;
            case :afghan:
                Storage.setValue("afghanSet", !Store.afghan());
                Publish.update();
                break;
            case :language:
                Storage.setValue("langSet", Store.isFa() ? "en" : "fa");
                Txt.release();
                break;
        }
        Walk.setting();
        WatchUi.requestUpdate();
    }

    //! Room for a row's text inside the round screen, at the side the text starts from.
    function room(w as Number) as Number {
        return w * 66 / 100;
    }

    //! One size for every row: medium when all the labels fit, else small.
    function labelSize(dc as Dc, max as Number) as Number {
        var big = Txt.M;
        var all = [:faces, :occasions, :afghan, :language] as Array<Symbol>;
        for (var i = 0; i < all.size(); i++) {
            if (Txt.width(dc, Txt.M, Words.get(all[i])) > max) {
                big = Txt.S;
            }
        }
        return big;
    }
}

class SettingsTitle extends WatchUi.Drawable {
    function initialize() {
        Drawable.initialize({});
    }

    function draw(dc as Dc) as Void {
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        var x = dc.getWidth() / 2;
        var y = dc.getHeight() / 2;
        if (Application.loadResource(Rez.Strings.TitleLines).equals("1")) {
            // Instinct AMOLED: the app's icon sits beside the title and leaves room for one line.
            Txt.draw(dc, x, y, Txt.S, Words.get(:app), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        // The app's full name, on two lines: "Gahshomar", "Persian Calendar".
        Txt.draw(dc, x, y - Txt.height(dc, Txt.S), Txt.S, Words.get(:app), Graphics.TEXT_JUSTIFY_CENTER);
        Txt.draw(dc, x, y, Txt.S, Words.get(:subtitle), Graphics.TEXT_JUSTIFY_CENTER);
    }
}

class SettingsItem extends WatchUi.CustomMenuItem {
    function initialize(id as Symbol) {
        CustomMenuItem.initialize(id, {});
    }

    function draw(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var id = getId() as Symbol;
        var big = Settings.labelSize(dc, Settings.room(w));
        var hb = Txt.height(dc, big);
        var y = (h - hb - Txt.height(dc, Txt.S)) / 2;
        // Some watches keep the left of the screen for their own mark: there a row begins
        // inside the round edge already.
        var inset = w < System.getDeviceSettings().screenWidth ? 6 : 18;
        var x = Store.isFa() ? w * 82 / 100 : w * inset / 100;
        dc.setColor(isFocused() ? Ui.FG : Ui.DIM, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, x, y, big, Words.get(id), Txt.start());
        dc.setColor(Ui.DIM, Graphics.COLOR_TRANSPARENT);
        Txt.draw(dc, x, y + hb, Txt.S, Settings.value(id), Txt.start());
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
