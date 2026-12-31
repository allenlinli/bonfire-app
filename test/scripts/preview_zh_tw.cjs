const {chromium}=require('playwright-core')
const fs=require('fs'),base='http://localhost:4098',guest=process.argv.includes('--guest')
if (!guest && !process.env.BONFIRE_TEST_PROFILE) throw Error('Use an isolated signed-in BONFIRE_TEST_PROFILE')
;(async()=>{
const ctx=await chromium.launchPersistentContext(guest?'':process.env.BONFIRE_TEST_PROFILE,{serviceWorkers:'block',channel:'chrome',locale:'zh-TW',viewport:{width:1440,height:960},colorScheme:'light',args:['--disable-background-networking']})
try{
 let failed=0
 await ctx.route('**/*',r=>{
 const u=new URL(r.request().url())
 if(u.origin!==base)return r.abort()
 return r.continue()
 })
 let paths=guest?['/login','/signup','/auth/whatsapp','/about','/','/login/forgot-password','/missing-zh-tw-page','/feed/local']:[
  "/settings/instance/extensions",
  "/settings/instance/appearance",
  "/settings/instance/admins",
  "/settings/instance/boundaries/roles",
  "/settings/instance/boundaries/acls",
  "/settings/instance/boundaries/acl",
  "/settings/instance/bonfire_open_id",
  "/settings/instance",
  "/settings/user/profile",
  "/forums/explore",
  "/feed/local",
  "/bonfire_rss",
  "/photos",
  "/groups/discover",
  "/events",
  "/messages",
  "/notifications",
  "/search",
  "/bookmarks",
  "/settings/instance/bonfire_geolocate",
  "/settings/instance/bonfire_translation",
  "/settings/instance/identity",
  "/settings/instance/site",
  "/settings/instance/interface",
  "/settings/instance/dashboard",
  "/settings/instance/feeds",
  "/settings/instance/discussions",
  "/settings/instance/trending",
  "/settings/instance/posting",
  "/settings/instance/media",
  "/settings/instance/restricted_content",
  "/settings/instance/terms",
  "/settings/instance/bonfire_community_rules",
  "/settings/instance/registration",
  "/settings/instance/invites",
  "/settings/instance/members",
  "/settings/instance/mods",
  "/settings/instance/suggested_profiles",
  "/settings/instance/bonfire_notify",
  "/settings/instance/safety",
  "/settings/instance/flags",
  "/settings/instance/boundaries/blocked",
  "/settings/instance/boundaries/ghosted",
  "/settings/instance/boundaries/silenced",
  "/settings/instance/blocks_export",
  "/settings/instance/blocks_import",
  "/settings/instance/boundaries/circles",
  "/settings/instance/bonfire_ui_boundaries",
  "/settings/instance/groups",
  "/settings/instance/bonfire_ui_groups",
  "/settings/instance/events",
  "/settings/instance/location",
  "/settings/instance/weather",
  "/settings/instance/translation",
  "/settings/instance/bonfire_federate_activitypub",
  "/settings/instance/remote_users",
  "/settings/instance/remote_instances",
  "/settings/instance/prune_remote",
  "/settings/instance/bonfire_ghost",
  "/settings/instance/configuration",
  "/settings/instance/import_status",
  "/settings/instance/emojis",
  "/settings/user/appearance",
  "/settings/user/extensions",
  "/settings/user/interface",
  "/settings/user/feeds",
  "/settings/user/discussions",
  "/settings/user/dashboard",
  "/settings/user/trending",
  "/settings/user/bonfire_notify",
  "/settings/user/safety",
  "/settings/user/flags",
  "/settings/user/blocks_import",
  "/settings/user/bonfire_ui_boundaries",
  "/settings/user/groups",
  "/settings/user/events",
  "/settings/user/location",
  "/settings/user/weather",
  "/settings/user/translation",
  "/settings/user/export",
  "/settings/user/import",
  "/settings/user/import_status",
  "/settings/user/emojis",
  "/settings",
  "/settings/account",
  "/forums",
  "/groups",
  "/events/discover",
  "/settings/instance/bonfire_wordpress",
  "/settings/instance/bonfire_gatherings",
  "/settings/instance/bonfire_ui_console",
  "/settings/instance/bonfire_search",
  "/settings/instance/bonfire_invite_links",
  "/about",
  "/login",
  "/settings/instance/code",
  "/settings/account/extensions"
]
 let out=process.cwd()+(guest?'/visitor.jsonl':'/member.jsonl')
 fs.writeFileSync(out,'')
 async function visit(p,path){
 try{
 const res=await p.goto(base+path,{waitUntil:'domcontentloaded',timeout:45000})
 await p.waitForFunction(()=>document.querySelector('.phx-connected')&&document.body.innerText.length>90,null,{timeout:guest?2300:9000}).catch(()=>{})
 await p.waitForTimeout(700)
 const row=await p.evaluate(()=>{
 let labels=new Set(),it=document.createTreeWalker(document.body,NodeFilter.SHOW_TEXT),n
 function add(t){t=t?.trim().replace(/\s+/g,' ');if(t&&/[a-zA-Z]{3}/.test(t)&&!/[一-龥]/.test(t)&&t.length<800&&!/https?:|@|localhost|^[a-f0-9]{12}/i.test(t))labels.add(t)}
 while(n=it.nextNode()){let el=n.parentElement;if(el?.checkVisibility()&&!el.closest('script,style,textarea,pre,code,[contenteditable],.prose,[data-role=post-content]'))add(n.data)}
 for(let e of document.querySelectorAll('[placeholder],[aria-label],[title],[data-tip]'))if(e.checkVisibility())for(let a of ['placeholder','aria-label','title','data-tip'])add(e.getAttribute(a))
 return {labels:[...labels],lang:document.documentElement.lang,live:!!document.querySelector('.phx-connected'),error:/意外錯誤|頁面載入中斷|找不到這個頁面|Internal Server Error/.test(document.body.innerText),links:[...new Set([...document.querySelectorAll('a[href]')].map(a=>a.pathname).filter(x=>/^\/settings\/(instance|user)\/[a-z_\/-]+$/.test(x)))]}
 })
 delete row.links
 const status = res.status()
 if(path==='/auth/whatsapp')row.zhError=(await p.locator('body').innerText()).includes('暫時無法使用')
 if(path==='/missing-zh-tw-page')row.zhError=/找不到|不存在/.test(await p.locator('body').innerText())
 if(row.zhError===undefined ? (status!==200 || row.lang!=='zh-TW' || row.error || !guest&&!row.live) : (!row.zhError || status!==(path==='/auth/whatsapp'?503:404)))failed++
 fs.appendFileSync(out,JSON.stringify({path,status:res.status(),actual:new URL(p.url()).pathname,...row})+'\n')
 if((guest?['/login','/auth/whatsapp','/login/forgot-password','/missing-zh-tw-page']:['/settings/instance/boundaries/acls','/settings/user/import','/notifications','/settings/instance/extensions','/settings/instance/bonfire_translation','/forums/explore','/bonfire_rss','/photos','/feed/local','/events']).includes(path))await p.screenshot({path:process.cwd()+'/Bonfire-TW2-'+path.split('/').pop()+'.png'})
 }catch(e){failed++;fs.appendFileSync(out,JSON.stringify({path,error:true,reason:e.message.slice(0,90)})+'\n')}
 }
 const p=ctx.pages()[0];for(let i=0;i<3;i++)await visit(p,paths[i])
 console.log('pages',paths.length)
 let remaining=paths.slice(3);await Promise.all([p,await ctx.newPage(),await ctx.newPage()].map(async tab=>{while(remaining.length)await visit(tab,remaining.shift())}))
 console.log('failed',failed); if(failed)process.exitCode=1
}finally{await ctx.close()}
})()
