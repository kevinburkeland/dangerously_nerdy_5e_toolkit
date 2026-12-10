#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )"
ROOT_DIR="$( cd "$SCRIPT_DIR/.." &> /dev/null && pwd )"

BOOT_SMOKE_PORT="${BOOT_SMOKE_PORT:-18765}"
SERVER_WAIT_SECONDS=15
CHECK_NAME="boot smoke: home screen shows and no failure page"

BUILD_DIR="${1:-${BOOT_SMOKE_BUILD_DIR:-$ROOT_DIR/build/web}}"
FAILURE_DIR="${2:-${BOOT_SMOKE_FAILURE_DIR:-$ROOT_DIR/build/boot_smoke_failure}}"

if [ ! -f "$BUILD_DIR/index.html" ]; then
  echo "FAIL: $CHECK_NAME: missing $BUILD_DIR/index.html (run ./scripts/build_web.sh first)"
  exit 1
fi

python3 -I -m http.server "$BOOT_SMOKE_PORT" --bind 127.0.0.1 --directory "$BUILD_DIR" > /dev/null 2>&1 &
SERVER_PID=$!

cleanup() {
  kill "$SERVER_PID" 2>/dev/null || true
  wait "$SERVER_PID" 2>/dev/null || true
}
trap cleanup EXIT

SERVER_URL="http://127.0.0.1:$BOOT_SMOKE_PORT/index.html"
READY=0
for _ in $(seq 1 "$SERVER_WAIT_SECONDS"); do
  if python3 -I -c "import urllib.request; urllib.request.urlopen('$SERVER_URL', timeout=1).read(1)" 2>/dev/null; then
    READY=1
    break
  fi
  sleep 1
done

if [ "$READY" -ne 1 ]; then
  echo "FAIL: $CHECK_NAME: local server at $SERVER_URL did not answer within ${SERVER_WAIT_SECONDS}s"
  exit 1
fi

set +e
node "$ROOT_DIR/firestore_rules_test/boot_smoke.mjs" "http://127.0.0.1:$BOOT_SMOKE_PORT/" "$BUILD_DIR" "$FAILURE_DIR"
STATUS=$?
set -e
exit "$STATUS"
