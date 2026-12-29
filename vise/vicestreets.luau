-- Vice Streets | offline VISE 0.9.10 | alpha.8
local rules = require("streets")
local game = require("game_ui")
local c = rules.config
local keys = c.keys
local function log(s) vise.log("Vice Streets: "..s) end
local phone = require("phone_comms")
local key = "profile_"..c.profile.."_"..c.item
local saved = rules.profile(vise.storage.get(key))
local dev = if c.development then require("streets_dev") else nil
local stats = if dev then dev.profile(rules,saved) else saved
local cornerKey = if c.profile == "slot1" then "corners" else "corners_"..c.profile
local zones = rules.layout(vise.storage.get(cornerKey) or {})
local time, nextContact = 0,0
local focus
local actor,contact,since,ticket
local function saveProfile(value)
    if stats ~= saved then return true end
    return vise.storage.set(key,value)
end

local function saveCorners(value)
    if stats ~= saved then return true end
    return vise.storage.set(cornerKey,value)
end

local shift = rules.new(stats,saveProfile,math.random)

local choosingArea=false
local function replies()
    if choosingArea then
        local rows={}
        for _,i in ipairs(rules.unlocked(zones,stats)) do
            table.insert(rows,{id="gps"..i,label="GPS "..c.tiers[i]})
        end
        table.insert(rows,{id="status",label="Back"})
        return rows
    end
    local active=shift.active()
    local choices={
        {id="status",label="Status"},
        {id="areas",label="Areas"},
        {id=if active then "stop" else "start",label=if active then "End shift" else "Start shift"},
        {id="nearest",label="Nearest GPS"},
    }
    return choices
end

local historyKey=if saved==stats then "connect_"..key else nil
local connect=require("streets_connect").new(phone,log,historyKey,replies)
local ui=require("streets_ui").new(game,connect,log)
local replying=false

local function notify(s,topic)
    log(s)
    if replying and connect.deliver(s,true) then return end
    ui.notice(s,time,topic)
end

local function clearContact()
    focus.clear()
    shift.cancel()
    contact,since,ticket = nil,nil,nil
    ui.discard("contact")
end

local function finish()
    shift.stop()
    clearContact()
    ui.discard("border")
    ui.discard("shift")
end

local function mark(index,pos)
    local updated,err = rules.edit(zones,index,pos,saveCorners)
    if not updated then notify(err); return end
    zones = updated
    local title = c.names[index]..(if stats == saved then " marked" else " (test)")
    if rules.level(stats) < c.required[index] then
        notify(title.." / Locked","mark")
    else notify(title.." / "..zones[index].radius.." m / Start in Connect","mark") end
end

local function position(ped)
    if not vise.native.handle_valid(ped) then return nil end
    if not vise.native.call("ENTITY::DOES_ENTITY_EXIST","h->b",ped) then return nil end
    if vise.native.call("ENTITY::IS_ENTITY_DEAD","h->b",ped) then return nil end
    local x,y,z = vise.native.call("ENTITY::GET_ENTITY_COORDS","h,b->v3",ped,true)
    if not (x and y and z) then return nil end
    return {x=x,y=y,z=z}
end

focus = require("streets_contact").new(game,rules,position,log)

local function navigate(id,pos)
    if not table.find(rules.unlocked(zones,stats),id) then return false end
    if not ui.route(zones[id]) then notify("Waypoint unavailable","route"); return false end
    notify("Waypoint: "..c.names[id].." / "..rules.distance(pos,zones[id]).." m","route")
    return true
end

local function nearest(pos)
    local best,distance = nil,math.huge
    for _,i in ipairs(rules.unlocked(zones,stats)) do
        local z = zones[i]
        local squared = (pos.x-z.x)^2+(pos.y-z.y)^2+(pos.z-z.z)^2
        if squared < distance then best,distance = i,squared end
    end
    return best
end

local function route(pos)
    local best=nearest(pos)
    if not best then notify("No unlocked corner marked","route"); return end
    navigate(best,pos)
end

local function status()
    local state=if shift.active() then "On shift: "..c.tiers[shift.zone()] else "Off shift"
    notify((if stats ~= saved then "TEST " else "")..rules.progress(stats).." / "..state.." / "..stats.stock.." "..c.item.." / $"..stats.credits,"status")
end

