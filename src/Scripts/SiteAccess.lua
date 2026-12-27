-- Query the local player's actual building unlocks on the game thread.
-- Only strings and booleans are retained, never a data-table row or player wrapper.
local Access={}
Access.__index=Access

local function valid(o) return o and o:IsValid() end
local function lookup(id)
    local n
    if EFindName and EFindName.FNAME_Find then n=FName(id,EFindName.FNAME_Find)
    else n=FName(id) end
    if n and n:ToString()~="None" then return n end
end

local function unlocked(tech,site)
    local id=lookup(site.id)
    if id then
        local ok,built=pcall(function() return tech:IsUnlockBuildObject(id) end)
        if ok and type(built)=="boolean" then return built end
    end
    -- Not all builds expose the building query. Use the separate technology ID.
    local recipe=lookup(site.tech)
    if recipe then return tech:IsUnlockRecipeTechnology(recipe) end
end

function Access.new(ctx)
    local self=setmetatable({ctx=ctx,sites=ctx.load("Config").sites},Access)
    self:onWorldChanged()
    return self
end

function Access:onWorldChanged()
    self.allowed,self.aliases,self.initialized={},{},false
    self.wait,self.owner,self.status=0,nil,nil
end

function Access:visible()
    if self.ctx.get().UnlockedOnly then return self.allowed end
    -- nil means use every catalog entry, including a guildmate's buildings.
end

-- Build IDs usually match map IDs. Resolve non-identical map IDs from the
-- live game's build table once. Never match an unrelated producer by output.
local function aliases(sites,world)
    local util=StaticFindObject("/Script/Pal.Default__PalUtility")
    if not valid(util) then return end
    local master=util:GetMasterDataTables(world)
    if not valid(master) then return end
    local dt=master.BuildObjectDataTable
    if not valid(dt) then return end
    local result={}
    for _,site in ipairs(sites) do
        local row=dt:FindRow(site.id)
        if row and row.MapObjectId then
            local key=row.MapObjectId:ToString():lower()
            if key~="none" and key~=site.id:lower() then
                if result[key]==nil then result[key]=site else result[key]=false end
            end
        end
    end
    return result
end

local function refresh(self)
    local ctx=self.ctx
    local world,pc=ctx.world(),ctx.controller()
    if not valid(world) or not valid(pc) or not pc:IsLocalPlayerController()
        or not valid(pc:GetDefaultPlayerCharacter()) then return end
    if not self.initialized then
        local ok,found=pcall(aliases,self.sites,world)
        -- A player can spawn before the building data table is available.
        if ok and found then self.aliases,self.initialized=found,true end
    end
    if not ctx.get().UnlockedOnly then return end
    local ps=pc:GetPalPlayerState()
    if not valid(ps) then return end
    local address=ps:GetAddress()
    if self.owner~=address then self.owner,self.allowed,self.status=address,{},nil end
    local ok,tech=pcall(function() return ps:GetTechnologyData() end)
    if not ok or not valid(tech) then
        local util=StaticFindObject("/Script/Pal.Default__PalUtility")
        if valid(util) then tech=util:GetLocalTechnologyData(world) else tech=nil end
    end
    local zh=ctx.get().Language=="zh"
    if not valid(tech) then
        return zh and "暂时无法读取科技数据。" or "Technology data is currently unavailable."
    end

    local visible,unknown,n={},0,0
    for _,site in ipairs(self.sites) do
        local success,value=pcall(unlocked,tech,site)
        if not success or type(value)~="boolean" then
            unknown=unknown+1
            value=self.allowed[site.setting]
        end
        if value then visible[site.setting]=true n=n+1 end
    end
    self.allowed=visible
    if unknown>0 then
        return (zh and "无法确认 %d 种设施的解锁状态，已保留上次的结果。"
            or "Could not verify unlocks for %d site types. Previous results were kept."):format(unknown)
    end
    local status=("unlocked %d/%d"):format(n,#self.sites)
    if self.status~=status then
        self.status=status
        if ctx.get().Debug then ctx.log("DEBUG","SiteAccess: "..status) end
    end
end

function Access:tick()
    if self.wait>0 then self.wait=self.wait-1 return end
    self.wait=1
    local ok,issue=pcall(refresh,self)
    if not ok or issue then
        local status=tostring(issue)
        if self.status~=status then
            self.status=status
            local advice=self.ctx.get().Language=="zh"
                and "如需管理所有设施，请关闭“仅管理已解锁设施”。"
                or " To manage all sites, turn off “Unlocked sites only”."
            self.ctx.log("WARN","SiteAccess: "..status..advice)
        end
    end
end

function Access:onConfigChanged(previous)
    if previous.UnlockedOnly~=self.ctx.get().UnlockedOnly then self.wait=0 self:tick() end
end

return Access
