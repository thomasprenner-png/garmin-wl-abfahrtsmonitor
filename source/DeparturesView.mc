import Toybox.Application.Storage;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

class DeparturesView extends WatchUi.View {

    private var _diva as Number;
    private var _stopName as String;
    private var _modeLabel as String?;
    private var _stopIds as Array<String>?;
    private var _api as WienerLinienApi;

    private var _departures as Array<Dictionary>;
    private var _trafficInfos as Array<Dictionary>;
    private var _trafficCount as Number;
    private var _isLoading as Boolean;
    private var _errorMessage as String?;
    private var _statusNotice as String?;
    private var _scrollIndex as Number;

    private var _refreshTimer as Timer.Timer?;
    private var _marqueeTimer as Timer.Timer?;
    private var _marqueeTick as Number;
    private var _needsMarquee as Boolean;
    private const ROWS_PER_PAGE = 3;
    private const REFRESH_INTERVAL_MS = 30000;
    private const MARQUEE_INTERVAL_MS = 100;

    function initialize(diva as Number, stopName as String, modeLabel as String?, stopIds as Array<String>?) {
        View.initialize();
        _diva = diva;
        _stopName = stopName;
        _modeLabel = modeLabel;
        _stopIds = stopIds;
        _api = new WienerLinienApi();
        _departures = [] as Array<Dictionary>;
        _trafficInfos = [] as Array<Dictionary>;
        _trafficCount = 0;
        _isLoading = true;
        _errorMessage = null;
        _statusNotice = null;
        _scrollIndex = 0;
        _refreshTimer = null;
        _marqueeTimer = null;
        _marqueeTick = 0;
        _needsMarquee = false;
    }

    function onShow() as Void {
        refresh();
        startAutoRefresh();
        startMarqueeTimer();
    }

    function onHide() as Void {
        stopAutoRefresh();
        stopMarqueeTimer();
    }

    function refresh() as Void {
        _isLoading = true;
        _errorMessage = null;
        _statusNotice = null;
        WatchUi.requestUpdate();
        _api.fetchDepartures(_diva, _stopIds, method(:onApiResult));
    }

    function isCurrentFavorite() as Boolean {
        return FavoriteStore.isFavorite(_diva, _modeLabel);
    }

    function getTrafficInfos() as Array<Dictionary> {
        return _trafficInfos;
    }

    function toggleFavorite() as Void {
        if (isCurrentFavorite()) {
            FavoriteStore.removeFavorite(_diva, _modeLabel);
            _statusNotice = "Aus Favoriten entfernt";
        } else {
            FavoriteStore.addFavorite(_diva, _stopName, _modeLabel, _stopIds);
            _statusNotice = "Als Favorit gespeichert";
        }
        WatchUi.requestUpdate();
    }

    function onApiResult(success as Boolean, result as Dictionary or String) as Void {
        _isLoading = false;
        if (success && result instanceof Dictionary) {
            var resDict = result as Dictionary;
            var deps = resDict["departures"];
            if (deps instanceof Array) {
                _departures = deps as Array<Dictionary>;
            } else {
                _departures = [] as Array<Dictionary>;
            }
            var ti = resDict["trafficInfos"];
            if (ti instanceof Array) {
                _trafficInfos = ti as Array<Dictionary>;
            } else {
                _trafficInfos = [] as Array<Dictionary>;
            }
            var tc = resDict["trafficCount"];
            _trafficCount = (tc instanceof Number) ? (tc as Number) : _trafficInfos.size();

            var stopTitle = resDict["stopTitle"];
            if (stopTitle instanceof String && (stopTitle as String).length() > 0) {
                _stopName = stopTitle as String;
            }

            if (_scrollIndex > 0 && _scrollIndex + ROWS_PER_PAGE > _departures.size()) {
                _scrollIndex = _departures.size() - ROWS_PER_PAGE;
                if (_scrollIndex < 0) { _scrollIndex = 0; }
            }

            _errorMessage = null;
            saveGlanceSnapshot();
        } else {
            // Keep existing _departures on temporary error; only full-screen error if empty
            _errorMessage = (result instanceof String) ? (result as String) : "Fehler beim Laden";
        }
        WatchUi.requestUpdate();
    }

