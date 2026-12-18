import Toybox.Communications;
import Toybox.Lang;
import Toybox.StringUtil;

class WienerLinienApi {

    private var _callback as Method?;
    private var _requestId as Number;

    // Queue of stopId batches (each batch is Array<String> of 1..2 stopIds)
    private var _batches as Array<Array<String>>;
    private var _batchIndex as Number;
    private var _currentBatch as Array<String>?;

    // Accumulated results across batches
    private var _grouped as Dictionary<String, Dictionary>;
    private var _trafficSeen as Dictionary<String, Boolean>;
    private var _trafficList as Array<Dictionary>;
    private var _stopTitle as String?;
    private var _anySuccess as Boolean;
    private var _lastError as String?;

    private const MAX_STOPIDS_PER_BATCH = 2;

    function initialize() {
        _callback = null;
        _requestId = 0;
        _batches = [] as Array<Array<String>>;
        _batchIndex = 0;
        _currentBatch = null;
        _grouped = {} as Dictionary<String, Dictionary>;
        _trafficSeen = {} as Dictionary<String, Boolean>;
        _trafficList = [] as Array<Dictionary>;
        _stopTitle = null;
        _anySuccess = false;
        _lastError = null;
    }

    function fetchDepartures(diva as Number, stopIds as Array<String>?, callback as Method) as Void {
        _requestId++;
        _callback = callback;
        _grouped = {} as Dictionary<String, Dictionary>;
        _trafficSeen = {} as Dictionary<String, Boolean>;
        _trafficList = [] as Array<Dictionary>;
        _stopTitle = null;
        _anySuccess = false;
        _lastError = null;
        _batches = [] as Array<Array<String>>;
        _batchIndex = 0;
        _currentBatch = null;

        if (stopIds != null && stopIds.size() > 0) {
            // Chunk stopIds into small batches (max 2 per request) so we never hit -402
            var i = 0;
            while (i < stopIds.size()) {
                var batch = [] as Array<String>;
                for (var j = 0; j < MAX_STOPIDS_PER_BATCH && (i + j) < stopIds.size(); j++) {
                    batch.add(stopIds[i + j]);
                }
                _batches.add(batch);
                i += MAX_STOPIDS_PER_BATCH;
            }
            sendNextBatch();
        } else {
            // Fallback: query by DIVA directly
            var url = "https://www.wienerlinien.at/ogd_realtime/monitor?diva=" + diva.toString();
            sendRequest(url);
        }
    }

    private function sendNextBatch() as Void {
        if (_batchIndex >= _batches.size()) {
            finishAll();
            return;
        }
        var batch = _batches[_batchIndex];
        _currentBatch = batch;
        _batchIndex++;

        var url = "https://www.wienerlinien.at/ogd_realtime/monitor?";
        for (var i = 0; i < batch.size(); i++) {
            if (i > 0) {
                url = url + "&";
            }
            url = url + "stopId=" + batch[i];
        }
        sendRequest(url);
    }

    private function sendRequest(url as String) as Void {
        var options = {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => {
                "Accept" => "application/json"
            },
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        };
        Communications.makeWebRequest(url, null, options, method(:onReceive));
    }

    function onReceive(responseCode as Number, data as Dictionary or String or Null) as Void {
        // If a 2-stopId batch was still too large (-402), split it into single stopIds and retry
        if ((responseCode == Communications.NETWORK_RESPONSE_TOO_LARGE || responseCode == -402) && _currentBatch != null && (_currentBatch as Array<String>).size() > 1) {
            var cur = _currentBatch as Array<String>;
            for (var i = 0; i < cur.size(); i++) {
                _batches.add([cur[i]]);
            }
            _currentBatch = null;
            sendNextBatch();
            return;
        }

        if (responseCode != 200) {
            _lastError = formatHttpError(responseCode);
            if (_batchIndex < _batches.size()) {
                sendNextBatch();
            } else {
                finishAll();
            }
            return;
        }

        if (data != null && data instanceof Dictionary) {
            parseResponse(data as Dictionary);
        } else {
            _lastError = "Ungültige Antwort";
        }

        if (_batchIndex < _batches.size()) {
            sendNextBatch();
        } else {
            finishAll();
        }
    }

