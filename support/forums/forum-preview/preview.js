const live = new LiveView.LiveSocket('/live',Phoenix.Socket,{params:{_csrf_token:document.querySelector('meta[name=csrf-token]').content}});
const sync=()=>{
 document.querySelectorAll('.vote').forEach(b=>{let voted=localStorage.getItem(b.dataset.title)==='1';b.setAttribute('aria-pressed',voted);b.querySelector('b').textContent=Number(b.dataset.count)+Number(voted)});
 document.querySelectorAll('nav:first-child a').forEach(a=>a.classList.toggle('current',a.pathname===(location.pathname==='/forums/explore'?location.pathname:'/forums')))
};
document.addEventListener('click',e=>{
 const b=e.target.closest('.vote');if(b){localStorage.setItem(b.dataset.title,b.getAttribute('aria-pressed')==='true'?'0':'1');sync();return}
 const a=e.target.closest('a[href^="/group"],button[phx-click="resolve"]');if(!a)return;
 e.preventDefault();e.stopImmediatePropagation();
 let p=document.getElementById('msg');p.textContent="完整的加入、發文與管理功能需要連接 Bonfire 主程式。";
 if(a.tagName==='BUTTON'){let link=document.createElement('a');link.href=a.getAttribute('phx-value-uri');link.textContent=link.href;link.rel='noopener noreferrer';link.target='_blank';p.textContent='此論壇的公開來源網址 ';p.append(link)}
 document.querySelector('dialog').showModal()
},true);
sync();window.addEventListener('phx:page-loading-stop',sync);live.connect();
