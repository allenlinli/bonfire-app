#!/bin/sh
set -eu
cd "$(dirname "$0")"
docker compose up -d
for i in $(seq 1 100); do
  if curl -fsS --max-time 4 http://localhost:4092/ -o /dev/null 2>/dev/null; then
    docker compose exec -T web ./bin/bonfire rpc 'Code.eval_file("/scripts/load.exs")'
    curl -fsS http://localhost:4092/forums | grep 'id="forums"' > /dev/null
    echo "http://localhost:4092/forums"
    exit 0
  fi
  sleep 2
done
echo 'Bonfire did not become ready' >&2
exit 1