    private function saveGlanceSnapshot() as Void {
        if (_departures.size() == 0) {
            return;
        }
        var bestRow = null as Dictionary?;
        var bestCd = 9999;
        for (var i = 0; i < _departures.size(); i++) {
            var row = _departures[i];
            var cds = row["countdowns"] as Array<Number>;
            if (cds.size() > 0 && cds[0] < bestCd) {
                bestCd = cds[0];
                bestRow = row;
            }
        }
        if (bestRow == null) {
            return;
        }
        var nowSec = Time.now().value();
        var bCds = (bestRow as Dictionary)["countdowns"] as Array<Number>;
        Storage.setValue("glanceStop", _stopName);
        Storage.setValue("glanceLine", (bestRow as Dictionary)["line"] as String);
        Storage.setValue("glanceEpoch1", nowSec + (bCds[0] * 60));
        if (bCds.size() > 1) {
            Storage.setValue("glanceEpoch2", nowSec + (bCds[1] * 60));
        } else {
            Storage.deleteValue("glanceEpoch2");
        }
        Storage.setValue("glanceSavedAt", nowSec);
    }

    function scrollDown() as Void {
        if (_departures.size() > ROWS_PER_PAGE) {
            var maxIdx = _departures.size() - ROWS_PER_PAGE;
            if (_scrollIndex < maxIdx) {
                _scrollIndex += 1;
                _marqueeTick = 0;
                WatchUi.requestUpdate();
            }
        }
    }

    function scrollUp() as Void {
        if (_scrollIndex > 0) {
            _scrollIndex -= 1;
            _marqueeTick = 0;
            WatchUi.requestUpdate();
        }
    }

    private function startAutoRefresh() as Void {
        stopAutoRefresh();
        _refreshTimer = new Timer.Timer();
        _refreshTimer.start(method(:onAutoRefreshTimer), REFRESH_INTERVAL_MS, true);
    }

    private function stopAutoRefresh() as Void {
        if (_refreshTimer != null) {
            _refreshTimer.stop();
            _refreshTimer = null;
        }
    }

    private function startMarqueeTimer() as Void {
        stopMarqueeTimer();
        _marqueeTick = 0;
        _marqueeTimer = new Timer.Timer();
        _marqueeTimer.start(method(:onMarqueeTick), MARQUEE_INTERVAL_MS, true);
    }

    private function stopMarqueeTimer() as Void {
        if (_marqueeTimer != null) {
            _marqueeTimer.stop();
            _marqueeTimer = null;
        }
    }

    function onMarqueeTick() as Void {
        if (_needsMarquee) {
            _marqueeTick++;
            WatchUi.requestUpdate();
        }
    }

    function onAutoRefreshTimer() as Void {
        if (!_isLoading) {
            refresh();
        }
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var cy = h / 2;

        // Pure AMOLED black background
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        _needsMarquee = false;

        // Top Wiener Linien red accent arc hugging the circular bezel
        dc.setPenWidth(5);
        dc.setColor(0xE2001A, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, cy, (w / 2) - 5, Graphics.ARC_COUNTER_CLOCKWISE, 70, 110);
        dc.setPenWidth(1);

        // Header: Station name always in crisp FONT_TINY with smooth marquee if wider than top chord
        var titleY = (h * 0.085).toNumber();
        var titleFont = Graphics.FONT_TINY;
        var titleFontH = dc.getFontHeight(titleFont);
        var titleMaxW = circleSafeWidth(w, titleY + (titleFontH / 2), 14);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        drawMarqueeText(dc, _stopName, titleFont, cx - (titleMaxW / 2), titleY, titleMaxW, titleFontH, true);

        // Subheader: Mode + live dot + time / warning (tightly tucked below title)
        var subY = titleY + (titleFontH * 0.82).toNumber();
        var subFontH = dc.getFontHeight(Graphics.FONT_XTINY);
        drawSubHeader(dc, w, cx, subY);

        // Loading state (no cached departures yet)
        if (_isLoading && _departures.size() == 0) {
            drawCenterMessage(dc, w, cx, cy, "Lade Abfahrten...", "Wiener Linien Echtzeit", 0x00E676);
            return;
        }

        // Error state
        if (_errorMessage != null && _departures.size() == 0) {
            drawCenterMessage(dc, w, cx, cy, _errorMessage as String, "Tippen zum Wiederholen", 0xFF5252);
            return;
        }

        // Empty state
        if (_departures.size() == 0) {
            drawCenterMessage(dc, w, cx, cy, "Keine Abfahrten", "in den nächsten 70 Min.", 0x9AA4B2);
            return;
        }

        // Compute card area strictly between subheader bottom and footer top -> ZERO overlap guaranteed
        var footerY = (h * 0.850).toNumber();
        var cardTop = subY + subFontH + 4;
        var cardGap = (h * 0.014).toNumber();
        var availH = (footerY - 8) - cardTop;
        var cardH = (availH - (cardGap * 2)) / ROWS_PER_PAGE;

        var endIdx = _scrollIndex + ROWS_PER_PAGE;
        if (endIdx > _departures.size()) {
            endIdx = _departures.size();
        }

        for (var i = _scrollIndex; i < endIdx; i++) {
            var slot = i - _scrollIndex;
            var y = cardTop + (slot * (cardH + cardGap));

            // Compute exact safe width at the card's outer circular edge (accounting for rounded corners)
            var outerY = (y < cy && (cy - y) > ((y + cardH) - cy)) ? (y + 6) : (y + cardH - 6);
            var cardW = circleSafeWidth(w, outerY, 10);
            var maxCardW = (w * 0.90).toNumber();
            if (cardW > maxCardW) { cardW = maxCardW; }
            var x = (w - cardW) / 2;

            drawDepartureCard(dc, _departures[i], w, x, y, cardW, cardH);
        }

        // Native-style curved scrollbar along right bezel when scrollable
        if (_departures.size() > ROWS_PER_PAGE) {
            drawScrollbarArc(dc, cx, cy, (w / 2) - 7);
        }

        // Footer strictly inside bottom circular chord
        var footerFontH = dc.getFontHeight(Graphics.FONT_XTINY);
        var footerMaxW = circleSafeWidth(w, footerY + footerFontH, 16);
        dc.setColor(0x7A8494, Graphics.COLOR_TRANSPARENT);
        var footerStr = (_departures.size() > ROWS_PER_PAGE)
            ? ((_scrollIndex + 1).toString() + "–" + endIdx.toString() + " / " + _departures.size().toString())
            : "Tippen: Update";
        footerStr = truncateToWidth(dc, footerStr, Graphics.FONT_XTINY, footerMaxW);
        dc.drawText(cx, footerY, Graphics.FONT_XTINY, footerStr, Graphics.TEXT_JUSTIFY_CENTER);
    }

