-- 0.0.2: filter a producer when the transport director updates its supply.
-- No inventory writes. The two director hooks bracket one synchronous call.
-- Do not retain UE struct views, array elements or TMap callback params.
local Gate={}
Gate.__index=Gate
local PATH="/Script/Pal.PalBaseCampModuleTransportItemDirector"
local SLOT="/Script/Pal.EPalMapObjectItemContainerSlotAttribute"
local PUBLIC, BLOCKED=2,4
local function valid(o) return o and o:IsValid() end
local function same(a,b) return valid(a) and valid(b) and a:GetAddress()==b:GetAddress() end

local function enumOK()
    local e=StaticFindObject(SLOT)
    if not valid(e) then return false end
    local function name(i)
        local s=e:GetNameByValue(i)
        return type(s)=="string" and s or s:ToString()
    end
    return name(PUBLIC):match("PublicOutput$") and name(BLOCKED):match("CannotTransport$")~=nil
end

function Gate.new(owner, guid)
    return setmetatable({owner=owner,guid=guid,byModule={},camps={},frames={},scanning={}},Gate)
end
function Gate:warn(key,msg)
    self.owner:warn("supply-"..key,msg)
end
function Gate:debug(site,msg)
    if self.owner.ctx.get().Debug then
        self.owner.ctx.log("DEBUG", ("Supply %s %s %s"):format(site.kind,site.id,msg))
    end
end
function Gate:worldOK()
    local w=self.owner.ctx.world()
    return self.owner.active and self.owner.ctx.isHost() and valid(w) and self.owner.worldId==w:GetAddress()
end
function Gate:remember(site,director)
    if valid(director) and self.guid(director.OwnerBaseCampId)==site.camp then
        self.camps[site.camp]=director
        return true
    end
end

function Gate:unbind(site)
    if site.moduleId and self.byModule[site.moduleId]==site then self.byModule[site.moduleId]=nil end
    site.moduleId=nil
end

-- Called only for recognized sources with one active output. Keep the binding even
-- while the director has no TakeOut work (e.g. between production cycles).
function Gate:bind(site)
    local model=site.model
    local module=model:GetItemContainerModule()
    if not valid(module) then return self:unbind(site) end
    local address=module:GetAddress()
    if site.moduleId~=address or self.byModule[address]~=site then
        self:unbind(site)
        site.moduleId=address
        self.byModule[address]=site
    end
    if valid(self.camps[site.camp]) or self.owner.clock < (site.probeAt or 0) then return end
    site.probeAt=self.owner.clock+10
    local base=model:GetBaseCampModelBelongTo()
    if not valid(base) then return end
    local array=base.ModuleArray
    for i=1,#array do
        local d=array[i]
        if valid(d) and d:IsA(PATH) and self:remember(site,d) then return end
    end
end
function Gate:track(site)
    -- Recheck the current module once per tick, not once per production event.
    if site.moduleTick==self.owner.clock and site.moduleId and self.byModule[site.moduleId]==site
        and valid(self.camps[site.camp]) then return end
    site.moduleTick=self.owner.clock
    local ok,err=pcall(self.bind,self,site)
    if not ok then self:warn("bind",err) end
end
function Gate:live(site)
    return site and self.owner.sites[site.id]==site and valid(site.model)
        and not site.model.bDisposed and self.guid(site.model:GetInstanceId())==site.id
        and self.guid(site.model:GetBaseCampIdBelongTo())==site.camp
end
function Gate:module(site)
    if not self:live(site) then return end
    local m=site.model:GetItemContainerModule()
    if valid(m) and m:GetAddress()==site.moduleId then return m end
end

-- Restrict only an existing public-output declaration. No array size changes,
-- no changes to private, input or already disabled slots. UE4SS uses index 1.
local function slotRead(array,i,nested)
    if nested then return array[i].Attribute end
    return array[i]
end
local function slotWrite(array,i,nested,value)
    if nested then array[i].Attribute=value else array[i]=value end
