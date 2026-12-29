-- Optional local sandbox. Set testLevel (1..20) or testStock (0..12)
-- and reload to test a temporary profile. Set both nil to resume normal play.
local M = {testLevel=nil,testStock=nil}

function M.profile(rules,saved)
    if M.testLevel == nil and M.testStock == nil then return saved end
    local p = table.clone(saved)
    if M.testLevel ~= nil then p.xp = rules.threshold(math.clamp(math.floor(M.testLevel),1,20)) end
    if M.testStock ~= nil then p.stock = math.clamp(math.floor(M.testStock),0,rules.config.stock) end
    return p
end

function M.inspect(rules,zones,pos,id,testing)
    local prefix = if testing then "TEST / " else ""
    if id then
        local z = zones[id]
        return prefix..rules.config.names[id].." / "..rules.distance(z,pos).." m from center / "..z.radius.." m radius"
    end
    local count = 0
    for _,z in ipairs(zones) do if z then count += 1 end end
    return prefix.."Outside / "..count.." of "..#rules.config.names.." corners marked"
end
return M
