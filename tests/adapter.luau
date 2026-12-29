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
local prompt,unfocused,invalid,offset=nil,false,nil,1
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
local failWrite=false
local generation = 1
local textReady=true
local filling,badRect=false,false
local tile,paints,labels,overlay,hudReady,phoneOpen=nil,{},{},0,true,false
local openedThread,avatar,bound=0,nil,0
local thread,commands,queue,registered={},"",nil,false
local historyKey="connect_"..key
store[historyKey]={{from="contact",text="Old message"},{from="player",text="Start shift"}}
local function bubble(from,body) table.insert(thread,{from=from,text=body}) end
local bridge={
    contact_add=function(name,title,iconKey,_,_,prior)
        if registered then assert(prior==51) end
        bound+=1
        avatar=iconKey
        assert(name=="Connect" and title=="Vice Streets")
        registered=true
        return 51
    end,
    contact_remove=yes,
    contact_poll=noop,
    is_open=function() return phoneOpen end,
    screen_rect=function() if badRect then return nil end;return 0.775,0.445,0.175,0.485 end,
    screen_state=function() return {home_active=phoneOpen,home_fill_active=filling,overlay_token=overlay} end,
    overlay_set=function(token,on)
        assert(token==99)
        overlay=if on then token else 0
        return true
    end,
}
local vise={
    on_tick=function(f) table.insert(ticks,f) end,
    joaat=function(name) assert(name=="vicestreets_connect"); return 42 end,
    on_unload=function(f) table.insert(callbacks,f) end,
    log=function(line) table.insert(log,line) end,
    storage={
        get=function(k) return clone(store[k]) end,
        set=function(k,v)
            if k==historyKey then store[k]=clone(v); return true end
            assert(k==key or k=="corners")
            if failWrite then return false end
            store[k]=clone(v); writes+=1; return true
        end,
    },
    input={pad_just_pressed=function(k) return pressed=="pad_"..k end,just_pressed=function(k)
        if overlay==99 then return pressed==k end
        if not table.find({"E","J","K","F7","F8","X"},k) then forbidden(k) end
        return pressed==k
    end},
    native={
        available=yes,
        resolve=function(n) return n end,
        handle_valid=function(h) return h==player or h==ped end,
        call=function(name,signature,...)
            local args={...}
            if name=="VISE::_GET_TEXT_LABEL" then
                assert(args[1]==770 and args[3]==512)
                buffer.writestring(args[2],0,"WhatUp")
                return 6
            end
            if name=="MAP::_BLIP_SET_TEXT_BY_HASH" then assert(args[2]==77);return end
            if name=="PLAYER::PLAYER_PED_ID" then return player end
            if name=="ENTITY::DOES_ENTITY_EXIST" then return args[1]==player or candidate end
            if name=="ENTITY::IS_ENTITY_DEAD" then return args[1]==ped and invalid=="dead" end
            if name=="ENTITY::GET_ENTITY_COORDS" then return pos.x+(if args[1]==ped then offset else 0),pos.y,pos.z end
            if name=="PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY" then
                assert(signature=="i32,buf,b,b->b" and args[1]==0 and not args[3] and not args[4])
                assert(typeof(args[2])=="buffer" and buffer.len(args[2])==16)
                if not candidate or unfocused then return false end
                buffer.writestring(args[2],0,if invalid=="self" then player else ped)
                return true
            end
            if name=="ENTITY::IS_ENTITY_A_PED" then return invalid~="prop" end
            if name=="PED::IS_PED_A_PLAYER" then return invalid=="player" end
            if name=="PED::IS_PED_IN_ANY_VEHICLE" then return invalid=="riding" end
            if name=="PED::IS_PED_HUMAN" then return invalid~="animal" end
            if name=="VISE::_SMS_SEND" then
                assert(registered and args[1]==51)
                bubble(if args[3]==1 then "player" else "contact",buffer.readstring(args[2],0,buffer.len(args[2])-1))
                return #thread
            end
            if name=="VISE::_SMS_SET_REPLIES" then
                assert(args[1]==51)
                commands=buffer.readstring(args[2],0,buffer.len(args[2])-1)
                return 1
            end
            if name=="VISE::_SMS_POLL_REPLY" then
                if args[2]==-2 and openedThread>0 then openedThread-=1;return 1 end
                if args[2]==-3 and queue then local pick=queue;queue=nil;return pick end
                return -1
            end
            if name=="VISE::_PHONE_NOTIFY" then
                local function decode(b) return buffer.readstring(b,0,buffer.len(b)-1) end
                assert(args[1]==51 and decode(args[2])=="Connect" and decode(args[3])=="Connect")
                assert(args[5]==1 and args[6]==0 and args[7]==3500)
                return delivered(decode(args[4]))
            end
            if name=="VISE::_SMS_CLEAR_THREAD" and pressed=="unload" then return true end
            forbidden(name)
        end,
    },
    gameui={available=yes,generation=function() return generation end,phone=bridge},
    ui={
        available=function() return hudReady end,
        viewport_size=function() return 1920,1080 end,
        on_hud=function(f) table.insert(paints,f) end,
        draw_rect=noop,draw_line=noop,
        draw_text_px=function(x,y,text)
            if not textReady then return false end
            table.insert(labels,text)
            return true
        end,
        push_clip_rect=function(x,y,w,h) assert(w<400 and h<600 and x>1300 and y>400) end,
        pop_clip_rect=noop,
    },
}
local icon="vicestreets/corner.png"
local map={
    row=function(_,o) assert(o.label=="VICE STREETS" and o.glyph and o.image==icon);return 221 end,
    sprite=function(_,o) assert(o.image==icon and o.shape=="circle" and o.rim_color==0xFFFFFF);return 222 end,
    style=function(_,o) assert(o.category==221 and o.sprite==222 and not o.parent);return 223 end,
    category=function(_,o) assert(o.style==223);return true end,
    poi=function(name,z,cat,opts)
        assert(string.match(name,"^Marked corner %d$") and not opts.persist and opts.text==name)
        local id=newId(); pins[id]=z;return id
    end,
    remove_poi=function(id) assert(pins[id]);pins[id]=nil;return true end,
    destination={set_coords=function(z) waypoint=clone(z);return true end},
}
local modules={game_ui={map=map,update=noop,close_all=function() pins={} end}}
modules.game_ui.phone={app=function(options)
    assert(options.id=="vicestreets" and options.label=="Vice Streets" and (options.icon_path=="vicestreets/corner.png" or options.icon_key=="501"))
    tile=options
    return 99
end}
local cue,drawCue,device
vise.input.is_down=function(k) return device=="mouse" and k==2 end
vise.input.pad_is_down=function(k) return device=="pad" and k=="LT" end
vise.input.pad_axis=function() return 0 end
vise.input.pad_connected=function() return true end
modules.ui_kit={
    hud=function(fn)
        assert(not drawCue)
        drawCue=fn
        return {remove=function() drawCue=nil end}
    end,
    tick=function(dt) assert(dt>0);drawCue() end,
    width=function() return 1920 end,height=function() return 1080 end,
    draw={cap_size=function(n) return n end},
    text=function(s) cue=s end,
    hints=function(list) cue=list[1][1] end,
}
modules.game_ui.menu=function(rows,opts)
    assert(not prompt and rows[2]=="Leave")
    prompt=opts
    prompt.rows=rows
    return true
