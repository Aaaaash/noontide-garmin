#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
source "$HOME/Library/Application Support/Garmin/ConnectIQ/env.sh"

KEY="$HOME/Library/Application Support/Garmin/ConnectIQ/Keys/developer_key.der"
OUT_DIR="$ROOT/bin"
mkdir -p "$OUT_DIR"

echo "Building Noontide Watch Face for Forerunner 965 (fr965)..."
monkeyc \
  -d fr965 \
  -f "$ROOT/monkey.jungle" \
  -o "$OUT_DIR/Noontide-fr965.prg" \
  -y "$KEY" \
  -w \
  -l 3 \
  -r \
  -O 2

echo "Built: $OUT_DIR/Noontide-fr965.prg"
echo "To test in Simulator: connectiq & sleep 2 && monkeydo \"$OUT_DIR/Noontide-fr965.prg\" fr965"
echo "To sideload on Forerunner 965: copy $OUT_DIR/Noontide-fr965.prg to GARMIN/APPS/ on your watch via USB (or Android File Transfer / OpenMTP on Mac)."
