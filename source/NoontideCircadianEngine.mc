import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Weather;

//! Borbely Two-Process circadian energy engine dynamically coupled to Garmin Body Battery & Stress,
//! plus GPS-first / offline-NOAA solar sunrise-sunset nightfall resolver.
module NoontideCircadianEngine {
    const EULER_E = 2.718281828459045d;

    function expD(x as Double) as Double {
        if (x < -20.0d) { return 0.0d; }
        if (x > 20.0d) { return 485165195.0d; }
        return Math.pow(EULER_E, x).toDouble();
    }

    function tanhD(x as Double) as Double {
        var cx = x;
        if (cx > 6.0d) { return 1.0d; }
        if (cx < -6.0d) { return -1.0d; }
        var e2x = expD(2.0d * cx);
        return (e2x - 1.0d) / (e2x + 1.0d);
    }

    function clampD(v as Double, lo as Double, hi as Double) as Double {
        if (v < lo) { return lo; }
        if (v > hi) { return hi; }
        return v;
    }

    //! Derives a readiness modifier (-0.30 .. +0.08) and afternoon drain slope (0.0 .. 0.12)
    //! from live Garmin Body Battery and Stress relative to the expected diurnal battery curve.
    function computeGarminModifiers(
        nowHour as Double,
        wakeHour as Double,
        bodyBattery as Number?,
        stress as Number?
    ) as Array<Double> {
        var readinessMod = 0.0d;
        var exertionDrain = 0.0d;

        if (bodyBattery != null) {
            var tau = clampD(nowHour - wakeHour, 0.0d, 20.0d);
            // Expected well-rested Garmin Body Battery trajectory: ~92 at wake -> ~26 after 16h
            var expectedBB = 92.0d * expD(-tau / 13.0d);
            var delta = (bodyBattery.toDouble() - expectedBB) / 100.0d;
            if (delta < -0.04d) {
                readinessMod = clampD(delta * 0.72d, -0.30d, 0.0d);
            } else if (delta > 0.06d) {
                readinessMod = clampD((delta - 0.06d) * 0.30d, 0.0d, 0.08d);
            }
        }

        if (stress != null && stress > 40) {
            var sFrac = clampD((stress.toDouble() - 40.0d) / 55.0d, 0.0d, 1.0d);
            exertionDrain = 0.11d * sFrac;
            if (stress > 65) {
                readinessMod = clampD(readinessMod - 0.05d * sFrac, -0.32d, 0.08d);
            }
        }

        return [readinessMod, exertionDrain];
    }

    //! Evaluates Borbely Two-Process energy (0.11 .. 0.95) at clock hour `hour` (6.0 .. 26.0).
    function evaluateEnergy(
        hour as Double,
        wakeHour as Double,
        readinessMod as Double,
        exertionDrainRate as Double
    ) as Double {
        var tau = clampD(hour - wakeHour, -3.0d, 22.0d);

        // Process S: homeostatic sleep pressure anchored to wake hour + Garmin strain penalty
        var strainPenalty = (readinessMod < 0.0d) ? (-readinessMod * 0.55d) : 0.0d;
        var s0 = clampD(0.10d + strainPenalty, 0.08d, 0.55d);
        var awakeRamp = 1.0d / (1.0d + expD(-tau * 1.4d));
        var posTau = (tau + 0.5d > 0.0d) ? (tau + 0.5d) : 0.0d;
        var processS = s0 + (1.0d - s0) * (1.0d - expD(-posTau / 18.5d)) * awakeRamp;

        // Progressive daytime stress/exertion drain
        var exProgress = clampD((tau - 2.0d) / 11.0d, 0.0d, 1.0d);
        var exDrain = exertionDrainRate * exProgress;

        // Process C: endogenous circadian alertness wave (morning peak, afternoon dip, evening lift, melatonin decline)
        var primary = 0.30d * Math.sin(2.0d * Math.PI * (tau - 0.6d) / 24.0d);
        var dipArg = (tau - 7.8d) / 2.1d;
        var dipDipole = -0.11d * expD(-(dipArg * dipArg));
        var eveArg = (tau - 11.4d) / 2.3d;
        var eveningLift = 0.09d * expD(-(eveArg * eveArg));
        var preWakeDip = -0.18d * (1.0d - awakeRamp);
        var melatoninWave = -0.22d / (1.0d + expD(-(tau - 15.8d) * 0.72d));

        var processC = 0.58d + primary + dipDipole + eveningLift + preWakeDip + melatoninWave;

        var raw = processC - 0.38d * processS + 0.24d + readinessMod - exDrain;
        var centered = (raw - 0.52d) / 0.44d;
        var smooth = 0.52d + 0.41d * tanhD(centered);
        return clampD(smooth, 0.11d, 0.95d);
    }

