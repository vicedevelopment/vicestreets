-- All draw calls run inside on_hud. Coordinates for the app are local to
-- the calibrated phone glass. Neither view captures or remaps game input.
local M = {}
local ink = {0.035,0.055,0.082}
local panel = {0.075,0.11,0.15}
local ice = {0.94,0.97,1}
local muted = {0.63,0.70,0.77}
local mint = {0.38,0.97,0.78}
local amber = {1,0.72,0.42}

local function box(x,y,w,h,c,r,a)
    vise.ui.draw_rect(x,y,w,h,c[1],c[2],c[3],a or 1,r or 0)
end

local function label(x,y,text,size,c,weight,align)
    local ok = vise.ui.draw_text_px(x,y,text,size,c[1],c[2],c[3],1,weight or 0,align or 0)
    if not ok then error("phone text not ready") end
end

-- Three facets, drawn from line segments at the final display scale.
local function prism(x,y,s)
    local function line(a,b,c,d)
        vise.ui.draw_line(x+s*a,y+s*b,x+s*c,y+s*d,mint[1],mint[2],mint[3],1,math.max(1,s*0.085))
    end
    line(0,0.32,0.25,0.04)
    line(0.25,0.04,0.75,0.04)
    line(0.75,0.04,1,0.32)
    line(0,0.32,1,0.32)
    line(0,0.32,0.5,0.98)
    line(1,0.32,0.5,0.98)
    line(0.25,0.32,0.5,0.98)
    line(0.75,0.32,0.5,0.98)
end

function M.hud(config,title,stock)
    local w,h = vise.ui.viewport_size()
    if w<640 or h<360 then return end
    local s = math.min(w/1920,h/1080)
    local x,y = w*0.955-188*s,h*math.clamp(config.hudY,0.15,0.85)
    box(x,y,188*s,36*s,ink,8*s,0.84)
    prism(x+11*s,y+8*s,20*s)
    label(x+40*s,y+8*s,tostring(stock),18*s,mint,2)
    label(x+176*s,y+8*s,title,18*s,ice,1,2)
end

function M.app(model)
    local vw,vh = vise.ui.viewport_size()
    local rx,ry,rw,rh = vise.gameui.phone.screen_rect()
    if not (rx and ry and rw and rh) or rx<0 or ry<0 or rx+rw>1.001 or ry+rh>1.001 then return false end
    local x,y,w,h = rx*vw,ry*vh,rw*vw,rh*vh
    if w<160 or h<260 then return false end
    local s = math.min(w/320,h/500)
    local left,top = x+(w-320*s)/2,y+(h-500*s)/2
    local function rect(a,b,width,height,color,r)
        box(left+a*s,top+b*s,width*s,height*s,color,(r or 0)*s)
    end
    local function text(a,b,t,size,color,weight,align)
        label(left+a*s,top+b*s,t,size*s,color,weight,align)
    end
    vise.ui.push_clip_rect(x,y,w,h)
    box(x,y,w,h,ink,0)
    prism(left+20*s,top+16*s,22*s)
    text(51,19,"VICE STREETS",16,ice,2)
    text(298,20,model.shift,13,mint,1,2)
    rect(16,54,288,134,panel,17)
    text(32,67,model.rank,28,ice,2)
    text(285,76,model.level,14,muted,1,2)
    text(32,104,model.progress,15,mint,1)
    rect(32,130,255,5,ink,3)
    if model.fraction>0 then rect(32,130,255*model.fraction,5,mint,3) end
    text(32,151,model.stock,15,ice,1)
    text(285,151,model.earnings,15,ice,1,2)
    text(21,204,model.heading,14,muted,2)
    text(298,204,model.counter,14,muted,1,2)
    for i,row in ipairs(model.rows) do
        local b = 230+43*(i-1)
        local fill = if row.danger then amber else mint
        rect(16,b,288,38,if row.selected then fill else panel,10)
        text(29,b+10,row.title,16,if row.selected then ink else ice,1)
        text(290,b+11,row.detail,14,if row.selected then ink else muted,1,2)
    end
    text(160,452,model.note,14,mint,1,1)
    text(160,475,model.hint,13,muted,0,1)
    vise.ui.pop_clip_rect()
    return true
end
return M
