-- Pure gameplay rules. Distances use world units and times use seconds.
local M = {}
M.config = {
    profile = "slot1", item = "prism", stock = 12, credits = 45, xp = 25,
    refusal = 0.24, signal = 0.08, cooldown = 1.4, limit = 8,
    range = 3, requestDelay = 3,
    keys = {mark="F8", interact="E", stop="X", status="K"},
    allowMark = true, radius = 12, height = 4,
    names = {"Palm Pier", "Orchid Row", "Solar Plaza", "Indigo Bay", "Crown Heights"},
    tiers = {"Rookie", "Local", "Regular", "Icon", "Legend"},
    badges = {"Mint", "Amber", "Coral", "Lilac", "Gold"},
    required = {1,5,9,13,17},
}
local c = M.config

function M.threshold(level)
    return (level-1)*(50+5*(level-2))
end

function M.level(p)
    local n = 1
    while n < 20 and p.xp >= M.threshold(n+1) do n += 1 end
    return n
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
    for i,z in ipairs(zones) do
        if math.abs(pos.z-z.z) <= c.height and
           (pos.x-z.x)^2 + (pos.y-z.y)^2 <= z.radius^2 then return i end
    end
    return nil
end

function M.near(a,b)
    return (a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2 <= c.range^2
end

function M.new(p, save, random)
    local api = {}
    local serial, ready, used = 0, 0, 0
    local session, corner, offer
    function api.stop()
        session, corner, offer = nil,nil,nil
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
        if not api.check(zone) or not session or not ped or now < ready then return nil end
        if mode ~= "npc" and mode ~= "player" then return nil end
        if not offer then
            serial += 1
            offer = {id=serial, session=session, ped=ped, mode=mode}
        end
        return table.clone(offer)
    end
    function api.resolve(zone, ped, ticket, now)
        if not api.check(zone) or not session or not offer or not ticket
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
