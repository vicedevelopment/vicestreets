-- Pure gameplay rules. Distances use world units and times use seconds.
local M = {}
M.config = {
    profile = "slot1", item = "prism", itemName = "Weed", stock = 12, credits = 45, xp = 25,
    refusal = 0.24, signal = 0.08, cooldown = 1.4, limit = 8,
    range = 3, requestDelay = 3,
    keys = {mark="F8", interact="E", stop="X", status="K", routes="J", dev="F7"},
    development = false, -- Enabled only in the local developer build.
    allowMark = true, radius = 225, height = 4, edge = 15, grace = 5,
    names = {},
    tiers = {"Unknown", "Hustler", "Regular", "Connected", "Kingpin"},
    badges = {"Mint", "Amber", "Coral", "Lilac", "Gold"},
    required = {1,5,9,13,17},
}
local c = M.config
for i in ipairs(c.tiers) do c.names[i] = "Marked corner "..i end

function M.threshold(level)
    return (level-1)*(50+5*(level-2))
end

function M.level(p)
    local n = 1
    while n < 20 and p.xp >= M.threshold(n+1) do n += 1 end
    return n
end

function M.rank(p)
    local tier = math.floor((M.level(p)-1)/4)+1
    local nextLevel = c.required[tier+1]
    local left = if nextLevel then M.threshold(nextLevel)-p.xp else 0
    return tier,c.tiers[tier],left,c.tiers[tier+1]
end

function M.progress(p)
    local _,title,left,target = M.rank(p)
    return title..(if target then " / "..left.." XP to "..target else " / Top rank")
end

function M.profile(saved)
    if saved == nil then
        return {xp=0, credits=0, stock=c.stock, done=0, refused=0}
    end
    assert(type(saved) == "table", "Invalid save")
    for _,key in ipairs({"xp","credits","stock","done","refused"}) do
        local v = saved[key]
        assert(type(v) == "number" and v >= 0 and v % 1 == 0, "Invalid stat")
    end
    assert(saved.stock <= c.stock, "Invalid stock")
    return saved
end

function M.corner(zones, pos)
    for i=1,#c.names do
        local z = zones[i]
        if z and math.abs(pos.z-z.z) <= c.height and
           (pos.x-z.x)^2 + (pos.y-z.y)^2 <= z.radius^2 then return i end
    end
    return nil
end

function M.size()
    return math.clamp(math.floor(c.radius),20,450)
end

-- Expand legacy circles in memory. Never relocate their centers.
-- Adjacent automatic slots share the gap. A manual radius keeps its footprint.
local function automatic(z)
    return z.autoRadius or (z.autoRadius == nil and (z.radius == 12 or z.radius == 45))
end

function M.layout(source)
    local zones = {}
    for i=1,#c.names do
        local z = source[i]
        if z then
            zones[i] = table.clone(z)
            if automatic(z) then
                local size = M.size()
                for j=1,#c.names do
                    local other = source[j]
                    if i ~= j and other then
                        local d = math.sqrt((z.x-other.x)^2+(z.y-other.y)^2)
                        local room = if automatic(other) then d/2 else d-other.radius
                        size = math.min(size,math.ceil(room)-1)
                    end
                end
                zones[i].radius = math.max(12,size)
                zones[i].autoRadius = true
            end
        else
            zones[i] = false
        end
    end
    return zones
end

-- A cleared slot is false, not nil: the JSON array must retain every later tier.
-- Dense alpha.1/.2 arrays are read unchanged. No write happens on load.
function M.vacant(zones)
    for i=1,#c.names do
        if not zones[i] then return i end
    end
    return nil
end

function M.edit(zones, index, pos, save)
    if index ~= "all" and (type(index) ~= "number" or not c.names[index]) then
        return nil,"Invalid corner"
    end
    local updated = {}
    for i=1,#c.names do
        updated[i] = if index == "all" then false else zones[i] or false
    end
    if index ~= "all" then
        updated[index] = false
        if pos then
            for _,z in ipairs(updated) do
                if z and (z.x-pos.x)^2+(z.y-pos.y)^2 <= (if automatic(z) then math.max(z.radius,2*math.min(M.size(),45)) else z.radius+M.size())^2 then
                    return nil,"Too close to another corner"
                end
            end
            updated[index] = {x=pos.x,y=pos.y,z=pos.z,radius=M.size(),autoRadius=true}
        end
    end
    updated = M.layout(updated)
    if not save(updated) then return nil,"Corner save failed" end
    return updated,nil
