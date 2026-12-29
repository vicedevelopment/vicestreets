-- Vice Streets | VISE offline single-player entry
local rules = require("streets")
local c = rules.config
local key = "profile_"..c.profile.."_"..c.item
local stats = rules.profile(vise.storage.get(key))
local zones = vise.storage.get("corners") or {}
local shift = rules.new(stats, function(value)
    return vise.storage.set(key,value)
end, math.random)

local time, untilTime, pulse, nextContact = 0,0,0,0
local phone = false
local scanAt, probe = 0,0
local prompt, message = "", ""
local actor, contact, since, ticket
local function notify(s)
    message, untilTime = s, time+2
end

local function finish()
    shift.stop()
    contact, since, ticket = nil,nil,nil
end

local function position(ped)
    if not vise.native.handle_valid(ped) then return nil end
    if not vise.native.call("ENTITY::DOES_ENTITY_EXIST","h->b",ped) then return nil end
    if vise.native.call("ENTITY::IS_ENTITY_DEAD","h->b",ped) then return nil end
    local x,y,z = vise.native.call("ENTITY::GET_ENTITY_COORDS","h,b->v3",ped,true)
    if not (x and y and z) then return nil end
    return {x=x,y=y,z=z}
end

local function mark(pos)
    if #zones >= #c.names then return notify("All corners assigned") end
    for _,z in ipairs(zones) do
        if (z.x-pos.x)^2+(z.y-pos.y)^2 <= (z.radius+c.radius)^2 then
            return notify("Choose a separate corner")
        end
    end
    local updated = table.clone(zones)
    table.insert(updated,{x=pos.x,y=pos.y,z=pos.z,radius=c.radius})
    if not vise.storage.set("corners",updated) then return notify("Corner save failed") end
    zones = updated
    notify(c.names[#zones].." marked")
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

local function update(dt)
    time += dt
    prompt = ""
    if vise.input.just_pressed(80) then phone = not phone end
    local interact = vise.input.just_pressed(69)
    local player = vise.native.call("PLAYER::PLAYER_PED_ID","->h")
    local pos = position(player)
    if player ~= actor or not pos or not shift.active() then finish() end
    actor = player
    if not pos then return end
    if not phone and not shift.active() and c.allowMark and vise.input.just_pressed(119) then
        mark(pos)
        return
    end
    local id = rules.corner(zones,pos)
    local eligible = shift.check(id)
    if not shift.active() then finish() end
    if not id then
        if #zones == 0 and c.allowMark then prompt = "F8   Mark first corner" end
        return
    end
    if not eligible then
        prompt = c.names[id].."   Level "..c.required[id].." required"
        return
    end
    if not shift.active() then
        prompt = c.names[id]..(if stats.stock == 0 then "   E   Refill" else "   E   Start shift")
        if interact and not phone and time >= nextContact then
            if stats.stock == 0 then
                notify(if shift.refill(id) then "Stock restored" else "Refill failed")
            else
                shift.start(id)
            end
        end
        return
    end
    if vise.input.just_pressed(88) then finish(); return end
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
            prompt = "Walk near a pedestrian   X   End"
            if interact then notify("No nearby contact yet") end
            return
        end
        vise.log("Vice Streets: nearby contact found")
    end
    since = since or time
    if not ticket and time-since >= c.requestDelay then
        ticket = shift.invite(id,contact,"npc",time)
    end
    prompt = if ticket then "E   Accept request   X   End" else "E   Offer "..c.item.."   X   End"
    if phone or not interact then return end
    ticket = ticket or shift.invite(id,contact,"player",time)
    local result, accepted = shift.resolve(id,contact,ticket,time)
    if not result then return end
    notify(result)
    if accepted then pulse = time+0.6 end
    nextContact = time+c.cooldown
    ticket, since, contact = nil,nil,nil

end

local failed = false
vise.on_tick(function(dt)
    if failed or not vise.native.available() then return end
    local ok,err = pcall(update,dt)
    if not ok then
        failed = true
        pcall(finish)
        prompt = "Vice Streets paused - check VISE log"
        vise.log("Vice Streets: "..tostring(err))
    end
end)

local function line(y,text)
    vise.ui.draw_text(48,y,text,134,255,219,255)
end
vise.ui.on_hud(function()
    if phone then
        local level = rules.level(stats)
        local tier = math.floor((level-1)/4)+1
        vise.ui.draw_rect(30,46,320,348,23,18,42,240,22)
        line(70,"VICE STREETS    /    "..c.profile)
        line(103,c.tiers[tier].."   LV "..level.."   "..stats.xp.." XP")
        line(128,if level == 20 then "Max level" else (rules.threshold(level+1)-stats.xp).." XP to next")
        line(156,stats.stock.." x "..c.item.."    "..stats.credits.." credits")
        line(180,stats.done.." complete    "..stats.refused.." declined")
        for i,name in ipairs(c.names) do
            local reward = if level >= c.required[i] then c.badges[i] else "LV "..c.required[i]
            line(190+i*23,name.."   /   "..reward..(if zones[i] then "" else "   unmarked"))
        end
        line(332,"Midnight Radio   /   Story locked")
        line(360,"P   Close")
    elseif time < untilTime then
        line(96,message)
        if time < pulse then
            vise.ui.draw_rect(48+120*(1-(pulse-time)/0.6),124,12,12,255,123,165,255,3)
        end
    elseif prompt ~= "" then
        line(96,prompt)
    end
end)
