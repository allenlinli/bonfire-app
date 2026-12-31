#!/bin/sh
set -eu
cd "$(dirname "$0")"
docker compose exec -T db psql -X --csv -v ON_ERROR_STOP=1 -U postgres bonfire_db < events.sql > events.csv
cut -d, -f1-8 events.csv
