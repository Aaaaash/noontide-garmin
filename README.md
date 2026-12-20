# Noontide (昼汐) — Garmin Forerunner 965 Watch Face

Gallery-grade **Rothko × Turner** oil-on-linen watch face for **Garmin Forerunner 965 (454×454 AMOLED)**, fusing Noontide's 24-hour Borbély Two-Process circadian energy curve with real-time Garmin Body Battery, Stress, Heart Rate, and Weather.

<p align="center">
  <img src="docs/preview-themes.png" alt="Noontide Forerunner 965 Palettes, Nocturne and AOD Preview" width="760" />
</p>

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

## Build & Sideload onto Forerunner 965
1. Install Garmin Connect IQ SDK + **Forerunner 965 (`fr965`)** device pack via Connect IQ SDK Manager.
2. Build the Release `.prg`:
   ```bash
   ./build.sh
   ```
3. **Preview in Connect IQ Simulator**:
   ```bash
   source "$HOME/Library/Application Support/Garmin/ConnectIQ/env.sh"
   connectiq &
   sleep 2
   monkeydo ./bin/Noontide-fr965.prg fr965
   ```
4. **Sideload to Forerunner 965 on macOS via USB (`libmtp`)**:
   ```bash
   brew install libmtp
   APPS_ID=$(mtp-folders 2>/dev/null | awk '$2=="Apps"{print $1; exit}')
   mtp-sendfile ./bin/Noontide-fr965.prg "$APPS_ID"
   ```
   Disconnect USB, then long-press **UP → Watch Face** and select **Noontide / 昼汐**.
