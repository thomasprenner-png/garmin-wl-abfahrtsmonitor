import Toybox.Lang;
import Toybox.Math;
import Toybox.WatchUi;

module StopRepository {

    const LAT_MIN = 48.11d;
    const LAT_MAX = 48.32d;
    const LON_MIN = 16.18d;
    const LON_MAX = 16.57d;
    const GRID_SIZE = 6;

    function getTileResource(r as Number, c as Number) as ResourceId {
        if (r == 0) {
            if (c == 0) { return Rez.JsonData.stops_0_0; }
            if (c == 1) { return Rez.JsonData.stops_0_1; }
            if (c == 2) { return Rez.JsonData.stops_0_2; }
            if (c == 3) { return Rez.JsonData.stops_0_3; }
            if (c == 4) { return Rez.JsonData.stops_0_4; }
            return Rez.JsonData.stops_0_5;
        } else if (r == 1) {
            if (c == 0) { return Rez.JsonData.stops_1_0; }
            if (c == 1) { return Rez.JsonData.stops_1_1; }
            if (c == 2) { return Rez.JsonData.stops_1_2; }
            if (c == 3) { return Rez.JsonData.stops_1_3; }
            if (c == 4) { return Rez.JsonData.stops_1_4; }
            return Rez.JsonData.stops_1_5;
        } else if (r == 2) {
            if (c == 0) { return Rez.JsonData.stops_2_0; }
            if (c == 1) { return Rez.JsonData.stops_2_1; }
            if (c == 2) { return Rez.JsonData.stops_2_2; }
            if (c == 3) { return Rez.JsonData.stops_2_3; }
            if (c == 4) { return Rez.JsonData.stops_2_4; }
            return Rez.JsonData.stops_2_5;
        } else if (r == 3) {
            if (c == 0) { return Rez.JsonData.stops_3_0; }
            if (c == 1) { return Rez.JsonData.stops_3_1; }
            if (c == 2) { return Rez.JsonData.stops_3_2; }
            if (c == 3) { return Rez.JsonData.stops_3_3; }
            if (c == 4) { return Rez.JsonData.stops_3_4; }
            return Rez.JsonData.stops_3_5;
        } else if (r == 4) {
            if (c == 0) { return Rez.JsonData.stops_4_0; }
            if (c == 1) { return Rez.JsonData.stops_4_1; }
            if (c == 2) { return Rez.JsonData.stops_4_2; }
            if (c == 3) { return Rez.JsonData.stops_4_3; }
            if (c == 4) { return Rez.JsonData.stops_4_4; }
            return Rez.JsonData.stops_4_5;
        } else {
            if (c == 0) { return Rez.JsonData.stops_5_0; }
            if (c == 1) { return Rez.JsonData.stops_5_1; }
            if (c == 2) { return Rez.JsonData.stops_5_2; }
            if (c == 3) { return Rez.JsonData.stops_5_3; }
            if (c == 4) { return Rez.JsonData.stops_5_4; }
            return Rez.JsonData.stops_5_5;
        }
    }

    function findNearbyStops(latDeg as Double, lonDeg as Double, maxResults as Number) as Array<Dictionary> {
        var rFloat = ((latDeg - LAT_MIN) / (LAT_MAX - LAT_MIN)) * GRID_SIZE;
        var cFloat = ((lonDeg - LON_MIN) / (LON_MAX - LON_MIN)) * GRID_SIZE;

        var r0 = Math.floor(rFloat).toNumber();
        var c0 = Math.floor(cFloat).toNumber();

        if (r0 < 0) { r0 = 0; } else if (r0 >= GRID_SIZE) { r0 = GRID_SIZE - 1; }
        if (c0 < 0) { c0 = 0; } else if (c0 >= GRID_SIZE) { c0 = GRID_SIZE - 1; }

        var rows = [r0] as Array<Number>;
        var rFrac = rFloat - Math.floor(rFloat);
        if (rFrac < 0.5d && r0 > 0) {
            rows.add(r0 - 1);
        } else if (rFrac >= 0.5d && r0 < GRID_SIZE - 1) {
            rows.add(r0 + 1);
        }

        var cols = [c0] as Array<Number>;
        var cFrac = cFloat - Math.floor(cFloat);
        if (cFrac < 0.5d && c0 > 0) {
            cols.add(c0 - 1);
        } else if (cFrac >= 0.5d && c0 < GRID_SIZE - 1) {
            cols.add(c0 + 1);
        }

        var results = [] as Array<Dictionary>;
        var worstDist = 999999999;

        for (var ri = 0; ri < rows.size(); ri++) {
            for (var ci = 0; ci < cols.size(); ci++) {
                var resId = getTileResource(rows[ri], cols[ci]);
                var tileData = WatchUi.loadResource(resId) as Array;
                var n = tileData.size();

                for (var i = 0; i + 4 < n; i += 5) {
                    var sLat = (tileData[i + 1] as Number).toDouble() / 100000.0d;
                    var sLon = (tileData[i + 2] as Number).toDouble() / 100000.0d;

                    var dLatM = (sLat - latDeg) * 111320.0d;
                    var dLonM = (sLon - lonDeg) * 74200.0d;
                    var distM = Math.sqrt(dLatM * dLatM + dLonM * dLonM).toNumber();

                    if (results.size() < maxResults || distM < worstDist) {
                        var entry = {
                            "diva" => tileData[i] as Number,
                            "name" => tileData[i + 3] as String,
                            "modes" => tileData[i + 4] as String,
                            "distM" => distM
                        };
                        insertSorted(results, entry, maxResults);
                        worstDist = results[results.size() - 1]["distM"] as Number;
                    }
                }
            }
        }

        return results;
    }

