WITH events AS (
 SELECT inserted_at, state, args->'params' AS p
 FROM oban_jobs WHERE queue='federator_incoming'
)
SELECT to_char(inserted_at,'HH24:MI:SS') AS utc, state,
       split_part(p->>'actor','/',3) AS site, p->>'type' AS inbound,
       p#>>'{object,type}' AS activity,
       right(coalesce(p#>>'{object,object,id}', p#>>'{object,object}', p#>>'{object,id}'),26) AS target_suffix
FROM events WHERE p->>'actor' IN ('https://sh.itjust.works/c/test',
 'https://community.nodebb.org/category/4','https://tarte.nuage-libre.fr/c/testpiefed')
ORDER BY inserted_at;
