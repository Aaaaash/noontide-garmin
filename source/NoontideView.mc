import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;
import Toybox.Weather;

//! Noontide (昼汐) Watch Face for Garmin Forerunner 965 (454 x 454 AMOLED).
//! Pairs Rothko x Turner oil-on-linen atmospheres with a dual-etched 24h circadian energy
//! + real-time Garmin Body Battery curve, vector moon.zzz bedtime marker, and <6% lit-pixel AOD.
class NoontideView extends WatchUi.WatchFace {
    // User settings
    private var _palette as Number = 0;         // 0=Venetian, 1=Celadon, 2=Burgundy
    private var _appearance as Number = 0;      // 0=Auto, 1=Daylight, 2=Nocturne
    private var _curveMode as Number = 0;       // 0=Dual, 1=Circadian, 2=BodyBattery
    private var _showBedtimeIcon as Boolean = true;
    private var _showWeather as Boolean = true;

    // Runtime state
    private var _isSleeping as Boolean = false;
    private var _bgBitmap as Graphics.BitmapType? = null;
    private var _loadedBgKey as Number = -1;

    // 60-second cached telemetry + curve to protect battery & stay well inside 30ms draw budget
    private var _lastRefreshSec as Number = -1;
    private var _telemetry as GarminTelemetrySnapshot;
    private var _circadianCurve as Array<Float> = new Array<Float>[0];
    private var _isNight as Boolean = false;

    // Cached phase strings
    private var _phaseLabels as Array<String>;

    // Cached scalable vector fonts (fr965 native Roboto TTF) with safe system fallbacks
    private var _fHero as Graphics.FontType;
    private var _fAod as Graphics.FontType;
    private var _fMetric as Graphics.FontType;
    private var _fCaption as Graphics.FontType;
    private var _fMicro as Graphics.FontType;

    // Palette colors (matching iOS NoontideTheme)
    private const INK_DARK       = 0x1C1F26;
    private const INK_DARK_MUTED = 0x525660;
    private const INK_IVORY      = 0xFAF6EE;
    private const INK_IVORY_MUTE = 0xC4BFB6;
    private const INK_AOD        = 0xC8C2B8;
    private const INK_AOD_DIM    = 0x9A948A;
    private const GOLD_CAFF_BB   = 0xFFDF80;
    private const WARN_DAY_DOT   = 0xC86B35;
    private const NODE_VENETIAN  = 0xC97739;
    private const NODE_CELADON   = 0x5A8C86;
    private const NODE_BURGUNDY  = 0x9C3050;

    function initialize() {
        WatchFace.initialize();
        _telemetry = new GarminTelemetrySnapshot();
        _fHero    = loadScalableFont(["RobotoRegular", "RobotoCondensedRegular"], 108, Graphics.FONT_NUMBER_HOT);
        _fAod     = loadScalableFont(["RobotoRegular", "RobotoCondensedRegular"], 98, Graphics.FONT_NUMBER_HOT);
        _fMetric  = loadScalableFont(["RobotoCondensedRegular", "RobotoRegular"], 32, Graphics.FONT_MEDIUM);
        _fCaption = loadScalableFont(["RobotoCondensedRegular", "RobotoRegular"], 24, Graphics.FONT_TINY);
        _fMicro   = loadScalableFont(["RobotoCondensedRegular", "RobotoRegular"], 19, Graphics.FONT_XTINY);
        _phaseLabels = [
            WatchUi.loadResource(Rez.Strings.PhaseRise) as String,
            WatchUi.loadResource(Rez.Strings.PhasePeak) as String,
            WatchUi.loadResource(Rez.Strings.PhaseDip) as String,
            WatchUi.loadResource(Rez.Strings.PhaseEvening) as String,
            WatchUi.loadResource(Rez.Strings.PhaseWindDown) as String,
            WatchUi.loadResource(Rez.Strings.PhaseBedtime) as String
        ];
        reloadSettings();
    }

    private function loadScalableFont(faces as Array<String>, size as Number, fallback as Graphics.FontDefinition) as Graphics.FontType {
        if (Graphics has :getVectorFont) {
            try {
                var vf = Graphics.getVectorFont({ :face => faces, :size => size });
                if (vf != null) {
                    return vf as Graphics.VectorFont;
                }
            } catch (ex) {
            }
        }
        return fallback;
    }

