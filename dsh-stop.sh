#!/bin/bash
# Stops the DSH server recorded by the DeepSeek Harness launcher.

set -u

export PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"

STATE_DIR="${DSH_STATE_DIR:-$HOME/.dsh}"
PIDFILE="${DSH_PIDFILE:-$STATE_DIR/dsh-web.pid}"
PORTFILE="${DSH_PORTFILE:-$STATE_DIR/dsh-web.port}"
PORT="${DSH_PORT:-}"

if [ -z "$PORT" ] && [ -f "$PORTFILE" ]; then
  PORT="$(tr -d '[:space:]' < "$PORTFILE" 2>/dev/null)"
fi

case "$PORT" in
  ''|*[!0-9]*) PORT="" ;;
esac
if [ -n "$PORT" ] && { [ "$PORT" -lt 1 ] || [ "$PORT" -gt 65535 ]; }; then
  PORT=""
fi

TARGET=""
if [ -n "$PORT" ] && [ -f "$PIDFILE" ]; then
  PID="$(tr -d '[:space:]' < "$PIDFILE" 2>/dev/null)"
  if [ -n "$PID" ] && kill -0 "$PID" 2>/dev/null && \
     lsof -nP -iTCP:"$PORT" -sTCP:LISTEN 2>/dev/null | awk 'NR>1{print $2}' | grep -qx "$PID"; then
    TARGET="$PID"
  fi
fi

if [ -n "$TARGET" ]; then
  kill "$TARGET" 2>/dev/null
  rm -f "$PIDFILE" "$PORTFILE"
  for _ in 1 2 3 4 5; do
    kill -0 "$TARGET" 2>/dev/null || break
    sleep 1
  done
  if kill -0 "$TARGET" 2>/dev/null; then
    osascript -e 'display notification "DSH 服务器未能停止" with title "DSH Stop"' 2>/dev/null
    exit 1
  fi
  osascript -e 'display notification "DSH 服务器已停止" with title "DSH Stop"' 2>/dev/null
else
  rm -f "$PIDFILE" "$PORTFILE"
  osascript -e 'display notification "未找到由 DeepSeek Harness 启动的 DSH 服务" with title "DSH Stop"' 2>/dev/null
fi

exit 0
