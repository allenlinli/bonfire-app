#!/bin/sh
set -eu
# Keep Ocean's own startup script and release as PID 1.
rm -f /tmp/photo-wall.ready
(
  for attempt in $(seq 1 90); do
    sleep 2
    if curl -fsS --max-time 8 -o /dev/null http://127.0.0.1:4000/login 2>/dev/null; then
      if ./bin/bonfire rpc 'Code.eval_file("/photo-wall/ocean/load.exs")'; then
        touch /tmp/photo-wall.ready
        echo "[photo-wall] ready /photos"
        exit 0
      fi
      echo "[photo-wall] failed to load. Check release compatibility." >&2
      exit 1
    fi
  done
  echo "[photo-wall] Ocean endpoint startup timed out" >&2
  exit 1
) &
exec sh /tmp/launch.sh
