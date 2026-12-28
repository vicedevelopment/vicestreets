const $=s=>document.querySelector(s), dialog=$('dialog'), action=$('#action'), who=$('select')
const memory=new Map()
let offline=false
const adapter={
 load(id,item){
   const k='vice.v1.'+id+'.'+item
   try{return memory.get(k)??JSON.parse(localStorage.getItem(k))}
   catch{offline=true;return memory.get(k)}
 },
 commit(id,item,p){
   const k='vice.v1.'+id+'.'+item
   memory.set(k,p)
   try{localStorage.setItem(k,JSON.stringify(p))}catch{offline=true}
 }
}
const now=()=>performance.now()
let sim,x,index,dir=0,due=0,hand=0,last=now(),timer
function toast(s){
 clearTimeout(timer);$('#toast').textContent=s;$('#toast').hidden=false
 timer=setTimeout(()=>$('#toast').hidden=true,1900)
}
function travel(i){
 sim.stop();index=i%rules.zones.length
 const z=rules.zones[index]
 x=(z.left+z.right)/2;sim.move(x);hand=0;dir=0
}
function init(){sim=game(who.value,adapter,now,Math.random);travel(0)}
init()
function interact(){
 const s=sim.state()
 if(!s.zone){travel(index);return}
 if(!s.eligible){toast('Unlock at level '+(1+s.zone.tier*4));return}
 if(!s.stock){sim.refill();toast('Demo inventory refilled');return}
 if(!s.session){sim.start();due=now()+3000;return}
 if(s.waiting)return
 const result=sim.resolve(s.offer||sim.invite('player'))
 if(!result)return
 hand=result.accepted?now()+750:0
 due=now()+3600
 toast((result.accepted?'+'+rules.xp+' XP   ·   +'+rules.credits+' credits':'Offer declined')+
 (result.signal?' · RP alert':'')+(!sim.state().session?' · Shift over':''))
}
function phone(){
 if(dialog.open){dialog.close();return}
 dir=0
 const s=sim.state(),i=Math.floor((s.level-1)/4),base=rules.thresholds[s.level-1],next=rules.thresholds[s.level]
 $('#profile').innerHTML='<h2>'+rules.tiers[i]+' · LV '+s.level+'</h2><progress value="'+(next?s.xp-base:1)+'" max="'+(next?next-base:1)+'"></progress><br>'+s.xp+' XP · '+(next?next-s.xp+' to next level':'Max level')+
 '<p>'+s.done+' complete · '+s.refused+' refused<br>'+s.credits+' credits · '+s.stock+' × '+rules.item+'</p><small>CORNERS / BADGES</small><p>'+
 rules.zones.map((z,j)=>'<section><span>'+z.name+'</span>'+(j<=i?'<b>◆ '+rules.badges[j]+'</b>':'LV '+(4*j+1))+'</section>').join('')+'</p><small>STORY · COMING LATER</small><p>Midnight Radio · Solo / Co-op</p>'+(offline?'Session only · storage unavailable':'')
 dialog.showModal()
}
who.onchange=()=>{init();dialog.close();phone()}
$('#phone').onclick=$('#close').onclick=phone
$('#travel').onclick=()=>travel(index+1)
action.onclick=interact
function walk(d){
 const active=sim.state().session
 x=Math.max(0,Math.min(3199,x+d))
 index=Math.floor(x/640);sim.move(x)
 if(active&&!sim.state().session){hand=0;toast('Left corner · Shift over')}
}
for(const [id,d] of [['#left',-1],['#right',1]]){
 $(id).onpointerdown=e=>{e.currentTarget.setPointerCapture(e.pointerId);dir=d;walk(d*5)}
 $(id).onlostpointercapture=()=>dir=0
 $(id).onclick=e=>{if(!e.detail)walk(20*d)}
}
const direction=k=>({a:-1,d:1,arrowleft:-1,arrowright:1})[k.toLowerCase()]
window.onkeydown=e=>{
 if(e.repeat||e.ctrlKey||e.altKey||e.metaKey)return
 const k=e.key.toLowerCase()
 if(k==='p')return phone()
 if(dialog.open)return
 if(direction(k)){dir=direction(k);walk(dir*4)}
 if(k==='e')interact()
 if(k==='escape'){sim.stop();hand=0}
}
window.onkeyup=e=>{if(direction(e.key)===dir)dir=0}
window.onblur=()=>dir=0
function frame(t){
 const width=innerWidth<=650?Math.round(320*canvas.clientWidth/canvas.clientHeight):640
 if(canvas.width!==width)canvas.width=width
 if(dir)walk(dir*Math.min(50,t-last)*.14)
 last=t
 let s=sim.state()
 if(!dialog.open&&s.session&&!s.offer&&t>=due){sim.invite('npc');s=sim.state()}
 const text=!s.zone?'Return to corner':!s.eligible?'Locked · Level '+(s.zone.tier*4+1):!s.stock?'E  ·  Refill demo stock':!s.session?'E  ·  Start shift':s.waiting?'One moment…':s.offer?'E  ·  Accept request':'E  ·  Offer prism'
 if(action.textContent!==text)action.textContent=text
 paint(x,index,rules.zones[index].name,t,dir,t<hand?39:s.offer?48:s.session?72:96,t<hand,!s.eligible)
 requestAnimationFrame(frame)
}
requestAnimationFrame(frame)
