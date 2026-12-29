-- Prefer the stock handset's Messages surface. The optional phone-sized
-- dashboard needs working HUD frames. Never accept input on a hidden page.
local M = {}
local function pressed(key,pad)
    return vise.input.just_pressed(key) or vise.input.pad_just_pressed(pad)
end

function M.new(game,rules,config,view,actions)
    local panel = actions.panel
    local bridge = vise.gameui.phone
    local api = {}
    local shortcut = require("streets_launcher").new(actions.log,actions.onIcon)
    local nativeTile,lastFrame,reported,firstTick
    local tile,generation,launch,model,claim,drawn
    local time,retry,touched,painted = 0,0,0,0
    local index,note,visible = 1,"",false
    local title,stock
    local c = rules.config

    function api.close()
        if panel then panel.lock() end
        local owned = claim or launch
        launch,claim,drawn,model = nil,nil,nil,nil
        index,note = 1,""
        if owned then pcall(bridge.overlay_set,owned,false) end
    end

    local function unavailable(reason)
        api.close()
        actions.log("dashboard unavailable / "..reason)
        actions.fallback()
    end

    local function register()
        local current = vise.gameui.generation()
        if generation ~= current then
            api.close()
            shortcut.clear()
            nativeTile,firstTick,reported=nil,time,nil
            generation,tile,retry = current,nil,0
        end
        if not reported and time-firstTick>3 then
            reported=true
            actions.log(if lastFrame and time-lastFrame<0.6 then "HUD frames received" else "no recent HUD frames / use Connect")
        end
        if tile or time<retry then return end
        if nativeTile==nil then
            if config.preferDashboard and lastFrame and time-lastFrame<0.6 and vise.ui.available() then
                nativeTile=false
            else
                nativeTile=shortcut.ready(time)
            end
        end
        if nativeTile~=false then return end
        retry = time+15
        local options={
            id="vicestreets",label="Vice Streets",
            on_open=function(value)
                if value==tile and not claim then launch=value end
            end,
        }
        if vise.gameui.picture_load then options.icon_key=shortcut.picture() end
        if not options.icon_key then options.icon_path="vicestreets/corner.png" end
        local id,reason=game.phone.app(options)
        if not id and options.icon_key then
            -- Match the known working alpha.6 call, not the failed PNG load.
            options.icon_key=nil
            options.icon_path="vicestreets/corner.png"
            id,reason=game.phone.app(options)
        end
        if id then
            tile=id
            actions.log("dashboard tile registered")
        else
            if reason=="invalid_arg" then retry=math.huge end
            actions.log("phone tile declined / "..tostring(reason))
        end
    end

    -- A successful paint must include the current selection before any
    -- submit is accepted. Never process blind input if rendering stops.
    local function paint()
        if not visible then return end
        if claim and model then
            local state=bridge.screen_state()
            if type(state)=="table" and state.home_active and state.overlay_token==claim
                and not state.native_overlay_busy and view.app(model) then
                drawn,painted=model,time
            end
        elseif config.showHud and not bridge.is_open() then
            view.hud(config,title,stock)
        end
    end
    local function render()
        local ok = pcall(paint)
        if not ok then drawn=nil else lastFrame=time end
    end
    local registered=pcall(vise.ui.on_hud,render)

    function api.hide()
        visible=false
        api.close()
    end

    function api.unload()
        api.hide()
        shortcut.clear()
    end

    local function dashboard(p,zones,pos,active)
        local tier,rank,left,target=rules.rank(p)
        local floor=rules.threshold(c.required[tier])
        local fraction=if target then (p.xp-floor)/(p.xp-floor+left) else 1
        local rows={}
        for _,id in ipairs(rules.unlocked(zones,p)) do
            table.insert(rows,{title=c.names[id],detail=rules.distance(pos,zones[id]).." m",id=id})
        end
        if #rows==0 then table.insert(rows,{title="No areas marked",detail=c.keys.mark.." to mark"}) end
        table.insert(rows,{title=if active then "End shift" else "Start shift",detail="Shift",shift=true})
        local page = {
            shift=if active then "ON SHIFT" else "OFF SHIFT",rank=rank,
            progress=if target then left.." XP to "..target else "Top rank",
            level="LV "..rules.level(p),fraction=fraction,stock=p.stock.." "..c.item,
            earnings="$"..p.credits.."   /   "..p.done.." complete",
            heading="AREAS & SHIFT",rows=rows,hint="Up / Down    Enter select    Backspace",
            note=if note~="" then note else p.xp.." XP    /    "..p.refused.." declined",
        }
        if panel then panel.decorate(page,p,zones) end
        return page
    end

    local function present(page)
        local rows=page.rows
        index=math.clamp(index,1,#rows)
        page.counter=index.." / "..#rows
        rows[index].selected=true
        local start=math.max(1,index-4)
        page.rows={}
        for i=start,math.min(start+4,#rows) do table.insert(page.rows,rows[i]) end
        model=page
    end

    function api.tick(now,p,zones,pos,active)
        time,visible=now,true
        local _,rank=rules.rank(p)
        title,stock=rank,p.stock
        if not vise.gameui.available() then api.close(); return false end
        register()
        if nativeTile then
            local opened=shortcut.poll(now)
            if opened==nil then nativeTile=nil
            elseif opened then actions.openMessages() end
            return opened==true or bridge.is_open()
        end
        if not launch and not claim then return bridge.is_open() end
        local state=bridge.screen_state()
        if type(state)~="table" or not state.home_active or state.home_fill_active or state.native_overlay_busy then
            api.close()
            return true
        end
        if launch then
            actions.log("dashboard tile selected")
            if not registered or not lastFrame or time-lastFrame>0.6 or not vise.ui.available() or state.overlay_token~=0
                or not bridge.overlay_set(launch,true,"Vice Streets") then
                unavailable("overlay inactive or occupied")
                return true
            end
            claim,launch,touched,painted=launch,nil,time,time
            present(dashboard(p,zones,pos,active))
            return true
        end
        if state.overlay_token~=claim or time-touched>60 then api.close(); return true end
        if time-painted>0.6 or not vise.ui.available() then unavailable("no painted frame"); return true end
        if pressed("BACKSPACE","B") then
            if panel and panel.back(p) then
                touched,note,index=time,"",1
                present(dashboard(p,zones,pos,active))
            else api.close() end
            return true
        end
        if drawn~=model then return true end
        local page=dashboard(p,zones,pos,active)
        local submit=pressed("ENTER","A")
        local up=pressed("UP","DPAD_UP")
        local changed=panel and panel.input(page.rows[index],index,p,active,submit)
        if changed then
            touched,note,index=time,"",changed
        elseif up or pressed("DOWN","DPAD_DOWN") then
            local delta=if up then -1 else 1
            index=(index+delta-1)%#page.rows+1
            touched,note=time,""
        elseif submit then
            touched=time
            local row=page.rows[index]
            if row and row.shift then
                note=actions.shift(pos,active)
            elseif row and row.id then
                note=if actions.route(row.id,pos) then "Waypoint set" else "Route unavailable"
            end
        end
        present(dashboard(p,zones,pos,active))
        return true
    end
    return api
end
return M
