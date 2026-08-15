#!/bin/bash
# Validate source, bundles, signatures, and optionally the launcher lifecycle.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
MAIN_APP="$ROOT_DIR/DeepSeek Harness.app"
STOP_APP="$ROOT_DIR/DSH Stop.app"
RUN_INTEGRATION=0

if [ "${1:-}" = "--integration" ]; then
  RUN_INTEGRATION=1
elif [ "$#" -gt 0 ]; then
  echo "usage: $0 [--integration]" >&2
  exit 2
fi

for command_name in bash node clang plutil codesign file cmp ditto xattr; do
  command -v "$command_name" >/dev/null 2>&1 || {
    echo "error: required command not found: $command_name" >&2
    exit 1
  }
done

bash -n "$ROOT_DIR/dsh-app.sh" "$ROOT_DIR/dsh-stop.sh" \
  "$ROOT_DIR/tests/fake-dsh.sh" "$ROOT_DIR/scripts/build.sh"
node --check "$ROOT_DIR/dsh-idle-exit.mjs"
plutil -lint "$ROOT_DIR/native-Info.plist" "$MAIN_APP/Contents/Info.plist" \
  "$STOP_APP/Contents/Info.plist" >/dev/null

cmp "$ROOT_DIR/dsh-app.sh" "$MAIN_APP/Contents/Resources/dsh-app.sh"
cmp "$ROOT_DIR/dsh-idle-exit.mjs" "$MAIN_APP/Contents/Resources/dsh-idle-exit.mjs"
cmp "$ROOT_DIR/native-Info.plist" "$MAIN_APP/Contents/Info.plist"

TEMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dsh-check.XXXXXX")"
TEST_STATE=""
cleanup() {
  if [ -n "$TEST_STATE" ] && [ -f "$TEST_STATE/dsh-web.pid" ]; then
    TEST_PID="$(tr -d '[:space:]' < "$TEST_STATE/dsh-web.pid" 2>/dev/null || true)"
    case "$TEST_PID" in
      ''|*[!0-9]*) ;;
      *) kill "$TEST_PID" 2>/dev/null || true ;;
    esac
  fi
  rm -rf "$TEMP_DIR"
  if [ -n "$TEST_STATE" ]; then
    rm -rf "$TEST_STATE"
  fi
}
trap cleanup EXIT INT TERM

clang -Wall -Wextra -Werror "$ROOT_DIR/stop.c" -o "$TEMP_DIR/stop"
clang -Wall -Wextra -Werror -framework Cocoa -framework WebKit \
  "$ROOT_DIR/native-app.m" -o "$TEMP_DIR/app_mode_loader"

file "$MAIN_APP/Contents/MacOS/app_mode_loader" | grep -q '2 architectures'
file "$STOP_APP/Contents/MacOS/stop" | grep -q '2 architectures'

ditto "$MAIN_APP" "$TEMP_DIR/DeepSeek Harness.app"
ditto "$STOP_APP" "$TEMP_DIR/DSH Stop.app"
xattr -cr "$TEMP_DIR/DeepSeek Harness.app" "$TEMP_DIR/DSH Stop.app"
codesign --verify --deep --strict --verbose=2 "$TEMP_DIR/DeepSeek Harness.app"
codesign --verify --deep --strict --verbose=2 "$TEMP_DIR/DSH Stop.app"

if [ "$RUN_INTEGRATION" -eq 1 ]; then
  for command_name in curl lsof python3; do
    command -v "$command_name" >/dev/null 2>&1 || {
      echo "error: integration test requires $command_name" >&2
      exit 1
    }
  done

  TEST_STATE="$(mktemp -d "${TMPDIR:-/tmp}/dsh-state.XXXXXX")"
  TEST_PORT="$(node -e 'const net=require("net");const s=net.createServer();s.listen(0,"127.0.0.1",()=>{console.log(s.address().port);s.close();});')"
  DSH_STATE_DIR="$TEST_STATE" DSH_MODE=persist DSH_PORT="$TEST_PORT" \
    DSH_CMD_OVERRIDE="$ROOT_DIR/tests/fake-dsh.sh" "$ROOT_DIR/dsh-app.sh"
  curl -sf --max-time 2 "http://127.0.0.1:$TEST_PORT/" >/dev/null
  DSH_STATE_DIR="$TEST_STATE" DSH_MODE=persist "$ROOT_DIR/dsh-stop.sh"
  if curl -sf --max-time 1 "http://127.0.0.1:$TEST_PORT/" >/dev/null 2>&1; then
    echo "error: integration test server is still running" >&2
    exit 1
  fi
fi

echo "check: pass"