    function insertSorted(list as Array<Dictionary>, item as Dictionary, maxResults as Number) as Void {
        var dist = item["distM"] as Number;
        var inserted = false;

        for (var i = 0; i < list.size(); i++) {
            var curDist = list[i]["distM"] as Number;
            if (dist < curDist) {
                list.add(item);
                for (var j = list.size() - 1; j > i; j--) {
                    list[j] = list[j - 1];
                }
                list[i] = item;
                inserted = true;
                break;
            }
        }

        if (!inserted) {
            list.add(item);
        }

        if (list.size() > maxResults) {
            list.remove(list[list.size() - 1]);
        }
    }

    function catToLabel(cat as String) as String {
        if (cat.equals("U")) { return "U-Bahn"; }
        if (cat.equals("T")) { return "Bim"; }
        if (cat.equals("B")) { return "Bus"; }
        if (cat.equals("S")) { return "S-Bahn"; }
        return "Linien";
    }

    // Parses "U:U1,U2,U4:4109,4120|T:1,2:1756,2610" into Array of mode dicts
    function parseModes(modesSpec as String) as Array<Dictionary> {
        var result = [] as Array<Dictionary>;
        if (modesSpec.length() == 0) {
            return result;
        }

        var parts = splitString(modesSpec, "|");
        for (var i = 0; i < parts.size(); i++) {
            var segs = splitString(parts[i], ":");
            if (segs.size() >= 3) {
                var cat = segs[0];
                var linesRaw = segs[1];
                var stopIdsRaw = segs[2];
                var stopIds = splitString(stopIdsRaw, ",");
                if (stopIds.size() > 0) {
                    result.add({
                        "cat" => cat,
                        "label" => catToLabel(cat),
                        "lines" => formatLineList(linesRaw),
                        "stopIds" => stopIds
                    });
                }
            }
        }
        return result;
    }

    function formatModesSummary(modesSpec as String) as String {
        var modes = parseModes(modesSpec);
        if (modes.size() == 0) {
            return "";
        }
        if (modes.size() == 1) {
            var lines = modes[0]["lines"] as String;
            if (lines.length() > 0) {
                return lines;
            }
            return modes[0]["label"] as String;
        }
        var out = "";
        for (var i = 0; i < modes.size(); i++) {
            if (i > 0) {
                out = out + ", ";
            }
            out = out + (modes[i]["label"] as String);
        }
        return out;
    }

    function formatLineList(csv as String) as String {
        var parts = splitString(csv, ",");
        var out = "";
        for (var i = 0; i < parts.size(); i++) {
            if (i > 0) {
                out = out + ", ";
            }
            out = out + parts[i];
        }
        return out;
    }

    function splitString(text as String, delim as String) as Array<String> {
        var res = [] as Array<String>;
        if (text.length() == 0) {
            return res;
        }
        var remaining = text;
        while (true) {
            var idx = remaining.find(delim);
            if (idx == null) {
                if (remaining.length() > 0) {
                    res.add(remaining);
                }
                break;
            }
            if (idx > 0) {
                var part = remaining.substring(0, idx);
                if (part != null) {
                    res.add(part);
                }
            }
            var nextStart = idx + delim.length();
            if (nextStart >= remaining.length()) {
                break;
            }
            var nextRem = remaining.substring(nextStart, remaining.length());
            if (nextRem == null) {
                break;
            }
            remaining = nextRem;
        }
        return res;
    }

    function formatDistance(distM as Number) as String {
        if (distM < 1000) {
            return distM.toString() + " m";
        }
        var km = distM.toFloat() / 1000.0f;
        return km.format("%.1f") + " km";
    }
}
