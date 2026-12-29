-- The SDK exposes the interaction target and standalone prompts. Do not
-- replace native social options or guess a target from nearby pedestrians.
local M = {}
function M.new(game,rules,position,log)
    local api = {}
    local target,handle,press,fallback
    local epoch = 0
    local output = buffer.create(16)

    function api.clear()
        epoch += 1
        target,press,fallback = nil,nil,false
        if handle then
            local old = handle
            handle = nil
            pcall(old.remove,old)
        end
    end

    function api.current(actor,pos,zones,zone)
        buffer.fill(output,0,0)
        -- Single-player index 0, two-cell entity output. VISE 0.9.10
        -- docs/re-deep/ambient-speech-1.0.2.1.md and sdk/luau/vise.d.luau.
        if not vise.native.call("PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY","i32,buf,b,b->b",0,output,false,false) then return nil end
        local ped = buffer.readstring(output,0,16)
        if ped==actor or not vise.native.handle_valid(ped) then return nil end
        local at = position(ped)
        if not at or not rules.near(pos,at) or rules.corner(zones,at)~=zone then return nil end
        if not vise.native.call("ENTITY::IS_ENTITY_A_PED","h->b",ped) then return nil end
        if vise.native.call("PED::IS_PED_A_PLAYER","h->b",ped) then return nil end
        if not vise.native.call("PED::IS_PED_HUMAN","h->b",ped) then return nil end
        return ped
    end

    function api.pick(ped,keyPressed)
        if target~=ped then api.clear() end
        if not ped then return false end
        if handle and not handle:exists() then api.clear() end
        if press==epoch then press=nil; return true end
        if not target then
            target=ped
            local token=epoch
            local ok,h,why=pcall(game.prompt_on,ped,"Offer prism",{0,0,1},function()
                if target==ped and epoch==token and handle then press=token end
            end)
            if ok and h then
                handle=h
                log("focused pedestrian / native prompt")
            else
                fallback=true
                log("standalone prompt unavailable: "..tostring(why or h))
            end
        end
        return fallback and keyPressed
    end

    function api.request()
        if handle then handle:set_text("Accept request") end
    end
    return api
end
return M
