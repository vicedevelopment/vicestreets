export const rules = {
  item:'prism', credits:45, xp:25, stock:12, limit:8, delay:1400,
  refusal:.24, signal:.08,
  thresholds:Array.from({length:20},(_,i)=>50*i+5*i*(i-1)),
  tiers:['Rookie','Local','Regular','Icon','Legend'],
  badges:['Mint','Amber','Coral','Lilac','Gold'],
  zones:['Palm Pier','Orchid Row','Solar Plaza','Indigo Bay','Crown Heights']
    .map((name,i)=>({name,left:i*640+200,right:i*640+440,tier:i}))
}
type Profile = {xp:number, credits:number, done:number, refused:number, stock:number}
export interface Inventory {
  load(character:string,item:string):Profile | null
  commit(character:string,item:string,next:Profile):void
}
export function seeded(seed:number){
  return ()=> (seed=(Math.imul(seed,1664525)+1013904223)>>>0)/4294967296
}
export function game(character:string, inventory:Inventory, clock:()=>number, random:()=>number, c=rules){
  if(!character.trim()) throw Error('Invalid character')
  let p=inventory.load(character,c.item) ?? {xp:0,credits:0,done:0,refused:0,stock:c.stock}
  if(![p.xp,p.credits,p.done,p.refused,p.stock].every(v=>Number.isSafeInteger(v)&&v>=0)||p.stock>c.stock)
    throw Error('Invalid save')
  let serial=0, session=0, used=0, ready=0, x=-1
  type Offer={id:number, session:number, mode:'npc'|'player'}
  let offer:Offer|null=null
  const zone=()=>c.zones.find(z=>x>=z.left&&x<=z.right)
  const level=()=>c.thresholds.filter(t=>p.xp>=t).length
  const eligible=()=> (zone()?.tier??Infinity)<=Math.floor((level()-1)/4)
  function stop(){ session=0; offer=null }
  function move(position:number){
    const old=zone()
    x=Number.isFinite(position)?position:-1
    if(!zone()||zone()!==old) stop()
  }
  function start(){
    if(session||!eligible()||!p.stock) return false
    used=0
    session=++serial
    return true
  }
  function invite(mode:Offer['mode']){
    if(!session||!eligible()||offer||clock()<ready||!['npc','player'].includes(mode)) return null
    offer={mode,id:++serial,session}
    return {...offer}
  }
  function resolve(request:Offer){
    if(!offer||!request||!session||request.session!==session||request.id!==offer.id||
       request.mode!==offer.mode||!eligible()||clock()<ready||used>=c.limit||!p.stock) return null
    const accepted=random()>=c.refusal
    const signal=random()<c.signal
    const next=accepted?{...p,stock:p.stock-1,done:p.done+1,credits:p.credits+c.credits,xp:p.xp+c.xp}
      :{...p,refused:p.refused+1}
    inventory.commit(character,c.item,next)
    p=next
    offer=null
    ready=clock()+c.delay
    if(++used>=c.limit||!p.stock) stop()
    return {accepted,signal}
  }
  function refill(){
    if(session||p.stock||!eligible()) return false
    const next={...p,stock:c.stock}
    inventory.commit(character,c.item,next)
    p=next
    return true
  }
  return {move,start,stop,invite,resolve,refill,state:()=>({...p,level:level(),zone:zone(),eligible:eligible(),
    session,offer:offer&&{...offer},waiting:clock()<ready})}
}
