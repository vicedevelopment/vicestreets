-- Private alpha only. The controller supplies scoped actions, never game saves.
local M = {}
function M.new(ui,rules,actions)
    local c = rules.config
    local view, index, level, stock, pending
    local dev = {}
    local function close()
        ui.close()
        view, pending = nil,nil
    end
    local function draw(pos,zones,p)
        local title = "VD / Development"
        local body,buttons
        if view == "main" then
            body = "ViceStreets   /   "..c.profile.."   /   "..(if actions.testing() then "Test copy" else "Saved profile")
                .."\nLevel "..rules.level(p).."     "..p.stock.." "..c.item.."     "..p.xp.." XP"
            buttons = {"Corners","Close","Test profile","Reset all corners"}
        elseif view == "corner" then
            local z = zones[index]
            title = c.names[index].."   "..index.."/"..#c.names
            body = "Level "..c.required[index].."   /   "
                ..(if z then string.format("X %.1f   Y %.1f   Z %.1f\nRadius %.1f   /   %d m away",
                    z.x,z.y,z.z,z.radius,rules.distance(z,pos)) else "Not assigned")
            buttons = {"Next","Back",if z then "Move here" else "Set here","Clear slot"}
        elseif view == "test" then
            title = "VD / Test profile"
            body = "Temporary until reload or Restore. Progress will not be saved.\nLevel "..level.."   /   "..stock.." "..c.item
            buttons = {"Apply","Back","Level +","Stock +"}
        elseif view == "profile" then
            body = "Testing never changes your saved progress. Plus controls wrap at the limit."
            buttons = {"Edit copy","Back","Restore saved"}
        elseif view == "confirm" then
            title = "VD / Confirm change"
            body = pending.text
            buttons = {"Cancel","Back","Confirm"}
        else
            return
        end
        if not ui.page(title,body,buttons) then close() end
    end
    function dev.active() return view ~= nil end
    function dev.open(pos,zones,p)
        index = rules.corner(zones,pos) or 1
        view = "main"
        draw(pos,zones,p)
    end
    dev.close = close

    function dev.poll(pos,zones,p)
        local b = ui.button()
        if not b then close(); return end
        if b == 0 then return end
        if view == "main" then
            if b == 1 then view = "corner"
            elseif b == 2 then close(); return
            elseif b == 3 then view = "profile"
            elseif b == 4 then
                pending = {slot="all",text="Remove all five saved corners? Your profile and stats stay intact."}
                view = "confirm"
            end
        elseif view == "corner" then
            if b == 1 then index = index % #c.names + 1
            elseif b == 2 then view = "main"
            elseif b == 3 or b == 4 then
                pending = {slot=index,position=if b == 3 then table.clone(pos) else nil,
                    text=if b == 3 then "Save "..c.names[index].." here?" else "Clear "..c.names[index].." only?"}
                view = "confirm"
            end
        elseif view == "profile" then
            if b == 1 then
                level,stock = rules.level(p),p.stock
                view = "test"
            elseif b == 2 then view = "main"
            elseif b == 3 then close(); actions.restore(); return end
        elseif view == "test" then
            if b == 1 then
                pending = {test=true,text="Use temporary level "..level.." and "..stock.." "..c.item.."?"}
                view = "confirm"
            elseif b == 2 then view = "profile"
            elseif b == 3 then level = level%20+1
            elseif b == 4 then stock = (stock+1)%(c.stock+1) end
        elseif view == "confirm" then
            local change = pending
            close()
            if b == 3 then
                if change.test then actions.test(level,stock)
                else actions.edit(change.slot,change.position) end
            end
            return
        end
        draw(pos,zones,p)
    end
    return dev
end
return M
