import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

//! Native on-watch Customize menu (long-press UP -> Watch Face -> Customize on Forerunner 965)
//! so sideloaded USB builds can switch palettes, day/night mode, curve mode, and weather right on the wrist.
class NoontideSettingsMenu extends WatchUi.Menu2 {
    function initialize() {
        Menu2.initialize({ :title => WatchUi.loadResource(Rez.Strings.AppName) as String });
        refreshItems();
    }

    function refreshItems() as Void {
        var palette = readNum("Palette", 0);
        var appearance = readNum("Appearance", 0);
        var curve = readNum("CurveMode", 0);
        var showBed = readBool("ShowBedtimeIcon", true);
        var showWeather = readBool("ShowWeather", true);

        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.SettingPalette) as String,
            paletteName(palette),
            :palette,
            null
        ));
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.SettingAppearance) as String,
            appearanceName(appearance),
            :appearance,
            null
        ));
        addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.SettingCurveMode) as String,
            curveName(curve),
            :curve,
            null
        ));
        addItem(new WatchUi.ToggleMenuItem(
            WatchUi.loadResource(Rez.Strings.SettingWeather) as String,
            null,
            :weather,
            showWeather,
            null
        ));
        addItem(new WatchUi.ToggleMenuItem(
            WatchUi.loadResource(Rez.Strings.SettingBedtimeIcon) as String,
            null,
            :bedtime,
            showBed,
            null
        ));
    }

    static function readNum(key as String, fallback as Number) as Number {
        try {
            var v = Application.Properties.getValue(key);
            if (v instanceof Number) { return v; }
        } catch (ex) {}
        return fallback;
    }

    static function readBool(key as String, fallback as Boolean) as Boolean {
        try {
            var v = Application.Properties.getValue(key);
            if (v instanceof Boolean) { return v; }
        } catch (ex) {}
        return fallback;
    }

    static function paletteName(v as Number) as String {
        if (v == 1) { return WatchUi.loadResource(Rez.Strings.PaletteCeladon) as String; }
        if (v == 2) { return WatchUi.loadResource(Rez.Strings.PaletteBurgundy) as String; }
        return WatchUi.loadResource(Rez.Strings.PaletteVenetian) as String;
    }

    static function appearanceName(v as Number) as String {
        if (v == 1) { return WatchUi.loadResource(Rez.Strings.AppearanceDay) as String; }
        if (v == 2) { return WatchUi.loadResource(Rez.Strings.AppearanceNight) as String; }
        return WatchUi.loadResource(Rez.Strings.AppearanceAuto) as String;
    }

    static function curveName(v as Number) as String {
        if (v == 1) { return WatchUi.loadResource(Rez.Strings.CurveCircadian) as String; }
        if (v == 2) { return WatchUi.loadResource(Rez.Strings.CurveBodyBattery) as String; }
        return WatchUi.loadResource(Rez.Strings.CurveDual) as String;
    }
}

class NoontideSettingsDelegate extends WatchUi.Menu2InputDelegate {
    private var _app as NoontideWatchApp;

    function initialize(app as NoontideWatchApp) {
        Menu2InputDelegate.initialize();
        _app = app;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :palette) {
            var next = (NoontideSettingsMenu.readNum("Palette", 0) + 1) % 3;
            Application.Properties.setValue("Palette", next);
            item.setSubLabel(NoontideSettingsMenu.paletteName(next));
        } else if (id == :appearance) {
            var next = (NoontideSettingsMenu.readNum("Appearance", 0) + 1) % 3;
            Application.Properties.setValue("Appearance", next);
            item.setSubLabel(NoontideSettingsMenu.appearanceName(next));
        } else if (id == :curve) {
            var next = (NoontideSettingsMenu.readNum("CurveMode", 0) + 1) % 3;
            Application.Properties.setValue("CurveMode", next);
            item.setSubLabel(NoontideSettingsMenu.curveName(next));
        } else if (id == :weather && item instanceof WatchUi.ToggleMenuItem) {
            Application.Properties.setValue("ShowWeather", (item as WatchUi.ToggleMenuItem).isEnabled());
        } else if (id == :bedtime && item instanceof WatchUi.ToggleMenuItem) {
            Application.Properties.setValue("ShowBedtimeIcon", (item as WatchUi.ToggleMenuItem).isEnabled());
        }
        _app.onSettingsChanged();
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}