end
local function mask(frame,module,field,nested)
    local array=module[field]
    if not array then return end
    local n=#array
    if n>256 then return end
    for i=1,n do
        if slotRead(array,i,nested)==PUBLIC then
            frame.edits[#frame.edits+1]={key=field,n=n,i=i,nested=nested}
            slotWrite(array,i,nested,BLOCKED)
            if slotRead(array,i,nested)~=BLOCKED then error("slot edit did not stick") end
        end
    end
end
local function undoSlot(module,edit)
    local array=module[edit.key]
    if array and #array==edit.n and slotRead(array,edit.i,edit.nested)==BLOCKED then
        slotWrite(array,edit.i,edit.nested,PUBLIC)
        if slotRead(array,edit.i,edit.nested)==BLOCKED then error("slot restoration did not stick") end
    end
end
local function undo(frame)
    if not valid(frame.module) then return end
    local failure
    for i=#frame.edits,1,-1 do
        -- Finish independent edits even if one slot is temporarily unwritable.
        local ok,err=pcall(undoSlot,frame.module,frame.edits[i])
        if ok then table.remove(frame.edits,i) else failure=err end
    end
    if failure then error(failure) end
end
function Gate:undo(frame)
    local ok,err=pcall(undo,frame)
    if not ok then self:warn("restore",err) end
    return ok
end
function Gate:recover()
    -- Retry incomplete post callbacks and outstanding edits in this world.
    for address,stack in pairs(self.frames) do
        for i=#stack,1,-1 do
            if self:undo(stack[i]) then table.remove(stack,i) end
        end
        if #stack==0 then self.frames[address]=nil end
    end
end

function Gate:before(director,module)
    if not valid(module) then return end
    local address=module:GetAddress()
    local site=self.byModule[address]
    if not site and not self.frames[address] then return end
    local stack=self.frames[address] or {}
    self.frames[address]=stack
    local frame={module=module,edits={}}
    stack[#stack+1]=frame
    if #stack>1 or not self:worldOK() or not self:live(site)
        or not self:remember(site,director) or not same(self:module(site),module) then return end
    frame.site=site
    self.owner:update(site) -- sample actual output, including this production event
    if not site.hold or site.refreshing or not self:live(site) then return end
    if self.slotsOK==nil then
        local ok,recognized=pcall(enumOK)
        self.slotsOK=ok and recognized==true
        if not self.slotsOK then self:warn("enum","Unknown slot enum, using unreserved supply only") end
    end
    if not self.slotsOK then return end
    local ok,err=pcall(function()
        mask(frame,module,"AllSlotAttribute",false)
        mask(frame,module,"SlotAttributeIndexes",true)
    end)
    if not ok then
        self:undo(frame)
        self:warn("slots",err)
    elseif #frame.edits>0 then
        site.filtered=true
        site.slotHits=(site.slotHits or 0)+1
        if site.slotHits==1 then self:debug(site,"scoped CannotTransport slots="..#frame.edits) end
    end
end

-- A producer may have been advertised before the first script tick. Only
-- clamp that product's *unreserved* offer. Never change actual stacks or
-- ReservedInfoMap. Every release asks Palworld to recompute the offer.
function Gate:scan(director,only)
    if not valid(director) then return end
    local camp=self.guid(director.OwnerBaseCampId)
    if not camp or self.scanning[camp] or (only and only.camp~=camp) then return end
    local sites,byWork={},{}
    local function add(site)
        if site.camp~=camp or not site.hold or site.refreshing or not self:live(site) then return end
        sites[site.id]=site
        for id,job in pairs(site.jobs) do
            if valid(job.work) and self.guid(job.work:GetWorkId())==id then byWork[id]=site end
        end
    end
    if only then add(only) else for _,site in pairs(self.owner.sites) do add(site) end end
    if not next(sites) then return end
    self.scanning[camp]=true
    local ok,err=pcall(function()
        director.TransportTargetMap:ForEach(function(key,value)
            local target=value:get()
            if not target or target.bTargetRemoved then return end
            local work=self.guid(target.WorkId)
            local keyed=sites[self.guid(key:get())]
            local site=byWork[work] or keyed
            if not site or (keyed and keyed~=site) then return end
            if not self:module(site) then return end
            site.targetSeen=true
            target.NotReservedItemInfoMap:ForEach(function(k,v)
                if k:get():ToString():lower()~=site.product:lower() then return end
                local n=v:get()
                if type(n)~="number" or n<=0 then return end
                -- The reference is only valid inside this iteration.
                site.filtered=true
                v:set(0)
                if v:get()~=0 then error("unreserved amount did not change") end
                site.offerHits=(site.offerHits or 0)+1
                if site.offerHits==1 then self:debug(site,"unreserved "..n.." -> 0") end
            end)
        end)
    end)
    self.scanning[camp]=nil
    if not ok then self:warn("map",err) end
end

function Gate:after(director,module)
    if not valid(module) then return end
    local address=module:GetAddress()
    local stack=self.frames[address]
    if not stack or #stack==0 then return end
    local frame=stack[#stack]
    if not self:undo(frame) then return end
    stack[#stack]=nil
    if #stack>0 then return end
    self.frames[address]=nil
    local site=frame.site
    if not site or not self:worldOK() or not self:live(site) or site.refreshing then return end
    if not site.hold then
        -- The just completed native update already saw the original slots.
        site.filtered=nil
        return
    end
    self:scan(director,site)
end

function Gate:refresh(site)
    if not site.filtered or site.hold or site.refreshing then return end
    local d=self.camps[site.camp]
    if not valid(d) or self.guid(d.OwnerBaseCampId)~=site.camp then return end
    local module=self:module(site)
    if not module or self.frames[site.moduleId] then return end
    site.refreshing=true
    local ok,err=pcall(function() d:OnUpdateMapObjectContainer(module) end)
    site.refreshing=false
    if ok then
        site.filtered=nil
        self:debug(site,"refreshed by game")
    else self:warn("refresh",err) end
end

function Gate:flush(closing)
    self:recover()
    local done=not next(self.frames)
    for _,site in pairs(self.owner.sites) do
        if not site.hold and site.filtered then
            local ok,err=pcall(self.refresh,self,site)
            if not ok then self:warn("refresh",err) end
            if site.filtered then done=false end
        end
    end
    if closing then return done end
    for _,d in pairs(self.camps) do
        local ok,err=pcall(self.scan,self,d)
        if not ok then self:warn("scan",err) end
    end
end
function Gate:reset()
    -- A live world was already flushed before travel. Never dereference
    -- wrappers here, since the old world may already have been destroyed.
    self.frames,self.camps,self.byModule,self.scanning={},{},{},{}
end
function Gate:install()
    local mod=self.owner
    mod:hook(PATH..":OnUpdateMapObjectContainer",
        function(_,ctx,arg) self:before(ctx:get(),arg:get()) end,
        function(_,ctx,arg) self:after(ctx:get(),arg:get()) end)
    mod:hook(PATH..":OnUnassignWorkTransportItemTarget",function() end,
        function(_,ctx,arg)
            if not self:worldOK() then return end
            local w=arg:get()
            if not valid(w) then return end
            local site=mod.sites[self.guid(w.OwnerMapObjectConcreteModelId)]
            if site and self:live(site) then
                mod:update(site)
                if site.hold then self:scan(ctx:get(),site) end
            end
        end)
end
return Gate