    private function parseResponse(root as Dictionary) as Void {
        if (root.hasKey("message") && root["message"] instanceof Dictionary) {
            var msg = root["message"] as Dictionary;
            var msgCode = msg["messageCode"];
            if (msgCode != null && msgCode instanceof Number && (msgCode as Number) != 1) {
                var val = msg["value"];
                _lastError = (val instanceof String) ? (val as String) : ("API Fehler " + (msgCode as Number).toString());
                return;
            }
        }

        var dataNode = root["data"];
        if (dataNode == null || !(dataNode instanceof Dictionary)) {
            _lastError = "Keine Daten";
            return;
        }

        _anySuccess = true;
        var dataDict = dataNode as Dictionary;
        var monitors = dataDict["monitors"];

        if (monitors != null && monitors instanceof Array) {
            var monArr = monitors as Array;
            for (var m = 0; m < monArr.size(); m++) {
                var mon = monArr[m];
                if (mon == null || !(mon instanceof Dictionary)) {
                    continue;
                }
                var monDict = mon as Dictionary;

                if (_stopTitle == null && monDict.hasKey("locationStop") && monDict["locationStop"] instanceof Dictionary) {
                    var locStop = monDict["locationStop"] as Dictionary;
                    if (locStop.hasKey("properties") && locStop["properties"] instanceof Dictionary) {
                        var props = locStop["properties"] as Dictionary;
                        if (props["title"] instanceof String) {
                            _stopTitle = props["title"] as String;
                        }
                    }
                }

                var lines = monDict["lines"];
                if (lines == null || !(lines instanceof Array)) {
                    continue;
                }

                var linesArr = lines as Array;
                for (var l = 0; l < linesArr.size(); l++) {
                    var lineObj = linesArr[l];
                    if (lineObj == null || !(lineObj instanceof Dictionary)) {
                        continue;
                    }
                    parseLine(lineObj as Dictionary);
                }
            }
        }

        // Parse & deduplicate active trafficInfos across batches
        var tInfos = dataDict["trafficInfos"];
        if (tInfos != null && tInfos instanceof Array) {
            var tArr = tInfos as Array;
            for (var t = 0; t < tArr.size(); t++) {
                var ti = tArr[t];
                if (ti instanceof Dictionary) {
                    var tiDict = ti as Dictionary;
                    var status = tiDict["status"];
                    if (status == null || (status instanceof String && (status as String).equals("active"))) {
                        var title = (tiDict["title"] instanceof String) ? cleanText(tiDict["title"] as String) : "";
                        var desc = (tiDict["description"] instanceof String) ? cleanText(tiDict["description"] as String) : "";
                        var key = (tiDict["name"] instanceof String) ? (tiDict["name"] as String) : title;
                        if (key.length() == 0) {
                            key = desc;
                        }
                        if (key.length() > 0 && !_trafficSeen.hasKey(key) && _trafficList.size() < 8) {
                            _trafficSeen[key] = true;
                            var relLinesStr = "";
                            var relLines = tiDict["relatedLines"];
                            if (relLines instanceof Array) {
                                var rlArr = relLines as Array;
                                for (var r = 0; r < rlArr.size() && r < 5; r++) {
                                    if (rlArr[r] instanceof String) {
                                        if (relLinesStr.length() > 0) { relLinesStr = relLinesStr + ", "; }
                                        relLinesStr = relLinesStr + (rlArr[r] as String);
                                    }
                                }
                            }
                            if (title.length() == 0) {
                                title = (relLinesStr.length() > 0) ? ("Störung " + relLinesStr) : "Störung";
                            }
                            if (desc.length() == 0) {
                                desc = title;
                            }
                            _trafficList.add({
                                "title" => title,
                                "description" => desc,
                                "lines" => relLinesStr
                            });
                        }
                    }
                }
            }
        }
    }

