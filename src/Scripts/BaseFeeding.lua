-- MoreCleverPals. Limit edits to the two feeding settings and to a Hungry action's
-- native recovery target. The game still chooses, uses and charges for each meal.
local Base = {}
Base.__index = Base
local START = "FullStomachPalStartEatFood"
local FINISH = "BaseCampWorkerFinishEatingFullStomach"
local EAT = "/Game/Pal/Blueprint/Controller/AIAction/BaseCamp/RecoverHungry/" ..
            "BP_AIAction_BaseCampRecoverHungry.BP_AIAction_BaseCampRecoverHungry_C:ChangeActionEat"

local function object(obj)
    if not obj then return false end
    local ok,valid=pcall(function() return obj:IsValid() end)
    return ok and valid
end
local function field(o,name)
    local ok,v=pcall(function() return o[name] end)
    if ok and type(v)=="number" and v==v then return v end
end
local function settings(world)
    if not object(world) then return end
    local util = StaticFindObject("/Script/Pal.Default__PalUtility")
    if object(util) then
        local ok, game = pcall(function() return util:GetGameSetting(world) end)
        if ok and object(game) and field(game,START) then return game end
    end
    for _, id in ipairs({"/Game/Pal/Blueprint/Global/BP_PalGameSetting.BP_PalGameSetting_C",
                            "/Script/Pal.PalGameSetting"}) do
        local cls=StaticFindObject(id)
        if object(cls) then
            local ok,cdo=pcall(function() return cls:GetCDO() end)
            if ok and object(cdo) and field(cdo,START) then return cdo end
        end
    end
end

function Base.new(ctx)
    return setmetatable({ctx=ctx,seconds=0, retryAt=0, warned={}, prior={}},Base)
end
function Base:warnOnce(key,why)
    if not self.warned[key] then self.ctx.log("WARN",tostring(why)) self.warned[key]=true end
end
function Base:allowed()
    local cfg=self.ctx.get()
    return cfg.Enabled and cfg.BaseFeedEnabled and not self.blocked and self.ctx.isHost()
end
function Base:restore(final)
    self.applied=false
    if not self.owner then return end
    -- Retry only within this world. Retain numbers, never a UE object.
    local ok,current=pcall(function()
        local target=settings(self.ctx.world())
        if object(target) and target:GetAddress()==self.owner then return target end
    end)
    if ok and current then
        for k,v in pairs(self.prior) do
            local observed=field(current,k)
            if observed==v.set then
                local restored=pcall(function() current[k]=v.old end)
                if restored and field(current,k)==v.old then self.prior[k]=nil end
            elseif observed~=nil then
                -- Another mod has changed the value. Its setting takes priority.
                self.prior[k]=nil
            end
        end
    end
    if next(self.prior) then
        self:warnOnce("restore",self.ctx.get().Language=="zh"
            and "暂时无法确认据点进食设置是否已恢复。"
            or "Could not confirm that the original base feeding settings were restored.")
    end
    if final or not next(self.prior) then self.owner,self.prior=nil,{} end
end

function Base:configure()
    local target=settings(self.ctx.world())
    if not object(target) then
        self:warnOnce("settings","No PalGameSetting available. Waiting for a playable world.")
        return
    end
    local start,finish=field(target,START),field(target,FINISH)
    if not (start and start>=0 and start<=100 and finish and finish>=0 and finish<=100) then
        self:warnOnce("units","Unexpected feeding fields. Leaving base meals under game control.")
        return
    end
    local addr=target:GetAddress()
    if self.owner and self.owner~=addr then self:restore(true) end
    self.owner=addr
    local cfg=self.ctx.get()
    local function assign(key,previous,value)
        local snapshot=self.prior[key]
        if snapshot and snapshot.set~=previous then
            self.blocked=true
            error("Another mod changed "..key..". Base meal overrides paused.")
        end
        local written,err=pcall(function() target[key]=value end)
        local actual=field(target,key)
        local confirmed=actual and math.abs(actual-value)<=.0001
        -- Preserve the earlier snapshot on rejected edits. A missing readback
        -- after a completed write still needs a conditional rollback.
        if confirmed or (written and not actual) then
            self.prior[key]={old=snapshot and snapshot.old or previous,set=actual or value}
        end
        if not written then error(err) end
        if not confirmed then error("Write not confirmed for "..key) end
    end
    local ok,msg=pcall(function()
        assign(START,start,cfg.BaseStart)
        -- Support a fractional finish setting as well as a percentage.
        local original = self.prior[FINISH] and self.prior[FINISH].old or finish
        assign(FINISH,finish,original>0 and original<=1 and cfg.BaseStop/100 or cfg.BaseStop)
    end)
    if not ok then
        self:restore()
        self:warnOnce("apply",msg)
        return
    end
    self.applied=true
    self.ctx.log("INFO", ("Base meals: %d%% -> %d%%"):format(cfg.BaseStart,cfg.BaseStop))
