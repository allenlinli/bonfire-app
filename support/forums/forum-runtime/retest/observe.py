"""Read-only, exact actor and object matches for the two-account public trial."""
import concurrent.futures, datetime, json, subprocess, sys
from pathlib import Path

base = "https://22cefa7a0a5807.app.lhr.life/pub/"
author = base + 'person/01MB2GQNKD3ZYW28693Z5G8KDJ'
reader = base + 'person/01MB2GSD589HBYR2SFZ7JN28AG'
apis = {"Lemmy":"https://sh.itjust.works/api/v3", "PieFed":"https://tarte.nuage-libre.fr/api/alpha", "NodeBB":"https://community.nodebb.org/api"}
def get(url):
    return json.loads(subprocess.check_output(['curl','-q','-fsS','--max-time','22',url]))
def observe(site):
    api=apis[site]
    try:
        if site=="NodeBB":
            t=next(t for t in get(api+'/category/4')['topics'] if str(t['mainPid']).startswith(base) and t['uid']==author)
            data=get(api+'/topic/'+str(t['tid']))
            p=next(p for p in data['posts'] if p['pid']==t['mainPid'])
            reply=next((c['pid'] for c in data['posts'] if c.get('toPid')==p['pid'] and c['uid']==reader),None)
            return dict(site=site,id=t['tid'],root=p['pid'],votes=p['votes'],reply=reply)
        community='test' if site=='Lemmy' else 'testpiefed'
        entries=get(api+'/post/list?community_name='+community+'&sort=New&limit=10')['posts']
        root=next(t['post'] for t in entries if t['post']['ap_id'].startswith(base) and t['creator']['actor_id']==author)
        post=get(api+'/post?id='+str(root['id']))['post_view']
        assert post['post']['ap_id']==root['ap_id']
        comments=get(api+'/comment/list?post_id='+str(root['id']))['comments'] if post['counts']['comments'] else []
        reply=next((c['comment']['ap_id'] for c in comments if c['comment']['post_id']==root['id'] and c['creator']['actor_id']==reader),None)
        return dict(site=site,id=root['id'],root=root['ap_id'],votes=post['counts']['upvotes'],reply=reply)
    except Exception as e:
        return dict(site=site,error=repr(e))
with concurrent.futures.ThreadPoolExecutor(3) as pool:
    report=dict(utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),results=list(pool.map(observe,apis)))
print(json.dumps(report,indent=2))
if any('error' in r for r in report['results']):sys.exit(1)