    private function finishAll() as Void {
        var cb = _callback;
        if (cb == null) {
            return;
        }

        if (!_anySuccess) {
            cb.invoke(false, (_lastError != null) ? (_lastError as String) : "Fehler beim Laden");
            return;
        }

        var rows = [] as Array<Dictionary>;
        var keys = _grouped.keys();
        for (var k = 0; k < keys.size(); k++) {
            var row = _grouped[keys[k]] as Dictionary;
            var cds = row["countdowns"] as Array<Number>;
            if (cds.size() > 0) {
                sortNumbers(cds);
                if (cds.size() > 3) {
                    row["countdowns"] = [cds[0], cds[1], cds[2]];
                }
                rows.add(row);
            }
        }

        sortDepartureRows(rows);

        cb.invoke(true, {
            "departures" => rows,
            "trafficCount" => _trafficList.size(),
            "trafficInfos" => _trafficList,
            "stopTitle" => _stopTitle
        });
    }

    private function parseLine(lineDict as Dictionary) as Void {
        var lineName = (lineDict["name"] instanceof String) ? (lineDict["name"] as String) : "?";
        var baseTowards = (lineDict["towards"] instanceof String) ? cleanText(lineDict["towards"] as String) : "";
        var lineType = (lineDict["type"] instanceof String) ? (lineDict["type"] as String) : "";
        var lineBarrierFree = (lineDict["barrierFree"] instanceof Boolean) ? (lineDict["barrierFree"] as Boolean) : false;
        var lineRealtime = (lineDict["realtimeSupported"] instanceof Boolean) ? (lineDict["realtimeSupported"] as Boolean) : false;
        var lineTrafficJam = (lineDict["trafficjam"] instanceof Boolean) ? (lineDict["trafficjam"] as Boolean) : false;

        var depsWrapper = lineDict["departures"];
        if (depsWrapper == null || !(depsWrapper instanceof Dictionary)) {
            return;
        }
        var depList = (depsWrapper as Dictionary)["departure"];
        if (depList == null || !(depList instanceof Array)) {
            return;
        }

        var depArr = depList as Array;
        for (var d = 0; d < depArr.size(); d++) {
            var depObj = depArr[d];
            if (depObj == null || !(depObj instanceof Dictionary)) {
                continue;
            }
            var depDict = depObj as Dictionary;
            var dtObj = depDict["departureTime"];
            if (dtObj == null || !(dtObj instanceof Dictionary)) {
                continue;
            }
            var dtDict = dtObj as Dictionary;
            var cdObj = dtDict["countdown"];
            if (cdObj == null || !(cdObj instanceof Number)) {
                continue;
            }
            var countdown = cdObj as Number;

            var towards = baseTowards;
            var barrierFree = lineBarrierFree;
            var cooling = false;
            var trafficjam = lineTrafficJam;
            var vType = lineType;
            var hasReal = (dtDict["timeReal"] != null) || lineRealtime;

            if (depDict.hasKey("vehicle") && depDict["vehicle"] instanceof Dictionary) {
                var veh = depDict["vehicle"] as Dictionary;
                if (veh["towards"] instanceof String) {
                    var vt = cleanText(veh["towards"] as String);
                    if (vt.length() > 0) {
                        towards = vt;
                    }
                }
                if (veh["barrierFree"] instanceof Boolean) {
                    barrierFree = veh["barrierFree"] as Boolean;
                }
                if (veh["cooling"] instanceof Boolean) {
                    cooling = veh["cooling"] as Boolean;
                }
                if (veh["trafficjam"] instanceof Boolean) {
                    trafficjam = veh["trafficjam"] as Boolean;
                }
                if (veh["type"] instanceof String) {
                    vType = veh["type"] as String;
                }
            }

            var key = lineName + "|" + towards;
            if (!_grouped.hasKey(key)) {
                _grouped[key] = {
                    "line" => lineName,
                    "towards" => towards,
                    "type" => vType,
                    "countdowns" => [countdown] as Array<Number>,
                    "firstCd" => countdown,
                    "barrierFree" => barrierFree,
                    "cooling" => cooling,
                    "realtime" => hasReal,
                    "trafficjam" => trafficjam
                };
            } else {
                var existing = _grouped[key] as Dictionary;
                var cds = existing["countdowns"] as Array<Number>;
                if (cds.size() < 6) {
                    cds.add(countdown);
                }
                if (countdown < (existing["firstCd"] as Number)) {
                    existing["firstCd"] = countdown;
                    existing["barrierFree"] = barrierFree;
                    existing["cooling"] = cooling;
                }
                if (trafficjam) {
                    existing["trafficjam"] = true;
                }
            }
        }
    }