end

function Base:meal(action)
    if not self.applied or not self:allowed() or not object(action) then return end
    local actor=action:GetCharacter()
    if not object(actor) or not actor:HasAuthority() then return end
    local meter=actor:GetCharacterParameterComponent()
    if not object(meter) then return end
    local capacity=meter:GetMaxFullStomach()
    if not (type(capacity)=="number" and capacity>0 and capacity<=1000000) then return end
    local request=action.HungeryParameter -- spelling in PalAIActionBaseCampRecoverHungry
    local reason=request.RecoverStatusType
    -- EPalBaseCampRecoverStatusType.Hungry = 0. Never change a sickness action.
    if reason~=0 then
        local name=tostring(reason)
        if name~="Hungry" and not name:match("[:%.]Hungry$") then return end
    end
    local target=capacity*self.ctx.get().BaseStop/100
    if not field(request,"RecoverSatietyTo") then return end
    request.RecoverSatietyTo=target
    if self.ctx.get().Debug then
        self.ctx.log("DEBUG",("Base meal target %.2f / %.2f"):format(target,capacity))
    end
end

function Base:install()
    if self.ids or type(RegisterHook)~="function" then return end
    local fn=StaticFindObject(EAT)
    if not object(fn) then return end
    local ok,a,b=pcall(RegisterHook,EAT,function(context)
        if not self.applied then return end
        local success,why=pcall(function() self:meal(context:get()) end)
        if not success then self:warnOnce("meal","Meal action unsupported: "..tostring(why)) end
    end)
    if ok and type(a)=="number" and type(b)=="number" then
        self.ids={a,b}
        self.ctx.log("INFO","Base meal action registered.")
    else self:warnOnce("hook","Cannot attach base meal action: "..tostring(a)) end
end

function Base:start()
    self.blocked=self.ctx.otherMod("SmartPalFeeding")
    if self.blocked then
        self.ctx.log("WARN","SmartPalFeeding enabled. MoreCleverPals base feeding skipped to avoid conflicting changes.")
    end
end
function Base:tick()
    self.seconds=self.seconds+1
    if not self:allowed() then
        if self.owner then self:restore() end
        return
    end
    if self.seconds>=self.retryAt then
        self.retryAt=self.seconds+5
        if not self.applied then self:configure() end
        if self.applied then self:install() end
        if self.seconds>=30 and not self.ids then
            self:warnOnce("waiting","Waiting for the base meal blueprint. Per-Pal stop has not been verified.")
        end
    end
end
function Base:onConfigChanged(prev)
    local cfg=self.ctx.get()
    if prev.Enabled~=cfg.Enabled or prev.BaseStart~=cfg.BaseStart or prev.BaseStop~=cfg.BaseStop or
        prev.BaseFeedEnabled~=cfg.BaseFeedEnabled then
        if self:allowed() then self:configure() else self:restore() end
        self.retryAt=0
    end
end
function Base:onWorldChanged()
    self:restore(true)
    self.retryAt=0
end
function Base:stop()
    self:restore(true)
    if self.ids then pcall(UnregisterHook,EAT,self.ids[1],self.ids[2]) self.ids=nil end
end
return Base
