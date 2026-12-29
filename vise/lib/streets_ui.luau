local M = {}
local icon = "vicestreets/corner.png"
function M.new(game,connect,log)
    local api = {}
    local map = game.map
    local generation,row,sprite,style,category
    local pins,nextTry = {},0
    local messages,seen,nextSend = {},{},0

    -- Keep only the latest state per topic. No repeated ambient prompts.
    function api.notice(body,now,topic)
        topic = topic or "action"
        local last = seen[topic]
        if last and last.body == body and now-last.at < 6 then return end
        for i=#messages,1,-1 do
            if messages[i].topic == topic then table.remove(messages,i) end
        end
        if topic=="phone" then messages={} end
        if #messages == 3 then table.remove(messages,1) end
        table.insert(messages,{body=body,topic=topic,at=now})
    end

    function api.discard(topic)
        for i=#messages,1,-1 do
            if messages[i].topic == topic then table.remove(messages,i) end
        end
    end

    function api.display(now)
        connect.bind(now)
        if now < nextSend then return end
        while #messages>0 do
            local item = table.remove(messages,1)
            if now-item.at > 7 then continue end
            local ok,sent,why = pcall(connect.deliver,item.body,false)
            nextSend = now+3.5
            if not ok or not sent then
                log("phone notice declined: "..tostring(why or sent))
            else
                seen[item.topic] = {body=item.body,at=now}
            end
            return
        end
    end

    function api.route(z)
        local ok,err = map.destination.set_coords(z)
        if not ok then log("waypoint: "..tostring(err)) end
        return ok
    end

    local function register()
        local why
        if not row then
            row,why = map.row("vd_streets",{label="VICE STREETS",image=icon,glyph=true})
            if not row then return false,why end
        end
        if not sprite then
            sprite,why = map.sprite("vs_corner_sign",{image=icon,shape="circle",fit="inside",
                rim=5,rim_color=0xFFFFFF,ground=0x101010})
            if not sprite then return false,why end
        end
        if not style then
            style,why = map.style("vd_corner",{category=row,sprite=sprite,
                size=1,frame_color=0x101010,sprite_color=0xFFFFFF})
            if not style then return false,why end
        end
        if not category then category,why = map.category("vd_corners",{style=style}) end
        return category,why
    end

    -- A radius has its own map row on some builds. Assign the mod style
    -- and an explicit label before keeping it, never the default legend.
    local loaded,nav=pcall(require,"world_nav")
    local rings={}
    local function drop(i)
        local r=rings[i]
        if not r then return end
        nav.remove_blip(r.id)
        vise.gameui.text_key_release(r.key)
        rings[i]=nil
    end
    function api.clearRings()
        for i in pairs(rings) do drop(i) end
    end
    local function ring(i,z,name)
        local key=vise.gameui.text_key(name.." boundary")
        if type(key)~="number" then return false end
        local id=nav.add_radius_blip(z.x,z.y,z.z,z.radius,{style=style,sprite=sprite})
        if id and pcall(vise.native.call,"MAP::_BLIP_SET_TEXT_BY_HASH","i32,u32->",id,key) then
            rings[i]={id=id,key=key,zone=z}
            return true
        end
        if id then nav.remove_blip(id) end
        vise.gameui.text_key_release(key)
        return false
    end

    function api.update()
        if not vise.gameui.available() then return end
        local current = vise.gameui.generation()
        if generation and generation ~= current then
            api.clearRings()
            game.close_all()
            pins,nextTry = {},0
            row,sprite,style,category = nil,nil,nil,nil
        end
        generation = current
        game.update()
    end

    function api.sync(now,open,zones,names,showRadius)
        if not vise.gameui.available() then return end
        local wanted = {}
        for _,i in ipairs(open) do wanted[i] = zones[i] end
        for i,r in pairs(rings) do
            if not showRadius or wanted[i]~=r.zone then drop(i) end
        end
        for i,pin in pairs(pins) do
            local z = wanted[i]
            if not z or z.x~=pin.zone.x or z.y~=pin.zone.y or z.z~=pin.zone.z then
                local ok,err = map.remove_poi(pin.id)
                if not ok then log("pin removal: "..tostring(err)) end
                pins[i] = nil
            end
        end
        if #open == 0 or now < nextTry then return end
        local ready,why = register()
        if not ready then
            log("map registration: "..tostring(why))
            nextTry = now+15
            return
        end
        for _,i in ipairs(open) do
            if loaded and showRadius and not rings[i] and not ring(i,zones[i],names[i]) then
                nextTry=now+15
                log("boundary unavailable / keeping center pin")
            end
            if not pins[i] then
                local id,err = map.poi(names[i],zones[i],"vd_corners",{text=names[i],persist=false})
                if id then
                    pins[i] = {zone=zones[i],id=id}
                    log("map pin: "..names[i])
                else
                    nextTry = now+10
                    log("pin unavailable: "..tostring(err))
                end
            end
        end
    end
    return api
end
return M