    private function sortNumbers(arr as Array<Number>) as Void {
        for (var i = 1; i < arr.size(); i++) {
            var key = arr[i];
            var j = i - 1;
            while (j >= 0 && arr[j] > key) {
                arr[j + 1] = arr[j];
                j--;
            }
            arr[j + 1] = key;
        }
    }

    private function sortDepartureRows(rows as Array<Dictionary>) as Void {
        for (var i = 1; i < rows.size(); i++) {
            var cur = rows[i];
            var j = i - 1;
            while (j >= 0 && compareDepartureRows(rows[j], cur) > 0) {
                rows[j + 1] = rows[j];
                j--;
            }
            rows[j + 1] = cur;
        }
    }

    // Night buses always at the bottom; otherwise alphabetical by line name, then destination
    private function compareDepartureRows(a as Dictionary, b as Dictionary) as Number {
        var aNight = isNightBus(a) ? 1 : 0;
        var bNight = isNightBus(b) ? 1 : 0;
        if (aNight != bNight) {
            return aNight - bNight;
        }
        var lineCmp = compareStrings(a["line"] as String, b["line"] as String);
        if (lineCmp != 0) {
            return lineCmp;
        }
        return compareStrings(a["towards"] as String, b["towards"] as String);
    }

    private function isNightBus(row as Dictionary) as Boolean {
        var vType = row["type"] as String;
        if (vType.find("Night") != null) {
            return true;
        }
        var line = (row["line"] as String).toUpper();
        if (line.length() >= 2) {
            var chars = line.toCharArray();
            if (chars[0] == 'N' && chars[1] >= '0' && chars[1] <= '9') {
                return true;
            }
        }
        return false;
    }

    private function compareStrings(a as String, b as String) as Number {
        var ca = a.toUpper().toCharArray();
        var cb = b.toUpper().toCharArray();
        var minLen = (ca.size() < cb.size()) ? ca.size() : cb.size();
        for (var i = 0; i < minLen; i++) {
            var diff = ca[i].toNumber() - cb[i].toNumber();
            if (diff != 0) {
                return diff;
            }
        }
        return ca.size() - cb.size();
    }

    private function cleanText(text as String) as String {
        var chars = text.toCharArray();
        var out = [] as Array<Char>;
        var lastWasSpace = true;

        for (var i = 0; i < chars.size(); i++) {
            var ch = chars[i];
            if (ch == '\n' || ch == '\r' || ch == '\t') {
                ch = ' ';
            }
            if (ch == ' ') {
                if (!lastWasSpace) {
                    out.add(' ');
                    lastWasSpace = true;
                }
            } else {
                out.add(ch);
                lastWasSpace = false;
            }
        }

        if (out.size() > 0 && out[out.size() - 1] == ' ') {
            out = out.slice(0, out.size() - 1);
        }

        return StringUtil.charArrayToString(out);
    }

    private function formatHttpError(code as Number) as String {
        if (code == Communications.BLE_CONNECTION_UNAVAILABLE || code == -104) {
            return "Kein Handy verbunden";
        } else if (code == Communications.NETWORK_REQUEST_TIMED_OUT || code == -300) {
            return "Zeitüberschreitung";
        } else if (code == Communications.BLE_HOST_TIMEOUT || code == -2) {
            return "Handy antwortet nicht";
        } else if (code == Communications.NETWORK_RESPONSE_TOO_LARGE || code == -402) {
            return "Antwort zu groß";
        }
        return "Netzwerkfehler (" + code.toString() + ")";
    }
}
