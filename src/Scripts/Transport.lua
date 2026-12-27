-- MoreCleverPals: gate new TakeOut assignments at the source. Inventory and existing
-- assignments are owned by Palworld. No chest, world drop or worker is edited.
local Transport = {}
Transport.__index = Transport

local PRODUCERS={"PalMapObjectProductItemModel","PalMapObjectMultiProductModel"}

-- Values from EPalWorkTransportItemType and EPalWorkAssignableFixedType.
local TAKE_OUT, BOTH, FREE_ONLY, CANNOT = 0, 0, 1, 3
local WORK = "/Script/Pal.PalWorkTransportItemInBaseCamp"
local DISCOVERY_PERIOD = 30 -- ticks, normally one tick/second

-- The amount present when a batch starts is its budget. Newly produced items
-- don't extend that budget forever. An empty tray always closes the batch.
local function shouldHold(site, stock, minimum)
    if minimum <= 1 or stock == 0 or site.minimum ~= minimum then
        site.remaining = 0
    elseif site.remaining > 0 then
        site.remaining = math.max(0, site.remaining - math.max(0, site.last - stock))
    end
    site.minimum, site.last = minimum, stock
    if minimum <= 1 then return false end
    if site.remaining == 0 and stock >= minimum then site.remaining = stock end
    return site.remaining == 0
end

local function valid(object)
    return object ~= nil and object:IsValid()
end

-- Never retain a UE struct/parameter view between callbacks.
local function guid(g)
    if g == nil then return nil end
    local a, b, c, d = g.A, g.B, g.C, g.D
    if not (a and b and c and d) or (a == 0 and b == 0 and c == 0 and d == 0) then
        return nil
    end
    return table.concat({a, b, c, d}, ":")
end

local function jobKey(work)
    if valid(work) and work.TransportType == TAKE_OUT then
        return guid(work:GetWorkId())
    end
end

local function currentTray(model)
    return model:GetItemContainer(), model:GetProductItemId()
end

-- The synthesizer's mode names are recipes, not item IDs. Only hold a tray
-- containing a single identifiable output. Mixed leftovers must be free to leave.
local function multiStock(site)
    local tray=site.model:GetItemContainer()
    if not valid(tray) then return end
    local size=tray:Num()
    if size<1 or size>256 then return end
    local item,total="",0
    for i=0,size-1 do
        local slot=tray:Get(i)
        if not valid(slot) then return end
        if not slot:IsEmpty() then
            local id=slot:GetItemId().StaticId:ToString()
            local count=slot:GetStackCount()
            if id=="None" or id=="" or count<=0 then return end
            if item~="" and item~=id then return nil,"mixed" end
            item,total=id,total+count
        end
    end
    if site.product~=item then
        site.product,site.minimum,site.remaining=item,nil,0
    end
    return total
end

local function readStock(site)
    if site.multi then return multiStock(site) end
    local model = site.model
    local ok, container, product = pcall(currentTray, model)
    if not ok or not valid(container) then
        -- The generic concrete model interface also provides item containers.
        local module = model:GetItemContainerModule()
        if not valid(module) then return nil end
        container = module:GetContainer()
        if not valid(container) then return nil end
    end
    if not product or product:ToString() == "None" then product = FName(site.product) end
    if product:ToString():lower() ~= site.product:lower() then return nil end
    local n = container:GetItemStackCount(product)
    if type(n) == "number" and n >= 0 and n % 1 == 0 then return n end
end

-- Only touch an idle/free assignment policy. Do not create, move, cancel or
-- steal work. If another system changes the policy, relinquish the job.
local function setHold(job, hold)
    local work = job.work
    if job.contested or jobKey(work) ~= job.id then return end
    local current = work.AssignableFixedType
    if job.saved ~= nil then
        if current ~= CANNOT then
            job.saved, job.contested = nil, true
        elseif not hold then
            work.AssignableFixedType = job.saved
            if work.AssignableFixedType ~= job.saved then error("cannot restore work policy") end
            job.saved = nil
        end
    elseif hold and (current == BOTH or current == FREE_ONLY) then
        job.saved = current
        work.AssignableFixedType = CANNOT
        if work.AssignableFixedType ~= CANNOT then error("assignment gate unavailable") end
    end
end

