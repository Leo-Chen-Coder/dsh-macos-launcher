#!/bin/bash
# Starts the local DSH web service for the native DeepSeek Harness wrapper.
# This file is also copied into the app bundle's Contents/Resources directory.

set -u

export PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
case "$SCRIPT_DIR" in
  */Contents/Resources) DEFAULT_WORKSPACE="$(cd "$SCRIPT_DIR/../../.." && pwd)" ;;
  *) DEFAULT_WORKSPACE="$SCRIPT_DIR" ;;
esac

WORKSPACE="${DSH_WORKSPACE:-$DEFAULT_WORKSPACE}"
STATE_DIR="${DSH_STATE_DIR:-$HOME/.dsh}"
LOG="${DSH_LOG:-$STATE_DIR/dsh-web.log}"
PIDFILE="${DSH_PIDFILE:-$STATE_DIR/dsh-web.pid}"
PORTFILE="${DSH_PORTFILE:-$STATE_DIR/dsh-web.port}"
PATCH_FILE="$STATE_DIR/dsh-idle.patch.yml"
PLUGIN_PATH="$SCRIPT_DIR/dsh-idle-exit.mjs"
PLUGIN_URL="file://${PLUGIN_PATH// /%20}"
DSH_PACKAGE="${DSH_PACKAGE:-@deepseek-ai/dsh@0.1.0-rc.6}"

mkdir -p "$STATE_DIR"

MODE="${DSH_MODE:-strict}"
if [ -f "$STATE_DIR/dsh-app.mode" ]; then
  read -r MODE < "$STATE_DIR/dsh-app.mode"
fi
[ "$MODE" = "persist" ] || MODE="strict"

USE_PATCH=0
if [ "$MODE" = "strict" ]; then
  printf '%s\n' \
    '- insert:' \
    '    - id: idle-exit' \
    "      name: '$PLUGIN_URL'" \
    '      config:' \
    '        graceSeconds: 10' \
    '        pollMs: 2000' > "$PATCH_FILE"
  USE_PATCH=1
fi

DSH_CMD="${DSH_CMD_OVERRIDE:-}"
if [ -z "$DSH_CMD" ]; then
  if command -v dsh >/dev/null 2>&1; then
    DSH_CMD="$(command -v dsh)"
  elif [ -x "$HOME/.npm/_npx/1e7f6d9597241db0/node_modules/.bin/dsh" ]; then
    DSH_CMD="$HOME/.npm/_npx/1e7f6d9597241db0/node_modules/.bin/dsh"
  fi
fi

if [ -n "$DSH_CMD" ]; then
  set -- "$DSH_CMD"
elif command -v npx >/dev/null 2>&1; then
  set -- npx --yes "$DSH_PACKAGE"
else
  osascript -e 'display dialog "未找到 dsh 命令，请先通过 npm 安装 @deepseek-ai/dsh"' 2>/dev/null
  exit 1
fi

valid_port() {
  case "$1" in
    ''|*[!0-9]*) return 1 ;;
  esac
  [ "$1" -ge 1 ] && [ "$1" -le 65535 ]
}

managed_server_is_up() {
  [ -f "$PIDFILE" ] || return 1
  local pid
  pid="$(tr -d '[:space:]' < "$PIDFILE" 2>/dev/null)"
  [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null || return 1
  lsof -nP -iTCP:"$PORT" -sTCP:LISTEN 2>/dev/null | awk 'NR>1{print $2}' | grep -qx "$pid" || return 1
  curl -sf -o /dev/null --max-time 2 "http://127.0.0.1:${PORT}/"
}

choose_free_port() {
  command -v node >/dev/null 2>&1 || return 1
  node -e 'const net=require("net");const s=net.createServer();s.unref();s.on("error",()=>process.exit(1));s.listen(0,"127.0.0.1",()=>{console.log(s.address().port);s.close();});' 2>/dev/null
}

PORT="${DSH_PORT:-}"
EXPLICIT_PORT=0
if [ -n "$PORT" ]; then
  EXPLICIT_PORT=1
fi
if [ -n "$PORT" ] && ! valid_port "$PORT"; then
  osascript -e 'display dialog "DSH_PORT 必须是 1 到 65535 之间的整数"' 2>/dev/null
  exit 1
fi

if [ -z "$PORT" ] && [ -f "$PORTFILE" ]; then
  SAVED_PORT="$(tr -d '[:space:]' < "$PORTFILE" 2>/dev/null)"
  if valid_port "$SAVED_PORT"; then
    PORT="$SAVED_PORT"
    managed_server_is_up || PORT=""
  fi
fi

if [ -z "$PORT" ]; then
  PORT=3080
  if lsof -nP -iTCP:"$PORT" -sTCP:LISTEN 2>/dev/null | grep -q .; then
    PORT="$(choose_free_port)"
    if ! valid_port "$PORT"; then
      osascript -e 'display dialog "无法自动选择空闲端口，请确认 Node.js 已安装"' 2>/dev/null
      exit 1
    fi
  fi
elif [ "$EXPLICIT_PORT" -eq 1 ] && ! managed_server_is_up && \
     lsof -nP -iTCP:"$PORT" -sTCP:LISTEN 2>/dev/null | grep -q .; then
  osascript -e "display dialog \"端口 $PORT 已被其他程序占用\"" 2>/dev/null
  exit 1
fi

URL="http://127.0.0.1:${PORT}/"
is_up() { curl -sf -o /dev/null --max-time 2 "$URL"; }

if ! is_up; then
  [ -d "$WORKSPACE" ] || WORKSPACE="$STATE_DIR"
  cd "$WORKSPACE" || exit 1

  if [ "$USE_PATCH" -eq 1 ]; then
    nohup "$@" --patch "$PATCH_FILE" --profile web --port "$PORT" >>"$LOG" 2>&1 &
  else
    nohup "$@" --profile web --port "$PORT" >>"$LOG" 2>&1 &
  fi
  echo "$!" > "$PIDFILE"

  for _ in $(seq 1 30); do
    is_up && break
    sleep 1
  done
  if ! is_up; then
    rm -f "$PIDFILE" "$PORTFILE"
    osascript -e "display dialog \"DSH 服务器启动失败，请查看日志：$LOG\"" 2>/dev/null
    exit 1
  fi
fi

printf '%s\n' "$PORT" > "$PORTFILE" || exit 1

exit 0
