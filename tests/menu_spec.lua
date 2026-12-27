-- Isolated filesystem for the menu. Never reads the player's mods.
local Config = dofile("src/Scripts/Config.lua")
local Menu = assert(loadfile("src/Scripts/Menu.lua"))(function(id)
    assert(id=="Config")
    return Config
end)
local iniDefaults = assert(Config.merge())
for k,v in pairs(iniDefaults) do assert(v==Menu.schema("en").defaults[k], k) end
for k,v in pairs(Menu.schema("en").defaults) do assert(v==iniDefaults[k], k) end
local files, calls, updates = {}, {}, 0
local root = [[F:\Demo\Mods\]]
local dir = root .. [[MoreCleverPals\Scripts\]]
local shared = root .. [[shared\]]
local index = shared .. "DarnMenu_schema_index.lua"
local target = shared .. "MoreCleverPals_user.lua"
local schemaFile = shared .. "DarnMenu_schema_MoreCleverPals.lua"
local cfg = {}
local messages = {}
local m
for k,v in pairs(Menu.schema("zh").defaults) do cfg[k] = v end
local oldOpen = io.open
io.open = function(path, mode)
    assert(mode == "rb")
    local raw = files[path]
    if raw == nil then return nil, "no such file", 2 end
    return {
        read=function(_, limit) return raw:sub(1,limit) end,
        close=function() end
    }
