# Noontide Watch Face for Garmin Forerunner 965 (`fr965`)

Gallery-grade **Rothko × Turner** oil-on-linen watch face for **Garmin Forerunner 965 (454×454 AMOLED)**, pairing the Noontide 24-hour Borbély Two-Process circadian energy wave with real-time Garmin Body Battery history.

## Features
- **Dual-Curve Etched Instrument (Mode C)**:
  - **Solid ivory curve**: 24-hour Borbély circadian alertness wave (`06:00–02:00`), anchored to your Garmin `UserProfile` wake/sleep schedule and dynamically compressed/steepened by live Body Battery & Stress.
  - **Dashed amber curve**: Real historical Garmin Body Battery readings (`SensorHistory.getBodyBatteryHistory`) plotted directly onto the same time axis.
  - **Vector `moon.zzz` marker**: Anchored at your configured bedtime on the curve.
- **3 Gallery Oil Palettes** (switchable in Garmin Connect IQ settings):
  - Venetian Ochre × Prussian Blue
  - Monet Celadon & Sea-Pine
  - Rothko Burgundy & Smoked Plum
- **Solar Auto Day/Night**: Uses `Toybox.Weather` GPS sunrise/sunset with offline NOAA fallback.
- **AMOLED Burn-In Safe AOD**: Pure `#000000` canvas, `<6%` lit pixels, minute-based pixel drift.

## Build & Sideload onto Forerunner 965
1. Open `/Applications/SdkManager.app` (Garmin Connect IQ SDK Manager) → **Devices** tab → download **Forerunner 965** (`fr965`).
2. Run:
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
4. **Install directly on your Forerunner 965 via USB**:
   Copy `bin/Noontide-fr965.prg` into `GARMIN/APPS/` on the watch (using OpenMTP / Android File Transfer on macOS), disconnect USB, and select **Noontide / 昼汐** in Watch Faces.