    function reloadSettings() as Void {
        _palette = readNumberProp("Palette", 0);
        _appearance = readNumberProp("Appearance", 0);
        _curveMode = readNumberProp("CurveMode", 0);
        _showBedtimeIcon = readBoolProp("ShowBedtimeIcon", true);
        _showWeather = readBoolProp("ShowWeather", true);
        _lastRefreshSec = -1;
        _loadedBgKey = -1;
    }

    private function readNumberProp(key as String, fallback as Number) as Number {
        try {
            var v = Application.Properties.getValue(key);
            if (v instanceof Number) { return v; }
        } catch (ex) {
        }
        return fallback;
    }

    private function readBoolProp(key as String, fallback as Boolean) as Boolean {
        try {
            var v = Application.Properties.getValue(key);
            if (v instanceof Boolean) { return v; }
        } catch (ex) {
        }
        return fallback;
    }

    function onLayout(dc as Dc) as Void {
        var scale = dc.getHeight().toFloat() / 454.0f;
        _fHero    = loadScalableFont(["RobotoRegular", "RobotoCondensedRegular"], (108.0f * scale + 0.5f).toNumber(), Graphics.FONT_NUMBER_HOT);
        _fAod     = loadScalableFont(["RobotoRegular", "RobotoCondensedRegular"], (98.0f * scale + 0.5f).toNumber(), Graphics.FONT_NUMBER_HOT);
        _fMetric  = loadScalableFont(["RobotoCondensedRegular", "RobotoRegular"], (32.0f * scale + 0.5f).toNumber(), Graphics.FONT_MEDIUM);
        _fCaption = loadScalableFont(["RobotoCondensedRegular", "RobotoRegular"], (24.0f * scale + 0.5f).toNumber(), Graphics.FONT_TINY);
        _fMicro   = loadScalableFont(["RobotoCondensedRegular", "RobotoRegular"], (19.0f * scale + 0.5f).toNumber(), Graphics.FONT_XTINY);
    }

    function onShow() as Void {
        _lastRefreshSec = -1;
    }

    function onHide() as Void {
        // Release active bitmap reference when hidden
        _bgBitmap = null;
        _loadedBgKey = -1;
    }

    function onEnterSleep() as Void {
        _isSleeping = true;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        _isSleeping = false;
        _lastRefreshSec = -1;
        WatchUi.requestUpdate();
    }

    //! Lazily loads only the single active (palette, isNight) oil-on-linen bitmap to minimize memory.
    private function ensureBackgroundLoaded(isNight as Boolean) as Void {
        var key = _palette * 2 + (isNight ? 1 : 0);
        if (key == _loadedBgKey && _bgBitmap != null) {
            return;
        }
        _bgBitmap = null;
        var resId = Rez.Drawables.BgVenetianDay;
        if (_palette == 1) {
            resId = isNight ? Rez.Drawables.BgCeladonNight : Rez.Drawables.BgCeladonDay;
        } else if (_palette == 2) {
            resId = isNight ? Rez.Drawables.BgBurgundyNight : Rez.Drawables.BgBurgundyDay;
        } else {
            resId = isNight ? Rez.Drawables.BgVenetianNight : Rez.Drawables.BgVenetianDay;
        }
        _bgBitmap = WatchUi.loadResource(resId) as Graphics.BitmapType;
        _loadedBgKey = key;
    }

    private function refreshDataIfNeeded(nowMoment as Time.Moment, clockTime as System.ClockTime) as Void {
        var nowSec = nowMoment.value();
        if (_lastRefreshSec >= 0 && (nowSec - _lastRefreshSec) < 55 && _circadianCurve.size() == 41) {
            return;
        }
        _lastRefreshSec = nowSec;
        _telemetry = GarminTelemetry.capture(nowMoment, clockTime);

        var rawHour = clockTime.hour.toDouble() + (clockTime.min.toDouble() / 60.0d);
        var timelineHour = (rawHour < 2.0d) ? (rawHour + 24.0d) : rawHour;

        // Resolve day/night appearance
        if (_appearance == 1) {
            _isNight = false;
        } else if (_appearance == 2) {
            _isNight = true;
        } else {
            var solar = NoontideCircadianEngine.resolveSolarWindow(nowMoment, clockTime);
            var sunriseH = solar[0];
            var nightfallH = solar[1];
            _isNight = (rawHour < sunriseH) || (rawHour >= nightfallH);
        }

        _circadianCurve = NoontideCircadianEngine.buildDailyCurve(
            _telemetry.wakeHour,
            timelineHour,
            _telemetry.bodyBattery,
            _telemetry.stress
        );
    }