local function applyChange(action,value)
    if not dev or shift.active() then return false,"End the shift first" end
    if action=="reset" then
        local updated,err=rules.edit(zones,value,nil,saveCorners)
        if not updated then return false,err end
        for i=1,#c.names do zones[i]=updated[i] end
        ui.discard("mark")
        ui.discard("route")
    else
        local copy=table.clone(stats)
        if action=="level" and type(value)=="number" and value%1==0 and value>=1 and value<=20 then
            copy.xp=rules.threshold(value)
        elseif action=="refill" then
            copy.stock=c.stock
        else return false,"Invalid change" end
        if not saveProfile(copy) then return false,"Profile save failed" end
        stats.xp,stats.stock=copy.xp,copy.stock
        ui.discard("status")
        ui.discard("unlock")
    end
    return true
end

local function start(id,pos)
    if shift.active() then status(); return end
    if not id or not shift.check(id) then
        local reason=if id then c.tiers[id].." required." else "Outside an area."
        local target=nearest(pos)
        local hint=if target then "Nearest GPS: "..c.names[target] else "No unlocked area marked."
        notify(reason.." Off shift. "..hint,"eligibility")
    elseif time<nextContact then notify("Wait a moment before starting again.")
    elseif stats.stock==0 and not shift.refill(id) then notify("Refill failed")
    elseif shift.start(id) then
        notify("Shift started / "..zones[id].radius.." m. Focus within "..c.range.." m. Offer prism: "..keys.interact.." or D-pad Right.","shift")
    else notify("Shift unavailable") end
end

local function openMessages()
    replying=true
    status()
    replying=false
end

local config=require("streets_config")
local app = require("streets_phone").new(game,rules,config,require("streets_view"),{
    route=navigate,log=log,openMessages=openMessages,onIcon=connect.avatar,
    fallback=function() notify("Open this text or choose Connect in WhatUp for status, GPS and shifts.","phone") end,
    shift=function(pos,active)
        if active then finish(); notify("Shift ended","shift"); return "Shift ended" end
        start(rules.corner(zones,pos),pos)
        return if shift.active() then "Shift started" else "Check Connect for eligibility"
    end,
    panel=if dev then dev.panel(rules,config,applyChange) else nil,
})

local function outside()
    if dev and c.allowMark and rules.vacant(zones) then return keys.mark.." Mark a corner / "..keys.routes.." Nearest" end
    if #rules.unlocked(zones,stats)>0 then return keys.routes.." Route to nearest corner" end
    return "No unlocked corners assigned"
end


local function handleReply(action,pos,id)
    if action=="start" then start(id,pos)
    elseif action=="stop" and shift.active() then
        finish()
        notify("Shift ended","shift")
    elseif action=="nearest" then route(pos)
    elseif action=="areas" then
        local list={}
        for _,i in ipairs(rules.unlocked(zones,stats)) do
            table.insert(list,c.tiers[i].." "..rules.distance(pos,zones[i]).." m")
        end
        choosingArea=#list>0
        notify(if choosingArea then "Choose a waypoint. "..table.concat(list," / ") else "No unlocked areas marked.")
    elseif string.match(action,"^gps[1-5]$") then
        local i=tonumber(string.sub(action,4))
        if not table.find(rules.unlocked(zones,stats),i) then status() else navigate(i,pos) end
    else status() end
end