    private function drawSubHeader(dc as Dc, w as Number, cx as Number, y as Number) as Void {
        var clock = System.getClockTime();
        var nowStr = clock.hour.format("%02d") + ":" + clock.min.format("%02d");

        var sub = "";
        var dotColor = 0x00E676;
        var textColor = 0x9AA4B2;

        if (_statusNotice != null) {
            sub = _statusNotice as String;
            dotColor = 0xFFD54F;
            textColor = 0xFFD54F;
        } else if (_errorMessage != null && _departures.size() > 0 && !_isLoading) {
            sub = "Offline · " + nowStr;
            dotColor = 0xFF5252;
            textColor = 0xFF8A80;
        } else {
            if (_modeLabel != null) {
                sub = _modeLabel as String;
            }
            if (_isLoading) {
                sub = (sub.length() > 0) ? (sub + " · Lade...") : "Aktualisiere...";
                dotColor = 0x40C4FF;
            } else {
                sub = (sub.length() > 0) ? (sub + " · " + nowStr) : nowStr;
            }

            if (isCurrentFavorite() && !_isLoading) {
                dotColor = 0xFFD54F;
            }
            if (_trafficCount > 0 && !_isLoading) {
                dotColor = 0xFF8A65;
                textColor = 0xFFD54F;
                sub = sub + " · !";
            }
        }

        var maxSubW = circleSafeWidth(w, y, 26) - 16;
        sub = truncateToWidth(dc, sub, Graphics.FONT_XTINY, maxSubW);

        var textW = dc.getTextWidthInPixels(sub, Graphics.FONT_XTINY);
        var fontH = dc.getFontHeight(Graphics.FONT_XTINY);
        var startX = cx - (textW / 2) + 6;
        dc.setColor(dotColor, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(startX - 10, y + (fontH / 2), 4);

        dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(startX, y, Graphics.FONT_XTINY, sub, Graphics.TEXT_JUSTIFY_LEFT);
    }

    private function drawCenterMessage(dc as Dc, w as Number, cx as Number, cy as Number, title as String, subtitle as String, accent as Number) as Void {
        var boxW = (w * 0.74).toNumber();
        var boxH = (w * 0.23).toNumber();
        var bx = cx - (boxW / 2);
        var by = cy - (boxH / 2);

        dc.setColor(0x181B22, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(bx, by, boxW, boxH, 16);

        dc.setColor(accent, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(bx, by + 18, 5, boxH - 36, 3);

        var innerMaxW = boxW - 28;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cy - (boxH * 0.18).toNumber(), Graphics.FONT_TINY, truncateToWidth(dc, title, Graphics.FONT_TINY, innerMaxW), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(0x9AA4B2, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cy + (boxH * 0.20).toNumber(), Graphics.FONT_XTINY, truncateToWidth(dc, subtitle, Graphics.FONT_XTINY, innerMaxW), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawDepartureCard(dc as Dc, item as Dictionary, screenW as Number, x as Number, y as Number, cardW as Number, cardH as Number) as Void {
        var lineName = item["line"] as String;
        var towards = item["towards"] as String;
        var vType = item["type"] as String;
        var cds = item["countdowns"] as Array<Number>;
        var trafficjam = item["trafficjam"] as Boolean;
        var realtime = item["realtime"] as Boolean;
        var barrierFree = (item["barrierFree"] instanceof Boolean) ? (item["barrierFree"] as Boolean) : false;
        var cooling = (item["cooling"] instanceof Boolean) ? (item["cooling"] as Boolean) : false;

        // Sleek dark card container
        dc.setColor(0x181B22, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x, y, cardW, cardH, 14);

        dc.setColor(0x282E3A, Graphics.COLOR_TRANSPARENT);
        dc.drawRoundedRectangle(x, y, cardW, cardH, 14);

        // Line pill badge on the left (scales cleanly for 390px and 454px)
        var badgeColor = getLineColor(lineName, vType);
        var badgeW = (screenW * 0.160).toNumber();
        var badgeH = (cardH * 0.58).toNumber();
        var badgeX = x + 10;
        var badgeY = y + ((cardH - badgeH) / 2);

        dc.setColor(badgeColor, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(badgeX, badgeY, badgeW, badgeH, 9);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var badgeFont = (lineName.length() <= 3) ? Graphics.FONT_TINY : Graphics.FONT_XTINY;
        dc.drawText(badgeX + (badgeW / 2), badgeY + (badgeH / 2), badgeFont, lineName, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // Right-side Hero Countdown
        var firstCd = cds[0];
        var rightPad = x + cardW - 12;
        var cdReserveW = 58;

        if (firstCd <= 0) {
            var nowStr = "0'";
            var pillW = dc.getTextWidthInPixels(nowStr, Graphics.FONT_TINY) + 20;
            var pillH = (cardH * 0.48).toNumber();
            var pillX = rightPad - pillW;
            var pillY = y + ((cardH - pillH) / 2);
            dc.setColor(0x00C853, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(pillX, pillY, pillW, pillH, 9);
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.drawText(pillX + (pillW / 2), pillY + (pillH / 2), Graphics.FONT_TINY, nowStr, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            cdReserveW = pillW + 10;
        } else {
            var cdStr = firstCd.toString() + "'";
            if (firstCd <= 2) {
                dc.setColor(0xFFD54F, Graphics.COLOR_TRANSPARENT);
            } else {
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            }
            var cdFont = (screenW >= 420) ? Graphics.FONT_MEDIUM : Graphics.FONT_SMALL;
            dc.drawText(rightPad, y + (cardH / 2), cdFont, cdStr, Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
            cdReserveW = dc.getTextWidthInPixels(cdStr, cdFont) + 10;
        }

        // Center text block: Destination + follow-up times with clean vertical separation
        var textX = badgeX + badgeW + 10;
        var maxTextW = (rightPad - cdReserveW) - textX;
        if (maxTextW < 40) { maxTextW = 40; }

        // Destination always in readable FONT_TINY with smooth marquee if longer than card width
        var destFont = Graphics.FONT_TINY;
        var destFontH = dc.getFontHeight(destFont);
        var destY = y + 7;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        drawMarqueeText(dc, towards, destFont, textX, destY, maxTextW, destFontH, false);

        // Secondary line: follow-up departures anchored cleanly at bottom of card
        var nextStr = "";
        if (cds.size() > 1) {
            nextStr = cds[1].toString() + "'";
            if (cds.size() > 2) {
                nextStr = nextStr + " · " + cds[2].toString() + "'";
            }
        }
        if (trafficjam) {
            nextStr = (nextStr.length() > 0) ? ("Stau · " + nextStr) : "Stau";
        } else if (!realtime) {
            nextStr = (nextStr.length() > 0) ? ("Plan · " + nextStr) : "Planzeit";
        }

        // Measure subtle vehicle hints (snowflake + NF) right-aligned right next to the current countdown
        var subH = dc.getFontHeight(Graphics.FONT_XTINY);
        var subY = y + cardH - subH - 5;
        var hintCy = subY + (subH / 2);

        var nfW = barrierFree ? dc.getTextWidthInPixels("NF", Graphics.FONT_XTINY) : 0;
        var snowW = cooling ? 12 : 0;
        var gapBetween = (cooling && barrierFree) ? 5 : 0;
        var hintsTotalW = snowW + gapBetween + nfW;

        var hintsRightX = textX + maxTextW;
        var showHints = (hintsTotalW > 0) && (maxTextW - hintsTotalW >= 36);
        var maxSubW = showHints ? (maxTextW - hintsTotalW - 8) : maxTextW;

        if (nextStr.length() > 0) {
            dc.setColor(trafficjam ? 0xFF8A65 : 0x8E99A8, Graphics.COLOR_TRANSPARENT);
            var subTrunc = truncateToWidth(dc, nextStr, Graphics.FONT_XTINY, maxSubW);
            dc.drawText(textX, subY, Graphics.FONT_XTINY, subTrunc, Graphics.TEXT_JUSTIFY_LEFT);
        }

        if (showHints) {
            var curX = hintsRightX - hintsTotalW;
            if (cooling) {
                drawSnowflake(dc, curX + 5, hintCy, 0x4FC3F7);
                curX += snowW + gapBetween;
            }
            if (barrierFree) {
                dc.setColor(0x6B7A8C, Graphics.COLOR_TRANSPARENT);
                dc.drawText(curX, subY, Graphics.FONT_XTINY, "NF", Graphics.TEXT_JUSTIFY_LEFT);
            }
        }
    }

    private function drawSnowflake(dc as Dc, cx as Number, cy as Number, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(cx, cy - 5, cx, cy + 5);
        dc.drawLine(cx - 5, cy, cx + 5, cy);
        dc.drawLine(cx - 3, cy - 3, cx + 3, cy + 3);
        dc.drawLine(cx - 3, cy + 3, cx + 3, cy - 3);
    }

    private function drawScrollbarArc(dc as Dc, cx as Number, cy as Number, radius as Number) as Void {
        var trackStart = -24;
        var trackEnd = 24;
        var totalSpan = trackEnd - trackStart;

        dc.setPenWidth(4);
        dc.setColor(0x2B303B, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, cy, radius, Graphics.ARC_COUNTER_CLOCKWISE, trackStart, trackEnd);

        var total = _departures.size();
        var thumbSpan = (totalSpan * ROWS_PER_PAGE) / total;
        if (thumbSpan < 8) { thumbSpan = 8; }

        var maxScroll = total - ROWS_PER_PAGE;
        var progress = (maxScroll > 0) ? (_scrollIndex.toFloat() / maxScroll.toFloat()) : 0.0f;
        var thumbTop = trackEnd - ((totalSpan - thumbSpan) * progress).toNumber();
        var thumbBottom = thumbTop - thumbSpan;

        dc.setColor(0xE0E6ED, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, cy, radius, Graphics.ARC_COUNTER_CLOCKWISE, thumbBottom, thumbTop);
        dc.setPenWidth(1);
    }

    // Exact horizontal chord width inside a circular screen at vertical position yEdge
    private function circleSafeWidth(w as Number, yEdge as Number, pad as Number) as Number {
        var r = w.toFloat() / 2.0f;
        var dy = yEdge.toFloat() - r;
        var sq = (r * r) - (dy * dy);
        if (sq <= 0.0f) {
            return 40;
        }
        var chord = (2.0f * Math.sqrt(sq)).toNumber();
        var safe = chord - (pad * 2);
        return (safe > 40) ? safe : 40;
    }

    private function getLineColor(lineName as String, vType as String) as Number {
        if (lineName.equals("U1")) { return 0xE2001A; }
        if (lineName.equals("U2")) { return 0xA862A4; }
        if (lineName.equals("U3")) { return 0xEE7D00; }
        if (lineName.equals("U4")) { return 0x00963F; }
        if (lineName.equals("U5")) { return 0x008F95; }
        if (lineName.equals("U6")) { return 0x9C6830; }

        if (vType.find("Tram") != null) {
            return 0xC62828;
        }
        if (vType.find("Night") != null) {
            return 0x283593;
        }
        if (vType.find("Bus") != null) {
            return 0x1565C0;
        }
        if (vType.find("Train") != null || vType.find("S") != null) {
            return 0x0277BD;
        }
        return 0x455A64;
    }

    // Draws text in full size; if wider than maxWidth, smoothly scrolls inside a clipped box
    private function drawMarqueeText(dc as Dc, text as String, font as FontType, x as Number, y as Number, maxWidth as Number, height as Number, centerIfFits as Boolean) as Void {
        var textW = dc.getTextWidthInPixels(text, font);
        if (textW <= maxWidth) {
            if (centerIfFits) {
                dc.drawText(x + (maxWidth / 2), y, font, text, Graphics.TEXT_JUSTIFY_CENTER);
            } else {
                dc.drawText(x, y, font, text, Graphics.TEXT_JUSTIFY_LEFT);
            }
            return;
        }

        _needsMarquee = true;
        var overflow = textW - maxWidth;
        var speedPx = 3;
        var pauseStart = 15; // 1.5s pause at beginning
        var scrollTicks = (overflow / speedPx) + 1;
        var pauseEnd = 12;   // 1.2s pause at end
        var cycle = pauseStart + scrollTicks + pauseEnd;

        var t = _marqueeTick % cycle;
        var offset = 0;
        if (t >= pauseStart) {
            if (t < pauseStart + scrollTicks) {
                offset = (t - pauseStart) * speedPx;
                if (offset > overflow) { offset = overflow; }
            } else {
                offset = overflow;
            }
        }

        dc.setClip(x, y, maxWidth, height);
        dc.drawText(x - offset, y, font, text, Graphics.TEXT_JUSTIFY_LEFT);
        dc.clearClip();
    }

    private function truncateToWidth(dc as Dc, text as String, font as FontType, maxWidth as Number) as String {
        if (dc.getTextWidthInPixels(text, font) <= maxWidth) {
            return text;
        }
        var len = text.length();
        while (len > 1) {
            len--;
            var candidate = text.substring(0, len) + "...";
            if (dc.getTextWidthInPixels(candidate, font) <= maxWidth) {
                return candidate;
            }
        }
        return text;
    }
}

class DeparturesMenuDelegate extends WatchUi.Menu2InputDelegate {

    private var _view as DeparturesView;

    function initialize(view as DeparturesView) {
        Menu2InputDelegate.initialize();
        _view = view;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        if (id != null && id instanceof Symbol) {
            if (id == :traffic) {
                TrafficInfoUi.openTrafficInfos(_view.getTrafficInfos());
            } else if (id == :fav) {
                _view.toggleFavorite();
            } else if (id == :refresh) {
                _view.refresh();
            }
        }
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}

class DeparturesDelegate extends WatchUi.BehaviorDelegate {

    private var _view as DeparturesView;

    function initialize(view as DeparturesView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onMenu() as Boolean {
        var menu = new WatchUi.Menu2({ :title => "Optionen" });
        var tInfos = _view.getTrafficInfos();
        if (tInfos.size() > 0) {
            var tSub = tInfos[0]["title"] as String;
            menu.addItem(new WatchUi.MenuItem("Störungen (" + tInfos.size().toString() + ")", tSub, :traffic, null));
        }
        if (_view.isCurrentFavorite()) {
            menu.addItem(new WatchUi.MenuItem("Favorit entfernen", "Aus Liste löschen", :fav, null));
        } else {
            menu.addItem(new WatchUi.MenuItem("Als Favorit", "Für GPS-Fallback speichern", :fav, null));
        }
        menu.addItem(new WatchUi.MenuItem("Aktualisieren", "Jetzt neu laden", :refresh, null));
        WatchUi.pushView(menu, new DeparturesMenuDelegate(_view), WatchUi.SLIDE_LEFT);
        return true;
    }

    function onNextPage() as Boolean {
        _view.scrollDown();
        return true;
    }

    function onPreviousPage() as Boolean {
        _view.scrollUp();
        return true;
    }

    function onSelect() as Boolean {
        _view.refresh();
        return true;
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        _view.refresh();
        return true;
    }

    function onSwipe(evt as WatchUi.SwipeEvent) as Boolean {
        var dir = evt.getDirection();
        if (dir == WatchUi.SWIPE_UP) {
            _view.scrollDown();
            return true;
        } else if (dir == WatchUi.SWIPE_DOWN) {
            _view.scrollUp();
            return true;
        } else if (dir == WatchUi.SWIPE_RIGHT) {
            WatchUi.popView(WatchUi.SLIDE_RIGHT);
            return true;
        }
        return false;
    }

    function onBack() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        return true;
    }
}