    //! Builds 41 normalized samples across 06:00 .. 02:00 (+1 day) at 30-min intervals.
    function buildDailyCurve(
        wakeHour as Double,
        nowHour as Double,
        bodyBattery as Number?,
        stress as Number?
    ) as Array<Float> {
        var mods = computeGarminModifiers(nowHour, wakeHour, bodyBattery, stress);
        var readinessMod = mods[0];
        var drainRate = mods[1];

        var samples = new Array<Float>[41];
        for (var i = 0; i < 41; i++) {
            var h = 6.0d + (i.toDouble() * 0.5d);
            var e = evaluateEnergy(h, wakeHour, readinessMod, drainRate);
            samples[i] = e.toFloat();
        }
        return samples;
    }

    //! Returns a short phase code (0..5) for the current hour relative to wake & sleep schedule.
    function phaseCode(nowHour as Double, wakeHour as Double, sleepHour as Double) as Number {
        var tau = nowHour - wakeHour;
        if (nowHour >= sleepHour - 0.75d || nowHour < 4.5d) { return 5; } // BEDTIME
        if (tau < 2.0d) { return 0; }                                     // MORNING RISE
        if (tau < 7.0d) { return 1; }                                     // MORNING PEAK
        if (tau < 9.25d) { return 2; }                                    // AFTERNOON DIP
        if (tau < 12.75d) { return 3; }                                   // EVENING LIFT
        return 4;                                                         // WIND DOWN
    }

    //! Resolves local [sunriseHour, nightfallHour] using Garmin Weather GPS coordinates when available,
    //! falling back cleanly to offline NOAA solar approximation from system timezone offset.
    function resolveSolarWindow(nowMoment as Time.Moment, clockTime as System.ClockTime) as Array<Double> {
        // 1. Try true GPS sunrise/sunset from Toybox.Weather
        if (Toybox has :Weather) {
            try {
                var cond = Weather.getCurrentConditions();
                if (cond != null && cond.observationLocationPosition != null) {
                    var loc = cond.observationLocationPosition as Position.Location;
                    var sr = Weather.getSunrise(loc, nowMoment);
                    var ss = Weather.getSunset(loc, nowMoment);
                    if (sr != null && ss != null) {
                        var srInfo = Gregorian.info(sr as Time.Moment, Time.FORMAT_SHORT);
                        var ssInfo = Gregorian.info(ss as Time.Moment, Time.FORMAT_SHORT);
                        var srH = srInfo.hour.toDouble() + (srInfo.min.toDouble() / 60.0d);
                        // Civil dusk is ~28 min after apparent sunset
                        var nfH = clampD(ssInfo.hour.toDouble() + (ssInfo.min.toDouble() / 60.0d) + 0.45d, 16.75d, 21.5d);
                        return [clampD(srH, 4.5d, 8.5d), nfH];
                    }
                }
            } catch (ex) {
                // Fall through to offline NOAA estimate
            }
        }

        // 2. Offline NOAA approximation from timezone meridian & calendar day of year
        var info = Gregorian.info(nowMoment, Time.FORMAT_SHORT);
        var monthNum = (info.month instanceof Number) ? (info.month as Number) : 6;
        var dayOfYear = ((monthNum - 1).toDouble() * 30.44d + info.day.toDouble());
        var gamma = (2.0d * Math.PI / 365.0d) * (dayOfYear - 1.0d);
        var decl = 0.006918d - 0.399912d * Math.cos(gamma) + 0.070257d * Math.sin(gamma)
            - 0.006758d * Math.cos(2.0d * gamma) + 0.000907d * Math.sin(2.0d * gamma);
        var latRad = 34.0d * Math.PI / 180.0d;
        var cosRiseRaw = (Math.cos(90.833d * Math.PI / 180.0d) / (Math.cos(latRad) * Math.cos(decl)))
            - Math.tan(latRad) * Math.tan(decl);
        var cosRise = clampD(cosRiseRaw.toDouble(), -0.98d, 0.98d);
        var haDeg = Math.acos(cosRise) * 180.0d / Math.PI;
        var srEst = clampD(12.0d - (haDeg / 15.0d), 4.5d, 8.5d);
        var nfEst = clampD(12.0d + (haDeg / 15.0d) + 0.45d, 16.75d, 21.5d);
        return [srEst, nfEst];
    }
}
