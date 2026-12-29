-- Vice Streets | offline VISE 0.9.10 | alpha.4
local rules = require("streets")
local world = require("world_nav")
local game = require("game_ui")
local c = rules.config
local keys = c.keys
local function log(s) vise.log("Vice Streets: "..s) end
local ui = require("streets_ui").new(game,world,log)
local key = "profile_"..c.profile.."_"..c.item
local saved = rules.profile(vise.storage.get(key))
local stats = saved
local zones = rules.layout(vise.storage.get("corners") or {})
local time, nextContact, scanAt, probe = 0,0,0,0
local actor,contact,since,ticket,shift
local prompt = ""
local dev, route
local function notify(s)
    log(s)
    ui.notice(s)
end

local function finish()
    if shift then shift.stop() end
    contact, since, ticket = nil,nil,nil
end

local function useProfile(p)
    finish()
    stats = p
    shift = rules.new(p,function(value)
        if p ~= saved then return true end -- temporary test copy never touches persistence
        return vise.storage.set(key,value)
    end,math.random)
end
useProfile(saved)

local function edit(index,pos)
    local updated,err = rules.edit(zones,index,pos,function(value)
        return vise.storage.set("corners",value)
    end)
    if not updated then notify(err); return end
    zones = updated
    if index == "all" then notify("Corners reset. Profile unchanged.")
    elseif not pos then notify(c.names[index].." cleared")
    elseif rules.level(stats) < c.required[index] then
        notify(c.names[index].." saved / unlocks at level "..c.required[index])
    else notify(c.names[index].." saved / "..zones[index].radius.." m / "..keys.interact.." Start") end
end

if c.development then
    dev = require("streets_dev").new(ui,rules,{
        edit=edit,
        testing=function() return stats ~= saved end,
        test=function(level,stock)
            local p = table.clone(stats)
            if rules.level(p) ~= level then p.xp = rules.threshold(level) end
            p.stock = stock
            useProfile(p)
            notify("Test copy / Level "..level.." / "..stock.." "..c.item)
        end,
        restore=function() useProfile(saved); notify("Saved profile active") end,
    })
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

local function routes(pos)
    if route then
        local pick = ui.button()
        if pick == 0 then return end
        local index = route[pick]
        route = nil
        ui.close()
        if not index then return end
        if zones[index] and rules.level(stats) >= c.required[index] and ui.route(zones[index]) then
            notify("Waypoint / "..c.names[index])
        else
            notify("Waypoint unavailable")
        end
        return
    end
    local open = rules.unlocked(zones,stats)
    if #open == 0 then notify("No unlocked corners marked"); return end
    table.sort(open,function(a,b)
        return rules.distance(pos,zones[a]) < rules.distance(pos,zones[b])
    end)
    local choices = {}
    for i,index in ipairs(open) do choices[i] = c.names[index] end
    table.insert(choices,"Close")
    local first = open[1]
    local detail = string.format("Set waypoint / Nearest: %s (%d m)",c.names[first],rules.distance(pos,zones[first]))
    if ui.list("VICE STREETS / Waypoints",detail,choices) then route = open end
end

local function outside()
    if c.allowMark and rules.vacant(zones) then return keys.mark.." Mark a corner / "..keys.routes.." Routes" end
    if #rules.unlocked(zones,stats)>0 then return keys.routes.." Choose an unlocked corner" end
    return "No unlocked corners assigned"
end

