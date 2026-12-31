"""Read-only verification of the three public threads. No Bonfire credentials needed."""
import concurrent.futures
import datetime
import json
import subprocess
import sys

BASE = "https://a41277521472be.app.lhr.life/pub/objects/"
TRIALS = [
    ("Lemmy", "https://sh.itjust.works/api/v3", 72346490,
     "01MB2ENMQA29022H77NW4600EF", "01MB2ETTFB8AHE2JTF0V5W0CXS"),
    ("PieFed", "https://tarte.nuage-libre.fr/api/alpha", 533644,
     "01MB2ENQPFJDY55HYPTXFY95EY", "01MB2ETZRPZGT1SSET4J765R57"),
    ("NodeBB", "https://community.nodebb.org/api", "2bcd0b83-53ac-42d1-8c66-08d92ee204d8",
     "01MB2ENVP0E3GHX2D3C4EWACYX", "01MB2EV32GHC0BFPWGP0DV47YB"),
]


def read(url):
    return json.loads(subprocess.check_output(
        ["curl", "-q", "-fsS", "--max-time", "25", url]))


def check(trial):
    site, api, topic, root, reply = trial
    try:
        if site == "NodeBB":
            thread = read(f"{api}/topic/{topic}")
            posts = {p["pid"]: p for p in thread["posts"]}
            post = posts[BASE + root]
            votes = post["votes"]
            linked = (thread["mainPid"] == BASE + root and
                      posts[BASE + reply]["toPid"] == BASE + root and
                      posts[BASE + reply]["uid"] == post["uid"])
        else:
            post = read(f"{api}/post?id={topic}")["post_view"]
            votes = post["counts"]["upvotes"]
            comments = read(f"{api}/comment/list?post_id={topic}")["comments"]
            linked = post["post"]["ap_id"] == BASE + root and any(
                c["comment"]["ap_id"] == BASE + reply and
                c["comment"]["post_id"] == topic and
                c["creator"]["id"] == post["creator"]["id"]
                for c in comments)
        return dict(site=site, topic=topic, votes=votes, reply_linked=linked)
    except Exception as error:
        return dict(site=site, error=str(error))


if __name__ == "__main__":
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
        results = list(pool.map(check, TRIALS))
    print(json.dumps(dict(utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),
                          results=results), indent=2))
    sys.exit(0 if all(r.get("reply_linked") for r in results) else 1)