function Transport.new(ctx)
    local self=setmetatable({
        ctx = ctx, hooks = {}, sites = {}, warnings = {}, active = false,
        clock = 0, nextScan = 0, worldId = nil, everMatched = false, facilities = {},
    }, Transport)
    for _,spec in ipairs(ctx.load("Config").sites) do
        self.facilities[spec.id:lower()]=spec
    end
    self.gate=ctx.load("HaulGate").new(self,guid)
    return self
end

function Transport:warn(key, detail)
    if (self.warnings[key] or -1) > self.clock then return end
    self.warnings[key] = self.clock + 60
    self.ctx.log("WARN", "Transport/" .. key .. ": " .. tostring(detail))
end

function Transport:release(site)
    site.hold=false
    local done=true
    for _, job in pairs(site.jobs) do
        if job.saved ~= nil then
            local ok, err = pcall(setHold, job, false)
            if not ok then done=false self:warn("restore", err) end
        end
    end
    return done
end

function Transport:sync(site)
    local model = site.model
    if not valid(model) or model.bDisposed or guid(model:GetInstanceId()) ~= site.id
        or guid(model:GetBaseCampIdBelongTo()) ~= site.camp then
        self:release(site)
        self.gate:unbind(site)
        self.sites[site.id] = nil
        return
    end
    local cfg = self.ctx.get()
    local minimum = cfg[site.setting]
    local visible=self.ctx.access and self.ctx.access:visible()
    if not cfg.Enabled or not cfg.TransportEnabled or not minimum or minimum <= 1
        or (cfg.UnlockedOnly and not visible) or (visible and not visible[site.setting]) then
        self:release(site)
        site.minimum = nil
        return
    end
    local stock,reason = readStock(site)
    if not stock then
        self:release(site)
        site.minimum = nil
        if reason~="mixed" then
            self:warn("stock-"..site.kind, "Missing output container or item, using native behavior")
        end
        return
    end
    local hold = shouldHold(site, stock, minimum)
    self.gate:track(site)
    for id, job in pairs(site.jobs) do
        if jobKey(job.work) ~= id then
            site.jobs[id] = nil
        else
            setHold(job, hold)
        end
    end
    if cfg.Debug and site.hold ~= hold then
        self.ctx.log("DEBUG", ("Transport %s %s stock=%d min=%d %s"):format(
            site.kind, site.id, stock, minimum, hold and "HOLD" or "RELEASE"))
    end
    site.hold = hold
end

function Transport:update(site)
    if site.busy then return end
    site.busy = true
    local ok, err = pcall(self.sync, self, site)
    if not ok then
        self:release(site)
        site.minimum=nil
        self:warn("sync", err)
    end
    site.busy = false
end

-- The public header uses a direct UObject*. Some bridges return a wrapper
-- instead. Don't retain the wrapper or trust a stale/wrong cached owner.
local function cachedModel(work, owner)
    local model = work.CachedOwnerMapObjectConcreteModel
    if not model then return nil end
    local ok, direct = pcall(valid, model)
    if ok and not direct then return nil end
    if not ok then
        local unwrapped, value = pcall(function() return model:get() end)
        if not unwrapped then value = model:Get() end
        model = value
    end
    if valid(model) and not model.bDisposed and guid(model:GetInstanceId()) == owner then
        return model
    end
end

-- Bind sources independently of work. An empty tray can have no TakeOut yet.
function Transport:source(model,owner,camp)
    if not valid(model) or model.bDisposed then return end
    local kind=model:TryGetMapObjectId():ToString()
    local spec=self.facilities[kind:lower()]
    local access=self.ctx.access
    if not spec and access and access.aliases then spec=access.aliases[kind:lower()] end
    if not spec then return end
    local ident,base=guid(model:GetInstanceId()),guid(model:GetBaseCampIdBelongTo())
    if not ident or not base or (owner and owner~=ident) or (camp and camp~=base) then return end
    local site=self.sites[ident]
    if site and valid(site.model) and site.model:GetAddress()==model:GetAddress() and site.camp==base then
        return site
    end
    if site then
        self:release(site)
        self.gate:unbind(site)
    end
    site={model=model,id=ident,camp=base,kind=kind,setting=spec.setting,product=spec.product,multi=spec.multi,
          jobs={},remaining=0}
    self.sites[ident]=site
    self:update(site)
    return site
end

