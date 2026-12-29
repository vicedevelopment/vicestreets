-- Bind each native list to one validated pedestrian until selection or Back.
local M={}
function M.new(game,rules,position,log)
    local api={}
    local menu
    local output=buffer.create(16)
    local previous,nextLog=nil,0
    function api.clear()
        local old=menu
        menu=nil
        if old and not old.choice then pcall(game.close_menu) end
    end

    local function target()
        buffer.fill(output,0,0)
        -- Single-player index 0, two-cell entity output. VISE 0.9.10
        -- docs/re-deep/ambient-speech-1.0.2.1.md and sdk/luau/vise.d.luau.
        if not vise.native.call("PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY","i32,buf,b,b->b",0,output,false,false) then return nil,"no interaction target" end
        return buffer.readstring(output,0,16)
    end

    local function validate(ped,actor,pos,zones,zone)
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
        local ped,reason=target()
        if ped then ped,reason=validate(ped,actor,pos,zones,zone) end
        if reason~=previous and now>=nextLog then
            previous,nextLog=reason,now+2
            log("target / "..reason)
        end
        return ped,reason
    end

    function api.open(ped,requested,now)
        if menu or game.is_menu_open() then return false end
        local token={ped=ped,deadline=now+10}
        menu=token
        local function choose(row)
            if menu==token and not token.choice then token.choice=row end
        end
        local ok,opened=pcall(game.menu,{if requested then "Accept request" else "Offer prism","Leave"},{
            highlight=1,on_select=choose,on_cancel=function() choose(2) end,
        })
        if not ok or not opened then menu=nil; log("offer list unavailable"); return false end
        return true
    end

    function api.pending() return menu~=nil end

    function api.poll(actor,pos,zones,zone,now)
        local token=menu
        if now>=token.deadline or not validate(token.ped,actor,pos,zones,zone) then return "cancel" end
        -- The list can suppress focus. Never transfer a selection to another target.
        local live=target()
        if live and live~=token.ped then return "cancel" end
        if token.choice==1 then return "accept" end
        if token.choice or not game.is_menu_open() then return "cancel" end
        return "wait"
    end
    return api
end
return M
