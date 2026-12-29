-- Offline contract tests, with no game or launcher files.
local key = "profile_slot1_prism"
local profile = {xp=0,credits=0,stock=12,done=0,refused=0}
local store = {[key]=profile,corners={}}
for i=1,2 do store.corners[i]={x=i*500,y=i,z=i*2,radius=12} end
local log, sms, pins, callbacks, ticks = {},{},{},{},{}
local pressed,waypoint,lastId,writes,clock = nil,nil,0,0,0
local sentAt = -100
local blocked = {}
local function forbidden(name)
    table.insert(blocked,name)
    error("unexpected operation "..name)
end
local function delivered(body)
    assert(clock-sentAt>=3.49 and #body<=120)
    table.insert(sms,body)
    sentAt=clock
    return 1
end
local pos, candidate = {x=0,y=1,z=2},true
local prompt,disabled,invalid,offset=nil,false,nil,1
local player,ped = string.rep("A",16),string.rep("B",16)
local function newId() lastId += 1; return lastId end
local function count()
    local n=0
    for _ in pairs(pins) do n+=1 end
    return n
end
local function yes() return true end
local function noop() end
local function clone(value)
    if type(value)~="table" then return value end
    local copy={}
    for k,v in pairs(value) do copy[k]=clone(v) end
    return copy
end
local generation = 1
local vise={
    on_tick=function(f) table.insert(ticks,f) end,
    joaat=function(name) assert(name=="vicestreets_connect"); return 42 end,
    on_unload=function(f) table.insert(callbacks,f) end,
    log=function(line) table.insert(log,line) end,
    storage={
        get=function(k) return clone(store[k]) end,
        set=function(k,v)
            assert(k==key or k=="corners")
            store[k]=clone(v); writes+=1; return true
        end,
    },
    input={just_pressed=function(k)
        if not table.find({"E","J","K","F7","F8","X"},k) then forbidden(k) end
        return pressed==k
    end},
    native={
        available=yes,
        resolve=function(n) return n end,
        handle_valid=function(h) return h==player or h==ped end,
        call=function(name,signature,...)
            local args={...}
            if name=="PLAYER::PLAYER_PED_ID" then return player end
            if name=="ENTITY::DOES_ENTITY_EXIST" then return args[1]==player or candidate end
            if name=="ENTITY::IS_ENTITY_DEAD" then return args[1]==ped and invalid=="dead" end
            if name=="ENTITY::GET_ENTITY_COORDS" then return pos.x+(if args[1]==ped then offset else 0),pos.y,pos.z end
            if name=="PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY" then
                assert(signature=="i32,buf,b,b->b" and args[1]==0 and not args[3] and not args[4])
                assert(typeof(args[2])=="buffer" and buffer.len(args[2])==16)
                if not candidate then return false end
                buffer.writestring(args[2],0,if invalid=="self" then player else ped)
                return true
            end
            if name=="ENTITY::IS_ENTITY_A_PED" then return invalid~="prop" end
            if name=="PED::IS_PED_A_PLAYER" then return invalid=="player" end
            if name=="PED::IS_PED_HUMAN" then return invalid~="animal" end
            if name=="VISE::_PHONE_NOTIFY" then
                local function decode(b) return buffer.readstring(b,0,buffer.len(b)-1) end
                assert(args[1]==42 and decode(args[2])=="Connect" and decode(args[3])=="Connect")
                assert(args[5]==1 and args[6]==0 and args[7]==3500)
                return delivered(decode(args[4]))
            end
            if name=="VISE::_SMS_CLEAR_THREAD" and pressed=="unload" then return true end
            forbidden(name)
        end,
    },
    gameui={available=yes,generation=function() return generation end},
}
local icon="vicestreets/corner.png"
local map={
    row=function(_,o) assert(o.label=="VICE STREETS" and o.glyph and o.image==icon);return 221 end,
    sprite=function(_,o) assert(o.image==icon and o.shape=="circle" and o.rim_color==0xFFFFFF);return 222 end,
    style=function(_,o) assert(o.category==221 and o.sprite==222 and not o.parent);return 223 end,
    category=function(_,o) assert(o.style==223);return true end,
    poi=function(name,z,cat,opts)
        assert(string.match(name,"^%a+ area$") and not opts.persist and opts.text==name)
        local id=newId(); pins[id]=z;return id
    end,
    remove_poi=function(id) assert(pins[id]);pins[id]=nil;return true end,
    destination={set_coords=function(z) waypoint=clone(z);return true end},
}
local modules={game_ui={map=map,update=noop,close_all=function() pins={} end}}
function modules.game_ui.prompt_on(h,text,at,press)
    assert(h==ped and text=="Offer prism" and at[3]==1 and not prompt)
    if disabled then return nil,"no provider" end
    prompt={press=press,text=text,
        exists=function(self) return prompt==self end,
        remove=function(self) assert(self==prompt);prompt=nil end,
        set_text=function(self,s) self.text=s end}
    return prompt
end
local function require(name) return assert(modules[name],name) end
modules.phone_comms={
    contact=function(c) assert(c.name=="Connect" and c.callable==false and c.textable);return c end,
    send_sms=function(c,text,opts)
        assert(c.name=="Connect" and opts.style=="sms" and not opts.vibrate)
        delivered(text)
        return true
    end,
}
math.randomseed(42)
-- LOAD ENTRY
local function step(k,dt)
    local elapsed=dt or 0.1
    clock+=elapsed
    pressed=k
    for _,tick in ipairs(ticks) do tick(elapsed) end
    assert(#blocked==0,blocked[1])
    for _,line in ipairs(log) do
        assert(not string.find(line,"failed:") and not string.find(line,"declined:") and not string.find(line,"map unavailable:"),line)
    end
end
local function shows(s) assert(#sms>0 and string.find(sms[#sms],s,1,true),tostring(sms[#sms]).." expected "..s) end
step()
assert(writes==0 and #sms==0 and count()==1 and not waypoint)
step("K")
shows("Unknown / 260 XP to Hustler")
for _=1,45 do step("K") end
assert(#sms==1)
pos.x=997
step("J")
shows("Waypoint: Unknown area")
assert(waypoint.x==500 and waypoint.y==1 and waypoint.z==2)
step("F7",4)
if modules.streets.config.development then shows("Hustler area") end
assert(writes==0 and count()==1)
step("E",4)
shows("Hustler required")
pos.x=500
step("F8",4)
shows("225 m")
candidate=false
step("E",4)
shows("Shift started")
step("E",4)
shows("Focus a pedestrian")
local n=#sms
for _=1,120 do step() end
assert(#sms==n and count()==1)
pos.x=719
step()
shows("Near the border")
pos.x=728
step()
step("E")
assert(writes==0)
pos.x=632
step(nil,3.6)
shows("shift resumed")
candidate=true
for _,reason in ipairs({"self","animal","player","prop","dead"}) do
    invalid=reason
    step("E")
    assert(not prompt and writes==0)
end
invalid=nil
offset=4
step("E")
assert(not prompt)
offset=1
pos.x=725
step()
assert(not prompt)
pos.x=630
step()
local stale=prompt.press
stale()
candidate=false
step()
assert(not prompt and writes==0)
candidate=true
step()
stale()
step("E",4)
assert(prompt.text=="Accept request" and writes==0)
prompt.press()
prompt.press()
step(nil,0.1)
assert(not prompt)
assert(writes==1 and store[key].done+store[key].refused==1)
step("E")
assert(writes==1)
disabled=true
step(nil,2)
step("E",2)
disabled=false
assert(writes==2 and store[key].done>0)
assert(store[key].stock==12-store[key].done and store[key].credits==store[key].done*45)
step("X",4)
shows("Shift ended")
local earned=store[key]
step("F7",4)
step("F7",0.1)
assert(writes==2 and earned==store[key])
step("E",4)
pos.x=760
step()
step(nil,5.1)
step(nil,3.6)
shows("Shift over")
pos.x=1550
step("F8",4)
shows("Regular area marked")
assert(writes==3 and store.corners[3].x==pos.x and count()==1)
assert(waypoint.x==500 and store[key]==earned)
generation+=1
step()
assert(count()==1)
local open=modules.streets.unlocked(store.corners,{xp=modules.streets.threshold(9)})
assert(#open==3)
if modules.streets.config.development then
    local dev=modules.streets_dev
    dev.testLevel,dev.testStock=9,2
    local copy=dev.profile(modules.streets,earned)
    assert(copy~=earned and copy.stock==2 and modules.streets.level(copy)==9)
end
-- A regular exchange still awards XP after a reload.
pos.x=500
step("E",4)
step(nil,0.2)
local level=modules.streets.level(store[key])
for i=1,7 do
    if modules.streets.level(store[key])>level then break end
    if prompt then prompt.press() end
    step(nil,4)
    step(nil,1.5)
end
assert(modules.streets.level(store[key])>level)
shows("XP")
assert(waypoint.x==500)
pressed="unload"
for _,f in ipairs(callbacks) do f("reload") end
assert(#blocked==0,blocked[1])
print("PASS: Connect SMS, throttle, nearest unlocked GPS, single pictogram POI, no modal controls, profile isolation, exchanges and grace")