local phoneWarning=false
local lastArea
local function update()
    if vise.gameui.available() then ui.update() end
    local action=connect.take()
    if action then log("Connect action / "..action) end
    local player = vise.native.call("PLAYER::PLAYER_PED_ID","->h")
    local pos = position(player)
    if player ~= actor or not pos then
        action=nil
        app.hide()
        finish()
    end
    actor = player
    if not pos then return end
    local id = rules.corner(zones,pos)
    local area=if not id then "outside" elseif rules.level(stats)<c.required[id] then c.tiers[id].." locked" else c.tiers[id].." eligible"
    if area~=lastArea then log("area / "..area); lastArea=area end
    local ok,inPhone = pcall(app.tick,time,stats,zones,pos,shift.active())
    if not ok then
        app.hide()
        if not phoneWarning then log("phone unavailable: "..tostring(inPhone)); phoneWarning=true end
        inPhone=false
    end
    if not action and not inPhone and shift.active() and vise.input.just_pressed(keys.stop) then
        finish()
        notify("Shift ended","shift")
        return
    end
    local boundary,meters = shift.observe(zones,pos,time)
    local paused = boundary == "paused" or boundary == "outside"
    if boundary == "ended" then
        finish()
        notify("Shift over / outside the corner","shift")
        return
    elseif paused then
        clearContact()
        if boundary == "outside" then
            notify("Outside by "..meters.." m. Return to keep your shift.","border")
        elseif not inPhone and vise.input.just_pressed(keys.interact) then
            notify("Return to the corner to continue","border")
        end
    elseif boundary == "returned" then
        notify("Back inside / shift resumed","border")
    elseif boundary == "edge" then
        notify("Near the border / "..meters.." m to the edge","border")
    end
    if action then
        clearContact()
        replying=true
        local ok=pcall(handleReply,action,pos,id)
        replying,choosingArea=false,false
        if not ok then log("Connect action unavailable"); status() end
        return
    end
    if inPhone then clearContact(); return end
    if dev and vise.input.just_pressed(keys.dev) then
        clearContact()
        notify(dev.inspect(rules,zones,pos,id,stats~=saved),"inspect")
        return
    end
    if vise.input.just_pressed(keys.routes) then clearContact(); route(pos); return end
    if vise.input.just_pressed(keys.status) then clearContact(); status(); return end
    if paused then return end
    local eligible = shift.check(id)
    if dev and vise.input.just_pressed(keys.mark) then
        if shift.active() then clearContact(); notify("End shift in Connect before marking"); return end
        if not c.allowMark then notify("Marking disabled"); return end
        if id then
            notify(c.names[id].." / "..zones[id].radius.." m"..(if eligible then " / Start in Connect" else " / "..c.tiers[id].." required"))
            return
        end
        local index = rules.vacant(zones)
        if not index then notify("All marked / "..outside()); return end
        mark(index,pos)
        return
    end
    local interact = vise.input.just_pressed(keys.interact)
    if not eligible or not shift.active() then
        if interact then start(id,pos) end
        return
    end
    if time < nextContact then return end
    local ped,reason = focus.current(actor,pos,zones,id,time)
    if not ped and contact and focus.gap(reason,time) then
        shift.cancel()
        ticket,since=nil,time
        return
    end
    if ped ~= contact then
        clearContact()
        contact,since = ped,time
    end
    if not ped then
        if interact then
            notify(if reason=="outside shift area" then "Both of you need to be inside the area."
                else "Focus a pedestrian on foot within "..c.range.." m.","contact")
        end
        return
    end
    local offer=interact or vise.input.pad_just_pressed("DPAD_RIGHT")
    local picked,fallback = focus.pick(ped,offer)
    if fallback and not picked then notify("Offer prism: "..keys.interact.." or D-pad Right / stay focused","contact") end
    if not picked then
        if not ticket and time-since >= c.requestDelay then
            ticket = shift.invite(id,ped,"npc",time)
            if ticket then focus.request() end
        end
        return
    end
    ticket = ticket or shift.invite(id,ped,"player",time)
    local previous = rules.rank(stats)
    local result = shift.resolve(id,ped,ticket,time)
    clearContact()
    if not result then notify("Request expired"); return end
    local current = rules.rank(stats)
    if current > previous then
        result ..= " / "..c.tiers[current].." unlocked"
    end
    if not shift.active() then finish(); result ..= " / Shift ended" end
    notify(result,if current > previous then "unlock" else "result")
    nextContact = time+c.cooldown
end


vise.on_unload(function(reason)
    if reason~="shutdown" then app.unload(); finish() end
end)
local mapRetry, warned = 0,false
log("alpha.8 loaded / Connect notifications")
vise.on_tick(function(dt)
    time += dt
    if not vise.native.available() then connect.take(); app.hide(); finish(); return end
    local ok,err = pcall(update)
    if not ok then
        app.hide()
        finish()
        if not warned then log("update failed: "..tostring(err)); warned = true end
        return
    end
    if not actor or not vise.native.handle_valid(actor) then return end
    ui.display(time)
    if time >= mapRetry then
        local synced,why = pcall(ui.sync,time,rules.unlocked(zones,stats),zones,c.names)
        if not synced then
            mapRetry = time+15
            log("map unavailable: "..tostring(why))
        end
    end
end)
