"""Generate a local evidence report from the captured public observations."""
import csv, json
from pathlib import Path
from html import escape

root=Path(__file__).resolve().parent
events=list(csv.DictReader((root/'events.csv').open()))
def snapshot(name,site):
    data=json.loads((root/(name+'.json')).read_text())
    item=next(i for i in data['results'] if i['site']==site)
    return dict(item,time=data['utc'][11:19])

html="""<!doctype html><html lang="zh-Hant"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Bonfire Forums · 兩帳號互通實測</title>
<style>
body{font:16px/1.65 system-ui;background:#f2f5f8;color:#192e43;margin:0}main{max-width:1060px;margin:auto;padding:4vw}
h1{font-size:clamp(23px,4vw,40px);line-height:1.3;margin:.3em 0}h2{font-size:21px;margin:0}small,time{color:#53677a;font-size:13px}
section{display:grid;grid-template-columns:repeat(auto-fit,minmax(260px,1fr));gap:15px;margin:24px 0}
article,details{background:white;border-radius:14px;padding:20px;border:1px solid #d9e2ec}a{color:#006695}
strong{font-size:25px;display:block;letter-spacing:.04em;color:#06705d}article:last-child strong{color:#a44217}
summary{cursor:pointer;font-weight:700}details{margin-bottom:10px;overflow-wrap:anywhere}
code{font-size:12px}time{font-variant-numeric:tabular-nums}p{margin:10px 0}
</style><main><small>BONFIRE FORUMS &nbsp; / &nbsp; 2026-12-30 · UTC</small>
<h1>三個公開論壇，兩個測試帳號</h1>
一個帳號發文，另一個按讚、撤票及回覆。數字來自各站 API，在不同時間取樣。<section>"""
for site,host,url,stages,note in [
    ('Lemmy','sh.itjust.works','https://sh.itjust.works/post/',('baseline','after-retry','after-undo'),'重試成功。收到訂閱確認及 Like、Undo、回覆轉送。'),
    ('PieFed','tarte.nuage-libre.fr','https://tarte.nuage-libre.fr/post/',('baseline','like-check','piefed-undo'),'收到訂閱確認。未觀察到互動轉送，短暫出現 502，恢復後再次確認 1 票及回覆。'),
    ('NodeBB','community.nodebb.org','https://community.nodebb.org/topic/',('baseline','after-retry'),'收到原文轉送。訂閱回傳 403，按讚和回覆回傳 400，無票可撤。')]:
    samples=[snapshot(n,site) for n in stages]
    assert len({s['root'] for s in samples})==1
    last=samples[-1]
    origin=last['root']
    entries=[e for e in events if e['site']==host]
    assert any(e['nested']=='Page' and e['target']==origin for e in entries)
    linked=last['reply'] and any(e['nested']=='Note' and e['target']==last['reply'] for e in entries)
    if site=='Lemmy':
        like=next(e['activity_id'] for e in entries if e['kind']=='Like')
        for kind,target in [('Like',origin),('Undo',like),('Create',last['reply'])]:
            assert any(e['direction']=='in' and e['nested']==kind and e['target']==target for e in entries)
    votes=' → '.join(str(s['votes']) for s in samples)
    times=' · '.join(s['time'] for s in samples)
    html+=f"""<article><h2>{site}</h2><small>{host}</small><strong>{votes}</strong><time>{times}</time>
    <p>回覆{'已核對作者及原文' if linked else '未送達'}</p><p>{note}</p>
    <a href="{url}{last['id']}">查看公開主題 ↗</a></article>"""
html+="""</section><h2>隔離站收件紀錄</h2><p>依活動 ID 去重。點開查看原始識別碼。觀察期間收到的回傳不代表長期同步。</p>"""
for e in events:
    if e['direction']=='in':
        html+=f"""<details><summary>{e['utc']} · {e['site']} · {e['kind']} / {e['nested']}　收到 {e['deliveries']} 次</summary>
        <code>{escape(e['activity_id'])}<br>→ {escape(e['target'])}</code></details>"""
html+="""<h2>本機修補驗證</h2><p>以先前公開活動重播上游處理函式，使用模擬儲存。NodeBB 遠端原文撤票從 0 → 1 → 1 修正為 0 → 1 → 0。PieFed 重複收到同一個 Like 不再取消原票。公開站未套用這些修補。</p></main></html>"""
(root/'report.html').write_text(html)
