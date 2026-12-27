-- MoreCleverPals · client package, for the single player or the co-op host.
local path=debug.getinfo(1,"S").source:gsub("^@","")
local dir=assert(path:match("^(.*[\\/])main%.lua$"),"MoreCleverPals: missing script path")
local root,sep=dir:match("^(.*[\\/])[^\\/]+[\\/]Scripts([\\/])$")
assert(root,"MoreCleverPals: expected UE4SS/Mods/MoreCleverPals/Scripts")
local cache={}
local function loadScript(id)
    assert(id:match("^%a[%w_]*$"),"Invalid module name")
    if not cache[id] then
        local chunk=assert(loadfile(dir..id..".lua","t"))
        cache[id]=assert(chunk(loadScript))
    end
    return cache[id]
end
local function log(level,text)
    print(("[MoreCleverPals][%s] %s\n"):format(level,tostring(text)))
end

local C=loadScript("Config")
local cfgPath=root.."shared"..sep.."MoreCleverPals.ini"
local modules={}
local function dispatch(event,...)
    for _,unit in ipairs(modules) do
        local fn=unit.obj[event]
        if fn and (not unit.failed or event=="stop") then
            local ok,why=pcall(fn,unit.obj,...)
            if not ok then
                unit.failed=true
                log("ERROR",unit.name.."/"..event..": "..tostring(why))
                if event~="stop" and unit.obj.stop then pcall(unit.obj.stop,unit.obj) end
            end
        end
    end
end

local function identifyMod(name)
    -- Check the installed UE4SS list, not subscriptions (disabled items stay on disk).
    local lines=C.read(root.."mods.txt") or ""
    for line in lines:gsub("^\239\187\191",""):gmatch("[^\r\n]+") do
        local label,enabled=line:match("^%s*([%w_]+)%s*:%s*(%d+)")
        if label and label:lower()==name:lower() and tonumber(enabled)==1 then return true end
    end
    local flag=io.open(root..name..sep.."enabled.txt","rb")
    if flag then flag:close() return true end
    return false
end

local function localPlayer(pc)
    return pc and pc:IsValid() and pc:IsLocalPlayerController()
end
local state={}
local nextLookup=0
local function acquire()
    local controller=state.pc
    if not localPlayer(controller) then
        if nextLookup>0 then nextLookup=nextLookup-1 return {} end
        local candidates=FindAllOf("PalPlayerController") or {}
        controller=nil
        for _,v in ipairs(candidates) do
            if localPlayer(v) then controller=v break end
        end
    end
    if not controller then nextLookup=2 return {} end
    local world=controller:GetWorld()
    if not world or not world:IsValid() then return {} end
    local pawn=controller:GetDefaultPlayerCharacter()
    local playing=pawn and pawn:IsValid() and controller:HasAuthority()
    return {pc=controller,world=world,id=world:GetAddress(),host=playing==true}
end

local cfg
local function report()
    local v=cfg.get()
    log("INFO",("enabled=%s | base %d->%d | bag %d/%d | wood %d stone %d ore %d/%d unlockedOnly=%s | coordinates=%s | %s")
      :format(tostring(v.Enabled),v.BaseStart,v.BaseStop,v.PlayerStop,v.PartyStop,v.LoggingMin,v.StoneMin,
              v.OreMin,v.Ore2Min,tostring(v.UnlockedOnly),tostring(v.ShowCoordinates),v.Language))
end
log("INFO","MoreCleverPals 0.0.5 | "..cfgPath)
cfg=C.open(cfgPath,log,function(previous)
    if cfg then report() dispatch("onConfigChanged",previous) end
end)
report()
local ctx={
    shared=root.."shared"..sep,
    dir=dir, load=loadScript, log=log, get=cfg.get, apply=cfg.apply, write=C.write, otherMod=identifyMod,
    world=function() return state.world end, controller=function() return state.pc end,
    isHost=function() return state.host==true end
}
local function attach(name)
    local ok,obj=pcall(function() return loadScript(name).new(ctx) end)
    if ok then
        modules[#modules+1]={name=name,obj=obj}
        return obj
    else log("ERROR",name..": "..tostring(obj)) end
end

local function leaveWorld()
    -- Called before map travel when available, while the original settings still exist.
    if state.host then
        for _,unit in ipairs(modules) do
            if unit.obj.beforeWorldChange then pcall(unit.obj.beforeWorldChange,unit.obj) end
        end
    end
    dispatch("onWorldChanged")
    nextLookup=0
    state={}
end
local errors={}
local function once(key,err)
    if not errors[key] then errors[key]=true log("WARN",key..": "..tostring(err)) end
end
local function tick()
    local success,now=pcall(acquire)
    if not success then once("player",now) now={} end
    if state.id~=now.id or state.host~=now.host then
        leaveWorld()
        if now.host then log("INFO","Host world active.") end
    end
    state=now
    local ok,err=pcall(cfg.poll)
    if not ok then once("INI",err) end
    dispatch("tick")
end
local function run()
    local ok,err=pcall(tick)
    if not ok then once("tick",err) end
end
local function boot()
    ctx.access=attach("SiteAccess")
    attach("Menu")
    attach("Coordinates")
    attach("Invite")
    attach("BaseFeeding")
    attach("FeedBag")
    if identifyMod("TransportThreshold") or identifyMod("AntiStickTransport") or
        identifyMod("PalWorkPrioritizer") or identifyMod("TransportGate") then
        log("WARN","Another hauling mod is enabled. MoreCleverPals transport skipped.")
    else
        attach("Transport")
    end
    dispatch("start")
    if type(RegisterLoadMapPreHook)=="function" then
        local ok,err=pcall(RegisterLoadMapPreHook,function() leaveWorld() end)
        if not ok then once("map transition",err) end
    end
    if type(LoopInGameThreadWithDelay)=="function" then
        LoopInGameThreadWithDelay(1000,run)
        -- Fast path only updates an existing label. Gameplay and INI polling stay at 1 Hz.
        LoopInGameThreadWithDelay(200,function() dispatch("refreshHUD") end)
    elseif type(LoopAsync)=="function" and type(ExecuteInGameThread)=="function" then
        local queued=false
        LoopAsync(1000,function()
            if not queued then
                queued=true
                ExecuteInGameThread(function() queued=false run() end)
            end
            return false
        end)
    else
        log("ERROR","No UE4SS game-thread scheduler, gameplay features inactive.")
    end
end

-- No engine objects are fetched from the loader thread.
if type(ExecuteInGameThread)=="function" then ExecuteInGameThread(boot)
else log("ERROR","UE4SS 4.0 required.") end
