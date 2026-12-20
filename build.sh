#!/usr/bin/env bash
set -euo pipefail

DEVICE="${1:-fr965}"
ROOT="$(cd "$(dirname "$0")" && pwd)"
source "$HOME/Library/Application Support/Garmin/ConnectIQ/env.sh"

KEY="$HOME/Library/Application Support/Garmin/ConnectIQ/Keys/developer_key.der"
OUT_DIR="$ROOT/bin"
mkdir -p "$OUT_DIR"

echo "Building Noontide Watch Face for ${DEVICE}..."
monkeyc \
  -d "$DEVICE" \
  -f "$ROOT/monkey.jungle" \
  -o "$OUT_DIR/Noontide-${DEVICE}.prg" \
  -y "$KEY" \
  -w \
  -l 3 \
  -r \
  -O 2

echo "Built: $OUT_DIR/Noontide-${DEVICE}.prg"
echo "Simulate: monkeydo \"$OUT_DIR/Noontide-${DEVICE}.prg\" ${DEVICE}"