function Transport:consider(work)
    local id = jobKey(work)
    if not id then return end
    local owner = guid(work.OwnerMapObjectConcreteModelId)
    local camp = guid(work.BaseCampIdBelongTo)
    if not owner or not camp then return end
    local site = self.sites[owner]
    if not site or not valid(site.model) then
        local ok, model = pcall(cachedModel, work, owner)
        if not ok then model = nil end
        if not model and valid(self.map) then
            model = self.map:FindConcreteModel(work.OwnerMapObjectConcreteModelId)
        end
        site=self:source(model,owner,camp)
        if not site then return end
    end
    if site.camp ~= camp then return end
    local job = site.jobs[id]
    if job and valid(job.work) and job.work:GetAddress() == work:GetAddress() then return end
    if job then setHold(job, false) end
    site.jobs[id] = { work = work, id = id }
    if not self.everMatched then
        self.everMatched = true
        self.ctx.log("INFO", "Transport: matched a " .. site.kind .. " TakeOut task")
    end
    self:update(site)
end

local function managers(world)
    local lib = StaticFindObject("/Script/Pal.Default__PalUtility")
    if valid(lib) then
        return lib:GetMapObjectManager(world), lib:GetWorkProgressManager(world)
    end
end

-- Prefer the host's work index. The slower fallback is only for builds in
-- which the work index is unavailable. Neither path runs every frame.
function Transport:discover(world)
    local ok, map, manager = pcall(managers, world)
    if ok then self.map = map end
    -- Use the indexed class search instead of walking every object in the
    -- world. Confirm membership against this world's map manager.
    if valid(self.map) then
        for _,class in ipairs(PRODUCERS) do
            local found,models=pcall(FindAllOf,class)
            for _,model in ipairs(found and models or {}) do
                local good,err=pcall(function()
                    if not valid(model) or model.bDisposed then return end
                    local resolved=self.map:FindConcreteModel(model:GetInstanceId())
                    if valid(resolved) and resolved:GetAddress()==model:GetAddress() then
                        self:source(model)
                    end
                end)
                if not good then self:warn("producer",err) end
            end
        end
    end
    local function visit(work)
        local good, err = pcall(self.consider, self, work)
        if not good then self:warn("discover", err) end
    end
    local indexed = ok and valid(manager) and pcall(function()
        manager.WorkMap_InServer:ForEach(function(_, value)
            local work = value:get()
            if valid(work) and work:IsA(WORK) then visit(work) end
        end)
    end)
    -- Some builds expose the server map but leave it empty. Probe by class
    -- until we have confirmed a supported facility in this world.
    if not indexed or (not self.everMatched and not next(self.sites)) then
        local found, list = pcall(FindAllOf, "PalWorkTransportItemInBaseCamp")
        if found then
            for _, work in ipairs(list or {}) do visit(work) end
        else
            self:warn("scan", list)
        end
    end
    if self.ctx.get().Debug then
        local sources, held, matched, linked, masks, offers = 0, 0, 0, 0, 0, 0
        for _, site in pairs(self.sites) do
            sources = sources + 1
            if site.moduleId and valid(self.gate.camps[site.camp]) then linked=linked+1 end
            masks=masks+(site.slotHits or 0)
            offers=offers+(site.offerHits or 0)
            for _, job in pairs(site.jobs) do
                matched = matched + 1
                if job.saved ~= nil then held = held + 1 end
            end
        end
        self.ctx.log("DEBUG", ("Transport: sources=%d jobs=%d held=%d index=%s linked=%d slots=%d offers=%d"):format(
            sources, matched, held, indexed and "work" or "scan",linked,masks,offers))
    end
end

local function currentWorld(ctx)
    local world = ctx.world()
    if valid(world) and ctx.isHost() then return world:GetAddress(), world end
end

function Transport:hook(path, callback, after)
    local hook = { path = path }
    local function wrap(fn)
        return function(...)
            if not self.active then return end
            local success, err = pcall(fn, self, ...)
            if not success then self:warn(path, err) end
        end
    end
    local ok,pre,post
    if after then ok,pre,post=pcall(RegisterHook,path,wrap(callback),wrap(after))
    else ok,pre,post=pcall(RegisterHook,path,wrap(callback)) end
    if ok and type(pre) == "number" then
        hook.pre, hook.post = pre, post
        table.insert(self.hooks, hook)
    else
        self:warn("hook", path .. " unavailable, using periodic scan: " .. tostring(pre))
    end
end

