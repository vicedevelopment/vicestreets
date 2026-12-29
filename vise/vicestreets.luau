-- Vice Streets | offline VISE 0.9.10 | alpha.5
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
local zones = rules.layout(vise.storage.get("corners") or {})
local time, nextContact, scanAt, probe = 0,0,0,0
local actor,contact,since,ticket
local shift = rules.new(stats,function(value)
    if stats ~= saved then return true end
    return vise.storage.set(key,value)
end,math.random)

local function notify(s,topic)
    log(s)
    ui.notice(s,time,topic)
end

local function finish()
    shift.stop()
    contact,since,ticket = nil,nil,nil
    ui.discard("contact")
    ui.discard("border")
    ui.discard("shift")
end

local function mark(index,pos)
    local updated,err = rules.edit(zones,index,pos,function(value)
        if stats ~= saved then return true end
        return vise.storage.set("corners",value)
    end)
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

-- Offset the query so the player is outside its search radius.
-- Rotate through eight overlapping search circles, then recheck distance.
local function nearby(pos,id)
    local out = buffer.create(16)
    local angle = probe * math.pi/4
    probe = (probe+3)%8
    local r = c.range*0.62
    local found = vise.native.call("PED::GET_CLOSEST_PED","v3,f32,b,b,buf,b,b,b,b->b",
        pos.x+r*math.cos(angle),pos.y+r*math.sin(angle),pos.z,
        r*0.98,true,true,out,false,false,false,false)
    if not found then return nil end
    local candidate = buffer.readstring(out,0,16)
    if candidate == actor then return nil end
    local at = position(candidate)
    if at and rules.corner(zones,at) == id and rules.near(pos,at) then return candidate end
    return nil
end

local function route(pos)
    local best,distance = nil,math.huge
    for _,i in ipairs(rules.unlocked(zones,stats)) do
        local z = zones[i]
        local squared = (pos.x-z.x)^2+(pos.y-z.y)^2+(pos.z-z.z)^2
        if squared < distance then best,distance = i,squared end
    end
    if not best then notify("No unlocked corner marked","route"); return end
    if ui.route(zones[best]) then
        notify("Waypoint: "..c.names[best].." / "..rules.distance(pos,zones[best]).." m","route")
    else notify("Waypoint unavailable","route") end
end

local function outside()
    if c.allowMark and rules.vacant(zones) then return keys.mark.." Mark a corner / "..keys.routes.." Nearest" end
    if #rules.unlocked(zones,stats)>0 then return keys.routes.." Route to nearest corner" end
    return "No unlocked corners assigned"
end

local function update()
    local player = vise.native.call("PLAYER::PLAYER_PED_ID","->h")
    local pos = position(player)
    if player ~= actor or not pos then
        finish()
    end
    actor = player
    if not pos then return end
    local id = rules.corner(zones,pos)
    if shift.active() and vise.input.just_pressed(keys.stop) then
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
        contact, since, ticket = nil,nil,nil
        ui.discard("contact")
        if boundary == "outside" then
            notify("Outside by "..meters.." m. Return to keep your shift.","border")
        elseif vise.input.just_pressed(keys.interact) then
            notify("Return to the corner to continue","border")
        end
    elseif boundary == "returned" then
        notify("Back inside / shift resumed","border")
    elseif boundary == "edge" then
        notify("Near the border / "..meters.." m to the edge","border")
    end
    if dev and vise.input.just_pressed(keys.dev) then
        notify(dev.inspect(rules,zones,pos,id,stats~=saved),"inspect")
        return
    end
    if vise.input.just_pressed(keys.routes) then route(pos); return end
    if vise.input.just_pressed(keys.status) then
        local level = rules.level(stats)
        local xp = if level == 20 then "MAX" else stats.xp.."/"..rules.threshold(level+1).." XP"
        notify((if stats ~= saved then "TEST " else "").."LV "..level.."   "..xp.."   "..stats.stock.." "..c.item.."   $"..stats.credits,"status")
        return
    end
    if paused then return end
    local eligible = shift.check(id)
    if vise.input.just_pressed(keys.mark) then
        if shift.active() then notify(keys.stop.." End shift before marking"); return end
        if not c.allowMark then notify("Marking disabled"); return end
        if id then
            notify(c.names[id].." / "..zones[id].radius.." m"..(if eligible then " / "..keys.interact.." Start" else " / Level "..c.required[id].." required"))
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
        if interact then notify(c.names[id].." / Level "..c.required[id].." required") end
        return
    end
    if not shift.active() then
        if interact and time >= nextContact then
            if stats.stock == 0 then
                notify(if shift.refill(id) then "Stock restored" else "Refill failed")
            elseif shift.start(id) then
                notify("Shift started / "..zones[id].radius.." m / "..keys.interact.." near a pedestrian / "..keys.stop.." End","shift")
            end
        end
        return
    end
    local npc = contact and position(contact)
    if not npc or rules.corner(zones,npc) ~= id or not rules.near(pos,npc) then
        if contact then
            shift.cancel()
            ui.discard("contact")
            contact, since, ticket = nil,nil,nil
        end
        if time >= scanAt and time >= nextContact then
            scanAt = time+0.12
            contact = nearby(pos,id)
        end
        if not contact then
            if interact and time >= nextContact then
                notify("No contact within "..c.range.." m. Try a pedestrian on foot.","contact")
            end
            return
        end
        vise.log("Vice Streets: nearby contact found")
    end
    since = since or time
    if not ticket and time-since >= c.requestDelay then
        ticket = shift.invite(id,contact,"npc",time)
        if ticket and not interact then notify("Someone nearby is asking / "..keys.interact.." Accept","contact") end
    end
    if not interact then return end
    ticket = ticket or shift.invite(id,contact,"player",time)
    local level = rules.level(stats)
    local result = shift.resolve(id,contact,ticket,time)
    if not result then notify("Request expired"); return end
    ui.discard("contact")
    local current = rules.level(stats)
    if current > level then
        result ..= " / Level "..current
        for i,needed in ipairs(c.required) do
            if level < needed and current >= needed then result ..= " / "..c.names[i].." unlocked" end
        end
    end
    if not shift.active() then finish(); result ..= " / Shift ended" end
    notify(result,if current > level then "unlock" else "result")
    nextContact = time+c.cooldown
    ticket, since, contact = nil,nil,nil
end


local mapRetry, warned = 0,false
log("alpha.5 loaded / Connect notifications")
vise.on_tick(function(dt)
    time += dt
    if not vise.native.available() then finish(); return end
    local ok,err = pcall(update)
    if not ok then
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
