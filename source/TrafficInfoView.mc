import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

module TrafficInfoUi {

    function openTrafficInfos(infos as Array<Dictionary>) as Void {
        if (infos.size() == 0) {
            return;
        }
        if (infos.size() == 1) {
            var detailView = new TrafficDetailView(infos[0]);
            WatchUi.pushView(detailView, new TrafficDetailDelegate(detailView), WatchUi.SLIDE_LEFT);
            return;
        }

        var menu = new WatchUi.Menu2({ :title => "Störungen" });
        for (var i = 0; i < infos.size(); i++) {
            var item = infos[i];
            var title = item["title"] as String;
            var lines = item["lines"] as String;
            var sub = (lines.length() > 0) ? ("Linie: " + lines) : "Details anzeigen";
            menu.addItem(new WatchUi.MenuItem(title, sub, i, null));
        }
        WatchUi.pushView(menu, new TrafficListDelegate(infos), WatchUi.SLIDE_LEFT);
    }
}

class TrafficListDelegate extends WatchUi.Menu2InputDelegate {

    private var _infos as Array<Dictionary>;

    function initialize(infos as Array<Dictionary>) {
        Menu2InputDelegate.initialize();
        _infos = infos;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id != null && id instanceof Number) {
            var idx = id as Number;
            if (idx >= 0 && idx < _infos.size()) {
                var detailView = new TrafficDetailView(_infos[idx]);
                WatchUi.pushView(detailView, new TrafficDetailDelegate(detailView), WatchUi.SLIDE_LEFT);
            }
        }
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}

class TrafficDetailView extends WatchUi.View {

    private var _title as String;
    private var _lines as String;
    private var _description as String;
    private var _wrappedLines as Array<String>?;
    private var _scrollLine as Number;

    function initialize(info as Dictionary) {
        View.initialize();
        _title = info["title"] as String;
        _lines = info["lines"] as String;
        _description = info["description"] as String;
        _wrappedLines = null;
        _scrollLine = 0;
    }

    function scrollDown() as Void {
        if (_wrappedLines != null && _scrollLine + 5 < (_wrappedLines as Array<String>).size()) {
            _scrollLine += 2;
            WatchUi.requestUpdate();
        }
    }

    function scrollUp() as Void {
        if (_scrollLine > 0) {
            _scrollLine -= 2;
            if (_scrollLine < 0) { _scrollLine = 0; }
            WatchUi.requestUpdate();
        }
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var cy = h / 2;

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        // Amber warning accent arc at top
        dc.setPenWidth(5);
        dc.setColor(0xFF8A65, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(cx, cy, (w / 2) - 5, Graphics.ARC_COUNTER_CLOCKWISE, 70, 110);
        dc.setPenWidth(1);

        // Header
        var headerY = (h * 0.10).toNumber();
        var headerStr = (_lines.length() > 0) ? ("Störung · " + _lines) : "Störung";
        dc.setColor(0xFFD54F, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, headerY, Graphics.FONT_XTINY, headerStr, Graphics.TEXT_JUSTIFY_CENTER);

        var bodyX = (w * 0.13).toNumber();
        var bodyMaxW = w - (bodyX * 2);
        var bodyTop = (h * 0.21).toNumber();
        var bodyBottom = (h * 0.84).toNumber();
        var font = Graphics.FONT_XTINY;
        var lineH = dc.getFontHeight(font) + 2;

        if (_wrappedLines == null) {
            var fullText = _title;
            if (!_description.equals(_title)) {
                fullText = _title + " — " + _description;
            }
            _wrappedLines = wrapText(dc, fullText, font, bodyMaxW);
        }

        var lines = _wrappedLines as Array<String>;
        var maxVisible = (bodyBottom - bodyTop) / lineH;
        if (maxVisible < 1) { maxVisible = 1; }

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var y = bodyTop;
        for (var i = _scrollLine; i < lines.size() && (i - _scrollLine) < maxVisible; i++) {
            dc.drawText(cx, y, font, lines[i], Graphics.TEXT_JUSTIFY_CENTER);
            y += lineH;
        }

        // Footer scroll hint
        dc.setColor(0x7A8494, Graphics.COLOR_TRANSPARENT);
        var footerY = (h * 0.86).toNumber();
        if (lines.size() > maxVisible) {
            var endL = _scrollLine + maxVisible;
            if (endL > lines.size()) { endL = lines.size(); }
            dc.drawText(cx, footerY, Graphics.FONT_XTINY, (_scrollLine + 1).toString() + "–" + endL.toString() + " / " + lines.size().toString(), Graphics.TEXT_JUSTIFY_CENTER);
        } else {
            dc.drawText(cx, footerY, Graphics.FONT_XTINY, "BACK · Zurück", Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    private function wrapText(dc as Dc, text as String, font as FontType, maxW as Number) as Array<String> {
        var words = StopRepository.splitString(text, " ");
        var out = [] as Array<String>;
        var current = "";

        for (var i = 0; i < words.size(); i++) {
            var word = words[i];
            var candidate = (current.length() == 0) ? word : (current + " " + word);
            if (dc.getTextWidthInPixels(candidate, font) <= maxW) {
                current = candidate;
            } else {
                if (current.length() > 0) {
                    out.add(current);
                }
                current = word;
            }
        }
        if (current.length() > 0) {
            out.add(current);
        }
        return out;
    }
}

class TrafficDetailDelegate extends WatchUi.BehaviorDelegate {

    private var _view as TrafficDetailView;

    function initialize(view as TrafficDetailView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onNextPage() as Boolean {
        _view.scrollDown();
        return true;
    }

    function onPreviousPage() as Boolean {
        _view.scrollUp();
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