    function onUpdate(dc as Dc) as Void {
        var nowMoment = Time.now();
        var clockTime = System.getClockTime();
        refreshDataIfNeeded(nowMoment, clockTime);

        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }

        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;

        // AMOLED Burn-In Safe Always-On Display (AOD)
        if (_isSleeping && System.getDeviceSettings().requiresBurnInProtection) {
            drawAlwaysOnDisplay(dc, w, h, cx, clockTime);
            return;
        }

        // Full Gallery Awake Mode
        ensureBackgroundLoaded(_isNight);
        if (_bgBitmap != null) {
            dc.drawBitmap(0, 0, _bgBitmap as Graphics.BitmapType);
        } else {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
        }

        var upperInk = _isNight ? INK_IVORY : INK_DARK;
        var upperMuted = _isNight ? INK_IVORY_MUTE : INK_DARK_MUTED;

        // 1. Top editorial header: Date + optional etched Weather micro-icon & temperature (y = 26..50)
        var dateInfo = Gregorian.info(nowMoment, Time.FORMAT_MEDIUM);
        var dateStr = (dateInfo.month.toString() + " " + dateInfo.day.toString() + " · " + dateInfo.day_of_week.toString()).toUpper();
        var topY = (h * 0.058).toNumber();
        dc.setColor(upperMuted, Graphics.COLOR_TRANSPARENT);
        if (_showWeather && _telemetry.weatherTempC != null) {
            var tempVal = _telemetry.weatherTempC as Number;
            if (System.getDeviceSettings().temperatureUnits == System.UNIT_STATUTE) {
                tempVal = ((tempVal * 9) / 5) + 32;
            }
            var tempStr = tempVal.toString() + "°";
            var sepStr = " · ";
            var dateW = dc.getTextWidthInPixels(dateStr, _fCaption);
            var sepW = dc.getTextWidthInPixels(sepStr, _fCaption);
            var tempW = dc.getTextWidthInPixels(tempStr, _fCaption);
            var iconW = 20;
            var totalW = dateW + sepW + iconW + 4 + tempW;
            var startX = cx - (totalW / 2);
            var textMidY = topY + (dc.getFontHeight(_fCaption) / 2);

            dc.drawText(startX, topY, _fCaption, dateStr + sepStr, Graphics.TEXT_JUSTIFY_LEFT);
            var iconCX = startX + dateW + sepW + (iconW / 2);
            drawWeatherGlyph(dc, iconCX, textMidY, _telemetry.weatherCondition, upperMuted);
            dc.drawText(startX + dateW + sepW + iconW + 4, topY, _fCaption, tempStr, Graphics.TEXT_JUSTIFY_LEFT);
        } else {
            dc.drawText(cx, topY, _fCaption, dateStr, Graphics.TEXT_JUSTIFY_CENTER);
        }

        // 2. Hero Time (y = 48..156, respects 12h / 24h watch preference)
        var displayHour = clockTime.hour;
        if (!System.getDeviceSettings().is24Hour) {
            displayHour = displayHour % 12;
            if (displayHour == 0) { displayHour = 12; }
        }
        var timeStr = displayHour.format("%02d") + ":" + clockTime.min.format("%02d");
        var timeY = (h * 0.106).toNumber();
        dc.setColor(upperInk, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, timeY, _fHero, timeStr, Graphics.TEXT_JUSTIFY_CENTER);

        // 3. Circadian Phase + Current Energy % readout (y = 156..180)
        var rawHour = clockTime.hour.toDouble() + (clockTime.min.toDouble() / 60.0d);
        var timelineHour = (rawHour < 2.0d) ? (rawHour + 24.0d) : rawHour;
        var currentEnergyPct = (sampleCurveAtHour(timelineHour) * 100.0f + 0.5f).toNumber();
        var phaseIdx = NoontideCircadianEngine.phaseCode(timelineHour, _telemetry.wakeHour, _telemetry.sleepHour);
        var phaseStr = _phaseLabels[phaseIdx] + " · " + currentEnergyPct.toString() + "%";
        var phaseY = (h * 0.344).toNumber();