local function update()
    prompt = ""
    local player = vise.native.call("PLAYER::PLAYER_PED_ID","->h")
    local pos = position(player)
    if player ~= actor or not pos then
        finish()
        if dev and dev.active() then dev.close() end
        if route then ui.close(); route = nil end
    end
    actor = player
    if not pos then return end
    local id = rules.corner(zones,pos)
    if shift.active() and vise.input.just_pressed(keys.stop) then
        finish()
        notify("Shift ended")
        return
    end
    local boundary,meters = shift.observe(zones,pos,time)
    if boundary == "ended" then
        finish()
        notify("Shift over / outside the corner")
        return
    elseif boundary == "paused" or boundary == "outside" then
        contact, since, ticket = nil,nil,nil
        if boundary == "outside" then
            notify("Outside by "..meters.." m / Return in "..c.grace.."s to keep your shift")
        elseif vise.input.just_pressed(keys.interact) then
            notify("Return inside the circle to continue")
        end
        return
    elseif boundary == "returned" then
        notify("Back inside / shift resumed")
    elseif boundary == "edge" then
        notify("Near the border / "..meters.." m to the edge")
    end
    local eligible = shift.check(id)
    if dev and dev.active() then
        if vise.input.just_pressed(keys.dev) then dev.close() else dev.poll(pos,zones,stats,time) end
        return
    end
    if route then
        if vise.input.just_pressed(keys.routes) then ui.close(); route = nil else routes(pos) end
        return
    end
    if dev and vise.input.just_pressed(keys.dev) then
        if shift.active() then notify(keys.stop.." End shift before editing") else dev.open(pos,zones,stats) end
        return
    end
    if vise.input.just_pressed(keys.routes) then
        if shift.active() then notify(keys.stop.." End shift before routing") else routes(pos) end
        return
    end
    if vise.input.just_pressed(keys.status) then
        local level = rules.level(stats)
        local xp = if level == 20 then "MAX" else stats.xp.."/"..rules.threshold(level+1).." XP"
        notify((if stats ~= saved then "TEST " else "").."LV "..level.."   "..xp.."   "..stats.stock.." "..c.item.."   $"..stats.credits)
        return
    end
    if vise.input.just_pressed(keys.mark) then
        if shift.active() then notify(keys.stop.." End shift before marking"); return end
        if not c.allowMark then notify("Marking disabled"); return end
        if id then
            notify(c.names[id].." / "..zones[id].radius.." m"..(if eligible then " / "..keys.interact.." Start" else " / Level "..c.required[id].." required"))
            return
        end
        local index = rules.vacant(zones)
        if not index then notify("All marked / "..outside()); return end
        edit(index,pos)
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
        prompt = c.names[id].." / "..zones[id].radius.." m / "..keys.interact..(if stats.stock == 0 then " Refill" else " Start shift")
        if interact and time >= nextContact then
            if stats.stock == 0 then
                notify(if shift.refill(id) then "Stock restored" else "Refill failed")
            elseif shift.start(id) then
                log("Shift started / "..c.names[id])
                prompt = "Shift started / "..zones[id].radius.." m zone / "..keys.stop.." End"
                notify(prompt)
            end
        end
        return
    end
    local npc = contact and position(contact)
    if not npc or rules.corner(zones,npc) ~= id or not rules.near(pos,npc) then
        if contact then
            shift.cancel()
            contact, since, ticket = nil,nil,nil
        end
        if time >= scanAt and time >= nextContact then
            scanAt = time+0.12
            contact = nearby(pos,id)
        end
        if not contact then
            prompt = "Walk within "..c.range.." m of a pedestrian / "..keys.stop.." End"
            if interact then
                if time < nextContact then notify("Wait for the next contact")
                else notify("No contact within "..c.range.." m / Stay inside the "..zones[id].radius.." m zone") end
            end
            return
        end
        vise.log("Vice Streets: nearby contact found")
    end
    since = since or time
    if not ticket and time-since >= c.requestDelay then
        ticket = shift.invite(id,contact,"npc",time)
    end
    prompt = keys.interact..(if ticket then " Accept request" else " Offer "..c.item).." / "..keys.stop.." End"
    if not interact then return end
    ticket = ticket or shift.invite(id,contact,"player",time)
    local level = rules.level(stats)
    local result = shift.resolve(id,contact,ticket,time)
    if not result then notify("Request expired"); return end
    if rules.level(stats) > level then result ..= "   /   Level "..rules.level(stats) end
    notify(result)
    prompt = ""
    nextContact = time+c.cooldown
    ticket, since, contact = nil,nil,nil
end


local mapRetry, warned, started = 0,false,false
log("alpha.4 loaded / native lists and hints")
vise.on_tick(function(dt)
    time += dt
    if not vise.native.available() then
        finish()
        return
    end
    -- Menu input must keep moving even while a map refresh is backing off.
    local ok,err = pcall(function()
        game.update()
        update()
    end)
    if not ok then
        finish()
        if dev and dev.active() then pcall(dev.close) end
        route = nil
        pcall(ui.close)
        if not warned then log("update failed: "..tostring(err)); warned = true end
        return
    end
    if not actor or not vise.native.handle_valid(actor) then return end
    if not started and vise.gameui.available() and not route and not (dev and dev.active()) then
        started = true
        log("native UI ready")
    end
    if time >= mapRetry then
        local synced,why = pcall(ui.sync,time,rules.unlocked(zones,stats),zones,c.names,shift.zone())
        if not synced then
            mapRetry = time+15
            log("map unavailable: "..tostring(why))
        end
    end
    local shown,why = pcall(ui.display,time,prompt)
    if not shown and not warned then log("HUD: "..tostring(why)); warned = true end
end)
