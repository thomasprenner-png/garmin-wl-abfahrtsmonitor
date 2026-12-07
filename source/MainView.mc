import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Position;
import Toybox.Timer;
import Toybox.WatchUi;

class MainView extends WatchUi.View {

    private var _statusText as String;
    private var _subText as String;
    private var _animStep as Number;
    private var _animTimer as Timer.Timer?;
    private var _gpsActive as Boolean;
    private var _forceFreshGps as Boolean;
    private var _menuShown as Boolean;

    // Fallback coordinates: Stephansplatz, Wien
    private const VIENNA_CENTER_LAT = 48.20849d;
    private const VIENNA_CENTER_LON = 16.37312d;

    function initialize() {
        View.initialize();
        _statusText = "Suche GPS";
        _subText = "Position wird ermittelt...";
        _animStep = 0;
        _animTimer = null;
        _gpsActive = false;
        _forceFreshGps = false;
        _menuShown = false;
    }

    function requestFreshGps() as Void {
        _forceFreshGps = true;
        _menuShown = false;
        _statusText = "Suche GPS";
        _subText = "Aktuelle Position...";
    }

    function onShow() as Void {
        _menuShown = false;
        startGps();
        startAnimTimer();
    }

    function onHide() as Void {
        stopGps();
        stopAnimTimer();
    }

    function useFallbackLocation() as Void {
        if (_menuShown) {
            return;
        }
        stopGps();
        stopAnimTimer();
        openNearbyStops(VIENNA_CENTER_LAT, VIENNA_CENTER_LON);
    }

    private function startGps() as Void {
        if (!_gpsActive) {
            Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPosition));
            _gpsActive = true;
        }
    }

    private function stopGps() as Void {
        if (_gpsActive) {
            Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPosition));
            _gpsActive = false;
        }
    }

    private function startAnimTimer() as Void {
        stopAnimTimer();
        _animTimer = new Timer.Timer();
        _animTimer.start(method(:onAnimTick), 250, true);
    }

    private function stopAnimTimer() as Void {
        if (_animTimer != null) {
            _animTimer.stop();
            _animTimer = null;
        }
    }

    function onAnimTick() as Void {
        _animStep = (_animStep + 1) % 12;

        if (!_forceFreshGps && !_menuShown) {
            var info = Position.getInfo();
            if (isValidPosition(info, false)) {
                handlePositionInfo(info);
                return;
            }
        }

        WatchUi.requestUpdate();
    }

    function onPosition(info as Position.Info) as Void {
        if (_menuShown) {
            return;
        }
        if (isValidPosition(info, _forceFreshGps)) {
            handlePositionInfo(info);
        }
    }

    private function isValidPosition(info as Position.Info?, requireLive as Boolean) as Boolean {
        if (info == null) {
            return false;
        }
        var pos = info.position;
        if (pos == null) {
            return false;
        }
        var minQuality = requireLive ? Position.QUALITY_POOR : Position.QUALITY_LAST_KNOWN;
        if (info.accuracy < minQuality) {
            return false;
        }
        var deg = pos.toDegrees();
        if (deg[0] == 0.0d && deg[1] == 0.0d) {
            return false;
        }
        if (deg[0] < -90.0d || deg[0] > 90.0d || deg[1] < -180.0d || deg[1] > 180.0d) {
            return false;
        }
        return true;
    }

    private function handlePositionInfo(info as Position.Info) as Void {
        var pos = info.position;
        if (pos == null) {
            return;
        }
        var deg = pos.toDegrees();
        _forceFreshGps = false;
        stopGps();
        stopAnimTimer();
        openNearbyStops(deg[0], deg[1]);
    }

    private function openNearbyStops(latDeg as Double, lonDeg as Double) as Void {
        _menuShown = true;
        var stops = StopRepository.findNearbyStops(latDeg, lonDeg, 12);
        var menu = NearbyStopsMenuBuilder.buildMenu(stops);
        var delegate = new NearbyStopsDelegate(self, stops);
        WatchUi.pushView(menu, delegate, WatchUi.SLIDE_LEFT);
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var cy = h / 2;

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        // Subtle outer track ring + animated emerald GPS sweep arc
        dc.setPenWidth(5);
        dc.setColor(0x1C2029, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, (w / 2) - 7);

        var sweepStart = (90 - (_animStep * 30) + 360) % 360;
        var sweepEnd = (sweepStart + 65) % 360;
        dc.setColor(0x00E676, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, cy, (w / 2) - 7, Graphics.ARC_COUNTER_CLOCKWISE, sweepStart, sweepEnd);
        dc.setPenWidth(1);

        // Red WL emblem pill (proportional for 390px and 454px)
        var badgeW = (w * 0.21).toNumber();
        var badgeH = (h * 0.105).toNumber();
        var badgeY = (h * 0.155).toNumber();
        dc.setColor(0xE2001A, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(cx - (badgeW / 2), badgeY, badgeW, badgeH, 10);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, badgeY + (badgeH / 2), Graphics.FONT_SMALL, "WL", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // App Title
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.305).toNumber(), Graphics.FONT_SMALL, "Abfahrtsmonitor", Graphics.TEXT_JUSTIFY_CENTER);

        // Status card (proportional)
        var cardW = (w * 0.66).toNumber();
        var cardH = (h * 0.21).toNumber();
        var cardY = (h * 0.44).toNumber();
        dc.setColor(0x181B22, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(cx - (cardW / 2), cardY, cardW, cardH, 14);
        dc.setColor(0x282E3A, Graphics.COLOR_TRANSPARENT);
        dc.drawRoundedRectangle(cx - (cardW / 2), cardY, cardW, cardH, 14);

        dc.setColor(0x00E676, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cardY + (cardH * 0.28).toNumber(), Graphics.FONT_TINY, _statusText, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(0x9AA4B2, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cardY + (cardH * 0.70).toNumber(), Graphics.FONT_XTINY, _subText, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // Bottom pill hint (proportional & safely inside bottom chord)
        var hintW = (w * 0.54).toNumber();
        var hintH = (h * 0.088).toNumber();
        var hintY = (h * 0.73).toNumber();
        dc.setColor(0x232833, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(cx - (hintW / 2), hintY, hintW, hintH, hintH / 2);
        dc.setColor(0xD0D7E2, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, hintY + (hintH / 2), Graphics.FONT_XTINY, "Wien Zentrum", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}

class MainDelegate extends WatchUi.BehaviorDelegate {

    private var _view as MainView;

    function initialize(view as MainView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onSelect() as Boolean {
        _view.useFallbackLocation();
        return true;
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        _view.useFallbackLocation();
        return true;
    }
}
