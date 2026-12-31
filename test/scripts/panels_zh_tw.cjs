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
const assert=require('node:assert/strict')
p.setDefaultTimeout(6000)
await go('/groups/discover');await click('建立群組')
await p.getByText('自訂群組權限範圍',{exact:true}).filter({visible:true}).last().click()
await p.waitForTimeout(700)
const scopes=(await labels()).filter(k=>k.includes('可見範圍（'))
console.log(scopes)
await p.screenshot({path:'groups.png'})
await p.keyboard.press('Escape')
await go('/feed/local');await click('分享你的近況…');await click('可看見的對象')
assert.ok((await labels()).includes('我關注的人可以閱讀、互動和回覆'))
await p.screenshot({path:'audience.png'})
await p.keyboard.press('Escape')
await go('/feed/local');await click('分享你的近況…');await click('加入表情符號')
const picker=p.locator('emoji-picker:visible').first()
const input=picker.locator('input').first()
assert.equal(await input.getAttribute('placeholder'),'搜尋表情符號')
await input.fill('zzzzzzzzzz');await p.getByText('找不到表情符號',{exact:true}).waitFor()
await p.screenshot({path:'emoji-empty.png'})
console.log('PASS audience and emoji')
assert.ok(scopes.length>=2&&!scopes.some(k=>/[a-z]/i.test(k)))
console.log('PASS group scopes')
}finally{await ctx.close()}
})()