end
local ctx = {
    dir = dir,
    write=function(path, raw, expected)
        assert(path==index or path==target or path==schemaFile)
        assert((files[path] or false)==expected, "missing compare-and-swap check")
        calls[path]=(calls[path] or 0)+1
        files[path] = raw
        return true
    end,
    log=function(level, message) messages[#messages+1] = level .. " " .. message end,
    get=function() return cfg end,
    apply=function(patch)
        if (patch.BaseStart or cfg.BaseStart)>=(patch.BaseStop or cfg.BaseStop) then
            return false, "invalid start/stop"
        end
        for k,v in pairs(patch) do cfg[k] = v end
        updates=updates+1
        m:onConfigChanged()
        return true
    end,
}
local function generated(path)
    -- Only inspect the known test data that the bridge itself emitted.
    return assert(load(files[path], "test menu", "t", {}))()
end

m=Menu.new(ctx)
m:start()
m:tick()
assert(not m.active and next(calls)==nil)
files[root..[[DarnMenu\Scripts\main.lua]]] = ""
local before = '\239\187\191-- shared index\r\nreturn { [1] = "First",\n[2] = "OtherMod" -- keep me\n}\n'
files[index]=before
files[target]='return { BaseStart=3, Language="en" }'
for i=1,30 do m:tick() end -- installation appeared after this mod loaded
assert(m.active and calls[index]==1 and calls[target]==1)
assert(files[index]:find("keep me",1,true) and files[index]:find("OtherMod",1,true))
local names=assert(load(files[index]:sub(4), "index", "t", {}))()
assert(names[1]=="First" and names[2]=="OtherMod" and names[3]=="MoreCleverPals")
local cn = generated(schemaFile)
assert(cn.schemaVersion==4 and cn.target=="MoreCleverPals_user" and cn.live)
assert(cn.tab=="MoreCleverPals" and cn.sections[2].title=="据点帕鲁进食")
local count, seen = 0, {}
for _,section in ipairs(cn.sections) do
    for _,option in ipairs(section.options) do
        assert(not seen[option.path])
        seen[option.path]=option
        count=count+1
        assert(option.label and option.help and option.live)
        assert(cn.defaults[option.path]~=nil)
    end
end
assert(count==14+#Config.sites)
local invite=cn.sections[5]
assert(invite.title=="邀请码分享" and #invite.options==2)
assert(invite.options[1]==seen.InviteEnabled and invite.options[2]==seen.InviteMinutes)
assert(seen.InviteEnabled.kind=="bool" and cn.defaults.InviteEnabled==false)
assert(seen.InviteMinutes.kind=="number" and seen.InviteMinutes.integer and seen.InviteMinutes.step==1)
assert(seen.InviteMinutes.min==1 and seen.InviteMinutes.max==60 and cn.defaults.InviteMinutes==3)
assert(generated(target).InviteEnabled==false and generated(target).InviteMinutes==3)
for _,word in ipairs({"GitHub CLI","房主","令牌","房间口令"}) do
    assert(seen.InviteEnabled.help:find(word,1,true))
end
assert(seen.InviteMinutes.help:find("在线状态",1,true) and seen.InviteMinutes.help:find("尽快上传",1,true))
assert(cn.defaults.UnlockedOnly==true and seen.UnlockedOnly.kind=="bool")
assert(cn.sections[1].options[4]==seen.UnlockedOnly and seen.UnlockedOnly.label=="仅管理已解锁设施")
for i,site in ipairs(Config.sites) do
    local option=seen[site.setting]
    assert(option==cn.sections[4].options[i+1] and option.label==site.zh.."起搬数量")
    assert(option.min==1 and option.max==9999 and option.integer and option.step==1)
    assert(cn.defaults[site.setting]==100 and generated(target)[site.setting]==100)
end
assert(cn.sections[1].options[3]==seen.ShowCoordinates and seen.ShowCoordinates.kind=="bool")
assert(seen.ShowCoordinates.label=="显示坐标" and seen.ShowCoordinates.help:find("左上角",1,true))
assert(cn.defaults.ShowCoordinates==true and generated(target).ShowCoordinates==true)
assert(seen.StoneMin.min==1 and seen.LoggingMin.max==9999)
assert(seen.PlayerStop.min==50 and seen.PartyStop.max==100)
assert(seen.Language.values[1].value=="zh" and seen.Language.values[2].value=="en")
assert(generated(target).BaseStart==50 and generated(target).Language=="zh")
m:start() -- same startup again does not duplicate or rewrite the shared index
assert(calls[index]==1 and calls[target]==1 and calls[schemaFile]==1)
for i=1,30 do m:tick() end
assert(updates==0 and calls[target]==1)

files[target]=[[
-- user edit
return {
   ["Language"] = "en", BaseStart=44, BaseStop=93, Enabled=false, ShowCoordinates=false,
   PlayerStop=81.0, PartyStop=70, FeedBagEnabled=false,
   StoneMin=200, LoggingMin=50, Debug=true, InviteEnabled=true, InviteMinutes=7,
}
]]
m:tick()
assert(updates==1 and cfg.Language=="en" and not cfg.Enabled and cfg.BaseStart==44)
assert(cfg.StoneMin==200 and cfg.LoggingMin==50 and cfg.BaseStop==93)
assert(cfg.PlayerStop==81 and cfg.PartyStop==70 and not cfg.FeedBagEnabled)
assert(generated(schemaFile).sections[1].title=="General")
local english=generated(schemaFile)
assert(english.sections[5].title=="Invite code sharing" and #english.sections[5].options==2)
local enInvite=english.sections[5].options
for _,word in ipairs({"GitHub CLI","host","token","room PIN"}) do assert(enInvite[1].help:find(word,1,true)) end
assert(enInvite[2].help:find("online status",1,true) and enInvite[2].help:find("as soon as possible",1,true))
assert(cfg.InviteEnabled==true and cfg.InviteMinutes==7)
assert(generated(target).InviteEnabled==true and generated(target).InviteMinutes==7)
assert(english.sections[1].options[4].label=="Unlocked sites only")
for i,site in ipairs(Config.sites) do
    assert(english.sections[4].options[i+1].label==site.en.." minimum")
end
local coordinates=generated(schemaFile).sections[1].options[3]
assert(coordinates.path=="ShowCoordinates" and coordinates.label=="Show coordinates")
assert(coordinates.help:find("upper-left",1,true))
assert(cfg.ShowCoordinates==false and generated(target).ShowCoordinates==false)
assert(generated(target).BaseFeedEnabled==true and generated(target).Enabled==false)
m:tick()
assert(updates==1)
files[target]='return { BaseStart=80, BaseStop=70 }'
m:tick()
assert(updates==1 and generated(target).BaseStop==93)
-- No execution of foreign Lua, even if someone tampers with the shared files.
files[target]='return { BaseStart=20, Debug=(function() _G.test_executed=true end)() }'
m:tick()
assert(updates==1 and not _G.test_executed and cfg.BaseStart==44)
files[target]='return { BaseStart=20, UnexpectedSetting=true }'
m:tick()
assert(updates==1 and cfg.BaseStart==44)
-- A newer INI change wins instead of importing the pending stale menu file.
files[target]='return { BaseStart=10, Language="en" }'
cfg.BaseStart=41
cfg.Language="zh"
cfg.ShowCoordinates=true
m:onConfigChanged()
m:tick()
assert(updates==1 and generated(target).BaseStart==41 and generated(target).Language=="zh")
assert(generated(schemaFile).sections[1].title=="常规")
assert(generated(target).ShowCoordinates==true)

-- A technology update changes only the schema. Keep the user file complete.
local visible={LoggingMin=true,Ore2Min=true}
ctx.access={visible=function() if cfg.UnlockedOnly then return visible end end}
local pageWrites, userWrites = calls[schemaFile],calls[target]
m:tick()
local filtered=generated(schemaFile)
local rows=filtered.sections[4].options
assert(#rows==3 and rows[2].path=="LoggingMin" and rows[3].path=="Ore2Min")
assert(filtered.defaults.Ore2Min==100 and filtered.defaults.StoneMin==nil)
assert(filtered.defaults.InviteEnabled==false and filtered.defaults.InviteMinutes==3)
assert(generated(target).InviteEnabled==true and generated(target).InviteMinutes==7)
assert(calls[target]==userWrites and generated(target).StoneMin==200)
visible={Ore2Min=true,LoggingMin=true}
m:tick()
assert(calls[schemaFile]==pageWrites+1 and calls[target]==userWrites)

-- An obsolete Esc page can still stage a hidden site's default. Repair the mirror.
files[target]='return { StoneMin=100 }'
m:tick()
assert(updates==1 and cfg.StoneMin==200 and generated(target).StoneMin==200)
-- Language change via INI, a technology unlock and pending menu edits in one tick.
files[target]='return { Language="zh", LoggingMin=74, StoneMin=100, Ore2Min=963 }'
local pending=files[target]
cfg.Language="en"
visible.OreMin=true
m:onConfigChanged()
assert(files[target]==pending and generated(schemaFile).defaults.OreMin==100)
m:tick()
assert(updates==2 and cfg.Language=="en" and cfg.LoggingMin==74 and cfg.Ore2Min==963)
assert(cfg.StoneMin==200 and generated(target).StoneMin==200)
assert(generated(schemaFile).sections[1].title=="General")
visible={}
m:tick()
assert(#generated(schemaFile).sections[4].options==1)
files[target]='return { UnlockedOnly=false }'
m:tick()
assert(updates==3 and cfg.UnlockedOnly==false)
assert(#generated(schemaFile).sections[4].options==1+#Config.sites)
assert(generated(target).Ore2Min==963 and generated(target).StoneMin==200)
files[target]='return { UnlockedOnly=true, StoneMin=512 }'
m:tick()
assert(updates==4 and cfg.UnlockedOnly==true and cfg.StoneMin==512)
assert(generated(schemaFile).defaults.StoneMin==nil)
visible=nil -- Unknown technology state uses all facilities.
m:tick()
assert(#generated(schemaFile).sections[4].options==1+#Config.sites)
assert(generated(target).StoneMin==512)
m:stop()
files[target]='return { BaseStart=10 }'
m:tick()
assert(updates==4)

files[index]='return unknown_index()'
m:start()
assert(not m.active and files[index]=='return unknown_index()')
files[index]=nil
m:start()
assert(m.active and generated(index)[1]=="MoreCleverPals")
files[index]='return {}'
m:start()
assert(m.active and generated(index)[1]=="MoreCleverPals")
files[index]='return { "MyFirstMod", }'
m:start()
assert(m.active and generated(index)[2]=="MoreCleverPals")
files[index]='return { "morecleverpals" }'
m:start()
assert(m.active and #generated(index)==1)
files[index]='--[[header\n"MoreCleverPals"\n]] return { --[=[ignored]=]\n "Other_Mod_2", "附加模组", }'
for i=1,30 do m:tick() end
assert(generated(index)[3]=="MoreCleverPals" and generated(index)[2]=="附加模组")
local extra='return { "OtherMod", { "unsupported" } }'
files[index]=extra
for i=1,30 do m:tick() end
assert(files[index]==extra)
files[index]=nil
files[schemaFile]=nil
for i=1,30 do m:tick() end
assert(generated(index)[1]=="MoreCleverPals" and generated(schemaFile).schemaVersion==4)
files[index]=nil
m:stop()
for i=1,35 do m:tick() end
assert(not files[index])
io.open=oldOpen
