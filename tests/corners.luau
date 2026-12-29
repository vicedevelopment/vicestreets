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
assert(not rules.edit(cleared,2,old[2],function() return false end))
assert(not cleared[2])
local moved = assert(rules.edit(cleared,2,{x=310,y=9,z=3},write))
assert(moved[2].x==310 and moved[3]==old[3])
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
