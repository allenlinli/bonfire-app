const {chromium}=require('playwright-core'),fs=require('fs')
const base='http://localhost:4098'
if(!process.env.BONFIRE_TEST_PROFILE) throw Error('Set an isolated BONFIRE_TEST_PROFILE for the local test site')
;(async()=>{
const ctx=await chromium.launchPersistentContext(process.env.BONFIRE_TEST_PROFILE,{channel:'chrome',locale:'zh-TW',serviceWorkers:'block',viewport:{width:1440,height:960}})
try{
await ctx.route('**/*',r=>new URL(r.request().url()).origin===base?r.continue():r.abort())
const p=ctx.pages()[0]
async function go(path){await p.goto(base+path,{waitUntil:'domcontentloaded'});await p.waitForSelector('.phx-connected',{timeout:18000,state:'attached'});await p.waitForTimeout(600)}
async function click(label){
const loc=p.locator('button:visible,summary:visible,[role=button]:visible')
const n=await loc.evaluateAll((els,label)=>els.findIndex(e=>[e.innerText,e.title,e.getAttribute('aria-label'),e.getAttribute('data-tip')].some(s=>s?.trim().split('\n')[0]===label)),label)
if(n<0)throw Error('找不到按鈕')
await loc.nth(n).click({timeout:3500});await p.waitForTimeout(850)
}
async function labels(){return p.evaluate(()=>{let a=[],it=document.createTreeWalker(document.body,NodeFilter.SHOW_TEXT),n
while(n=it.nextNode()){let el=n.parentElement;if(el?.checkVisibility()&&!el.closest('script,style,textarea,pre,code,[contenteditable],.prose,[data-role=post-content]')&&n.data.trim())a.push(n.data.trim().replace(/\s+/g,' '))}
for(let el of document.querySelectorAll('[aria-label],[placeholder],[data-tip],[title]'))if(el.checkVisibility())for(let k of ['aria-label','placeholder','data-tip','title'])if(el.getAttribute(k))a.push(el.getAttribute(k))
return [...new Set(a)]})}
// Opt in only on the empty local demo reader. This creates and then removes test subscriptions.
if(process.env.BONFIRE_DEMO_FEEDS!=='1') throw Error('Require BONFIRE_DEMO_FEEDS=1')
p.setDefaultTimeout(8500)
const assert=require('node:assert/strict')
const feeds={Atom:'https://github.com/elixir-lang/elixir/releases.atom',PeerTube:'https://framatube.org/feeds/videos.xml',Bluesky:'https://bsky.app/profile/bsky.app',Loops:'https://loops.video/@loops',YouTube:'https://www.youtube.com/channel/UC_x5XG1OV2P6uZZ5FSM9Ttw'}
const open=()=>go('/bonfire_rss')
async function empty(){await open();await click('管理訂閱');await p.getByText('尚未訂閱任何來源。',{exact:true}).waitFor()}
async function confirm(el,ok){
let msg
p.once('dialog',async dialog=>{msg=dialog.message();if(ok&&msg==='取消訂閱並刪除所有已存文章？')await dialog.accept();else await dialog.dismiss()})
await el.click();await p.waitForTimeout(550);return msg
}
for(let [name,url] of Object.entries(feeds)){
if(process.argv[2]&&process.argv[2]!==name)continue
await empty()
let row={name},created=false
try{
await click('新增訂閱');await p.fill('#rss-url',url);await p.click('#rss-follow')
await p.locator('#rss-follow').waitFor({state:'hidden',timeout:35000})
created=true
await open()
const cards=p.locator('.rr-card');await cards.first().waitFor()
row.count=await cards.count()
for(let action of ['saved','seen']){
const b=cards.first().locator('button[phx-click="'+action+'"]')
assert.equal(await b.getAttribute('aria-pressed'),'false')
await b.click();await cards.first().locator('button[phx-click="'+action+'"][aria-pressed=true]').waitFor()
row[action]=await b.getAttribute('title')
await b.click();await cards.first().locator('button[phx-click="'+action+'"][aria-pressed=false]').waitFor()
}
row.mark=await confirm(p.locator('#rr-mark'),false)
assert.equal(row.mark,'將目前篩選條件下的所有文章標為已讀？')
}catch(e){row.error=e.message.split('\n')[0].slice(0,95)}
finally{
try{
if(created){
await open();await click('管理訂閱')
let sub=p.locator('.rr-sub');assert.equal(await sub.count(),1)
let source=await sub.locator('span[title]').getAttribute('title')
const expected=name==='YouTube'?'https://www.youtube.com/feeds/videos.xml?channel_id='+url.split('/').pop():name==='Bluesky'?url+'/rss':url
assert.equal(source,expected)
const remove=sub.locator('[phx-click=remove]')
row.cancel=await confirm(remove,false);assert.ok(await remove.isVisible())
row.removed=await confirm(remove,true);await remove.waitFor({state:'hidden'})
}
await empty();row.clean=true
}catch(e){row.cleanup=e.message.split('\n')[0]}
fs.appendFileSync('feeds.jsonl',JSON.stringify(row)+'\n')
if(!row.clean || row.error) throw Error(name+" failed, inspect feeds.jsonl")
}
}
}finally{await ctx.close()}
})()