        var isStrained = (_telemetry.bodyBattery != null && (_telemetry.bodyBattery as Number) < 45)
            || (_telemetry.stress != null && (_telemetry.stress as Number) > 65);
        dc.setColor(upperMuted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, phaseY, _fCaption, phaseStr, Graphics.TEXT_JUSTIFY_CENTER);
        if (isStrained) {
            var tw = dc.getTextWidthInPixels(phaseStr, _fCaption);
            var ph = dc.getFontHeight(_fCaption);
            dc.setColor(_isNight ? GOLD_CAFF_BB : WARN_DAY_DOT, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(cx - (tw / 2) - 10, phaseY + (ph / 2), 4);
        }

        // 4. Center Dual-Curve Etched Instrument (y = 192..288)
        var plotLeft = (w * 0.125).toNumber();
        var plotRight = (w * 0.875).toNumber();
        var plotTop = (h * 0.424).toNumber();
        var plotBottom = (h * 0.635).toNumber();
        drawDualEtchedCurve(dc, plotLeft, plotRight, plotTop, plotBottom, timelineHour, false);

        // Minimal 24h time ruler directly beneath plot (y = 294..314)
        var rulerY = plotBottom + 6;
        var rulerHours = [6, 10, 14, 18, 22, 26];
        var rulerLabels = ["06", "10", "14", "18", "22", "02"];
        dc.setColor(INK_IVORY_MUTE, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < 6; i++) {
            var rx = plotLeft + (((rulerHours[i] - 6).toFloat() / 20.0f) * (plotRight - plotLeft)).toNumber();
            dc.drawText(rx, rulerY, _fMicro, rulerLabels[i], Graphics.TEXT_JUSTIFY_CENTER);
        }

        // 5. Lower Deep-Oil Telemetry Quartet: BB | HR | STR | CAL (y = 324..377)
        var metricsY = (h * 0.714).toNumber();
        var valOffset = (h * 0.048).toNumber();
        var colStep = (w * 0.176).toNumber();
        var halfStep = colStep / 2;
        drawMetricColumn(dc, cx - colStep - halfStep, metricsY, valOffset, "BB",  _telemetry.bodyBattery != null ? (_telemetry.bodyBattery as Number).toString() : "--", GOLD_CAFF_BB);
        drawMetricColumn(dc, cx - halfStep,           metricsY, valOffset, "HR",  _telemetry.heartRate != null ? (_telemetry.heartRate as Number).toString() : "--", INK_IVORY);
        drawMetricColumn(dc, cx + halfStep,           metricsY, valOffset, "STR", _telemetry.stress != null ? (_telemetry.stress as Number).toString() : "--", INK_IVORY);
        drawMetricColumn(dc, cx + colStep + halfStep, metricsY, valOffset, "CAL", _telemetry.calories != null ? (_telemetry.calories as Number).toString() : "--", INK_IVORY);

        // Subtle vertical hairlines between the 4 columns
        var lineTop = metricsY + (h * 0.013).toNumber();
        var lineBot = metricsY + (h * 0.110).toNumber();
        dc.setPenWidth(1);
        dc.setColor(INK_IVORY_MUTE, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(cx - colStep, lineTop, cx - colStep, lineBot);
        dc.drawLine(cx,           lineTop, cx,           lineBot);
        dc.drawLine(cx + colStep, lineTop, cx + colStep, lineBot);

        // 6. Quiet bottom arc micro-readout: Steps · Distance · Watch Battery (y = 389..409)
        var footStr = formatSteps(_telemetry.steps) + " · " + formatDistance(_telemetry.distanceCm) + " · " + _telemetry.watchBattery.toString() + "%";
        dc.setColor(INK_IVORY_MUTE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.858).toNumber(), _fMicro, footStr, Graphics.TEXT_JUSTIFY_CENTER);
    }

