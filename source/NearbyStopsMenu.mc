import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

module FavoritesMenuUi {

    function openFavorites(favs as Array<Dictionary>) as Void {
        if (favs.size() == 0) {
            return;
        }
        if (favs.size() == 1) {
            openSingleFavorite(favs[0]);
            return;
        }
        var menu = new WatchUi.Menu2({ :title => "Favoriten" });
        for (var i = 0; i < favs.size(); i++) {
            var f = favs[i];
            var fName = f["name"] as String;
            var fMode = f["modeLabel"];
            var fSub = (fMode instanceof String) ? (fMode as String) : "Alle Linien";
            menu.addItem(new WatchUi.MenuItem(fName, fSub, i, null));
        }
        WatchUi.pushView(menu, new FavoritesMenuDelegate(favs), WatchUi.SLIDE_LEFT);
    }

    function openSingleFavorite(fav as Dictionary) as Void {
        var fDiva = fav["diva"] as Number;
        var fName = fav["name"] as String;
        var fMode = fav["modeLabel"] as String?;
        var fStopIds = fav["stopIds"] as Array<String>?;
        var depView = new DeparturesView(fDiva, fName, fMode, fStopIds);
        WatchUi.pushView(depView, new DeparturesDelegate(depView), WatchUi.SLIDE_LEFT);
    }
}

class FavoritesMenuDelegate extends WatchUi.Menu2InputDelegate {

    private var _favs as Array<Dictionary>;

    function initialize(favs as Array<Dictionary>) {
        Menu2InputDelegate.initialize();
        _favs = favs;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id != null && id instanceof Number) {
            var idx = id as Number;
            if (idx >= 0 && idx < _favs.size()) {
                FavoritesMenuUi.openSingleFavorite(_favs[idx]);
            }
        }
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}

class ModeChooserDelegate extends WatchUi.Menu2InputDelegate {

    private var _diva as Number;
    private var _stopName as String;
    private var _modes as Array<Dictionary>;

    function initialize(diva as Number, stopName as String, modes as Array<Dictionary>) {
        Menu2InputDelegate.initialize();
        _diva = diva;
        _stopName = stopName;
        _modes = modes;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == null || !(id instanceof Number)) {
            return;
        }
        var idx = id as Number;
        if (idx >= 0 && idx < _modes.size()) {
            var mode = _modes[idx];
            var label = mode["label"] as String;
            var stopIds = mode["stopIds"] as Array<String>;

            var depView = new DeparturesView(_diva, _stopName, label, stopIds);
            var depDelegate = new DeparturesDelegate(depView);
            WatchUi.pushView(depView, depDelegate, WatchUi.SLIDE_LEFT);
        }
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}

class NearbyStopsDelegate extends WatchUi.Menu2InputDelegate {

    private var _mainView as MainView;
    private var _stops as Array<Dictionary>;

    function initialize(mainView as MainView, stops as Array<Dictionary>) {
        Menu2InputDelegate.initialize();
        _mainView = mainView;
        _stops = stops;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == null || !(id instanceof Number)) {
            return;
        }

        var idx = id as Number;
        if (idx == -1) {
            _mainView.requestFreshGps();
            WatchUi.popView(WatchUi.SLIDE_RIGHT);
            return;
        }

        if (idx == -2) {
            var favs = FavoriteStore.getFavorites();
            if (favs.size() > 0) {
                FavoritesMenuUi.openFavorites(favs);
            }
            return;
        }

        if (idx >= 0 && idx < _stops.size()) {
            var stop = _stops[idx];
            var diva = stop["diva"] as Number;
            var name = stop["name"] as String;
            var modesSpec = stop["modes"] as String;

            Storage.setValue("lastStopName", name);
            Storage.setValue("lastStopDiva", diva);

            var modes = StopRepository.parseModes(modesSpec);
            if (modes.size() > 1) {
                // Multi-modal station: let user pick U-Bahn / Bim / Bus
                var modeMenu = new WatchUi.Menu2({ :title => name });
                for (var i = 0; i < modes.size(); i++) {
                    var m = modes[i];
                    var mLabel = m["label"] as String;
                    var mLines = m["lines"] as String;
                    modeMenu.addItem(new WatchUi.MenuItem(mLabel, mLines, i, null));
                }
                WatchUi.pushView(modeMenu, new ModeChooserDelegate(diva, name, modes), WatchUi.SLIDE_LEFT);
            } else if (modes.size() == 1) {
                var m0 = modes[0];
                var depView = new DeparturesView(diva, name, m0["label"] as String, m0["stopIds"] as Array<String>);
                WatchUi.pushView(depView, new DeparturesDelegate(depView), WatchUi.SLIDE_LEFT);
            } else {
                var depViewFallback = new DeparturesView(diva, name, null, null);
                WatchUi.pushView(depViewFallback, new DeparturesDelegate(depViewFallback), WatchUi.SLIDE_LEFT);
            }
        }
    }

    function onBack() as Void {
        System.exit();
    }
}

module NearbyStopsMenuBuilder {

    function buildMenu(stops as Array<Dictionary>) as WatchUi.Menu2 {
        var menu = new WatchUi.Menu2({ :title => "Haltestellen" });

        for (var i = 0; i < stops.size(); i++) {
            var s = stops[i];
            var name = s["name"] as String;
            var distM = s["distM"] as Number;
            var modesSpec = s["modes"] as String;

            var sub = StopRepository.formatDistance(distM);
            var summary = StopRepository.formatModesSummary(modesSpec);
            if (summary.length() > 0) {
                sub = sub + " · " + summary;
            }
            menu.addItem(new WatchUi.MenuItem(name, sub, i, null));
        }

        var favs = FavoriteStore.getFavorites();
        if (favs.size() == 1) {
            var fName = favs[0]["name"] as String;
            var fMode = favs[0]["modeLabel"];
            var fSub = (fMode instanceof String) ? (fName + " · " + (fMode as String)) : fName;
            menu.addItem(new WatchUi.MenuItem("Favorit", fSub, -2, null));
        } else if (favs.size() > 1) {
            var firstName = favs[0]["name"] as String;
            menu.addItem(new WatchUi.MenuItem("Favoriten (" + favs.size().toString() + ")", firstName + ", ...", -2, null));
        }

        menu.addItem(new WatchUi.MenuItem("GPS aktualisieren", "Standort neu suchen", -1, null));
        return menu;
    }
}
