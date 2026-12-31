"""Render the public subset of verify_library.exs results without login or write actions."""
from pathlib import Path
from html import escape
from urllib.parse import urlparse
import json
here = Path(__file__).parent
data = json.loads((here/'library-sample.json').read_text())
platform = {'programming.dev': 'Lemmy', 'piefed.social': 'PieFed', 'community.nodebb.org': 'NodeBB'}
parts = ['''<!doctype html><html lang="zh-Hant"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Bonfire Forums · 收藏與追蹤實測</title>
<style>
*{box-sizing:border-box}body{background:#f3f6fa;margin:0;color:#122e43;font:16px/1.6 system-ui}main{width:min(760px,92%);margin:6vh auto}small,footer{color:#506e80}
header{font-weight:700;letter-spacing:.1em;font-size:13px;color:#087061}h1{margin:8px 0;font-size:clamp(24px,5vw,34px)}nav{display:flex;gap:8px;margin:24px 0 12px}
button{font:inherit;border:1px solid #cedbe3;cursor:pointer;padding:7px 16px;border-radius:22px;background:white;color:#1c4664}
button[aria-pressed=true]{background:#115a65;color:white;border-color:#115a65}
article{padding:20px 23px;background:white;border-radius:16px;border:1px solid #dee6ee;margin:10px 0}h2{font-size:19px;margin:7px 0}a{color:#125676;text-decoration:none}a:hover{text-decoration:underline}
aside{margin-top:12px;border-left:3px solid #b8ded9;padding:3px 14px;background:#f4faf9;overflow-wrap:anywhere}span{color:#097767;font-weight:600;font-size:14px}footer{font-size:14px;margin-top:18px}
</style><main><header>BONFIRE　/　FORUMS　0.3.0</header><h1>收藏與追蹤實測</h1>
<small>本機 Bonfire 在測試期間讀取的公開資料快照。切換清單只會改變這份報告的顯示。</small>
<nav><button aria-pressed="false">我的收藏 · 3</button><button aria-pressed="true">追蹤中 · 6</button></nav>''']
assert len(data['saved'])==3 and len(data['following'])==6
for post in data['saved']:
    pid=post['object']
    assert pid==post['root'] and post['saved'] and post['watch'] and post in data['following']
    host=urlparse(post['source']).hostname
    link=escape(post['source'])
    title=escape(post['title'])
    parts.append(f'<article><small>{platform[host]}　·　<a href="{link}">{host} ↗</a></small><h2><a href="http://localhost:4092/discussion/{escape(pid)}">{title}</a></h2><span>★ 已收藏　 ✓ 追蹤中</span>')
    for reply in data['following']:
        if reply['root']==pid and reply['object']!=pid:
            assert reply['watch'] and not reply['saved'] and urlparse(reply['source']).hostname==host
            parts.append(f'<aside><small>回覆　</small><a href="{escape(reply["source"])}">{escape(reply["title"]) or "開啟原始回覆"} ↗</a></aside>')
    parts.append('</article>')
parts.append(f'<footer>{escape(data["utc"][:19].replace("T"," "))} UTC · 測試完成後已回滾。<br>點標題開啟 Bonfire 討論，點網域前往來源站。 <a href="http://localhost:4092/forums">開啟論壇 →</a></footer>')
parts.append('''</main><script>
const tabs=document.querySelectorAll("button")
tabs.forEach((tab,i)=>tab.onclick=()=>{
 tabs.forEach(b=>b.setAttribute("aria-pressed", String(tab===b)))
 document.querySelectorAll("aside").forEach(r=>r.hidden=i===0)
})
</script></html>''')
(here/'library-report.html').write_text(''.join(parts))
