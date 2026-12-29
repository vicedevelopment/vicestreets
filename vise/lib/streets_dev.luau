-- Optional local sandbox. Set testLevel (1..20) or testStock (0..12)
-- and reload to test a temporary profile. Set both nil to resume normal play.
local M = {testLevel=nil,testStock=nil}

function M.profile(rules,saved)
    if M.testLevel == nil and M.testStock == nil then return saved end
    local p = table.clone(saved)
    if M.testLevel ~= nil then p.xp = rules.threshold(math.clamp(math.floor(M.testLevel),1,20)) end
    if M.testStock ~= nil then p.stock = math.clamp(math.floor(M.testStock),0,rules.config.stock) end
    return p
end

function M.inspect(rules,zones,pos,id,testing)
    local prefix = if testing then "TEST / " else ""
    if id then
        local z = zones[id]
        return prefix..rules.config.names[id].." / "..rules.distance(z,pos).." m from center / "..z.radius.." m radius"
    end
    local count = 0
    for _,z in ipairs(zones) do if z then count += 1 end end
    return prefix.."Outside / "..count.." of "..#rules.config.names.." corners marked"
end

-- Local convenience gate for development builds. Input is masked on screen
-- and never written to profile storage or the log.
function M.panel(rules,config,apply)
    local c=rules.config
    local secret=config.password
    if not c.development or type(secret)~="string" or #secret<4 or #secret>16
        or not string.match(secret,"^[a-z0-9]+$") then return nil end

    local api={}
    local mode,typed,pending,level,feedback
    local function edit(p,message)
        mode,typed,pending,level,feedback="edit","",nil,rules.level(p),message
    end

    function api.lock()
        mode,typed,pending,level,feedback=nil,"",nil,nil,nil
    end

    function api.back(p)
        if not mode then return false end
        if mode=="confirm" then edit(p,"Cancelled") else api.lock() end
        return true
    end

    function api.decorate(page,p,zones)
        if not mode then
            table.insert(page.rows,{title="Vice Streets Admin",detail="Locked",action="unlock"})
            return
        end
        page.heading="VICE STREETS ADMIN"
        page.note=feedback or "Local profile only"
        if mode=="login" then
            page.rows={{title="Password",detail=string.rep("*",#typed)}}
            page.hint="Type password    Enter    Backspace exit"
        elseif mode=="confirm" then
            page.note=if pending.action=="level" then "Set XP to "..rules.threshold(pending.value) else "Confirm change to this profile"
            page.hint="Select Confirm to save"
            page.rows={
                {title="Cancel",detail="Back"},
                {title="Confirm",detail=pending.summary,danger=true},
            }
        else
            local tier=rules.rank({xp=rules.threshold(level)})
            page.hint="Left / Right level    Enter review"
            page.rows={
                {title="Set level",detail=c.tiers[tier].."  "..level,action="level",value=level,summary=c.tiers[tier].."  "..level},
                {title="Refill "..c.itemName,detail=tostring(c.stock),action="refill",summary="Refill"},
            }
            local any=false
            for i,name in ipairs(c.tiers) do
                if zones[i] then
                    any=true
                    table.insert(page.rows,{title="Reset "..name,detail=zones[i].radius.." m",
                        action="reset",value=i,summary="Reset "..name,danger=true})
                end
            end
            if any then
                table.insert(page.rows,{title="Reset all areas",detail="Keep stats",action="reset",
                    value="all",summary="Reset all areas",danger=true})
            end
        end
    end

    -- Called only for a painted page. A submit cannot both select an
    -- operation and approve it. Each confirmation opens on Cancel.
    function api.input(row,index,p,active,submit)
        if not mode then
            if submit and row and row.action=="unlock" then
                mode,typed,feedback="login","","Enter local password"
                return 1
            end
            return nil
        end
        if mode=="login" then
            if submit then
                if typed==secret then edit(p,"Unlocked for this visit")
                else typed,feedback="","Incorrect password" end
                return 1
            end
            if #typed<16 then
                for code=48,90 do
                    if code>57 and code<65 then continue end
                    if vise.input.just_pressed(code) then
                        typed..=string.lower(string.char(code))
                        feedback="Enter local password"
                        return 1
                    end
                end
            end
        elseif mode=="confirm" and submit then
            if index~=2 then edit(p,"Cancelled")
            elseif active then edit(p,"End the shift first")
            else
                local success,why=apply(pending.action,pending.value)
                edit(p,if success then "Updated" else why)
            end
            return 1
        elseif mode=="edit" then
            if index==1 then
                if vise.input.just_pressed("LEFT") or vise.input.pad_just_pressed("DPAD_LEFT") then
                    level=math.max(1,level-1)
                    return index
                elseif vise.input.just_pressed("RIGHT") or vise.input.pad_just_pressed("DPAD_RIGHT") then
                    level=math.min(20,level+1)
                    return index
                end
            end
            if submit and row then
                if active then feedback="End the shift first"; return index end
                mode,pending="confirm",row
                return 1
            end
        end
        return nil
    end
    return api
end
return M
