-- Mock only public reflected members. No Unreal process or save is used here.
local Transport = dofile("src/Scripts/Transport.lua")
local function uid(n) return { A=101, B=0, C=0, D=n } end
local function object(address, values)
    local o = values or {}
    function o:IsValid() return not self.dead end
    function o:GetAddress() return address end
    return o
end
local function name(s) return { ToString = function() return s end } end
function FName(s) return name(s) end
local function asParam(x) return {get = function() return x end} end
local function source(n, kind, amount)
    local product = name(kind=="StonePit" and "Stone" or "Wood")
    local s = object(n,{qty=amount, kind=kind})
    local tray = object(n + 10000)
    function s:GetInstanceId() return uid(n) end
    function s:GetBaseCampIdBelongTo() return uid(1) end
    function s:TryGetMapObjectId() return name(self.kind) end
    function s:GetProductItemId() return product end
    function s:GetItemContainer() return tray end
    function tray:GetItemStackCount(p)
        assert(p:ToString() == product:ToString())
        if s.broken then error("No read access") end
        return s.qty
    end
    return s
end
local function job(n, src, policy, direction)
    local w = object(n,{
        OwnerMapObjectConcreteModelId = src:GetInstanceId(), BaseCampIdBelongTo=uid(1),
        TransportType=direction or 0, AssignableFixedType=policy or 0,
        CachedOwnerMapObjectConcreteModel=src, isTransport=true,
    })
    function w:IsA(which) return self.isTransport and which=="/Script/Pal.PalWorkTransportItemInBaseCamp" end
    function w:GetWorkId() return uid(n) end
    return w
end

