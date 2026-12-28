import test from 'node:test'
import assert from 'node:assert/strict'
import {game,seeded,rules} from './core.ts'
function setup(overrides={}){
 let time=0
 const db=new Map()
 const create=(id='Aman')=>game(id,{
  load:key=>db.get(key),commit:(key,item,p)=>{assert.equal(item,rules.item);db.set(key,p)}
 },()=>time,seeded(42),{...rules,...overrides})
 const g=create()
 g.move(320)
 return {g,create,tick:()=>time+=rules.delay}
}
test('boundaries, locked tiers and leaving cancel offers',()=>{
 const {g}=setup()
 for(const x of [NaN,Infinity,199,441,960]){g.move(x);assert.equal(g.start(),false)}
 g.move(200);assert.ok(g.start());assert.ok(!g.start())
 const a=g.invite('npc')
 g.move(440);assert.ok(g.state().session)
 g.move(441);assert.ok(!g.state().session)
 g.move(300);g.start();assert.equal(g.resolve(a),null)
})
test('validate request and commit once across initiation modes',()=>{
 const {g,tick}=setup()
 assert.equal(g.invite('npc'),null)
 g.start();assert.equal(g.invite('bad'),null)
 const a=g.invite('player')
 for(const change of [{id:0},{session:0},{mode:'npc'}])assert.equal(g.resolve({...a,...change}),null)
 assert.ok(g.resolve(a).accepted)
 assert.equal(g.invite('npc'),null)
 tick();assert.equal(g.resolve(a),null)
 const b=g.invite('npc');assert.ok(g.resolve(b).accepted)
 const s=g.state()
 assert.deepEqual([s.stock,s.credits,s.done,s.level],[10,90,2,2])
})
test('refusal and mock signal with session cap',()=>{
 const {g}=setup({refusal:1,signal:1,limit:1})
 g.start();assert.deepEqual(g.resolve(g.invite('npc')),{accepted:false,signal:true})
 const s=g.state()
 assert.deepEqual([s.session,s.stock,s.credits,s.xp,s.refused],[0,12,0,0,1])
})
test('save isolation, refill, tier unlock and max level',()=>{
 const {g,create,tick}=setup({stock:1,refusal:0})
 for(let i=0;i<120;i++){
 assert.ok(g.start());g.resolve(g.invite('player'));assert.ok(!g.start())
 assert.ok(g.refill());assert.ok(!g.refill());tick()
 }
 const loaded=create();loaded.move(2880)
 assert.ok(loaded.start());assert.equal(loaded.state().level,20)
 assert.equal(create('Rico').state().xp,0)
})
