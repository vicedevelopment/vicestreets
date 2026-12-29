-- Resolve the messaging app by its live, unlocked label. No hardcoded
-- tile IDs, focus interception, global label changes or phone render hooks.
local M={}
local icon="vicestreets/phone.png"
local function label(row)
    if row.display_name and row.display_name~="" then return row.display_name end
    if type(row.label_hash)~="number" then return "" end
    local out=buffer.create(512)
    local n=vise.native.call("VISE::_GET_TEXT_LABEL","u32,buf,i32->i32",row.label_hash,out,512)
    return if type(n)=="number" and n>0 and n<512 then buffer.readstring(out,0,n) else ""
end

local function lookup(bridge)
    local apps=bridge.unlocked_apps()
    if type(apps)~="table" or #apps==0 then return nil,"waiting" end
    local target
    for _,row in ipairs(apps) do
        if row.custom or row.locked then continue end
        local name=string.lower(label(row))
        if name=="whatup" or name=="messages" then
            if target then return nil,"ambiguous label" end
            target=row.tile_id
        end
    end
    if type(target)~="number" or target==0 then return nil,"no matching label" end
    for _,row in ipairs(apps) do
        if row.custom and row.tile_id==target then return nil,"Messages already shared" end
    end
    return target
end

function M.new(log,onIcon)
    local bridge=vise.gameui.phone
    local id,picture,last,probeAt,started=nil,nil,nil,0,nil
    local api={}
    local shared=false
    function api.picture()
        if picture then return picture end
        -- The SDK defaults to the file stem. "phone" is not a unique key.
        local loaded,why=vise.gameui.picture_load(icon,"vicestreets_home_v8")
        if type(loaded)~="string" then
            log("home icon declined / "..tostring(why).." / trying corner icon")
            loaded,why=vise.gameui.picture_load("vicestreets/corner.png")
            shared=true
        else shared=false end
        if type(loaded)~="string" then
            log("corner icon declined / "..tostring(why))
            return nil
        end
        picture=loaded
        if onIcon then onIcon(picture) end
        return picture
    end
    function api.clear()
        if id then pcall(bridge.app_remove,id) end
        if picture and not shared then pcall(vise.gameui.picture_release,picture) end
        id,picture,last,probeAt,started=nil,nil,nil,0,nil
    end

    function api.ready(now)
        if id then return true end
        if not bridge.unlocked_apps or not bridge.app_add then return false end
        if not bridge.is_open() or now<probeAt then return nil end
        local state=bridge.screen_state()
        if type(state)~="table" or state.home_fill_active or not state.home_active then return nil end
        started=started or now
        probeAt=now+0.35
        local ok,target,why=pcall(lookup,bridge)
        if not ok or not target then
            if now-started<1.5 then return nil end
            log("Messages shortcut unavailable / "..tostring(why or "label lookup"))
            return false
        end
        if not api.picture() then return false end
        local tile,reason=bridge.app_add("vicestreets","Vice Streets",picture,target)
        if type(tile)~="number" then
            log("Messages shortcut declined / "..tostring(reason))
            return false
        end
        id=tile
        log("Messages shortcut registered / reopen phone to refresh grid")
        return true
    end

    function api.poll(now)
        local event,reason=bridge.app_poll(id)
        if reason=="not_found" then api.clear(); return nil end
        if event==id and (not last or now-last>1) then
            last=now
            log("Messages shortcut selected")
            return true
        end
        return false
    end
    return api
end
return M
