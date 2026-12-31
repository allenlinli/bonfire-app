#!/bin/sh
set -eu
cd "$(dirname "$0")"
for db in db peerdb; do
  echo "$db"
  docker compose exec -T "$db" psql -X -U postgres -d bonfire_db -v ON_ERROR_STOP=1 <<'SQL'
BEGIN READ ONLY;
SELECT count(distinct data->>'id') as received_topics FROM ap_object
WHERE data->>'type'='Note' and data->>'id' in (
'http://localhost:4096/pub/objects/01MB2DFKA5YBA6PTE0E5EFNX0F',
'http://localhost:4096/pub/objects/01MB2DHKQE34Q807WNGEBPPY8H',
'http://localhost:4096/pub/objects/01MB2DKP7EDHX4SN2AN0WF5TJK');
SELECT count(*) as linked_replies FROM bonfire_data_social_replied r
JOIN bonfire_data_social_post_content c ON c.id=r.id
JOIN bonfire_data_social_post_content p ON p.id=r.reply_to_id
WHERE c.html_body like '%已收到第一篇%' AND p.html_body like '%跨站測試 01%';
SELECT count(*) FILTER (WHERE data->>'type'='Like') AS likes,
count(*) FILTER (WHERE data->>'type'='Undo' AND data->'object'->>'type'='Like') AS undo_likes,
count(*) FILTER (WHERE data->>'type'='Dislike') AS dislikes
FROM ap_object WHERE data->>'actor'='http://localhost:4092/pub/person/01MB2D8CT8N063SF630TKA6N6Q'
AND 'http://localhost:4096/pub/objects/01MB2DFKA5YBA6PTE0E5EFNX0F' IN (data->>'object', data->'object'->>'object');
COMMIT;
SQL
done
