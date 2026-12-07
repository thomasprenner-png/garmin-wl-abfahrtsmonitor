import Toybox.Application.Storage;
import Toybox.Lang;

module FavoriteStore {

    const KEY_DIVA = "favStopDiva";
    const KEY_NAME = "favStopName";
    const KEY_MODE = "favStopModeLabel";
    const KEY_STOPIDS = "favStopIds";

    function saveFavorite(diva as Number, name as String, modeLabel as String?, stopIds as Array<String>?) as Void {
        Storage.setValue(KEY_DIVA, diva);
        Storage.setValue(KEY_NAME, name);
        if (modeLabel != null) {
            Storage.setValue(KEY_MODE, modeLabel);
        } else {
            Storage.deleteValue(KEY_MODE);
        }
        if (stopIds != null && stopIds.size() > 0) {
            var joined = "";
            for (var i = 0; i < stopIds.size(); i++) {
                if (i > 0) { joined = joined + ","; }
                joined = joined + stopIds[i];
            }
            Storage.setValue(KEY_STOPIDS, joined);
        } else {
            Storage.deleteValue(KEY_STOPIDS);
        }
    }

    function clearFavorite() as Void {
        Storage.deleteValue(KEY_DIVA);
        Storage.deleteValue(KEY_NAME);
        Storage.deleteValue(KEY_MODE);
        Storage.deleteValue(KEY_STOPIDS);
    }

    function getFavorite() as Dictionary? {
        var diva = Storage.getValue(KEY_DIVA);
        var name = Storage.getValue(KEY_NAME);
        if (!(diva instanceof Number) || !(name instanceof String)) {
            return null;
        }
        var modeLabel = Storage.getValue(KEY_MODE);
        var stopIdsRaw = Storage.getValue(KEY_STOPIDS);

        var stopIds = null as Array<String>?;
        if (stopIdsRaw instanceof String) {
            stopIds = StopRepository.splitString(stopIdsRaw as String, ",");
        }

        return {
            "diva" => diva as Number,
            "name" => name as String,
            "modeLabel" => (modeLabel instanceof String) ? (modeLabel as String) : null,
            "stopIds" => stopIds
        };
    }

    function isFavorite(diva as Number, modeLabel as String?) as Boolean {
        var fav = getFavorite();
        if (fav == null) {
            return false;
        }
        if ((fav["diva"] as Number) != diva) {
            return false;
        }
        var favMode = fav["modeLabel"];
        if (favMode == null && modeLabel == null) {
            return true;
        }
        if (favMode instanceof String && modeLabel != null) {
            return (favMode as String).equals(modeLabel);
        }
        return false;
    }
}
