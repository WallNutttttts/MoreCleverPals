-- Optional contract test. Provide a trusted DarnMenu Scripts path, then run
-- python tools/test.py tests/menu_darnmenu.lua. No game or Workshop writes.
local dir = assert(os.getenv("MORECLEVERPALS_DARN_SCRIPTS"), "Set MORECLEVERPALS_DARN_SCRIPTS")
local shared = assert(TEST_TMP) .. "shared/"
local function scratch(path)
    -- Flatten shared/ directly into the unique test runner scratch directory.
    assert(path:sub(1,#shared)==shared, "unexpected file access")
    local name = path:sub(#shared+1)
    assert(name:match("^[%w._%-]+$") and name~="." and name~="..", "unexpected file name")
    return TEST_TMP .. name
end
local env = {}
for _,key in ipairs({
    "assert","error","setmetatable","getmetatable","next","type","string","pairs","ipairs",
    "tonumber","tostring","rawget","rawset","math","pcall","xpcall","table","_VERSION","select","utf8"
}) do env[key] = _G[key] end
env.load = function(text, source) return load(text,source,"t",env) end
env.io = {
    open=function(path, mode)
        if path==TEST_TMP.."DarnMenu/Scripts/main.lua" and mode=="rb" then
            return {close=function() end} -- installation marker
        end
        return io.open(scratch(path),mode)
    end,
}
env.os = {
    rename=function(a,b) return os.rename(scratch(a),scratch(b)) end,
    remove=function(a) return os.remove(scratch(a)) end,
    time=os.time, clock=os.clock
}
local function module(path,...) return assert(loadfile(path,"t",env))(...) end
local Writers = module(dir.."/writers.lua")
env.require = function(name) assert(name=="writers") return Writers end
local Schemas = module(dir.."/schemas.lua")
local Config = module("src/Scripts/Config.lua")
local Menu = module("src/Scripts/Menu.lua",function(id)
    assert(id=="Config")
    return Config
end)
local ini, index = shared.."MoreCleverPals.ini", shared.."DarnMenu_schema_index.lua"
local m
local function log(level,msg)
    if level=="ERROR" then error(msg) end
end
local c = Config.open(ini,log,function(v) if m then m:onConfigChanged(v) end end)
local visible
local access={visible=function() if c.get().UnlockedOnly then return visible end end}
m = Menu.new({dir=TEST_TMP.."MoreCleverPals/Scripts/",get=c.get,apply=c.apply,log=log,write=Config.write,
              access=access})
m:start()
assert(m.active)
local function page()
    local pages=Schemas.loadAll(shared,print)
    assert(#pages==1 and pages[1].regName=="MoreCleverPals")
    return pages[1]
end
local first = page()
assert(first.sections[1].title=="常规")
local options,count = {},0
for _,section in ipairs(first.sections) do
    for _,opt in ipairs(section.options) do
        assert(Schemas.optLive(first,opt))
        assert(not options[opt.path])
        options[opt.path]=opt
        count=count+1
        if opt.kind=="number" then
            assert(Schemas.coerce(opt,tostring(opt.max))==opt.max)
            assert(Schemas.coerce(opt,tostring(opt.min-1))==nil)
            assert(Schemas.coerce(opt,tostring(opt.max+1))==nil)
        end
    end
end
assert(count==14+#Config.sites and Schemas.enumValue(options.Language.values[2])=="en")
assert(first.schemaVersion==4 and first.defaults.UnlockedOnly and options.UnlockedOnly.kind=="bool")
assert(first.sections[5].title=="邀请码分享" and #first.sections[5].options==2)
assert(first.defaults.InviteEnabled==false and options.InviteEnabled.kind=="bool")
assert(first.defaults.InviteMinutes==3 and options.InviteMinutes.kind=="number")
assert(Schemas.coerce(options.InviteMinutes,"1")==1 and Schemas.coerce(options.InviteMinutes,"60")==60)
assert(Schemas.coerce(options.InviteMinutes,"1.5")==nil)
for _,site in ipairs(Config.sites) do
    assert(first.defaults[site.setting]==100 and options[site.setting].kind=="number")
end
assert(first.defaults.ShowCoordinates==true and options.ShowCoordinates.kind=="bool")
local target=shared..first.target..".lua"
local edits={Language="en",BaseStart=42,BaseStop=83,PlayerStop=100,PartyStop=50,LoggingMin=101,
             InviteEnabled=true,InviteMinutes=19,
             StoneMin=56,FeedBagEnabled=false,Enabled=false,ShowCoordinates=false,Debug=true}
assert(Writers.apply(target,edits))
m:tick()
local saved=assert(Config.parse(assert(Config.read(ini))))
local shown=Schemas.currentValues(page(),assert(Writers.read(target)))
for key,value in pairs(edits) do
    assert(c.get()[key]==value and saved[key]==value and shown[key]==value,key)
end
assert(page().sections[1].title=="General")
assert(page().sections[5].title=="Invite code sharing")
assert(Writers.apply(target,{InviteMinutes=61}))
m:tick()
assert(c.get().InviteMinutes==19 and Writers.read(target).InviteMinutes==19)
assert(Writers.apply(target,{BaseStart=90,BaseStop=70}))
m:tick()
assert(c.get().BaseStart==42 and Writers.read(target).BaseStop==83)
assert(Writers.write(index,{"Old_Mod-1","Other2"}))
for i=1,30 do m:tick() end
local names=Writers.read(index)
assert(#names==3 and names[1]=="Old_Mod-1" and names[2]=="Other2" and names[3]=="MoreCleverPals")
assert(page()) -- DarnMenu prunes the two dummy pages after verifying they are absent.
assert(Config.write(ini,Config.encode(Config.merge(c.get(),{Language="zh",StoneMin=333,ShowCoordinates=true})),Config.read(ini)))
c.poll()
c.poll()
assert(Writers.read(target).StoneMin==333 and page().sections[1].title=="常规")
assert(Writers.read(target).ShowCoordinates==true)

-- DarnMenu stages every schema default on Restore Defaults. Neither a filtered
-- page nor a cached pre-filter page may reset the hidden threshold in the INI.
visible={LoggingMin=true,OreMin=true}
assert(Writers.apply(target,{OreMin=222,LoggingMin=303}))
m:tick()
local restricted=page()
assert(#restricted.sections[4].options==3 and restricted.defaults.StoneMin==nil)
assert(Schemas.currentValues(restricted,Writers.read(target)).StoneMin==nil)
assert(c.get().StoneMin==333 and c.get().OreMin==222 and c.get().LoggingMin==303)
assert(Writers.apply(target,restricted.defaults))
assert(Writers.read(target).StoneMin==333)
m:tick()
assert(c.get().StoneMin==333 and c.get().OreMin==100 and c.get().LoggingMin==100)
assert(c.get().InviteEnabled==false and c.get().InviteMinutes==3)
assert(Writers.read(target).InviteEnabled==false and Config.parse(Config.read(ini)).InviteMinutes==3)
assert(Writers.apply(target,first.defaults))
assert(Writers.read(target).StoneMin==100)
m:tick()
assert(c.get().StoneMin==333 and Writers.read(target).StoneMin==333)
assert(Config.parse(Config.read(ini)).StoneMin==333)
assert(Writers.apply(target,{UnlockedOnly=false,Language="en"}))
m:tick()
assert(#page().sections[4].options==1+#Config.sites)
assert(Schemas.currentValues(page(),Writers.read(target)).StoneMin==333)
assert(Writers.apply(target,{UnlockedOnly=true}))
m:tick()
assert(page().defaults.StoneMin==nil)
visible.StoneMin=true
m:tick()
assert(Schemas.currentValues(page(),Writers.read(target)).StoneMin==333)

-- Saving in DarnMenu during the first of two INI polls must not discard the
-- user's other edit. The changed INI value wins only the conflicting field.
local external=Config.merge(c.get(),{StoneMin=811})
assert(Config.write(ini,Config.encode(external),Config.read(ini)))
assert(Writers.apply(target,{StoneMin=222,LoggingMin=499}))
assert(not c.poll())
m:tick()
assert(Writers.read(target).LoggingMin==499, "pending menu edit lost")
assert(c.poll())
m:tick()
local merged=assert(Config.parse(Config.read(ini)))
assert(merged.StoneMin==811 and merged.LoggingMin==499)
assert(Writers.read(target).StoneMin==811 and Writers.read(target).LoggingMin==499)
