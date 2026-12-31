"""Compare the captured self-vote trial with inbound evidence. Never publishes."""
import csv
import json
from pathlib import Path
from verify import TRIALS
from urllib.parse import urlparse

root = Path(__file__).resolve().parent
with (root / 'inbound.csv').open() as f:
    events = list(csv.DictReader(f))
report = json.loads((root / "snapshot.json").read_text())
# Samples recorded before Like and before Undo in this single trial.
samples = {"Lemmy": (1, 1), "PieFed": (1, 0), "NodeBB": (0, 1)}
for site, api, topic, post, reply in TRIALS:
    result = next(r for r in report['results'] if r['site'] == site and r['topic'] == topic)
    rows = [e for e in events if e['site'] == urlparse(api).hostname and e['state'] == 'completed']
    echoes = {e['activity'] for e in rows if e['inbound'] == 'Announce' and e['target_suffix'] == post}
    accepted = any(e['inbound'] == 'Accept' and e['activity'] == 'Follow' for e in rows)
    reply_echo = any(e['inbound'] == 'Announce' and e['target_suffix'] == reply for e in rows)
    undo_observed = any(e['activity'] == 'Undo' for e in rows)
    counts = (*samples[site], result["votes"])
    print(site, "accepted", accepted, "reply", result['reply_linked'], "reply echo", reply_echo,
          "Like echo", 'Like' in echoes, "Undo observed", undo_observed, "samples", counts)
    if counts[-1] or counts[1] < counts[0] or not undo_observed:
        print("  REVIEW: vote sequence or remote acknowledgement inconclusive")
    if not reply_echo:
        print("  REVIEW: no reply echo during observation window")
