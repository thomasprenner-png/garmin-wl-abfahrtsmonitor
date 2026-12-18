import Toybox.Application.Storage;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.WatchUi;

(:glance)
class AbfahrtsmonitorGlanceView extends WatchUi.GlanceView {

    private const MAX_CACHE_AGE_SEC = 900; // 15 minutes

    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc as Dc) as Void {
        var h = dc.getHeight();

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        var topLine = "WL ABFAHRTEN";
        var bottomLine = "Nahe Haltestellen";
        var bottomColor = 0xBBBBBB;
        var accentColor = 0xE2001A;

        var usedLive = false;
        var savedAt = Storage.getValue("glanceSavedAt");
        var epoch1 = Storage.getValue("glanceEpoch1");
        var gStop = Storage.getValue("glanceStop");
        var gLine = Storage.getValue("glanceLine");

        if (savedAt instanceof Number && epoch1 instanceof Number && gLine instanceof String) {
            var nowSec = Time.now().value();
            if ((nowSec - (savedAt as Number)) <= MAX_CACHE_AGE_SEC) {
                var diff1 = (epoch1 as Number) - nowSec;
                var epoch2 = Storage.getValue("glanceEpoch2");
                var diff2 = (epoch2 instanceof Number) ? ((epoch2 as Number) - nowSec) : -999;

                var activeDiff = -999;
                var nextDiff = -999;
                if (diff1 >= -30) {
                    activeDiff = diff1;
                    if (diff2 >= -30) { nextDiff = diff2; }
                } else if (diff2 >= -30) {
                    activeDiff = diff2;
                }

                if (activeDiff >= -30) {
                    usedLive = true;
                    var min1 = (activeDiff + 30) / 60;
                    if (min1 < 0) { min1 = 0; }

                    if (gStop instanceof String && (gStop as String).length() > 0) {
                        topLine = gStop as String;
                    }

                    var lineStr = gLine as String;
                    if (min1 == 0) {
                        bottomLine = lineStr + " · jetzt";
                        bottomColor = 0x00E676;
                    } else {
                        bottomLine = lineStr + " · in " + min1.toString() + "'";
                        bottomColor = (min1 <= 2) ? 0xFFD54F : 0xFFFFFF;
                    }
                    if (nextDiff >= 0) {
                        var min2 = (nextDiff + 30) / 60;
                        bottomLine = bottomLine + " (" + min2.toString() + "')";
                    }
                }
            }
        }

        if (!usedLive) {
            var stored = Storage.getValue("lastStopName");
            if (stored instanceof String && (stored as String).length() > 0) {
                bottomLine = stored as String;
            }
        }

        // Red WL accent bar on the left
        dc.setColor(accentColor, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(4, (h * 0.18).toNumber(), 6, (h * 0.64).toNumber(), 3);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(20, (h * 0.28).toNumber(), Graphics.FONT_GLANCE, topLine, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(bottomColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(20, (h * 0.70).toNumber(), Graphics.FONT_GLANCE, bottomLine, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
