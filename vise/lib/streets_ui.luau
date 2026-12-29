-- Native HUD and pause-map surfaces only. No external overlay or subtitle ticker.
local M = {}

-- A cut-glass prism in opaque ice, mint and violet. Shared by the
-- native fallback card and map pin; RGBA8 words are little endian.
local function badge()
    local pixels = buffer.create(64*64*4)
    for y=0,63 do
        for x=0,63 do
            local color = 0xFF190E0C
            local dx = math.abs(x-32)
            if y >= 11 and y <= 54 then
                local rim = if y < 24 then 14+(y-11)*0.8 else (55-y)*0.8
                local seam = if y < 24 then (y-11)*0.88 else (55-y)*0.37
                if dx <= rim then
                    color = if x < 32 then 0xFFFFB655 else 0xFFFF62C7
                    if dx < seam then color = 0xFFFFF252 end
                    if y < 24 then color = if dx < seam then 0xFFFFFFFF else 0xFFFFE3AB end
                    if y == 24 or math.abs(dx-seam)<1 or rim-dx<1 then color = 0xFFFFFFFF end
                end
            end
            buffer.writeu32(pixels,(64*y+x)*4,color)
        end
    end
    return buffer.tostring(pixels)
end

function M.new(game,world,log)
    local api = {}
    local art = badge()
    local picture, card, generation, menu
    local pending, lastHint, expires, previous = nil,"",0,nil
    local row, sprite, style, category, areaStyle
    local pins, nextTry = {},0
    local map = game.map
    local function clearCard()
        if card then pcall(vise.gameui.cancel,card) end
        card = nil
    end

    function api.notice(text)
        pending = text
    end

    -- A card ID only acknowledges the post. The native hint box also works
    -- when the renderer suppresses cards. Never post two surfaces together.
    local function show(title,text,seconds)
        clearCard()
        local id,why = game.hint(title,text,seconds)
        if id and id ~= 0 then return true end
        log("native hint refused: "..tostring(why))
        if picture == nil then
            local badgeId = vise.gameui.picture_rgba("vs_prism",64,64,art)
            picture = badgeId or false
        end
        local handle = vise.gameui.notice("card",title,text,picture or nil,seconds)
        if type(handle) == "number" and handle > 0 then card = handle; return true end
        return false
    end

    function api.display(now,hint)
        if menu or not vise.gameui.available() then return end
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
        if not show("ViceStreets",text,4) then log("no HUD response") end
        previous,expires = text,now+4
    end

    -- GameUI.update owns the one shared ListMenu.update call per tick. Its
    -- callback closes the list, then we consume the choice exactly once.
    function api.close()
        local old = menu
        menu = nil
        if old and not old.picked and game.is_menu_open() then game.close_menu() end
    end

    function api.list(title,detail,labels,highlight)
        api.close()
        clearCard()
        pending = nil
        local rows = {{text=title,enabled=false}}
        for i,label in ipairs(labels) do rows[i+1] = label end
        local state = {size=#labels}
        menu = state
        local ok,why = game.menu(rows,{
            highlight=1+(highlight or 1),
            on_select=function(i)
                if menu == state then state.picked = i-1 end
            end,
            on_cancel=function()
                if menu == state then state.picked = -1 end
            end,
        })
        if not ok then
            menu = nil
            log("list refused: "..tostring(why))
            api.notice(title.." / List unavailable. No changes made.")
            return false
        end
        if detail and detail ~= "" then show(title,detail,5) end
        return true
    end

    function api.button()
        local state = menu
        if not state then return nil end
        if state.picked then
            menu = nil
            if state.picked < 1 or state.picked > state.size then return nil end
            return state.picked
        end
        if not game.is_menu_open() then menu = nil; return nil end
        return 0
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
            sprite,why = map.sprite("vs_prism_pin",{rgba=art,width=64,height=64,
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
        if areaStyle == nil then
            areaStyle,why = map.style("vs_area",{category=row,frame_color=0x366584,sprite_color=0x62BBC5})
            if not areaStyle then
                areaStyle = false
                log("area style refused: "..tostring(why))
            end
        end
        if not category then
            category,why = map.category("vd_corners",{style=style})
        end
        return category,why
    end

    function api.sync(now,open,zones,names,active)
        if not vise.gameui.available() then return end
        world.tick()
        local current = vise.gameui.generation()
        if generation ~= current then
            if generation then
                menu,card,picture = nil,nil,nil
                world.cleanup()
                game.close_all()
                pins,nextTry = {},0
                row,sprite,style,category,areaStyle = nil,nil,nil,nil,nil
            end
            generation = current
        end
        local wanted = {}
        for _,i in ipairs(open) do wanted[i] = zones[i] end
        for i,pin in pairs(pins) do
            local z = wanted[i]
            local changed = not z or z.x~=pin.zone.x or z.y~=pin.zone.y or z.z~=pin.zone.z
            if pin.ring and (changed or z.radius~=pin.zone.radius or (active==i)~=pin.active) then
                world.remove_blip(pin.ring)
                pin.ring = nil
            end
            if changed then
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
            local pin = pins[i]
            if pin and areaStyle and not pin.ring and now >= (pin.retry or 0) then
                local z = zones[i]
                pin.active, pin.zone = active==i,z
                local color = if pin.active then world.COLORS.YELLOW else world.COLORS.OBJECTIVE
                pin.ring = world.add_radius_blip(z.x,z.y,z.z,z.radius,{style=areaStyle,color=color})
                if not pin.ring then
                    log("area marker refused / "..names[i])
                    pin.retry = now+15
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
