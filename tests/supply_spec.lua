-- Exercise the actual transport callbacks against a native dispatcher that
-- completely ignores AssignableFixedType (the v0.0.1 live failure).
local T=dofile(SCRIPTS.."Transport.lua")
local Config=dofile(SCRIPTS.."Config.lua")
local function obj(n,t)
    t=t or {}
    function t:IsValid() return not self.dead end
    function t:GetAddress() return n end
    return t
end
local function id(n) return {A=33,B=0,C=44,D=n} end
local function name(s) return {ToString=function() return s end} end
local function ref(value) return {get=function() return value end} end
local function emap(rows)
    function rows:ForEach(fn)
        for _,r in ipairs(self) do
            local v={get=function() return r[2] end,set=function(_,n) r[2]=n end}
            if fn(ref(r[1]),v)==true then break end
        end
    end
    return rows
end
local DI="/Script/Pal.PalBaseCampModuleTransportItemDirector"
local path=DI..":OnUpdateMapObjectContainer"
local unassign=DI..":OnUnassignWorkTransportItemTarget"
local dispatch=DI..":OnAssignWorkTransportItemTarget"
local world, cfg, logs, callbacks=obj(100),assert(Config.merge(nil,{Debug=true,UnlockedOnly=false})),{},{}
local mod=T.new({
    load=function(n) return dofile(SCRIPTS..n..".lua") end,
    world=function() return world end,isHost=function() return true end,
    get=function() return cfg end,log=function(level,msg) logs[#logs+1]=level.." "..msg end
})
local dir=obj(101,{OwnerBaseCampId=id(73),TransportTargetMap=emap({})})
function dir:IsA(s) return s==DI end
local base=obj(3,{ModuleArray={dir}})
local jobs=emap({})
local producers={}
local map=obj(6)
function map:FindConcreteModel(g) return producers[g.D] end
local manager=obj(2,{WorkMap_InServer=jobs})
local utility=obj(1,{GetMapObjectManager=function() return map end, GetWorkProgressManager=function() return manager end})
local enum=obj(102,{GetNameByValue=function(_,n)
    return name("EPalMapObjectItemContainerSlotAttribute::"..(n==2 and "PublicOutput" or "CannotTransport"))
end})
function StaticFindObject(s)
    if s=="/Script/Pal.Default__PalUtility" then return utility end
    if s=="/Script/Pal.EPalMapObjectItemContainerSlotAttribute" then return enum end
end
function RegisterHook(s,pre,post) callbacks[s]={pre=pre,post=post} return 1,2 end
function UnregisterHook(s) callbacks[s]=nil end
function FindAllOf(class)
    local found={}
    for _,model in pairs(producers) do
        if model:IsA("/Script/Pal."..class) then found[#found+1]=model end
    end
    return found
end
local function stack(item,qty)
    local slot={item=item,qty=qty}
    function slot:IsValid() return true end
    function slot:IsEmpty() return self.qty==0 end
    function slot:GetStackCount() return self.qty end
    function slot:GetItemId() return {StaticId=name(self.item)} end
    return slot
end
local function add(n,kind,product,stock,multi)
    local tray=obj(n+99,{qty=stock})
    local module=obj(n+199,{AllSlotAttribute={1,2,4},SlotAttributeIndexes={{Attribute=2,Indexes={0}},{Attribute=4,Indexes={1}}}})
    local model=obj(n)
    producers[n]=model
    local className=multi and "PalMapObjectMultiProductModel" or "PalMapObjectProductItemModel"
    function model:IsA(class) return class=="/Script/Pal."..className end
    function model:TryGetMapObjectId() return name(kind) end
    function model:GetItemContainer() return tray end
    function module:GetContainer() return tray end
    function model:GetItemContainerModule() return module end
    function model:GetBaseCampModelBelongTo() return base end
    function model:GetInstanceId() return id(n) end
    function model:GetBaseCampIdBelongTo() return id(73) end
    if multi then
        tray.slots={stack(product,stock)}
        function tray:Num() return #self.slots end
        function tray:Get(i) return assert(self.slots[i+1],"Get expects zero-based slot indices") end
    else
        function model:GetProductItemId() return name(product) end
        function tray:GetItemStackCount(k) assert(k:ToString()==product) return self.qty end
    end
    local work=obj(n+300,{OwnerMapObjectConcreteModelId=id(n), BaseCampIdBelongTo=id(73),
            TransportType=0,AssignableFixedType=0,CachedOwnerMapObjectConcreteModel=model})
    function work:GetWorkId() return id(n+300) end
    function work:IsA(s) return s=="/Script/Pal.PalWorkTransportItemInBaseCamp" end
    jobs[#jobs+1]={work:GetWorkId(),work}
    local t={WorkId=work:GetWorkId(), bTargetRemoved=false, ReservedInfoMap={ticket=0},
        NotReservedItemInfoMap=emap({{name(product),stock},{name("Unrelated"),7}})}
    dir.TransportTargetMap[#dir.TransportTargetMap+1]={id(n+500),t} -- WorkId path
    local site={module=module,model=model,work=work,tray=tray,target=t,refreshes=0}
    module.site=site
    function site:offer() return self.target.NotReservedItemInfoMap[1][2] end
    function site:produce(count,item,second)
        self.tray.qty=count
        if multi then
            local primary=item or self.tray.slots[1].item
            self.tray.slots={stack(primary,count),second}
            self.target.NotReservedItemInfoMap[1][1]=name(primary)
            self.target.NotReservedItemInfoMap[2]=second and {name(second.item),second.qty} or nil
        end
        dir:OnUpdateMapObjectContainer(self.module)
    end
    function site:take(count)
        assert(self:offer()>=count,"scheduler dispatched without sufficient supply")
        self:produce(self.tray.qty-count)
    end
    return site
end
local wood=add(1,"StationDeforest2","Wood",1)
local stone=add(2,"StonePit","Stone",99)
local wood2=add(3,"StationDeforest2","Wood",50)
local other=add(4,"OtherFacility","Stone",1)
local empty=add(5,"StonePit","Stone",0)
table.remove(jobs) -- no work exists at load time
local originalReserve=wood.target.ReservedInfoMap
local leaked=0
local function pre(m) callbacks[path].pre(ref(dir),ref(m)) end
local function post(m) callbacks[path].post(ref(dir),ref(m)) end
function dir:OnUpdateMapObjectContainer(m)
    local s=m.site
    s.refreshes=s.refreshes+1
    assert(s.refreshes<80,"unexpected recursion")
    pre(m)
    local blocked=m.AllSlotAttribute[2]==4 or m.SlotAttributeIndexes[1].Attribute==4
    local stock=s.tray.qty
    local second=s.tray.slots and s.tray.slots[2]
    if second and second.item==s.tray.slots[1].item then
        stock=stock+second.qty
        s.target.NotReservedItemInfoMap[2]=nil
    elseif second then
        s.target.NotReservedItemInfoMap[2][2]=blocked and 0 or second.qty
    end
    local n=math.max(0,stock-s.target.ReservedInfoMap.ticket)
    s.target.NotReservedItemInfoMap[1][2]=blocked and 0 or n
    if s.expectInside then
        assert(m.AllSlotAttribute[1]==1 and m.AllSlotAttribute[3]==4)
        assert(m.SlotAttributeIndexes[1].Attribute==4 and m.SlotAttributeIndexes[2].Attribute==4)
        if not blocked then leaked=leaked+1 end
    end
    post(m)
    assert(m.AllSlotAttribute[2]==2 and m.SlotAttributeIndexes[1].Attribute==2,"temporary flags leaked")
end
mod:start()
mod:tick()
empty.expectInside=true
empty:produce(1)
assert(empty:offer()==0 and empty.tray.qty==1)
-- Build one new source after the discovery scan, before its first job.
local built=add(6,"StationDeforest2","Wood",0)
table.remove(jobs)
callbacks[DI..":OnAvailableMapObjectConcreteModel"].pre(ref(dir),ref(built.model))
built.expectInside=true
built:produce(1)
assert(built:offer()==0 and built.tray.qty==1)
empty.expectInside,built.expectInside=false,false
assert(wood:offer()==0 and wood2:offer()==0 and stone:offer()==0 and other:offer()==1)
assert(wood.tray.qty==1 and stone.tray.qty==99 and wood.target.NotReservedItemInfoMap[2][2]==7)
assert(wood.target.ReservedInfoMap==originalReserve)
-- Normal production, both types. Incoming item cannot immediately be booked.
wood.expectInside,stone.expectInside=true,true
wood:produce(1)
wood:produce(99)
stone:produce(99)
other:produce(23)
assert(wood:offer()==0 and stone:offer()==0 and other:offer()==23 and leaked==0)
-- Only one site reaches 100. Native slots open. Multiple trips until empty.
wood.expectInside=false
wood:produce(100)
assert(wood:offer()==100 and stone:offer()==0 and wood2:offer()==0)
wood:take(65)
assert(wood:offer()==35)
wood:take(35)
wood:produce(1)
assert(wood:offer()==0 and wood.tray.qty==1)
-- Rebuild only unreserved offers on hot apply. A previous delivery is not revoked.
stone.expectInside=false
stone.target.ReservedInfoMap.ticket=8
cfg.StoneMin=99
mod:onConfigChanged()
assert(stone:offer()==91 and stone.target.ReservedInfoMap.ticket==8)
cfg.StoneMin=100
mod:onConfigChanged()
assert(stone:offer()==0 and stone.tray.qty==99)
stone.target.NotReservedItemInfoMap[1][2]=99
stone.target.ReservedInfoMap.ticket=0
callbacks[unassign].post(ref(dir),ref(stone.work))
assert(stone:offer()==0)
-- Reentrant scope: nested post cannot restore an outer call prematurely.
pre(wood.module)
pre(wood.module)
post(wood.module)
assert(wood.module.AllSlotAttribute[2]==4)
post(wood.module)
assert(wood.module.AllSlotAttribute[2]==2)
-- No post, simulate another consumer changing a slot. Recover without clobbering it.
pre(wood.module)
wood.module.AllSlotAttribute[2]=1
mod:tick()
assert(wood.module.AllSlotAttribute[2]==1 and wood.module.SlotAttributeIndexes[1].Attribute==2)
wood.module.AllSlotAttribute[2]=2
-- Native versions with no public slot metadata must still filter existing offers.
wood2.module.AllSlotAttribute={}
wood2.module.SlotAttributeIndexes={}
wood2.target.NotReservedItemInfoMap[1][2]=51
wood2.tray.qty=51
pre(wood2.module) post(wood2.module)
assert(wood2:offer()==0)
wood2.module.AllSlotAttribute={1,2,4}
wood2.module.SlotAttributeIndexes={{Attribute=2}}
-- Do not touch another camp, removed targets or offers of other products.
local alt=obj(505,{OwnerBaseCampId=id(555),TransportTargetMap=dir.TransportTargetMap})
wood.target.NotReservedItemInfoMap[1][2]=1
mod.gate:scan(alt)
assert(wood:offer()==1)
wood.target.bTargetRemoved=true
mod:tick()
assert(wood:offer()==1)
wood.target.bTargetRemoved=false
mod:tick()
assert(wood:offer()==0)
-- Config disable, re-enable, reseed, and travel.
cfg.TransportEnabled=false
mod:onConfigChanged()
assert(wood:offer()==1 and stone:offer()==99 and wood2:offer()==51)
assert(wood.target.ReservedInfoMap==originalReserve and other.refreshes==1)
cfg.TransportEnabled=true
mod:onConfigChanged()
assert(wood:offer()==0 and stone:offer()==0)
cfg.LoggingMin=1
mod:onConfigChanged()
assert(wood:offer()==1 and wood2:offer()==51 and stone:offer()==0)
cfg.LoggingMin=100
mod:onConfigChanged()
assert(wood:offer()==0)
-- The same building can acquire a replacement output module.
local oldModule=wood.module
wood.module=obj(9001,{AllSlotAttribute={1,2,4},SlotAttributeIndexes={{Attribute=2}},site=wood})
function wood.model:GetItemContainerModule() return wood.module end
mod:tick()
wood:produce(1)
assert(wood:offer()==0 and not mod.gate.byModule[oldModule:GetAddress()],
    "replacement module did not inherit the gate")
mod:beforeWorldChange()
assert(wood:offer()==1 and stone:offer()==99 and wood2:offer()==51)
assert(not next(mod.gate.frames) and not next(mod.gate.byModule))

-- A new world with one producer of every supported type. Seed the native
-- supply table before discovery, then exercise pre/post on every update.
producers,jobs,dir.TransportTargetMap={},emap({}),emap({})
manager.WorkMap_InServer=jobs
local sites,byId={},{}
assert(#Config.sites==14,"catalog coverage changed")
for i,spec in ipairs(Config.sites) do
    local minimum=10+i*3
    cfg[spec.setting]=minimum
    local product=spec.multi and "Wood" or assert(spec.product)
    local s=add(i,spec.id,product,minimum-1,spec.multi)
    s.kind,s.minimum=spec.id,minimum
    sites[i],byId[spec.id]=s,s
end
-- With no TakeOut work yet, only the separate multi-product class scan
-- can protect the very first batch of a second, initially empty synthesizer.
local idleSynth=add(#sites+1,"AncientMultiProduct","CopperOre",0,true)
table.remove(jobs)
mod:tick()
idleSynth:produce(1)
assert(idleSynth:offer()==0 and idleSynth.tray.qty==1)
local function checkOffers(open,offered)
    for _,s in ipairs(sites) do
        local expected=s==open and offered or 0
        assert(s:offer()==expected,("%s offered %d, expected %d"):format(s.kind,s:offer(),expected))
    end
end
checkOffers()
for _,s in ipairs(sites) do
    local minimum=s.minimum
    s.expectInside=true
    s:produce(minimum-1)
    assert(s.tray.qty==minimum-1 and leaked==0,s.kind)
    checkOffers()
    s.expectInside=false
    s:produce(minimum)
    checkOffers(s,minimum)
    s:take(minimum-2)
    mod:tick()
    checkOffers(s,2)
    s:take(2)
    s:produce(minimum-1)
    checkOffers()
    s:produce(minimum+3)
    checkOffers(s,minimum+3)
    s:take(minimum+3)
    s:produce(minimum-1)
    checkOffers()
    assert(s.target.ReservedInfoMap.ticket==0 and s.tray.qty==minimum-1,s.kind)
end

-- Identical product and quantity. Changing either threshold must not affect
-- the other tier's offer, including after an immediate config reload.
local ore1,ore2=assert(byId.CopperPit),assert(byId.CopperPit_2)
assert(ore1.model:GetProductItemId():ToString()=="CopperOre")
assert(ore2.model:GetProductItemId():ToString()=="CopperOre")
ore1:produce(ore1.minimum)
ore2:produce(ore1.minimum)
checkOffers(ore1,ore1.minimum)
cfg.OreMin,cfg.Ore2Min=ore1.minimum+1,ore1.minimum
mod:onConfigChanged()
checkOffers(ore2,ore1.minimum)
cfg.OreMin,cfg.Ore2Min=ore1.minimum,ore2.minimum
mod:onConfigChanged()
checkOffers(ore1,ore1.minimum)
ore1:take(ore1.minimum)
checkOffers()

-- Same machine, new product. An unfinished wood batch must not authorize
-- an equally sized stone output. Count all stacks of the current product.
local synth=assert(byId.AncientMultiProduct)
local limit=synth.minimum
synth:produce(limit,"Wood")
synth:take(1)
checkOffers(synth,limit-1)
synth:produce(limit-1,"Stone")
checkOffers()
synth:produce(2,"Stone",stack("Stone",limit-2))
checkOffers(synth,limit)
synth:produce(0)
checkOffers()

-- Mixed output belongs to the native dispatcher. Both offers must survive.
synth:produce(2,"Stone",stack("Wood",3))
checkOffers(synth,2)
assert(synth.target.NotReservedItemInfoMap[2][2]==3)
synth:produce(2,"Stone")
checkOffers()
mod:beforeWorldChange()
assert(idleSynth:offer()==1)
for _,s in ipairs(sites) do
    assert(s:offer()==s.tray.qty,s.kind.." did not restore native supply")
end
local full=table.concat(logs,"\n")
assert(not full:find("WARN",1,true),full)
assert(full:find("scoped CannotTransport",1,true) and full:find("unreserved ",1,true))

-- A single native write failure must not strand all temporary slot flags.
mod:tick()
local m=sites[1].module
local attr,fail=2,true
m.SlotAttributeIndexes[1]=setmetatable({},{
    __index=function(_,key) if key=="Attribute" then return attr end end,
    __newindex=function(_,key,v)
        assert(key=="Attribute")
        if fail and v==2 then error("slot is temporarily read-only") end
        attr=v
    end
})
pre(m)
assert(attr==4 and m.AllSlotAttribute[2]==4)
post(m)
assert(m.AllSlotAttribute[2]==2,"one failed edit prevented unrelated restoration")
fail=false
mod:tick()
assert(attr==2 and not next(mod.gate.frames),"lost a pending slot restoration")

-- Disabling must retry a failed native refresh without reactivating hooks.
local refresh=dir.OnUpdateMapObjectContainer
function dir:OnUpdateMapObjectContainer(module)
    if module==m then error("native refresh is temporarily unavailable") end
    refresh(self,module)
end
cfg.TransportEnabled=false
mod:onConfigChanged()
assert(not mod.active and sites[1]:offer()==0)
dir.OnUpdateMapObjectContainer=refresh
mod:tick()
assert(sites[1]:offer()==sites[1].tray.qty and not next(mod.sites),"disabled site did not reopen")
cfg.TransportEnabled=true
mod:onConfigChanged()

-- If the old world is already gone, drop unfinished callbacks untouched.
pre(m)
local touched=false
function m:IsValid() touched=true return false end
world=nil
mod:onWorldChanged()
assert(not touched and not next(mod.gate.frames),"accessed a disposed module during world reset")
mod:stop()
assert(not next(callbacks))