end

function M.unlocked(zones,p)
    local open = {}
    local level = M.level(p)
    for i,required in ipairs(c.required) do
        if zones[i] and level >= required then table.insert(open,i) end
    end
    return open
end

function M.distance(a,b)
    return math.floor(math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2)+0.5)
end

function M.near(a,b)
    return (a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2 <= c.range^2
end

function M.new(p, save, random)
    local api = {}
    local serial, ready, used = 0, 0, 0
    local session, corner, offer, outsideSince, nearEdge
    function api.stop()
        session, corner, offer = nil,nil,nil
        outsideSince,nearEdge = nil,false
    end
    function api.zone() return corner end

    -- A shift may survive a short excursion, but its ticket cannot.
    function api.observe(zones,pos,now)
        if not session then return "idle" end
        local z = zones[corner]
        if not z then api.stop(); return "ended" end
        local margin = z.radius - math.sqrt((z.x-pos.x)^2+(z.y-pos.y)^2)
        local vertical = math.abs(z.z-pos.z)-c.height
        if outsideSince and now-outsideSince >= c.grace then
            api.stop()
            return "ended"
        end
        if margin < 0 or vertical > 0 then
            offer = nil
            if outsideSince then return "paused" end
            outsideSince = now
            return "outside",math.ceil(math.max(-margin,vertical))
        end
        if outsideSince then
            outsideSince = nil
            nearEdge = margin <= c.edge
            return "returned"
        end
        if margin > c.edge+2 then nearEdge = false end
        if not nearEdge and margin <= c.edge then
            nearEdge = true
            return "edge",math.floor(margin)
        end
        return "inside"
    end
    function api.active() return session ~= nil end
    function api.check(zone)
        if zone ~= corner then api.stop() end
        return zone ~= nil and c.required[zone] ~= nil and M.level(p) >= c.required[zone]
    end
    function api.start(zone)
        if session or not api.check(zone) or p.stock == 0 then return false end
        serial += 1
        session, corner, used = serial, zone, 0
        return true
    end
    function api.refill(zone)
        if session or not api.check(zone) or p.stock ~= 0 then return false end
        local nextStats = table.clone(p)
        nextStats.stock = c.stock
        if not save(nextStats) then return false end
        p.stock = c.stock
        return true
    end
    function api.cancel() offer = nil end
    function api.invite(zone, ped, mode, now)
        if outsideSince or not api.check(zone) or not session or not ped or now < ready then return nil end
        if mode ~= "npc" and mode ~= "player" then return nil end
        if not offer then
            serial += 1
            offer = {id=serial, session=session, ped=ped, mode=mode}
        end
        return table.clone(offer)
    end
    function api.resolve(zone, ped, ticket, now)
        if outsideSince or not api.check(zone) or not session or not offer or not ticket
            or ticket.session ~= session or ticket.id ~= offer.id or ticket.mode ~= offer.mode
            or ticket.ped ~= ped or ped ~= offer.ped or now < ready
            or used >= c.limit or p.stock <= 0 then return nil end
        offer = nil
        local accepted, signal = random() >= c.refusal, random() < c.signal
        local nextStats = table.clone(p)
        if accepted then
            nextStats.stock -= 1
            nextStats.done += 1
            nextStats.credits += c.credits
            nextStats.xp += c.xp
        else
            nextStats.refused += 1
        end
        if not save(nextStats) then api.stop(); return "Save failed",false end
        for k,v in pairs(nextStats) do p[k] = v end
        used += 1
        ready = now + c.cooldown
        if used >= c.limit or p.stock == 0 then api.stop() end
        local result = if accepted then "+"..c.xp.." XP   +"..c.credits.." credits" else "Declined"
        return result .. (if signal then "   RP alert" else ""), accepted
    end
    return api
end
return M
