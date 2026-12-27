local Config=dofile(SCRIPTS.."Config.lua")
local Access=dofile(SCRIPTS.."SiteAccess.lua")
local Transport=dofile(SCRIPTS.."Transport.lua")
local function obj(id,t)
    t=t or {}
    function t:IsValid() return not self.dead end
    function t:GetAddress() return id end
    return t
end
local function guid(n) return {A=n,B=3,C=4,D=5} end
local function fname(id) return {ToString=function() return id end} end
EFindName={FNAME_Find=1}
function FName(id,flag) assert(flag==1) return fname(id) end
local cfg=Config.merge(nil,{OreMin=17,Ore2Min=31,Debug=true})
local world,pc,ps,player,tech=obj(1),obj(2),obj(3),obj(4),obj(5)
local unlocked={StonePit=true,CopperPit=true}
local calls=0
function pc:IsLocalPlayerController() return true end
function pc:GetPalPlayerState() return ps end
function pc:GetDefaultPlayerCharacter() return player end
function ps:GetTechnologyData() return tech end
function tech:IsUnlockBuildObject(id)
    calls=calls+1
    return unlocked[id:ToString()]==true
end
function tech:IsUnlockableRecipeTechnology() error("must not check eligibility") end
local util,master,rows=obj(6),obj(7),obj(8)
function StaticFindObject(key)
    if key=="/Script/Pal.Default__PalUtility" then return util end
end
function util:GetMasterDataTables(w) assert(w==world) return master end
master.BuildObjectDataTable=rows
function rows:FindRow(id)
    if id=="CopperPit_2" then return {MapObjectId=fname("OreProducerTest")} end
end
local logs={}
local ctx={get=function() return cfg end,world=function() return world end,
    controller=function() return pc end,isHost=function() return true end,
    load=function(name) return dofile(SCRIPTS..name..".lua") end,
    log=function(_,text) logs[#logs+1]=text end}
local a=Access.new(ctx)
ctx.access=a
assert(next(a:visible())==nil)
player.dead=true
a:tick()
assert(next(a:visible())==nil and calls==0)
player.dead=false
a:tick() a:tick()
assert(calls==#Config.sites and a:visible().StoneMin and a:visible().OreMin)
assert(not a:visible().Ore2Min and not a:visible().LoggingMin)
assert(a.aliases.oreproducertest.setting=="Ore2Min")
local mod=Transport.new(ctx)
local function facility(n,id,count)
    local m=obj(n,{count=count})
    function m:TryGetMapObjectId() return fname(id) end
    function m:GetInstanceId() return guid(n) end
    function m:GetBaseCampIdBelongTo() return guid(44) end
    function m:GetProductItemId() return fname("CopperOre") end
    function m:GetItemContainerModule() return nil end
    function m:GetItemContainer() return obj(n+10,{GetItemStackCount=function() return m.count end}) end
    return mod:source(m)
end
local one,two=facility(20,"CopperPit",16),facility(21,"OreProducerTest",29)
assert(one.hold and not two.hold and two.setting=="Ore2Min")
assert(not facility(22,"Chest",1))
unlocked.CopperPit_2=true
a:tick()
assert(not a:visible().Ore2Min and calls==#Config.sites)
a:tick()
mod:update(two)
assert(a:visible().Ore2Min and two.hold)
two.model.count=31
mod:update(two)
assert(not two.hold and one.hold)
-- A transient state failure keeps the mask for the same player.
tech.dead=true
a:tick() a:tick()
assert(a:visible().OreMin)
tech.dead=false
unlocked.CopperPit=false
a:tick() a:tick()
mod:update(one)
assert(not one.hold and not a:visible().OreMin)
cfg.UnlockedOnly=false
a:onConfigChanged({UnlockedOnly=true})
mod:update(one)
assert(a:visible()==nil and one.hold)
cfg.UnlockedOnly=true
a:onConfigChanged({UnlockedOnly=false})
mod:update(one)
assert(not one.hold and cfg.OreMin==17)
-- Another world must never inherit a previous unlock.
a:onWorldChanged()
assert(next(a:visible())==nil and not next(a.aliases))
ps=obj(33)
function util:GetLocalTechnologyData(w) assert(w==world) return tech end
tech.IsUnlockBuildObject=nil
function tech:IsUnlockRecipeTechnology(id)
    return id:ToString()=="Product_CopperPit" or id:ToString()=="Product_StationDeforest2"
end
a:tick()
assert(a:visible().OreMin and not a:visible().Ore2Min)
assert(a:visible().Logging2Min and not a:visible().LoggingMin)
tech.IsUnlockRecipeTechnology=nil
ps=obj(34)
a:tick() a:tick()
assert(next(a:visible())==nil and table.concat(logs):match("无法确认 %d+ 种设施的解锁状态"))
cfg.Language="en"
a:tick() a:tick()
assert(table.concat(logs):match("Could not verify unlocks for %d+ site types"))

-- A late-loading table must not permanently hide non-identical map IDs.
local retry=Access.new(ctx)
master.dead=true
retry:tick()
master.dead=false
retry:tick() retry:tick()
assert(retry.aliases.oreproducertest,"building ID aliases did not recover after map load")

-- A missing unlock provider is not permission to control every site.
ctx.access=nil
mod:update(one)
assert(not one.hold,"limited mode took over an unknown building")
