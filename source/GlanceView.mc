import Toybox.Application.Storage;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

(:glance)
class AbfahrtsmonitorGlanceView extends WatchUi.GlanceView {

    private var _lastStop as String;

    function initialize() {
        GlanceView.initialize();
        var stored = Storage.getValue("lastStopName");
        if (stored instanceof String && (stored as String).length() > 0) {
            _lastStop = stored as String;
        } else {
            _lastStop = "Nahe Haltestellen";
        }
    }

    function onUpdate(dc as Dc) as Void {
        var h = dc.getHeight();

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        // Red WL accent bar on the left
        dc.setColor(0xE2001A, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(4, (h * 0.18).toNumber(), 6, (h * 0.64).toNumber(), 3);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(20, (h * 0.28).toNumber(), Graphics.FONT_GLANCE, "WL ABFAHRTEN", Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(0xBBBBBB, Graphics.COLOR_TRANSPARENT);
        dc.drawText(20, (h * 0.70).toNumber(), Graphics.FONT_GLANCE, _lastStop, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
