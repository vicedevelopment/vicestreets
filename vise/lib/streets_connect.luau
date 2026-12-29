-- Connect uses the registered PhoneComms contact, not the game's save slots.
-- Store a short, per-profile transcript. Restore only text, never commands.
local M={}
local limit=12

function M.new(phone,log,key,menu)
    local api={}
    local pending,ready,restoring=nil,false,false
    local allowed={}
    local history={}
    local function remember(from,text)
        table.insert(history,{from=from,text=text})
        if #history>limit then table.remove(history,1) end
    end
    local function choose(id)
        if not restoring and not pending and allowed[id] then
            if ready and key then remember("player",allowed[id]) end
            pending=id
            allowed={}
        end
    end
    local spec={
        id="vicestreets_connect",name="Connect",subtitle="Vice Streets",
        callable=true,textable=true,
        on_reply=choose,
        on_text_open=function() log("Connect thread opened") end,
        on_call=function() choose("status") end,
    }
    local sender=phone.contact(spec)

    function api.avatar(keyValue)
        if type(keyValue)~="string" or not string.match(keyValue,"^0[xX]%x+$") then return end
        if spec.avatar==keyValue then return end
        spec.avatar=keyValue
        -- Reuse the original contact handle and native ID. Do not remove
        -- the thread, append another greeting or replay any replies.
        local ok,updated=pcall(phone.contact,spec)
        if not ok or updated~=sender then log("Connect avatar update unavailable") end
    end

    local function send(body,silent)
        local replies=menu()
        local ok,sent=pcall(phone.send_sms,sender,body,{
            style="sms",seconds=3.5,vibrate=false,silent=silent,replies=replies,
        })
        if not ok or not sent then return false end
        allowed={}
        for _,row in ipairs(replies) do allowed[row.id]=row.label end
        return true
    end

    function api.bind(now)
        if ready then return end
        if not sender or not sender.native_id then
            if now>5 and not api.warned then
                log("Connect waiting for native contact / SMS banners only")
                api.warned=true
            end
            return
        end
        ready=true
        restoring=true
        local cached=if key then vise.storage.get(key) else nil
        if type(cached)=="table" then
            for i=math.max(1,#cached-limit+1),#cached do
                local msg=cached[i]
                if type(msg)~="table" or type(msg.text)~="string" or #msg.text<1
                    or #msg.text>240 or string.find(msg.text,"%c") then continue end
                if msg.from=="player" then
                    pcall(sender.send_reply,sender,msg.text)
                elseif msg.from=="contact" then
                    pcall(phone.send_sms,sender,msg.text,{silent=true})
                else continue end
                remember(msg.from,msg.text)
            end
        end
        restoring=false
        if send("Welcome back. Choose Status, Areas or Start shift below.",true) then
            log("Connect registered / history restored: "..#history)
        else log("Connect greeting unavailable") end
    end

    function api.take()
        local id=pending
        pending=nil
        return id
    end

    local lastStatus
    function api.deliver(body,silent)
        if silent and not pending and allowed.status and body==lastStatus then return true end
        lastStatus=if silent and string.find(body," XP to ",1,true) then body else nil
        if not send(body,silent) then return false end
        if ready and key then
            remember("contact",body)
            local ok,saved=pcall(vise.storage.set,key,history)
            if not ok or not saved then log("Connect history write unavailable") end
        end
        return true
    end
    return api
end
return M