    private function drawMetricColumn(dc as Dc, x as Number, y as Number, valOffset as Number, label as String, val as String, valColor as Number) as Void {
        dc.setColor(INK_IVORY_MUTE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, _fMicro, label, Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(valColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y + valOffset, _fMetric, val, Graphics.TEXT_JUSTIFY_CENTER);
    }

    private function drawDualEtchedCurve(
        dc as Dc,
        left as Number,
        right as Number,
        top as Number,
        bottom as Number,
        nowHour as Double,
        isAod as Boolean
    ) as Void {
        var plotW = (right - left).toFloat();
        var plotH = (bottom - top).toFloat();

        // A. Real Garmin Body Battery historical curve (dashed gold-leaf line in Dual or BB-only mode)
        if (!isAod && (_curveMode == 0 || _curveMode == 2) && _telemetry.bbHours.size() >= 2) {
            dc.setColor(GOLD_CAFF_BB, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            var nBB = _telemetry.bbHours.size();
            for (var i = 0; i < nBB - 1; i++) {
                var h1 = _telemetry.bbHours[i];
                var h2 = _telemetry.bbHours[i + 1];
                var v1 = _telemetry.bbValues[i];
                var v2 = _telemetry.bbValues[i + 1];
                var x1 = left + (((h1 - 6.0f) / 20.0f) * plotW).toNumber();
                var y1 = top + ((1.0f - (v1 / 100.0f)) * plotH).toNumber();
                var x2 = left + (((h2 - 6.0f) / 20.0f) * plotW).toNumber();
                var y2 = top + ((1.0f - (v2 / 100.0f)) * plotH).toNumber();
                // Dashed style in Dual mode, solid in Body-Battery-Only mode
                if (_curveMode == 2 || (i % 2 == 0)) {
                    dc.drawLine(x1, y1, x2, y2);
                }
            }
            // Small amber dot at latest Body Battery point
            var lastH = _telemetry.bbHours[nBB - 1];
            var lastV = _telemetry.bbValues[nBB - 1];
            var lx = left + (((lastH - 6.0f) / 20.0f) * plotW).toNumber();
            var ly = top + ((1.0f - (lastV / 100.0f)) * plotH).toNumber();
            dc.fillCircle(lx, ly, 3);
        }

        // B. Solid Etched Noontide 24h Circadian Energy Curve (in Dual, Circadian-Only, and AOD)
        if ((_curveMode == 0 || _curveMode == 1 || isAod) && _circadianCurve.size() == 41) {
            dc.setColor(isAod ? INK_AOD_DIM : INK_IVORY, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            for (var j = 0; j < 40; j++) {
                var t1 = j.toFloat() / 40.0f;
                var t2 = (j + 1).toFloat() / 40.0f;
                var e1 = normalizeEnergy(_circadianCurve[j]);
                var e2 = normalizeEnergy(_circadianCurve[j + 1]);
                var px1 = left + (t1 * plotW).toNumber();
                var py1 = top + ((1.0f - e1) * plotH).toNumber();
                var px2 = left + (t2 * plotW).toNumber();
                var py2 = top + ((1.0f - e2) * plotH).toNumber();
                dc.drawLine(px1, py1, px2, py2);
            }
        }

        // C. Current time geometric node + vertical dotted thread
        var clampedNow = nowHour;
        if (clampedNow < 6.0d) { clampedNow = 6.0d; }
        if (clampedNow > 26.0d) { clampedNow = 26.0d; }
        var nowT = ((clampedNow - 6.0d) / 20.0d).toFloat();
        var nowX = left + (nowT * plotW).toNumber();

        var nowNormY = normalizeEnergy(sampleCurveAtHour(clampedNow));
        if (_curveMode == 2 && _telemetry.bodyBattery != null) {
            nowNormY = (_telemetry.bodyBattery as Number).toFloat() / 100.0f;
        }
        var nowY = top + ((1.0f - nowNormY) * plotH).toNumber();

        // D. Etched vector moon.zzz bedtime marker (if enabled & not in AOD)
        if (!isAod && _showBedtimeIcon && _telemetry.sleepHour >= 6.0d && _telemetry.sleepHour <= 26.0d) {
            var bedT = ((_telemetry.sleepHour - 6.0d) / 20.0d).toFloat();
            var bedX = left + (bedT * plotW).toNumber();
            var bedY = top + ((1.0f - normalizeEnergy(sampleCurveAtHour(_telemetry.sleepHour))) * plotH).toNumber();
            if ((bedX - nowX).abs() > 26) {
                drawMoonZzzMarker(dc, bedX, bedY);
            }
        }

        // Vertical dotted alignment thread (awake mode only)
        if (!isAod) {
            dc.setColor(INK_IVORY_MUTE, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(1);
            for (var dy = nowY + 8; dy < bottom; dy += 6) {
                dc.drawLine(nowX, dy, nowX, dy + 2);
            }
        }

        // Crisp geometric node (hollow ring on day, solid pearl on night/AOD)
        if (isAod) {
            dc.setColor(INK_AOD, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(nowX, nowY, 4);
        } else if (_isNight) {
            dc.setColor(INK_IVORY, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(nowX, nowY, 5);
        } else {
            var fillCol = NODE_VENETIAN;
            if (_palette == 1) { fillCol = NODE_CELADON; }
            else if (_palette == 2) { fillCol = NODE_BURGUNDY; }
            dc.setColor(fillCol, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(nowX, nowY, 5);
            dc.setColor(INK_IVORY, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            dc.drawCircle(nowX, nowY, 5);
        }
    }

    //! Draws a delicate etched crescent moon + tiny "z" glyphs directly above the bedtime node.
    private function drawMoonZzzMarker(dc as Dc, x as Number, y as Number) as Void {
        dc.setColor(INK_IVORY, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawCircle(x, y, 3);

        // Crescent arc at (x - 4, y - 16)
        var mx = x - 4;
        var my = y - 17;
        dc.setPenWidth(2);
        dc.drawArc(mx, my, 5, Graphics.ARC_COUNTER_CLOCKWISE, 110, 320);

        // Micro "z" strokes to the upper-right of the crescent
        dc.setPenWidth(1);
        var zx = x + 3;
        var zy = y - 22;
        dc.drawLine(zx, zy, zx + 4, zy);
        dc.drawLine(zx + 4, zy, zx, zy + 4);
        dc.drawLine(zx, zy + 4, zx + 4, zy + 4);

        var z2x = x + 8;
        var z2y = y - 26;
        dc.drawLine(z2x, z2y, z2x + 3, z2y);
        dc.drawLine(z2x + 3, z2y, z2x, z2y + 3);
        dc.drawLine(z2x, z2y + 3, z2x + 3, z2y + 3);
    }

    //! AMOLED Burn-In Safe Always-On Display (<6% lit pixels, minute-shifted coordinates).
    private function drawAlwaysOnDisplay(
        dc as Dc,
        w as Number,
        h as Number,
        cx as Number,
        clockTime as System.ClockTime
    ) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        // Subtle minute-based anti-burn-in drift (-2..+2 px)
        var sx = (clockTime.min % 5) - 2;
        var sy = ((clockTime.min / 5) % 3) - 1;

        var displayHour = clockTime.hour;
        if (!System.getDeviceSettings().is24Hour) {
            displayHour = displayHour % 12;
            if (displayHour == 0) { displayHour = 12; }
        }
        var timeStr = displayHour.format("%02d") + ":" + clockTime.min.format("%02d");

        dc.setColor(INK_AOD, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + sx, (h * 0.21).toNumber() + sy, _fAod, timeStr, Graphics.TEXT_JUSTIFY_CENTER);

        // Ultra-thin 1px etched circadian curve + current node
        var rawHour = clockTime.hour.toDouble() + (clockTime.min.toDouble() / 60.0d);
        var timelineHour = (rawHour < 2.0d) ? (rawHour + 24.0d) : rawHour;
        drawDualEtchedCurve(
            dc,
            (w * 0.16).toNumber() + sx,
            (w * 0.84).toNumber() + sx,
            (h * 0.50).toNumber() + sy,
            (h * 0.67).toNumber() + sy,
            timelineHour,
            true
        );

        // Quiet Body Battery & HR footer
        var bbTxt = _telemetry.bodyBattery != null ? ("BB " + (_telemetry.bodyBattery as Number).toString()) : "NOONTIDE";
        dc.setColor(INK_AOD_DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + sx, (h * 0.74).toNumber() + sy, _fCaption, bbTxt, Graphics.TEXT_JUSTIFY_CENTER);
    }

    //! Draws a minimal etched vector weather glyph (sun, moon, cloud, rain, snow) matching the gallery line weight.
    private function drawWeatherGlyph(dc as Dc, cx as Number, cy as Number, cond as Number?, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);

        // Classify Garmin Weather.Condition enum into 4 clean minimalist glyphs
        var isRain = false;
        var isSnow = false;
        var isCloudy = false;
        if (cond != null) {
            var c = cond as Number;
            if (c == Weather.CONDITION_RAIN || c == Weather.CONDITION_LIGHT_RAIN || c == Weather.CONDITION_HEAVY_RAIN
                || c == Weather.CONDITION_SHOWERS || c == Weather.CONDITION_LIGHT_SHOWERS || c == Weather.CONDITION_HEAVY_SHOWERS
                || c == Weather.CONDITION_SCATTERED_SHOWERS || c == Weather.CONDITION_THUNDERSTORMS || c == Weather.CONDITION_SCATTERED_THUNDERSTORMS
                || c == Weather.CONDITION_DRIZZLE || c == Weather.CONDITION_CHANCE_OF_SHOWERS || c == Weather.CONDITION_CHANCE_OF_THUNDERSTORMS) {
                isRain = true;
            } else if (c == Weather.CONDITION_SNOW || c == Weather.CONDITION_LIGHT_SNOW || c == Weather.CONDITION_HEAVY_SNOW
                || c == Weather.CONDITION_RAIN_SNOW || c == Weather.CONDITION_LIGHT_RAIN_SNOW || c == Weather.CONDITION_HEAVY_RAIN_SNOW
                || c == Weather.CONDITION_SLEET || c == Weather.CONDITION_ICE || c == Weather.CONDITION_HAIL || c == Weather.CONDITION_FLURRIES) {
                isSnow = true;
            } else if (c != Weather.CONDITION_CLEAR && c != Weather.CONDITION_FAIR && c != Weather.CONDITION_PARTLY_CLEAR) {
                isCloudy = true;
            }
        }

        if (isRain || isSnow || isCloudy) {
            // Minimal etched cloud silhouette
            dc.drawCircle(cx - 2, cy - 1, 3);
            dc.drawCircle(cx + 2, cy, 2);
            dc.drawLine(cx - 5, cy + 2, cx + 5, cy + 2);
            if (isRain) {
                dc.drawLine(cx - 3, cy + 4, cx - 4, cy + 7);
                dc.drawLine(cx + 1, cy + 4, cx, cy + 7);
            } else if (isSnow) {
                dc.fillCircle(cx - 2, cy + 5, 1);
                dc.fillCircle(cx + 2, cy + 5, 1);
            }
        } else if (_isNight) {
            // Clear night crescent
            dc.setPenWidth(2);
            dc.drawArc(cx, cy, 4, Graphics.ARC_COUNTER_CLOCKWISE, 105, 325);
        } else {
            // Clear day sun: delicate circle + 4 cardinal micro-rays
            dc.drawCircle(cx, cy, 3);
            dc.drawLine(cx, cy - 6, cx, cy - 5);
            dc.drawLine(cx, cy + 5, cx, cy + 6);
            dc.drawLine(cx - 6, cy, cx - 5, cy);
            dc.drawLine(cx + 5, cy, cx + 6, cy);
        }
    }

    private function normalizeEnergy(e as Float) as Float {
        var n = (e - 0.11f) / 0.84f;
        if (n < 0.0f) { return 0.0f; }
        if (n > 1.0f) { return 1.0f; }
        return n;
    }

    private function sampleCurveAtHour(hour as Double) as Float {
        if (_circadianCurve.size() != 41) { return 0.65f; }
        var idxF = ((hour - 6.0d) * 2.0d).toFloat();
        if (idxF <= 0.0f) { return _circadianCurve[0]; }
        if (idxF >= 40.0f) { return _circadianCurve[40]; }
        var lo = idxF.toNumber();
        var hi = lo + 1;
        if (hi > 40) { hi = 40; }
        var frac = idxF - lo.toFloat();
        return _circadianCurve[lo] + (_circadianCurve[hi] - _circadianCurve[lo]) * frac;
    }

    private function formatSteps(steps as Number) as String {
        if (steps >= 1000) {
            var k = steps / 1000;
            var rem = steps % 1000;
            return k.toString() + "," + rem.format("%03d") + " STP";
        }
        return steps.toString() + " STP";
    }

    private function formatDistance(distCm as Number) as String {
        var useStatute = (System.getDeviceSettings().distanceUnits == System.UNIT_STATUTE);
        var val = useStatute ? (distCm.toFloat() / 160934.4f) : (distCm.toFloat() / 100000.0f);
        var unit = useStatute ? " MI" : " KM";
        return val.format("%.1f") + unit;
    }
}
