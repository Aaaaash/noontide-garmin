# Noontide (昼汐) — Garmin AMOLED Watch Face

Gallery-grade **Rothko × Turner** oil-on-linen watch face for **Garmin round AMOLED watches** (`454×454`, `416×416`, `390×390`, `360×360`), fusing Noontide's 24-hour Borbély Two-Process circadian energy curve with real-time Garmin Body Battery, Heart Rate, Stress, Calories, Steps, Distance, and Weather.

<p align="center">
  <img src="docs/preview-themes.png" alt="Noontide Garmin Watch Face Palettes, Nocturne and AOD Preview" width="760" />
</p>

## Supported Devices
Includes native resolution oil-canvas sets and proportional vector typography across **33 Garmin AMOLED models**:
- **454 × 454**: Forerunner 965 / 970 / 570 (47mm), fēnix 8 / 8 Pro / 9 (47mm), epix Pro (51mm), Venu 3 / 4 (45mm), MARQ (Gen 3), Approach S70 (47mm), Descent Mk3 (51mm)
- **416 × 416**: Forerunner 265, fēnix 8 / 9 (43mm) / E, epix (Gen 2) / epix Pro (47mm), Venu 2 / 2 Plus, Instinct 3 AMOLED (50mm)
- **390 × 390**: Forerunner 165 / 165 Music / 570 (42mm), epix Pro (42mm), Venu 3S / 4 (41mm), vívoactive 5 / 6, MARQ (Gen 2), Instinct 3 AMOLED (45mm)
- **360 × 360**: Forerunner 265S, Venu 2S

## Features
- **Dual-Curve Etched Instrument (Mode C)**:
  - **Solid ivory curve**: 24-hour Borbély circadian alertness wave (`06:00–02:00`), anchored to your Garmin `UserProfile` wake/sleep schedule and dynamically calibrated by live Body Battery & Stress.
  - **Dashed gold curve**: Real historical Garmin Body Battery readings (`SensorHistory.getBodyBatteryHistory`) plotted directly onto the same time axis.
  - **Vector `☾zz` bedtime marker**: Anchored at your configured bedtime on the curve.
- **3 Gallery Oil Palettes + On-Watch Customize Menu**:
  - **Venetian Ochre × Prussian Blue** (`威尼斯赭`)
  - **Monet Celadon & Sea-Pine** (`莫奈青瓷`)
  - **Rothko Burgundy & Smoked Plum** (`罗斯科酒红`)
  - Long-press **UP → Watch Face → Customize** directly on the watch to switch palette, day/night mode, curve mode, weather, and bedtime icon—even when sideloaded via USB.
- **Live Weather & Solar Auto Day/Night**: Minimal etched vector weather glyph + temperature (`Toybox.Weather`) and GPS sunrise/sunset auto-switching with offline NOAA fallback.
- **AMOLED Burn-In Safe AOD**: Pure `#000000` canvas, `<6%` lit pixels, minute-based pixel drift, ~`19 KB` RAM footprint.

## Build & Sideload
1. Install Garmin Connect IQ SDK + your target device pack via Connect IQ SDK Manager.
2. Build for any supported device (defaults to `fr965`):
   ```bash
   ./build.sh fr965      # or fr265, fenix847mm, venu3, fr165, fr265s ...
   ```
3. **Preview in Connect IQ Simulator**:
   ```bash
   source "$HOME/Library/Application Support/Garmin/ConnectIQ/env.sh"
   connectiq &
   sleep 2
   monkeydo ./bin/Noontide-fr965.prg fr965
   ```
4. **Sideload on macOS via USB (`libmtp`)**:
   ```bash
   brew install libmtp
   APPS_ID=$(mtp-folders 2>/dev/null | awk '$2=="Apps"{print $1; exit}')
   mtp-sendfile ./bin/Noontide-fr965.prg "$APPS_ID"
   ```
   Disconnect USB, then long-press **UP → Watch Face** and select **Noontide / 昼汐**.