end
modules.game_ui.is_menu_open=function() return prompt~=nil end
modules.game_ui.close_menu=function() prompt=nil end
local function pick(row)
    local old=assert(prompt)
    prompt=nil
    if row then old.on_select(row) else old.on_cancel() end
end
local rings={}
modules.world_nav={
    add_radius_blip=function(x,y,z,r,opts)
        assert(opts.style==223 and opts.sprite==222 and r==225)
        local id=newId()
        rings[id]=x
        return id
    end,
    remove_blip=function(id) assert(rings[id]);rings[id]=nil;return true end,
}
vise.gameui.text_key=function(name) assert(string.find(name," boundary"));return 77 end
vise.gameui.text_key_release=function(k) assert(k==77) end
local function require(name) return assert(modules[name],name) end
local mockContact
modules.phone_comms={
    contact=function(c)
        assert(c.name=="Connect" and c.callable and c.textable)
        c.native_id=bridge.contact_add(c.name,c.subtitle,c.avatar,nil,true,c.native_id)
        function c:send_reply(text) bubble("player",text); self.on_reply(text) end
        mockContact=c
        return c
    end,
    send_sms=function(c,text,opts)
        bubble("contact",text)
        if opts.replies then
            c.rows=opts.replies
            local names={}
            for _,row in ipairs(c.rows) do table.insert(names,row.label) end
            commands=table.concat(names,"\n")
        end
        if not opts.silent then delivered(text) end
        return true
    end,
}
math.randomseed(42)
-- LOAD ENTRY
local function step(k,dt)
    local elapsed=dt or 0.1
    cue=nil
    clock+=elapsed
    pressed=k
    if mockContact and queue then mockContact.on_reply(mockContact.rows[queue+1].id);queue=nil end
    for _,tick in ipairs(ticks) do tick(elapsed) end
    labels={}
    if hudReady then for _,paint in ipairs(paints) do paint() end end
    assert(#blocked==0,blocked[1])
    for _,line in ipairs(log) do
        assert(not string.find(line,"failed:") and not string.find(line,"declined:") and not string.find(line,"map unavailable:") and not string.find(line,"phone unavailable:"),line)
    end
end
local function shows(s) assert(#sms>0 and string.find(sms[#sms],s,1,true),tostring(sms[#sms]).." expected "..s) end
step()
assert(writes==0 and #sms==0 and count()==1 and not waypoint)
local rid,x=next(rings)
assert(x==500 and next(rings,rid)==nil)
assert(registered and thread[1].text=="Old message" and thread[2].from=="player")
assert(string.find(commands,"Start shift",1,true))
local function reply(n)
    queue=n
    step()
    assert(not queue)
    return thread[#thread].text
end
assert(string.find(reply(0),"12 Weed",1,true))
assert(string.find(reply(2),"Outside",1,true))
assert(writes==0 and #sms==0)
step("K")
shows("Unknown / 260 XP to Hustler")
for _=1,45 do step("K") end
assert(#sms==1)
pos.x=997
assert(string.find(reply(2),"Hustler required",1,true))
assert(string.find(reply(1),"Waypoint: Marked corner 1",1,true))
assert(commands=="Status\nNearest GPS\nStart shift\nGPS 1")
assert(string.find(reply(0),"Off shift",1,true))
waypoint=nil
assert(string.find(reply(3),"Waypoint: Marked corner 1",1,true) and waypoint.x==500)
step("J")
shows("Waypoint: Marked corner 1")
assert(waypoint.x==500 and waypoint.y==1 and waypoint.z==2)
step("F7",4)
if modules.streets.config.development then shows("Marked corner 2") end
assert(writes==0 and count()==1)
step("E",4)
shows("Hustler required")
pos.x=500
step("F8",4)
if modules.streets.config.development then shows("225 m") end
candidate=false
assert(string.find(reply(2),"Shift started",1,true) and string.find(commands,"End shift",1,true))
assert(string.find(reply(2),"Shift ended",1,true))
assert(#store[historyKey]<=12 and writes==0)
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
for _,reason in ipairs({"self","animal","player","prop","dead","riding"}) do
    invalid=reason
    step("E")
    assert(not prompt and not cue and writes==0)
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
assert(not prompt and not cue)
step(nil,0.2)
assert(cue=="E  -  Offer" and not drawCue)
device="pad"
step()
assert(cue=="btn_dpad_right")
device="mouse"
step()
assert(cue=="E  -  Offer")
device=nil
step("E")
local stale=assert(prompt)
assert(not cue and prompt.rows[1]=="Offer Weed")
ped=string.rep("C",16)
step()
assert(not prompt and writes==0)
step("E")
stale.on_select(1)
step()
assert(prompt and writes==0)
pick(nil)
step()
step("E")
step(nil,11)
assert(not prompt and writes==0)
step("E")
pick(1)
offset=5
step()
assert(not prompt and writes==0)
offset=1
step()
step("E",4)
assert(prompt.rows[1]=="Accept request")
unfocused=true
local old=prompt
pick(1)
old.on_select(1)
step()
unfocused=false
assert(writes==1 and store[key].done+store[key].refused==1)
step("E")
assert(writes==1 and not prompt)
step("E",4)
pick(2)
step()
assert(writes==1)
for i=2,5 do
    step(if i==2 then "pad_DPAD_RIGHT" else "E",4)
    assert(prompt and writes==i-1)
    pick(1)
    step()
    assert(not prompt and writes==i)
end
assert(store[key].done>0 and store[key].stock==12-store[key].done and store[key].credits==store[key].done*45)
step("E",4)
step("X")
assert(not prompt and writes==5)
print("PASS: native list, Back, Leave, expiry, focus changes, replay, keyboard and controller")
local earned=store[key]
step("F7",4)
step("F7",0.1)
assert(writes==5 and earned==store[key])
step("E",4)
pos.x=760
step()
step(nil,5.1)
step(nil,3.6)
shows("Shift over")
pos.x=1550
step("F8",4)
if modules.streets.config.development then
    shows("Marked corner 3 marked")
    assert(writes==6 and store.corners[3].x==pos.x and count()==1)
else
    assert(writes==5 and not store.corners[3])
end
assert(waypoint.x==500 and store[key]==earned)
generation+=1
step()
assert(count()==1)
local open=modules.streets.unlocked(store.corners,{xp=modules.streets.threshold(9)})
assert(#open==(if modules.streets.config.development then 3 else 2))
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
    step("E",4)
    if prompt then pick(1); step() end
    step(nil,1.5)
end
assert(modules.streets.level(store[key])>level)
shows("XP")
assert(waypoint.x==500)
-- Launch the actual registered callback, draw its phone-only view,
-- exercise navigation, then remove display support and verify release.
assert(tile and #labels==0)
step("X",4)
local before=writes
phoneOpen=true
filling=true
tile.on_open(99)
step("ENTER")
assert(overlay==0 and #labels==0 and writes==before)
filling=false
badRect=true
step("ENTER")
assert(overlay==99 and #labels==0)
-- A native grid reset can clear ownership before the first usable frame.
overlay=0
badRect=false
step("ENTER")
assert(writes==before)
local access=modules.streets.config.development and modules.streets_config.password~=nil
assert((table.find(labels,"Vice Streets Admin")~=nil)==access)
assert(overlay==99 and table.find(labels,"Marked corner 1") and not table.find(labels,"Marked corner 2"))
local _,_,left=modules.streets.rank(store[key])
assert(table.find(labels,left.." XP to Hustler"))
waypoint=nil
step("E")
assert(not waypoint and writes==before)
step("pad_A")
assert(waypoint.x==500 and table.find(labels,"Waypoint set"))
step("DOWN")
step("ENTER")
assert(table.find(labels,"Shift started"))
step()
assert(table.find(labels,"End shift"))
step("ENTER")
assert(table.find(labels,"Shift ended"))
step("pad_B")
assert(overlay==0)
hudReady=false
tile.on_open(99)
step(nil,4)
assert(overlay==0 and writes==before)
shows("Connect in WhatUp")
hudReady=true
tile.on_open(99)
step()
phoneOpen=false
step()
assert(overlay==0 and writes==before)
phoneOpen=true
tile.on_open(99)
step()
hudReady=false
step("ENTER")
assert(overlay==0 and writes==before)
hudReady=true
phoneOpen=false
if access then
    local secret=modules.streets_config.password
    local function has(s) assert(table.find(labels,s),"missing "..s) end
    local function enter()
        phoneOpen=true
        tile.on_open(99)
        step()
        has("Vice Streets Admin")
        step("UP")
        step("ENTER")
        has("Password")
    end
    local function login()
        for i=1,#secret do
            step(string.byte(string.upper(secret),i))
            has(string.rep("*",i))
        end
        step("ENTER")
        has("Set level")
    end
    local function confirm()
        step("ENTER")
        has("Cancel")
        has("1 / 2")
        step("DOWN")
        has("2 / 2")
        step("ENTER")
    end
    enter()
    step("ENTER")
    has("Incorrect password")
    assert(before==writes)
    login()
    step("RIGHT")
    step("ENTER")
    step("ENTER")
    has("Cancelled")
    assert(before==writes)
    -- The confirmation selection has to render successfully first.
    step("ENTER")
    textReady=false
    step("DOWN")
    step("ENTER")
    assert(writes==before)
    step("ENTER",0.7)
    assert(overlay==0 and writes==before)
    textReady=true
    enter()
    login()
    local start=modules.streets.level(store[key])
    for _=start,8 do step("pad_DPAD_RIGHT") end
    has("Regular  9")
    confirm()
    has("Regular")
    assert(writes==before+1 and count()==3 and store[key].xp==modules.streets.threshold(9))
    local rep=store[key].xp
    for _=1,10 do step("LEFT") end
    has("Unknown  1")
    confirm()
    assert(count()==1 and store[key].xp==0)
    for _=1,8 do step("RIGHT") end
    confirm()
    assert(count()==3 and store[key].xp==rep)
    before+=2
    step("BACKSPACE")
    has("Marked corner 2")
    step("DOWN")
    step("ENTER")
    assert(waypoint.x==1000)
    step("BACKSPACE")
    assert(overlay==0)
    phoneOpen=false
    step("E",4)
    enter()
    login()
    step("DOWN")
    step("ENTER")
    has("End the shift first")
    assert(writes==before+1)
    phoneOpen=false
    step()
    step("X",4)
    enter()
    login()
    step("DOWN")
    confirm()
    assert(writes==before+2 and store[key].stock==12)
    step("DOWN")
    step("DOWN")
    step("DOWN")
    step("ENTER")
    has("Reset Hustler")
    step("DOWN")
    -- Close before committing. No pending action can survive reentry.
    phoneOpen=false
    step("ENTER")
    assert(overlay==0 and writes==before+2)
    enter()
    login()
    for _=1,3 do step("DOWN") end
    failWrite=true
    confirm()
    has("Corner save failed")
    assert(writes==before+2 and count()==3)
    failWrite=false
    for _=1,3 do step("DOWN") end
    confirm()
    assert(writes==before+3 and count()==2 and not store.corners[2] and store.corners[3].x==1550)
    step("UP")
    confirm()
    assert(writes==before+4 and count()==0 and not next(rings) and store[key].xp==rep)
    step("BACKSPACE")
    has("No areas marked")
    step("BACKSPACE")
    assert(overlay==0)
    print("PASS: masked local gate, relock, cancel, confirmation, level gates, selected GPS, refill, failed write and resets")
end
assert(#store[historyKey]<=12)
print("PASS: native contact, silent history replay, reply dispatch, guarded start and stop, nearest route")
-- Frame-generation case: no HUD callbacks, no app overlay. Register only
-- an unlocked, positively identified Messages tile and reuse its own UI.
phoneOpen=true
hudReady=false
generation+=1
local added,poll,removed,released=0,false,0,0
local grid={{tile_id=3,display_name="Photos"},{tile_id=4,label_hash=770}}
bridge.unlocked_apps=function() return grid end
vise.gameui.picture_load=function(path) assert(path=="vicestreets/phone.png");return "501" end
vise.gameui.picture_release=function(id) assert(id=="501");released+=1 end
bridge.app_add=function(id,name,iconKey,target)
    assert(id=="vicestreets" and name=="Vice Streets" and target==4 and iconKey=="501")
    added+=1
    return 75
end
bridge.app_remove=function(id) assert(id==75);removed+=1 end
bridge.app_poll=function(id) assert(id==75);if poll then poll=false;return id end;return false end
step()
assert(added==1 and overlay==0)
local old=#thread
poll=true
step()
assert(#thread==old and overlay==0)
poll=true
step()
assert(#thread==old)
poll=true
step(nil,2)
assert(#thread==old,"reopening the tile duplicated a status")
generation+=1
grid[2].locked=true
step()
step(nil,2)
assert(added==1 and removed==1 and released==1)
generation+=1
grid[2].locked=false
table.insert(grid,{custom=true,tile_id=4})
step()
step(nil,2)
assert(added==1 and overlay==0)
print("PASS: localized Messages shortcut, missing HUD, one launch, locked or occupied tile, release")
-- Mirror the reported invalid_arg and a second phone visit with no HUD.
generation+=1
grid[2].locked=false
grid[3]=nil
local attempts=0
vise.gameui.picture_load=function(path,name)
    attempts+=1
    if path=="vicestreets/phone.png" then
        assert(name=="vicestreets_home_v8")
        return false,"invalid_arg"
    end
    assert(path=="vicestreets/corner.png" and not name)
    return "0x502"
end
bridge.app_add=function(_,_,iconKey,target)
    assert(iconKey=="0x502" and target==4)
    return 75
end
step()
assert(bound==2 and avatar=="0x502" and attempts==2)
for visit=1,2 do
    phoneOpen=false
    step(nil,2)
    phoneOpen=true
    poll=true
    local banners=#sms
    step()
    if mockContact then mockContact.on_text_open() else openedThread=1 end
    step()
    assert(string.find(reply(0),"Off shift",1,true))
    assert(#sms==banners and bound==2 and attempts==2 and overlay==0)
end
local openedCount=0
for _,line in ipairs(log) do if string.find(line,"Connect thread opened",1,true) then openedCount+=1 end end
assert(openedCount==2)
-- A permanent error on both icons must not create an endless retry loop.
generation+=1
local failures=0
vise.gameui.picture_load=function() return false,"invalid_arg" end
modules.game_ui.phone.app=function(o)
    assert(o.icon_path=="vicestreets/corner.png")
    failures+=1
    return nil,"invalid_arg"
end
step()
step(nil,16)
assert(failures==1)
print("PASS: invalid icon fallback, repeated native thread callbacks without notification, bounded retries")
pressed="unload"
for _,f in ipairs(callbacks) do f("reload") end
assert(#blocked==0,blocked[1])
print("PASS: Connect SMS, throttle, nearest unlocked GPS, single pictogram POI, no global input capture, profile isolation, exchanges and grace")
print("PASS: home tile, painted rank and route, back, close, grid fill, no persistent HUD, overlay loss")
