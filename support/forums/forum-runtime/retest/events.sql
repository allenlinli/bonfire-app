WITH jobs AS (
 SELECT inserted_at, state, attempt, queue,
 CASE WHEN queue='federator_incoming' THEN args->'params'
      ELSE (args#>>'{params,json}')::jsonb END AS activity,
 args#>>'{params,inbox}' AS inbox
 FROM oban_jobs
 WHERE (queue='federator_incoming' OR args->>'op'='publish_one')
), evidence AS (
 SELECT to_char(inserted_at,'HH24:MI:SS') AS utc, state, attempt,
 CASE WHEN queue='federator_incoming' THEN 'in' ELSE 'out' END AS direction,
 split_part(coalesce(inbox,activity->>'actor'),'/',3) AS site,
 activity->>'type' AS kind, activity->>'id' AS activity_id,
 activity#>>'{object,type}' AS nested,
 coalesce(activity#>>'{object,object,id}',activity#>>'{object,object}',activity#>>'{object,id}',activity->>'object') AS target
 FROM jobs
 WHERE coalesce(inbox,activity->>'actor') ~ '^https://(sh\.itjust\.works|tarte\.nuage-libre\.fr|community\.nodebb\.org)/'
)
SELECT min(utc) AS utc, direction, site, kind, nested, state, max(attempt) AS attempts,
 count(*) AS deliveries, activity_id, target
FROM evidence GROUP BY direction,site,kind,nested,state,activity_id,target ORDER BY min(utc);
