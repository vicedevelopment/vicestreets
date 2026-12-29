-- The SDK exposes the interaction target and standalone prompts. Do not
-- replace native social options or guess a target from nearby pedestrians.
local M = {}
function M.new(game,rules,position,log)
    local api = {}
    local target,handle,press,fallback
    local epoch = 0
    local output = buffer.create(16)
    local previous,nextLog=nil,0

    function api.clear()
        epoch += 1
        target,press,fallback = nil,nil,false
        if handle then
            local old = handle
            handle = nil
            pcall(old.remove,old)
        end
    end

    local function current(actor,pos,zones,zone)
        buffer.fill(output,0,0)
        -- Single-player index 0, two-cell entity output. VISE 0.9.10
        -- docs/re-deep/ambient-speech-1.0.2.1.md and sdk/luau/vise.d.luau.
        if not vise.native.call("PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY","i32,buf,b,b->b",0,output,false,false) then return nil,"no interaction target" end
        local ped = buffer.readstring(output,0,16)
        if ped==actor or not vise.native.handle_valid(ped) then return nil,"invalid or self" end
        local at = position(ped)
        if not at then return nil,"missing or dead" end
        if not rules.near(pos,at) then return nil,"outside interaction range" end
        if rules.corner(zones,at)~=zone then return nil,"outside shift area" end
        if not vise.native.call("ENTITY::IS_ENTITY_A_PED","h->b",ped) then return nil,"object" end
        if vise.native.call("PED::IS_PED_A_PLAYER","h->b",ped) then return nil,"player" end
        if not vise.native.call("PED::IS_PED_HUMAN","h->b",ped) then return nil,"non-human" end
        if vise.native.call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",ped,true,false,false) then
            return nil,"in vehicle"
        end
        return ped,"eligible pedestrian"
    end

    function api.current(actor,pos,zones,zone,now)
        local ped,reason=current(actor,pos,zones,zone)
        if reason~=previous and now>=nextLog then
            previous,nextLog=reason,now+2
            log("target / "..reason)
        end
        return ped,reason
    end

    function api.pick(ped,keyPressed)
        if target~=ped then api.clear() end
        if not ped then return false end
        -- Some hosts retire the prompt on completion. The actor and
        -- focus were revalidated this tick before checking the press.
        if press==epoch then press=nil; return true end
        if handle and not handle:exists() then api.clear() end
        if not target then
            target=ped
            local token=epoch
            local ok,h=pcall(game.prompt_on,ped,"Offer prism",{0,0,1},function()
                if target==ped and epoch==token and handle then press=token end
            end)
            if ok and h then
                handle=h
                log("focused pedestrian / native prompt")
            else
                fallback=true
                log("native prompt declined / keyboard fallback")
                return keyPressed,true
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
