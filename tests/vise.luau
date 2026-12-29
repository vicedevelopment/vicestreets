-- Run with the published SDK helpers, substituting only the game host
-- and the unused list menu. No graphics, native runtime or installation.
local registry={list_menu_helpers={update=function() end,close=function() end}}
local function require(name) return assert(registry[name],name) end
local function yes() return true end
local function noop() end
local function unused() error("unexpected UI") end
local actor,ped=string.rep("A",16),string.rep("B",16)
local live,pressed,grant,word,opened,token,paint=false,false,false,nil,false,0,nil
local stub={row_add=unused,row_remove=unused,section_add=unused,section_remove=unused}
local bridge={
    app_add=function(name,title,key)
        assert(name=="vicestreets" and title=="Vice Streets" and key=="1234")
        return 27
    end,
    app_poll=function(id)
        assert(id==27)
        if opened then opened=false; return id end
        return false
    end,
    app_remove=yes,reminder_add=unused,message_send=unused,feed_post=unused,
    wallpaper_set=unused,picture_set=unused,is_open=yes,
    screen_state=function() return {home_active=true,overlay_token=token} end,
    overlay_set=function(id,active)
        assert(id==27)
        token=if active then id else 0
        return true
    end,
}
local vise={
    log=print,on_unload=noop,
    ui={available=yes,on_hud=function(f) paint=f end},
    gameui={
        available=yes,generation=function() return 1 end,
        status=function() return "phone_app_events=ready" end,
        picture_load=function(path) assert(path=="vicestreets/phone.png");return "1234" end,
        notice=unused,cancel=unused,hud=unused,group=unused,group_poll=unused,group_close=unused,
        page=unused,page_poll=unused,page_close=unused,phone=bridge,pause=stub,settings=stub,
        radio={station_add=unused,station_remove=unused,tile_set=unused},
    },
    native={
        available=yes,handle_valid=function(h) return h==actor or h==ped end,
        call=function(name,signature,...)
            local args={...}
            if name=="PLAYER::_REGISTER_STANDALONE_INTERACTION" then
                assert(args[5]==ped and not live)
                live=true
                return 51
            end
            assert(args[1]==51)
            if name=="VISE::_SET_INTERACTION_PROMPT_TEXT" then
                word=buffer.readstring(args[2],0,buffer.len(args[2])-1)
            elseif name=="PLAYER::_GRANT_INTERACTION" then grant=true
            elseif name=="PLAYER::IS_PLAYER_CONTROL_ON" then return live
            elseif name=="PLAYER::_GET_HAS_INTERACTION_BEEN_COMPLETED" then return pressed
            elseif name=="PLAYER::_UNREGISTER_STANDALONE_INTERACTION" then live=false
            else error(name) end
        end,
    },
}
-- INSERT SDK
local game=registry.game_ui
local rules=registry.streets
local contact=registry.streets_contact.new(game,rules,unused,print)
assert(not contact.pick(ped,false))
assert(live and grant and word=="Offer prism")
game.update()
assert(not contact.pick(ped,false))
contact.request()
assert(word=="Accept request")
pressed=true
game.update()
assert(contact.pick(ped,false))
game.update()
assert(not contact.pick(ped,false))
contact.clear()
assert(not live)
local drawn=false
local view={app=function(model) drawn=model.rank;return true end}
local actions={log=print,status=unused,route=unused}
local app=registry.streets_phone.new(game,rules,{},view,actions)
local p=rules.profile(nil)
app.tick(1,p,{},nil,false)
paint()
opened=true
game.update()
app.tick(1.1,p,{},nil,false)
paint()
assert(token==27 and drawn=="Unknown")
app.hide()
assert(token==0)
game.close_all()
print("PASS: VISE 0.9.10 prompt handles, press dispatch, phone app registration and launch callbacks")
