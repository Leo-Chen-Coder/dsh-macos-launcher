#!/bin/bash
# Minimal local stand-in used to verify the bundled launcher's startup path.
set -u

PORT=""
while [ "$#" -gt 0 ]; do
  if [ "$1" = "--port" ] && [ "$#" -gt 1 ]; then
    PORT="$2"
    shift 2
  else
    shift
  fi
done

[ -n "$PORT" ] || exit 2
exec /usr/bin/python3 -m http.server "$PORT" --bind 127.0.0.1