function Transport:start()
    if self.started then return end
    self.started = true
    self.gate:install()
    self:hook("/Script/Pal.PalBaseCampModuleTransportItemDirector:OnAvailableMapObjectConcreteModel",
        function(mod,context,argument)
            if mod.worldId~=currentWorld(mod.ctx) then return end
            local director=context:get()
            if not valid(director) then return end
            local camp=guid(director.OwnerBaseCampId)
            if not camp then return end
            local model=argument:get()
            if not valid(model) or not (model:IsA("/Script/Pal.PalMapObjectProductItemModel")
                or model:IsA("/Script/Pal.PalMapObjectMultiProductModel")) then return end
            local site=mod:source(model,nil,camp)
            if site then mod.gate:remember(site,director) end
        end)
    self:hook("/Script/Pal.PalBaseCampManager:OnRegisteredNewWork_ServerInternal",
        function(mod, _, argument)
            local work = argument:get()
            if valid(work) and work:IsA(WORK) and mod.worldId == currentWorld(mod.ctx) then
                mod:consider(work)
            end
        end)
    local function containerChanged(mod, context)
        local model = context:get()
        if not valid(model) then return end
        local site = mod.sites[guid(model:GetInstanceId())]
        if site and mod.worldId == currentWorld(mod.ctx) then mod:update(site) end
    end
    for _,class in ipairs(PRODUCERS) do
        self:hook("/Script/Pal."..class..":OnUpdateContainerContent",containerChanged)
    end
    -- This is a void notification, not an opportunity to cancel a delivery.
    -- Report builds on which the native scheduler ignores the assignment flag.
    self:hook("/Script/Pal.PalBaseCampModuleTransportItemDirector:OnAssignWorkTransportItemTarget",
        function(mod, context, argument)
            local work = argument:get()
            local id = jobKey(work)
            if not id then return end
            local site = mod.sites[guid(work.OwnerMapObjectConcreteModelId)]
            local job = site and site.jobs[id]
            if job and site.hold and not site.refreshing then
                if context then mod.gate:remember(site,context:get()) end
                mod:update(site)
                if site.hold then
                    mod:warn("dispatch-"..site.kind, ("Assignment while held: %s %d/%d slots=%d offers=%d target=%s"):format(
                        site.kind, site.last, site.minimum, site.slotHits or 0,site.offerHits or 0,tostring(site.targetSeen==true)))
                end
            end
        end)
end

function Transport:onWorldChanged()
    -- Objects from a world that has already torn down must not be accessed.
    self.active, self.everMatched, self.nextScan = false, false, 0
    self.gate:reset()
    self.sites, self.map, self.worldId, self.releaseUntil = {}, nil, nil, nil
end

function Transport:tick()
    self.clock = self.clock + 1
    local cfg = self.ctx.get()
    local id, world = currentWorld(self.ctx)
    if self.worldId ~= id then self:onWorldChanged() end
    if not id then return end
    if not cfg.Enabled or not cfg.TransportEnabled then
        if self.worldId then
            -- Stop new work immediately, but keep a short window to finish
            -- restoring failed native writes in the same live world.
            self.active, self.nextScan = false, 0
            self.releaseUntil = self.releaseUntil or self.clock + 5
            local done=true
            for _, site in pairs(self.sites) do
                site.minimum=nil
                if not self:release(site) then done=false end
            end
            if not self.gate:flush(true) or not done then
                if self.clock < self.releaseUntil then return end
                self:warn("cleanup",cfg.Language=="zh"
                    and "运输限制已停用，但部分搬运设置未能恢复。请重新载入世界。"
                    or "Transport limits are off, but some settings could not be restored. Please reload the world.")
            end
            self:onWorldChanged()
        end
        return
    end
    self.worldId, self.active, self.releaseUntil = id, true, nil
    if self.clock >= self.nextScan then
        self.nextScan = self.clock + DISCOVERY_PERIOD
        self:discover(world)
    end
    for _, site in pairs(self.sites) do self:update(site) end
    self.gate:flush(false)
end

function Transport:onConfigChanged()
    self:tick()
end

function Transport:beforeWorldChange()
    self.active = false
    if self.worldId and self.worldId == currentWorld(self.ctx) then
        for _, site in pairs(self.sites) do self:release(site) end
        self.gate:flush(true)
    end
    self:onWorldChanged()
end

function Transport:stop()
    self:beforeWorldChange()
    for _, hook in ipairs(self.hooks) do pcall(UnregisterHook, hook.path, hook.pre, hook.post) end
    self.hooks, self.started = {}, false
end

return Transport
