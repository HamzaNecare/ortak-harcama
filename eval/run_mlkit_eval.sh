#!/usr/bin/env bash
# Veri setini bağlı cihazda (emülatör veya USB telefon) ML Kit ile okur ve değerlendirir.
#
#   bash eval/run_mlkit_eval.sh                 # ilk bağlı cihaz, dataset/images + dataset/labels
#   bash eval/run_mlkit_eval.sh emulator-5554
#   IMAGES=... LABELS=... RUN=deneme bash eval/run_mlkit_eval.sh
#
# Çıktılar: eval/ocr/<RUN>/*.json (ham OCR), eval/results/<RUN>.json (rapor)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ADB="${ADB:-adb}"
command -v "$ADB" >/dev/null || ADB="${ANDROID_HOME:-D:/dev/android-sdk}/platform-tools/adb.exe"

DEVICE="${1:-$("$ADB" devices | awk 'NR>1 && $2=="device" {print $1; exit}')}"
[ -n "$DEVICE" ] || { echo "Bağlı cihaz yok."; exit 1; }
MODEL="$("$ADB" -s "$DEVICE" shell getprop ro.product.model | tr -d '\r' | tr ' ' '_')"

IMAGES="$(cd "${IMAGES:-$ROOT/dataset/images}" && pwd)"
LABELS="$(cd "${LABELS:-$ROOT/dataset/labels}" && pwd)"
RUN="${RUN:-mlkit-$MODEL}"
PORT="${PORT:-8765}"
OUT="$ROOT/eval/ocr/$RUN"

echo "Cihaz: $DEVICE ($MODEL)  |  Görüntüler: $IMAGES  |  Çıktı: $OUT"
python "$ROOT/eval/ocr_eval_server.py" --images "$IMAGES" --out "$OUT" --port "$PORT" &
SERVER=$!
trap 'kill $SERVER 2>/dev/null || true; "$ADB" -s "$DEVICE" reverse --remove tcp:$PORT 2>/dev/null || true' EXIT
sleep 1
"$ADB" -s "$DEVICE" reverse "tcp:$PORT" "tcp:$PORT"

(cd "$ROOT/app" && flutter test integration_test/ocr_dataset_dump_test.dart -d "$DEVICE" \
  --dart-define=EVAL_SERVER="http://127.0.0.1:$PORT")

(cd "$ROOT/packages/receipt_parser" && dart run bin/evaluate.dart \
  --ocr "$OUT" --labels "$LABELS" --out "$ROOT/eval/results/$RUN.json")
