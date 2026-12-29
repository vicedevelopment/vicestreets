-- Offline contract tests, with no game or launcher files.
local key = "profile_slot1_prism"
local profile = {xp=0,credits=0,stock=12,done=0,refused=0}
local store = {[key]=profile,corners={}}
for i=1,5 do store.corners[i]={x=i*100,y=1,z=2,radius=12} end
local log, cards, pins, callbacks = {},{},{},{}
local tick, pressed, page, waypoint, button, lastId, live, writes = nil,nil,nil,nil,0,0,nil,0
local pos, candidate = {x=0,y=1,z=2},true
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
local generation, allowCards, allowRows = 1,true,true
local allowHints,allowMenus,allowRings = true,true,true
local rings = {}
local vise={
    on_tick=function(f) tick=f end,
    on_unload=function(f) table.insert(callbacks,f) end,
    log=function(line) table.insert(log,line) end,
    storage={
        get=function(k) return clone(store[k]) end,
        set=function(k,v)
            assert(k==key or k=="corners")
            store[k]=clone(v); writes+=1; return true
        end,
    },
    input={just_pressed=function(k) return pressed==k end},
    native={
        available=yes,
        handle_valid=function(h) return h==player or h==ped end,
        call=function(name,signature,...)
            local args={...}
            if name=="PLAYER::PLAYER_PED_ID" then return player end
            if name=="ENTITY::DOES_ENTITY_EXIST" then return args[1]==player or candidate end
            if name=="ENTITY::IS_ENTITY_DEAD" then return false end
            if name=="ENTITY::GET_ENTITY_COORDS" then return pos.x+(if args[1]==ped then 1 else 0),pos.y,pos.z end
            if name=="PED::GET_CLOSEST_PED" then
                assert(typeof(args[7])=="buffer" and buffer.len(args[7])==16)
                if not candidate then return false end
                buffer.writestring(args[7],0,ped)
                return true
            end
            error("unexpected native "..name)
        end,
    },
    gameui={
        available=yes,generation=function() return generation end,
        picture_rgba=function(_,w,h,pixels) assert(#pixels==w*h*4); return "badge" end,
        picture_release=yes,
        notice=function(kind,title,text,image,seconds)
            if not allowCards and kind=="card" then return false,"offline rejection" end
            if kind=="card" then assert(title=="ViceStreets" and image=="badge" and not live)
            else assert(kind=="toast"); text=title end
            live=newId()
            table.insert(cards,text)
            return live
        end,
        cancel=function(id) assert(id==live);live=nil;return true end,
    },
}
local map={
    row=function(_,opts) assert(opts.label=="VICE STREETS"); if allowRows then return 221 end; return nil,"disabled" end,
    sprite=function(_,opts) assert(#opts.rgba==64*64*4); return 222 end,
    style=function(name,opts)
        assert(opts.category==221 and not opts.parent)
        if name=="vs_area" then return 224 end
        assert(opts.sprite==222); return 223
    end,
    category=function(_,opts) assert(opts.style==223); return true end,
    poi=function(name,z,cat,opts)
        assert(opts.persist==false and opts.text==name and cat=="vd_corners")
        local id=newId(); pins[id]=z; return id
    end,
    remove_poi=function(id) assert(pins[id]);pins[id]=nil;return true end,
    destination={set_coords=function(z) waypoint=z;return true end},
}
local world={
    COLORS={YELLOW=9,OBJECTIVE=7}, tick=noop,
    add_radius_blip=function(x,y,z,r,opts)
        if not allowRings then return nil end
        assert(opts.style==224 and r==45)
        local id=newId()
        rings[id]={x=x,color=opts.color}
        return id
    end,
    remove_blip=function(id) assert(rings[id]);rings[id]=nil;return true end,
    cleanup=function() rings={} end,
}
local function checkRings(expected,active)
    local n=0
    for _,ring in pairs(rings) do
        assert(ring.color==(if active==ring.x then 9 else 7))
        n+=1
    end
    assert(n==expected)
end
local game={map=map,close_all=function() pins={};page=nil end}
function game.menu(rows,opts)
    if not allowMenus then return false,"test denial" end
    assert(not page and #rows<=12 and rows[1].enabled==false)
    assert(opts.highlight>=2 and opts.highlight<=#rows)
    page={title=rows[1].text,rows=rows,callbacks=opts}
    return true
end
function game.hint(title,body,duration)
    if not allowHints then return nil,"test denial" end
    assert(#title>0 and #body>0 and duration>=4)
    table.insert(cards,body)
    return newId()
end
function game.is_menu_open() return page~=nil end
function game.close_menu() page=nil end
function game.update()
    if page and button~=0 then
        local old=page
        page=nil
        if button==-1 then old.callbacks.on_cancel()
        else
            assert(old.rows[button+1],"button outside list")
            old.callbacks.on_select(button+1,old.rows[button+1])
        end
    end
end
local modules={game_ui=game,world_nav=world}
local function require(name) return assert(modules[name],name) end
math.randomseed(42)
-- LOAD ENTRY
local function step(k,dt)
    button = if type(k)=="number" then k else 0
    pressed=k
    tick(dt or 0.1)
    for _,s in ipairs(log) do
        if s=="Vice Streets: card unavailable: offline rejection" and not allowCards then continue end
        assert(not string.find(s,"failed:") and not string.find(s,"unavailable:") and not string.find(s,"HUD:"),s)
    end
end
local function sequence(...)
    for _,k in ipairs({...}) do step(k) end
end
local function shows(s) assert(string.find(cards[#cards],s,1,true),cards[#cards].." expected "..s) end
step()
assert(count()==1 and writes==0 and store.corners[1].radius==12)
checkRings(1)
sequence("F8","E")
shows("Choose an unlocked corner")
assert(not string.find(cards[#cards],"F8"))
step("K")
shows("LV 1")
local n=#cards
for _=1,10 do step(nil,1) end
assert(#cards==n)
step("J")
assert(page.title=="VICE STREETS / Waypoints" and page.rows[2]=="Palm Pier" and #page.rows==3)
step(-1)
assert(not page and not waypoint)
step("J")
step(1)
assert(waypoint.x==100 and not page)
pos.x=200
step("E")
shows("Level 5 required")
pos.x=100
candidate=false
step("E")
shows("Shift started / 45 m")
checkRings(1,100)
pos.x=135
step("E")
shows("No contact within 3 m")
pos.x=141
step()
shows("Near the border")
pos.x=148
step()
shows("Return in 5s")
step("E")
assert(writes==0)
pos.x=133
step(nil,3)
shows("shift resumed")
candidate=true
step(nil,1.2)
step(nil,3.2)
shows("Accept request")
step("E")
assert(store[key].done+store[key].refused==1)
step("E")
assert(writes==1)
step(nil,2)
step("E")
assert(store[key].done+store[key].refused==2 and store[key].done>0)
assert(store[key].stock==12-store[key].done and store[key].credits==45*store[key].done)
pos.x=0
step()
checkRings(1,100)
step(nil,5.2)
checkRings(1)
shows("Shift over")
local earned=store[key]
assert(writes==2)
if not modules.streets.config.development then
    step("F7")
    assert(not page and writes==2)
    print("PASS: standard profile / editor disabled")
    return
end
local function confirm()
    local code=assert(string.match(page.rows[2],"%d%d%d"))
    shows(code)
    for i=1,3 do step(string.sub(code,i,i)) end
    assert(not page)
end
step("F7")
assert(page.rows[2]=="Corners" and page.rows[5]=="Reset all corners")
step(4)
assert(page.title=="Reset ALL corners?" and #page.rows==2)
step(1) -- accepting Cancel cannot reset
sequence("F7",4,"0") -- wrong first digit
assert(writes==2 and not page)
sequence("F7",4)
step(nil,13) -- expiry
assert(writes==2 and not page)
allowMenus=false
step("F7")
assert(not page and writes==2)
allowMenus=true
assert(not page and writes==2 and count()==1)
sequence("F7",1,4)
confirm()
assert(store.corners[1]==false and store.corners[2].x==200 and count()==0)
step("F8")
assert(store.corners[1].x==0 and count()==1)
pos.x=650
sequence("F7",1,3)
confirm()
assert(store.corners[1].x==650 and count()==1)
sequence("F7",3,1)
for _=1,5 do step(3) end
sequence(4,1)
confirm()
assert(count()==2 and store[key]==earned)
checkRings(2)
sequence("J",2)
assert(waypoint.x==200)
sequence("E","E","X")
assert(store[key]==earned and writes==5)
sequence("F7",3,3)
assert(count()==1 and store[key]==earned)
live=nil
generation+=1
step()
assert(count()==1)
sequence("F7",4)
confirm()
checkRings(0)
assert(count()==0 and writes==6 and store[key]==earned)
assert(not page and #store.corners==5)
assert(store[key]==earned and store[key].credits==earned.done*45)
-- Rejected native hints fall back to the prism card.
allowHints=false
step("K")
shows("LV ")
allowHints=true
assert(writes==6)
generation+=1
live=nil
allowRows=false
step("F8")
assert(count()==0)
step("J")
assert(page and #page.rows==3 and page.rows[2]=="Palm Pier")
step(1)
assert(waypoint.x==pos.x)
allowRows=true
allowRings=false
step(nil,16)
assert(count()==1)
checkRings(0)
allowRings=true
step(nil,16)
checkRings(1)
for _,f in ipairs(callbacks) do f("reload") end
print("PASS: stub SDK / hint and card, list callbacks, map rings, exit grace, NPC exchange, code checks, profile and recovery")
