-- Vice Streets | offline VISE 0.9.10 | alpha.6
local rules = require("streets")
local game = require("game_ui")
local c = rules.config
local keys = c.keys
local function log(s) vise.log("Vice Streets: "..s) end
local phone = require("phone_comms")
local ui = require("streets_ui").new(game,phone,log)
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

local function notify(s,topic)
    log(s)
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
    else notify(title.." / "..zones[index].radius.." m / "..keys.interact.." Start","mark") end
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

local function route(pos)
    local best,distance = nil,math.huge
    for _,i in ipairs(rules.unlocked(zones,stats)) do
        local z = zones[i]
        local squared = (pos.x-z.x)^2+(pos.y-z.y)^2+(pos.z-z.z)^2
        if squared < distance then best,distance = i,squared end
    end
    if not best then notify("No unlocked corner marked","route"); return end
    navigate(best,pos)
end

local function status()
    notify((if stats ~= saved then "TEST " else "")..rules.progress(stats).." / "..stats.stock.." "..c.item.." / $"..stats.credits,"status")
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

local config=require("streets_config")
local app = require("streets_phone").new(game,rules,config,require("streets_view"),{
    route=navigate,status=status,log=log,
    panel=if dev then dev.panel(rules,config,applyChange) else nil,
})

local function outside()
    if c.allowMark and rules.vacant(zones) then return keys.mark.." Mark a corner / "..keys.routes.." Nearest" end
    if #rules.unlocked(zones,stats)>0 then return keys.routes.." Route to nearest corner" end
    return "No unlocked corners assigned"
end

local phoneWarning=false
local function update()
    if vise.gameui.available() then ui.update() end
    local player = vise.native.call("PLAYER::PLAYER_PED_ID","->h")
    local pos = position(player)
    if player ~= actor or not pos then
        app.hide()
        finish()
    end
    actor = player
    if not pos then return end
    local id = rules.corner(zones,pos)
    local ok,inPhone = pcall(app.tick,time,stats,zones,pos,shift.active())
    if not ok then
        app.hide()
        if not phoneWarning then log("phone unavailable: "..tostring(inPhone)); phoneWarning=true end
        inPhone=false
    end
    if not inPhone and shift.active() and vise.input.just_pressed(keys.stop) then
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
    if inPhone then clearContact(); return end
    if dev and vise.input.just_pressed(keys.dev) then
        notify(dev.inspect(rules,zones,pos,id,stats~=saved),"inspect")
        return
    end
    if vise.input.just_pressed(keys.routes) then route(pos); return end
    if vise.input.just_pressed(keys.status) then status(); return end
    if paused then return end
    local eligible = shift.check(id)
    if vise.input.just_pressed(keys.mark) then
        if shift.active() then notify(keys.stop.." End shift before marking"); return end
        if not c.allowMark then notify("Marking disabled"); return end
        if id then
            notify(c.names[id].." / "..zones[id].radius.." m"..(if eligible then " / "..keys.interact.." Start" else " / "..c.tiers[id].." required"))
            return
        end
        local index = rules.vacant(zones)
        if not index then notify("All marked / "..outside()); return end
        mark(index,pos)
        return
    end
    local interact = vise.input.just_pressed(keys.interact)
    if not id then
        if interact then notify(outside()) end
        return
    end
    if not eligible then
        if interact then notify(c.names[id].." / "..c.tiers[id].." required") end
        return
    end
    if not shift.active() then
        if interact and time >= nextContact then
            if stats.stock == 0 then
                notify(if shift.refill(id) then "Stock restored" else "Refill failed")
            elseif shift.start(id) then
                notify("Shift started / "..zones[id].radius.." m / Focus a pedestrian / "..keys.stop.." End","shift")
            end
        end
        return
    end
    if time < nextContact then return end
    local ped = focus.current(actor,pos,zones,id)
    if ped ~= contact then
        clearContact()
        contact,since = ped,time
    end
    if not ped then
        if interact then notify("Focus a pedestrian within "..c.range.." m.","contact") end
        return
    end
    local picked = focus.pick(ped,interact)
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


vise.on_unload(function() app.hide(); finish() end)
local mapRetry, warned = 0,false
log("alpha.6 loaded / Connect notifications")
vise.on_tick(function(dt)
    time += dt
    if not vise.native.available() then app.hide(); finish(); return end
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
