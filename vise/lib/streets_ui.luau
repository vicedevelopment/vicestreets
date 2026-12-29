-- Native HUD and pause-map surfaces only. No external overlay or subtitle ticker.
local M = {}

-- Original slanted VD mark: one RGBA texture for contact cards and pins.
local function badge()
    local pixels = buffer.create(64*64*4)
    for y=0,63 do
        for x=0,63 do
            local u = x + math.floor((y-32)/6)
            local v = y-17
            local color = 0xFF281623
            if y >= 52 and y < 56 and u >= 10 and u < 52 then color = 0xFFA467FF end
            if v >= 0 and v < 30 then
                local dist = math.abs(u-18)
                if dist+v*0.30 <= 12 and dist+v*0.30 >= 5 then color = 0xFFD9FA66 end
                local edge = 54-math.max(0,math.abs(v-14)-8)
                if u >= 32 and u <= edge and (u < 39 or u > edge-7 or v < 6 or v >= 24) then
                    color = 0xFFEAF5FF
                end
            end
            buffer.writeu32(pixels,(64*y+x)*4,color)
        end
    end
    return buffer.tostring(pixels)
end

function M.new(game,log)
    local api = {}
    local art = badge()
    local picture, card, generation, page
    local pageSize = 0
    local pending, lastHint, expires, previous = nil,"",0,nil
    local row, sprite, style, category
    local pins, nextTry = {},0
    local map = game.map
    local function clearCard()
        if card then pcall(vise.gameui.cancel,card) end
        card = nil
    end

    function api.notice(text)
        pending = text
    end

    function api.display(now,hint)
        if page or not vise.gameui.available() then return end
        if hint == "" then lastHint = "" end
        local text = pending
        if not text then
            if now < expires or hint == "" or hint == lastHint then return end
            text = hint
            lastHint = hint
        end
        pending = nil
        if hint == text then lastHint = hint end
        if text == previous and now < expires then return end
        clearCard()
        if picture == nil then
            local id,why = vise.gameui.picture_rgba("vd_streets_badge",64,64,art)
            picture = id or false
            if not picture then log("badge unavailable: "..tostring(why)) end
        end
        local title = if picture then "ViceStreets" else "VD  /  ViceStreets"
        local id,why = vise.gameui.notice("card",title,text,picture or nil,3)
        if not id or id == 0 then
            log("card unavailable: "..tostring(why))
            id = vise.gameui.notice("toast","VD / ViceStreets   "..text,"",nil,3)
        end
        if type(id) == "number" and id > 0 then card = id end
        previous,expires = text,now+3
    end

    function api.close()
        if page then
            local ok,err = vise.gameui.page_close(page)
            if not ok then log("page close: "..tostring(err)) end
        end
        page, pageSize = nil,0
    end

    function api.page(title,body,buttons)
        clearCard()
        pending = nil
        local ok,why
        if page then
            ok,why = vise.gameui.page_update(page,title,body,buttons)
        else
            ok,why = vise.gameui.page(title,body,buttons)
            if ok then page = ok end
        end
        if not ok then
            api.close()
            log("page unavailable: "..tostring(why))
            api.notice("Menu unavailable. Check the VISE log.")
        end
        if ok then pageSize = #buttons end
        return ok ~= nil and ok ~= false
    end

    function api.button()
        if not page then return nil end
        local action,why = vise.gameui.page_poll(page)
        if not action then
            log("page poll: "..tostring(why))
            api.close()
            return nil
        end
        if action == 0 then
            for i=1,pageSize do
                if vise.input.just_pressed(tostring(i)) then return i end
            end
        end
        return if action > pageSize then 0 else action
    end

    function api.route(z)
        local ok,err = map.destination.set_coords(z)
        if not ok then log("waypoint: "..tostring(err)) end
        return ok
    end

    -- The facade repairs lost POIs and owns the unload callback. Persist only
    -- our source corners: never restore a POI before checking the current tier.
    local function register()
        local why
        if not row then
            row,why = map.row("vd_streets",{label="VICE STREETS"})
            if not row then return false,why end
        end
        if sprite == nil then
            sprite,why = map.sprite("vd_pin",{rgba=art,width=64,height=64,
                shape="pin",rim=6,rim_color=0x66FAD9,ground=0x231628})
            if not sprite then
                sprite = false
                log("pin art unavailable: "..tostring(why))
            end
        end
        if not style then
            style,why = map.style("vd_corner",{category=row,sprite=sprite or nil,
                size=1.15,frame_color=0x231628,sprite_color=if sprite then 0xFFFFFF else 0x66FAD9})
            if not style then return false,why end
        end
        if not category then
            category,why = map.category("vd_corners",{style=style})
        end
        return category,why
    end

    function api.sync(now,open,zones,names)
        if not vise.gameui.available() then return end
        local current = vise.gameui.generation()
        if generation ~= current then
            if generation then
                page,card,picture = nil,nil,nil
                game.close_all()
                pins,nextTry = {},0
                row,sprite,style,category = nil,nil,nil,nil
            end
            generation = current
        end
        game.update()
        local wanted = {}
        for _,i in ipairs(open) do wanted[i] = zones[i] end
        for i,pin in pairs(pins) do
            if wanted[i] ~= pin.zone then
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

    vise.on_unload(function(reason)
        if reason == "shutdown" then return end
        api.close()
        clearCard()
        if picture then vise.gameui.picture_release(picture) end
    end)
    return api
end
return M
