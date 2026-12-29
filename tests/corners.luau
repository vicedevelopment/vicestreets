local rules = require("../vise/lib/streets")
local old = {}
for i=1,5 do old[i]={x=i*40,y=0,z=5,radius=12} end
local p = rules.profile({xp=0,stock=4,credits=75,done=1,refused=2})
local saves = 0
local function write(z)
    assert(#z == 5)
    saves += 1
    return true
end
assert(rules.vacant(old) == nil)
assert(#rules.unlocked(old,p)==1)
local cleared = assert(rules.edit(old,2,nil,write))
assert(old[2] and not cleared[2] and rules.corner(cleared,old[3])==3)
assert(rules.vacant(cleared)==2)
assert(not rules.edit(cleared,2,old[1],write) and saves==1)
assert(not rules.edit(cleared,2,{x=310,y=9,z=3},function() return false end))
assert(not cleared[2])
local moved = assert(rules.edit(cleared,2,{x=310,y=9,z=3},write))
assert(moved[2].x==310 and moved[3].x==old[3].x and moved[3].y==old[3].y and moved[3].z==old[3].z)
for level=1,20 do
    local test=table.clone(p)
    test.xp=rules.threshold(level)
    assert(#rules.unlocked(moved,test)==math.ceil(level/4))
    assert(rules.level(test)==level)
end
assert(not rules.corner(moved,{x=310,y=9,z=10}))
local empty=assert(rules.edit(moved,"all",nil,write))
assert(#rules.unlocked(empty,p)==0 and rules.vacant(empty)==1)
assert(p.xp==0 and p.stock==4 and p.credits==75 and p.done==1 and p.refused==2)
assert(saves==3)
print("PASS: legacy slots, clears, overlap, write failure, height, 20 level gates and profile isolation")
local original={{x=0,y=0,z=0,radius=12}}
local wide=rules.layout(original)
assert(wide[1].radius==225 and original[1].radius==12)
assert(rules.corner(wide,{x=35,y=0,z=0})==1)
local close=rules.layout(old)
assert(close[1].radius==19 and close[2].radius==19)
assert(not rules.edit(wide,2,{x=89,y=0,z=0},write))
local mixed=rules.layout({original[1],{x=60,y=0,z=0,radius=32}})
assert(mixed[1].radius==27 and mixed[2].radius==32)
rules.config.radius=500
assert(rules.layout(wide)[1].radius==450)
rules.config.radius=1
assert(rules.layout(wide)[1].radius==20)
rules.config.radius=225
local prev={{x=8,y=1,z=4,radius=45}}
local upgraded=rules.layout(prev)
assert(upgraded[1].x==8 and upgraded[1].y==1 and upgraded[1].z==4)
assert(upgraded[1].radius==225 and prev[1].radius==45)
local manual=rules.layout({{x=0,y=0,z=0,radius=45,autoRadius=false}})
assert(manual[1].radius==45)
local pair=rules.layout({prev[1],{x=308,y=1,z=4,radius=45,autoRadius=true}})
assert(pair[1].radius==149 and pair[2].radius==149)
assert(rules.corner(pair,{x=158,y=1,z=4})==nil)
for i,level in ipairs(rules.config.required) do
    local n,title,left,nextName=rules.rank({xp=rules.threshold(level)})
    assert(n==i and title==rules.config.tiers[i])
    assert((left>0 and nextName~=nil) or i==5)
end
local sim=rules.new(p,function() return true end,function() return 1 end)
local function watch(x,t) return sim.observe(wide,{x=x,y=0,z=0},t) end
assert(sim.start(1) and sim.zone()==1)
local before=sim.invite(1,"ped","npc",0)
assert(watch(211,1)=="edge" and watch(220,2)=="inside")
assert(watch(226,3)=="outside" and watch(230,4)=="paused")
assert(not sim.resolve(1,"ped",before,4) and not sim.invite(1,"ped","player",4))
assert(watch(223,7.9)=="returned" and not sim.resolve(1,"ped",before,8))
assert(sim.invite(1,"ped","player",8))
assert(watch(229,9)=="outside" and watch(229,14)=="ended" and not sim.active())
assert(sim.start(1))
assert(sim.observe(wide,{x=0,y=0,z=10},20)=="outside")
assert(watch(0,26)=="ended")
print("PASS: radius migration, config limits, overlap, edge warning, exit grace and stale tickets")
