-- VISE UI Kit labels follow the validated pedestrian in world space.
local M={}
function M.new(game,rules,position,log)
    local api={}
    local ok,kit=pcall(require,"ui_kit")
    local target,label,missedAt
    local output=buffer.create(16)
    local previous,nextLog=nil,0
    local function remove()
        if label then pcall(label.remove,label); label=nil end
    end
    function api.clear()
        remove()
        target,missedAt=nil,nil
    end
    local function caption(action)
        local pad=vise.input.pad_connected and vise.input.pad_connected()
        return action.."   "..(if pad then "D-pad Right" else rules.config.keys.interact)
    end
    function api.tick(dt)
        if ok and label then
            local drawn=pcall(kit.tick,dt)
            if not drawn then remove(); ok=false; log("world label unavailable / use shift controls") end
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

    function api.gap(reason,now)
        if not target or reason~="no interaction target" then return false end
        missedAt=missedAt or now
        return now-missedAt<0.4
    end

    function api.pick(ped,keyPressed)
        if target~=ped then
            api.clear()
            if not ped then return false end
            target=ped
            if ok then
                local made,item=pcall(kit.label,ped,caption("Offer prism"),{height=1.12,max_distance=rules.config.range})
                if made and item then label=item end
            end
            if not label then log("world label unavailable / use shift controls") end
            return false
        end
        if missedAt then
            missedAt=nil
            if label then label:set({text=caption("Offer prism")}) end
            return false
        end
        return keyPressed
    end

    function api.request()
        if label then label:set({text=caption("Accept request")}) end
    end
    return api
end
return M
