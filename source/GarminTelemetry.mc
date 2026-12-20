import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Lang;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.UserProfile;
import Toybox.Weather;

//! Lightweight, memory-safe snapshot of Garmin Forerunner 965 live telemetry & history.
class GarminTelemetrySnapshot {
    public var wakeHour as Double = 6.75d;
    public var sleepHour as Double = 23.0d;
    public var bodyBattery as Number? = null;
    public var stress as Number? = null;
    public var heartRate as Number? = null;
    public var steps as Number = 0;
    public var calories as Number? = null;
    public var distanceCm as Number = 0;
    public var watchBattery as Number = 100;
    public var weatherTempC as Number? = null;
    public var weatherCondition as Number? = null;
    //! Downsampled Body Battery history points as pairs [hourFloat (6..26), bbValue (0..100)]
    public var bbHours as Array<Float> = new Array<Float>[0];
    public var bbValues as Array<Float> = new Array<Float>[0];
}

module GarminTelemetry {
    function capture(nowMoment as Time.Moment, clockTime as System.ClockTime) as GarminTelemetrySnapshot {
        var snap = new GarminTelemetrySnapshot();

        // 1. Watch battery %
        var sysStats = System.getSystemStats();
        snap.watchBattery = sysStats.battery.toNumber();

        // 2. Configured sleep / wake schedule from UserProfile
        if (Toybox has :UserProfile) {
            try {
                var prof = UserProfile.getProfile();
                if (prof != null) {
                    if (prof.wakeTime != null) {
                        var wSec = (prof.wakeTime as Time.Duration).value();
                        var wh = wSec.toDouble() / 3600.0d;
                        if (wh >= 3.5d && wh <= 12.0d) {
                            snap.wakeHour = wh;
                        }
                    }
                    if (prof.sleepTime != null) {
                        var sSec = (prof.sleepTime as Time.Duration).value();
                        var sh = sSec.toDouble() / 3600.0d;
                        if (sh < 5.0d) { sh += 24.0d; }
                        if (sh >= 19.0d && sh <= 26.0d) {
                            snap.sleepHour = sh;
                        }
                    }
                }
            } catch (ex) {
                // Keep defaults
            }
        }

        // 3. Steps, calories, distance & live stress from ActivityMonitor
        var amInfo = ActivityMonitor.getInfo();
        if (amInfo != null) {
            if (amInfo.steps != null) {
                snap.steps = amInfo.steps as Number;
            }
            if ((amInfo has :calories) && amInfo.calories != null) {
                snap.calories = amInfo.calories as Number;
            }
            if ((amInfo has :distance) && amInfo.distance != null) {
                snap.distanceCm = amInfo.distance as Number;
            }
            if ((amInfo has :stressScore) && amInfo.stressScore != null) {
                var sc = amInfo.stressScore as Number;
                if (sc >= 0 && sc <= 100) {
                    snap.stress = sc;
                }
            }
        }

        // 4. Heart rate: ActivityInfo live HR -> ActivityMonitor history fallback
        var actInfo = Activity.getActivityInfo();
        if (actInfo != null && actInfo.currentHeartRate != null) {
            snap.heartRate = actInfo.currentHeartRate as Number;
        }
        if (snap.heartRate == null && (ActivityMonitor has :getHeartRateHistory)) {
            var hrIter = ActivityMonitor.getHeartRateHistory(1, true);
            var hrSample = hrIter.next();
            if (hrSample != null && hrSample.heartRate != ActivityMonitor.INVALID_HR_SAMPLE) {
                snap.heartRate = hrSample.heartRate;
            }
        }

        // 5. Fallback Stress from SensorHistory if ActivityMonitor didn't report it
        if (snap.stress == null && (Toybox has :SensorHistory) && (SensorHistory has :getStressHistory)) {
            try {
                var sIter = SensorHistory.getStressHistory({
                    :period => 2,
                    :order => SensorHistory.ORDER_NEWEST_FIRST
                });
                var sSample = sIter.next();
                while (sSample != null) {
                    if (sSample.data != null) {
                        var sv = (sSample.data as Numeric).toNumber();
                        if (sv >= 0 && sv <= 100) {
                            snap.stress = sv;
                            break;
                        }
                    }
                    sSample = sIter.next();
                }
            } catch (ex) {
            }
        }

        // 6. Body Battery live reading + historical series mapped onto 06:00 .. 02:00 active window
        if ((Toybox has :SensorHistory) && (SensorHistory has :getBodyBatteryHistory)) {
            try {
                // Compute today's 00:00 local midnight epoch in seconds
                var nowSec = nowMoment.value();
                var secSinceMidnight = clockTime.hour * 3600 + clockTime.min * 60 + clockTime.sec;
                var midnightSec = nowSec - secSinceMidnight;
                // If it's after midnight but before 02:00, anchor to yesterday's active rhythm day
                if (clockTime.hour < 2) {
                    midnightSec -= 86400;
                }

                var bbIter = SensorHistory.getBodyBatteryHistory({
                    :period => new Time.Duration(18 * 3600),
                    :order => SensorHistory.ORDER_OLDEST_FIRST
                });

                var rawHours = new Array<Float>[0];
                var rawVals = new Array<Float>[0];
                var lastBucket = -999;

                var sample = bbIter.next();
                while (sample != null) {
                    if (sample.data != null && sample.when != null) {
                        var val = (sample.data as Numeric).toFloat();
                        if (val >= 0.0f && val <= 100.0f) {
                            snap.bodyBattery = val.toNumber();
                            var hFloat = ((sample.when as Time.Moment).value() - midnightSec).toFloat() / 3600.0f;
                            if (hFloat >= 6.0f && hFloat <= 26.0f) {
                                // Downsample to 30-min buckets (max ~40 points) to keep heap tiny & rendering crisp
                                var bucket = (hFloat * 2.0f).toNumber();
                                if (bucket != lastBucket) {
                                    rawHours.add(hFloat);
                                    rawVals.add(val);
                                    lastBucket = bucket;
                                } else if (rawVals.size() > 0) {
                                    // Keep the freshest value inside the current bucket
                                    rawHours[rawHours.size() - 1] = hFloat;
                                    rawVals[rawVals.size() - 1] = val;
                                }
                            }
                        }
                    }
                    sample = bbIter.next();
                }

                snap.bbHours = rawHours;
                snap.bbValues = rawVals;
            } catch (ex) {
            }
        }

        // 7. Live Weather temperature (Celsius) & condition code from Toybox.Weather
        if (Toybox has :Weather) {
            try {
                var wCond = Weather.getCurrentConditions();
                if (wCond != null) {
                    if (wCond.temperature != null) {
                        snap.weatherTempC = (wCond.temperature as Numeric).toNumber();
                    }
                    if (wCond.condition != null) {
                        snap.weatherCondition = wCond.condition as Number;
                    }
                }
            } catch (ex) {
            }
        }

        return snap;
    }
}
