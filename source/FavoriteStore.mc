import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.StringUtil;

module FavoriteStore {

    // Legacy single-favorite keys (auto-migrated to v2)
    const KEY_OLD_DIVA = "favStopDiva";
    const KEY_OLD_NAME = "favStopName";
    const KEY_OLD_MODE = "favStopModeLabel";
    const KEY_OLD_STOPIDS = "favStopIds";

    // v2: Stored as newline-free packed string "diva~name~mode~stopIds;;diva2~..."
    // Avoids nested Array<String> type-checker issues with Storage.setValue
    const KEY_FAVS_V2 = "favorites_v2";
    const KEY_FAVS_AT_TOP = "favsAtTop";
    const MAX_FAVORITES = 5;

    function getFavoritesAtTop() as Boolean {
        var val = Storage.getValue(KEY_FAVS_AT_TOP);
        return (val instanceof Boolean) ? (val as Boolean) : false;
    }

    function setFavoritesAtTop(atTop as Boolean) as Void {
        Storage.setValue(KEY_FAVS_AT_TOP, atTop);
    }

    function getFavorites() as Array<Dictionary> {
        migrateLegacyIfNeeded();

        var raw = Storage.getValue(KEY_FAVS_V2);
        var list = [] as Array<Dictionary>;
        if (!(raw instanceof String) || (raw as String).length() == 0) {
            return list;
        }

        var entries = StopRepository.splitString(raw as String, ";;");
        for (var i = 0; i < entries.size(); i++) {
            var parts = splitKeepEmpty(entries[i], "~");
            if (parts.size() >= 2) {
                var diva = parts[0].toNumber();
                var name = parts[1];
                if (diva != null && name.length() > 0) {
                    var modeLabel = (parts.size() >= 3 && parts[2].length() > 0) ? parts[2] : null;
                    var stopIds = null as Array<String>?;
                    if (parts.size() >= 4 && parts[3].length() > 0) {
                        stopIds = StopRepository.splitString(parts[3], ",");
                    }
                    list.add({
                        "diva" => diva,
                        "name" => name,
                        "modeLabel" => modeLabel,
                        "stopIds" => stopIds
                    });
                }
            }
        }
        return list;
    }

    function addFavorite(diva as Number, name as String, modeLabel as String?, stopIds as Array<String>?) as Void {
        var list = getFavorites();
        var updated = [] as Array<Dictionary>;

        // Put new/updated favorite at index 0
        updated.add({
            "diva" => diva,
            "name" => sanitizeField(name),
            "modeLabel" => (modeLabel != null) ? sanitizeField(modeLabel) : null,
            "stopIds" => stopIds
        });

        for (var i = 0; i < list.size() && updated.size() < MAX_FAVORITES; i++) {
            var item = list[i];
            if (!matchesFavorite(item, diva, modeLabel)) {
                updated.add(item);
            }
        }

        saveList(updated);
    }

    function removeFavorite(diva as Number, modeLabel as String?) as Void {
        var list = getFavorites();
        var updated = [] as Array<Dictionary>;
        for (var i = 0; i < list.size(); i++) {
            if (!matchesFavorite(list[i], diva, modeLabel)) {
                updated.add(list[i]);
            }
        }
        saveList(updated);
    }

    function isFavorite(diva as Number, modeLabel as String?) as Boolean {
        var list = getFavorites();
        for (var i = 0; i < list.size(); i++) {
            if (matchesFavorite(list[i], diva, modeLabel)) {
                return true;
            }
        }
        return false;
    }

    function matchesFavorite(item as Dictionary, diva as Number, modeLabel as String?) as Boolean {
        if ((item["diva"] as Number) != diva) {
            return false;
        }
        var favMode = item["modeLabel"];
        if (favMode == null && modeLabel == null) {
            return true;
        }
        if (favMode instanceof String && modeLabel != null) {
            return (favMode as String).equals(modeLabel);
        }
        return false;
    }

    function saveList(list as Array<Dictionary>) as Void {
        if (list.size() == 0) {
            Storage.deleteValue(KEY_FAVS_V2);
            return;
        }

        var packed = "";
        for (var i = 0; i < list.size(); i++) {
            if (i > 0) {
                packed = packed + ";;";
            }
            var item = list[i];
            var divaStr = (item["diva"] as Number).toString();
            var nameStr = sanitizeField(item["name"] as String);
            var modeStr = (item["modeLabel"] instanceof String) ? sanitizeField(item["modeLabel"] as String) : "";
            var stopIdsStr = "";
            if (item["stopIds"] instanceof Array) {
                var sArr = item["stopIds"] as Array<String>;
                for (var j = 0; j < sArr.size(); j++) {
                    if (j > 0) { stopIdsStr = stopIdsStr + ","; }
                    stopIdsStr = stopIdsStr + sArr[j];
                }
            }
            packed = packed + divaStr + "~" + nameStr + "~" + modeStr + "~" + stopIdsStr;
        }
        Storage.setValue(KEY_FAVS_V2, packed);
    }

    function migrateLegacyIfNeeded() as Void {
        if (Storage.getValue(KEY_FAVS_V2) != null) {
            return;
        }
        var oldDiva = Storage.getValue(KEY_OLD_DIVA);
        var oldName = Storage.getValue(KEY_OLD_NAME);
        if (oldDiva instanceof Number && oldName instanceof String) {
            var oldMode = Storage.getValue(KEY_OLD_MODE);
            var oldStopIdsRaw = Storage.getValue(KEY_OLD_STOPIDS);
            var stopIds = null as Array<String>?;
            if (oldStopIdsRaw instanceof String) {
                stopIds = StopRepository.splitString(oldStopIdsRaw as String, ",");
            }
            saveList([{
                "diva" => oldDiva as Number,
                "name" => oldName as String,
                "modeLabel" => (oldMode instanceof String) ? (oldMode as String) : null,
                "stopIds" => stopIds
            }]);
            Storage.deleteValue(KEY_OLD_DIVA);
            Storage.deleteValue(KEY_OLD_NAME);
            Storage.deleteValue(KEY_OLD_MODE);
            Storage.deleteValue(KEY_OLD_STOPIDS);
        }
    }

    function sanitizeField(text as String) as String {
        // Ensure our delimiter chars (~ and ;) never corrupt storage
        var chars = text.toCharArray();
        for (var i = 0; i < chars.size(); i++) {
            if (chars[i] == '~' || chars[i] == ';') {
                chars[i] = ' ';
            }
        }
        return StringUtil.charArrayToString(chars);
    }

    function splitKeepEmpty(text as String, delim as String) as Array<String> {
        var res = [] as Array<String>;
        var remaining = text;
        while (true) {
            var idx = remaining.find(delim);
            if (idx == null) {
                res.add(remaining);
                break;
            }
            var part = (idx > 0) ? remaining.substring(0, idx) : "";
            res.add((part != null) ? part : "");
            var nextStart = idx + delim.length();
            if (nextStart > remaining.length()) {
                break;
            }
            var nextRem = (nextStart < remaining.length()) ? remaining.substring(nextStart, remaining.length()) : "";
            remaining = (nextRem != null) ? nextRem : "";
        }
        return res;
    }
}