local cfg = {Enabled=true,TransportEnabled=true,LoggingMin=100,StoneMin=130,Debug=true}
local world, host, logs, hooks = object(9),true,{},{}
local mod = Transport.new({
    load=function(id) return dofile(SCRIPTS..id..".lua") end,
    get=function() return cfg end,
    world=function() return world end,
    isHost=function() return host end,
    log=function(level, msg) logs[#logs+1]=level .. " " .. msg end,
})
local map, manager = object(32),object(31)
local wood, woods, stone = source(2,"StationDeforest2",99),source(3,"StationDeforest2",50),source(4,"StonePit",110)
local a,b,c = job(1000,wood), job(1001,woods), job(1002,stone,1)
local chest, ore = job(1003,source(5,"Chest",20)),job(1004,source(6,"MetalPit",3))
local unrelated, deposit, restricted = job(1005,wood),job(1006,wood,0,1),job(1007,wood,2)
local foreign = job(1008,wood)
unrelated.isTransport = false
foreign.BaseCampIdBelongTo = uid(17)
c.CachedOwnerMapObjectConcreteModel = nil
function map:FindConcreteModel(id) if id.D==4 then return stone end end
local jobs = {a,b,c,chest,ore,unrelated,deposit,restricted,foreign}
local scans=0
manager.WorkMap_InServer = { ForEach = function(_,callback)
    scans=scans+1
    for i, work in ipairs(jobs) do callback(asParam(uid(i)),asParam(work)) end
end }
local lib = object(90)
function lib:GetMapObjectManager(w) assert(world==w) return map end
function lib:GetWorkProgressManager(w) assert(world==w) return manager end
function StaticFindObject(path) assert(path=="/Script/Pal.Default__PalUtility") return lib end
function RegisterHook(path,callback) hooks[path]=callback return 1,2 end
function UnregisterHook(path,pre,post)
    assert(pre==1 and post==2 and hooks[path])
    hooks[path] = nil
end
function FindAllOf(class) assert(class=="PalMapObjectProductItemModel") return {} end
local update = "/Script/Pal.PalMapObjectProductItemModel:OnUpdateContainerContent"
local register = "/Script/Pal.PalBaseCampManager:OnRegisteredNewWork_ServerInternal"
local dispatch = "/Script/Pal.PalBaseCampModuleTransportItemDirector:OnAssignWorkTransportItemTarget"
mod:start()
host=false
mod:tick()
assert(scans==0 and a.AssignableFixedType==0)
host=true
mod:tick()
assert(scans==1 and a.AssignableFixedType==3 and b.AssignableFixedType==3 and c.AssignableFixedType==3)
assert(unrelated.AssignableFixedType==0 and deposit.AssignableFixedType==0)
assert(ore.AssignableFixedType==0 and chest.AssignableFixedType==0)
assert(restricted.AssignableFixedType==2 and foreign.AssignableFixedType==0)
hooks[dispatch](nil,asParam(a))
assert(table.concat(logs," "):find("Transport/dispatch") and a.AssignableFixedType==3)

-- Wrapped owner pointer and the generic container module path.
local fallback = source(33,"StationDeforest2",15)
local tray = fallback:GetItemContainer()
fallback.GetItemContainer,fallback.GetProductItemId=nil,nil
local containerModule = object(34)
function containerModule:GetContainer() return tray end
function fallback:GetItemContainerModule() return containerModule end
local wrapped = job(1010,fallback,1)
wrapped.CachedOwnerMapObjectConcreteModel = asParam(fallback)
hooks[register](nil,asParam(wrapped))
assert(wrapped.AssignableFixedType==3)
fallback.qty=100
mod:tick()
assert(wrapped.AssignableFixedType==1)

-- Counts are per facility, not pooled. Threshold is inclusive. Draining
-- below 100 continues the original batch and reaches empty without deadlock.
wood.qty=100
hooks[update](asParam(wood))
assert(a.AssignableFixedType==0 and b.AssignableFixedType==3 and c.AssignableFixedType==3)
wood.qty=1
mod:tick()
assert(a.AssignableFixedType==0)
wood.qty=0
mod:tick()
assert(a.AssignableFixedType==3)
wood.qty=5
mod:tick()
assert(a.AssignableFixedType==3 and scans==1)
-- Continuous production cannot renew the first batch forever.
for _,n in ipairs({100,70,90,30,40}) do
    wood.qty=n
    mod:tick()
    assert(a.AssignableFixedType==0)
end
wood.qty=30
mod:tick()
assert(a.AssignableFixedType==3)
-- Lowering/raising the threshold acts on the next policy decision.
cfg.StoneMin=110
mod:onConfigChanged()
assert(c.AssignableFixedType==1 and a.AssignableFixedType==3)
cfg.StoneMin=111
mod:onConfigChanged()
assert(c.AssignableFixedType==3)
cfg.StoneMin=1
mod:onConfigChanged()
assert(c.AssignableFixedType==1)

-- An arriving work item is checked before the next discovery pass.
local fresh = job(1009,wood,1)
hooks[register](nil, asParam(fresh))
assert(fresh.AssignableFixedType == 3)
-- On read failure, open that site and leave unrelated sites alone.
wood.broken = true
mod:tick()
assert(a.AssignableFixedType==0 and fresh.AssignableFixedType==1 and b.AssignableFixedType==3)
assert(table.concat(logs," "):find("No read access"))
wood.broken = false
mod:tick()
assert(a.AssignableFixedType==3 and fresh.AssignableFixedType==3)
-- A temporarily rejected restoration on disable must not strand a blocked job.
local policy,refuseRestore=3,true
fresh.AssignableFixedType=nil
setmetatable(fresh,{
    __index=function(_,key) if key=="AssignableFixedType" then return policy end end,
    __newindex=function(t,key,value)
        if key~="AssignableFixedType" then return rawset(t,key,value) end
        if refuseRestore and value==1 then error("temporary policy write failure") end
        policy=value
    end
})
-- A foreign policy change must not be overwritten on cleanup.
b.AssignableFixedType = 2
mod:tick()
cfg.TransportEnabled=false
mod:onConfigChanged()
assert(fresh.AssignableFixedType==3 and a.AssignableFixedType==0 and not mod.active)
refuseRestore=false
mod:tick()
assert(a.AssignableFixedType==0 and fresh.AssignableFixedType==1 and b.AssignableFixedType==2)
assert(not next(mod.sites),"finished cleanup retained disabled jobs")
assert(c.AssignableFixedType==1 and a.TransportType==0 and wood.qty==30)
cfg.TransportEnabled=true
mod:onConfigChanged()
assert(a.AssignableFixedType==3)
mod:beforeWorldChange()
assert(a.AssignableFixedType==0 and b.AssignableFixedType==2 and next(hooks) and not next(mod.sites))
mod:tick()
assert(a.AssignableFixedType==3)
mod:stop()
assert(a.AssignableFixedType==0 and b.AssignableFixedType==2 and not next(hooks))

-- Test fallback path and stale-world cleanup without dereferencing old handles.
function StaticFindObject() return nil end
function FindAllOf(short)
    assert(short=="PalWorkTransportItemInBaseCamp")
    return {a,b}
end
mod:start()
mod:tick()
assert(a.AssignableFixedType==3)
world = nil
mod:onWorldChanged()
function a:IsValid() error("old UE wrapper was used") end
mod:tick()
mod:stop()
assert(not next(hooks) and not next(mod.sites))
assert(not table.concat(logs," "):find("old UE wrapper"))
