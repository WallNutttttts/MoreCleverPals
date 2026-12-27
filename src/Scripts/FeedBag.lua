-- Extend a feed-bag meal one native serving at a time. All object references
-- are local to a single game-thread tick; only plain Lua values survive it.
local FeedBag = {}
FeedBag.__index = FeedBag

local START, ACK_TICKS = 50, 5

local function valid(obj)
    return obj ~= nil and obj:IsValid()
end

local function target(value)
    if type(value) == "number" and value > START and value <= 100 then return value end
    return START
end

local function reset(self)
    self.meals, self.pending, self.lastCount, self.turn = {}, nil, nil, 0
end

function FeedBag.new(ctx)
    local self = setmetatable({ ctx = ctx, reported = {} }, FeedBag)
    reset(self)
    return self
end

function FeedBag:warn(key, reason)
    if self.reported[key] then return end
    self.reported[key] = true
    self.ctx.log("WARN", "FeedBag " .. key .. ": " .. tostring(reason))
end

-- Resolve the unlocked food equipment container, never the main inventory.
local function bagContents(utility, pc, state)
    local inventory = state:GetInventoryData()
    if not valid(inventory) then return end
    local unlocked = inventory:GetUnlockedFoodEquipSlotNum()
    if unlocked < 1 then return end
    local manager = utility:GetItemContainerManager(pc)
    if not valid(manager) then return end
    local containerId = inventory.MyInventoryInfo.FoodEquipContainerId
    if not containerId then return end
    local container = manager:GetContainer(containerId)
    if not valid(container) then return end
    local first, total = nil, 0
    -- Container:Get uses a native zero-based slot index.
    for index = 0, math.min(unlocked, container:Num()) - 1 do
        local slot = container:Get(index)
        if valid(slot) and not slot:IsEmpty() then
            local count = slot:GetStackCount()
            if count > 0 then
                first, total = first or slot, total + count
            end
        end
    end
    return first, total
end

local function sample(rows, param, goal, role)
    if goal <= START or not valid(param) or param:IsDead() then return end
    local max, current = param:GetMaxFullStomach(), param:GetFullStomach()
    if not (max > 0 and current >= 0 and current <= max) then return end
    rows[#rows + 1] = {
        key = role .. "/" .. tostring(param:GetAddress()),
        role = role, param = param, pct = current * 100 / max, goal = goal, capacity = max
    }
end

local function party(rows, utility, pc, goal)
    local holder = utility:GetOtomoHolderComponent(pc)
    if not valid(holder) then return end
    for index = 0, holder:GetMaxOtomoNum() - 1 do
        local handle = holder:GetOtomoIndividualHandle(index)
        if valid(handle) then
            sample(rows, handle:TryGetIndividualParameter(), goal, "party")
        end
    end
end

-- Retain the meal after passing 50%. A vanilla first bite may occur between
-- polls: require both a near-threshold rise and a decrease in feed-bag stock.
local function observe(meal, row, consumed, reached)
    local previous, pct = meal.last, row.pct
    meal.last = pct
    if reached or pct >= row.goal then
        meal.eating = false
        meal.blocked = false
    elseif meal.blocked then
        if pct > START then meal.blocked = false end
    elseif pct <= START or
           (consumed and previous and previous <= START + 1 and pct > previous) then
        meal.eating = true
    end
    -- Defer a first sub-50 reading to vanilla. Do not issue a duplicate
    -- serving while vanilla is already restoring a very hungry character.
    return meal.eating and previous and (pct > START or pct <= previous)
end

local function request(self, slot, row)
    local item = {}
    if not slot:TryGetStaticItemData(item) then return false end
    local data = item.OutStaticItemData
    if not valid(data) then
        if self.ctx.get().Debug and not self.reported["item-data"] then
            local keys = {}
            for key in pairs(item) do keys[#keys+1] = tostring(key) end
            self:warn("item-data", "Missing OutStaticItemData. Output fields: " .. table.concat(keys, ", "))
        end
        return false
    end
    if not data:IsA("/Script/Pal.PalStaticConsumeItemData") then
        if self.ctx.get().Debug then self:warn("item-class", "First slot did not resolve to a consumable") end
        return false
    end
    local nutrition = data:GetRestoreSatiety()
    if not (nutrition > 0) then return false end
    local id = row.param:GetPalId()
    if not id or not slot:CanUseItemToCharacter(id) then return false end
    slot:RequestUseToCharacter(id, 1)
    return nutrition
end

local function update(self, settings)
    local pc = self.ctx.controller()
    if not valid(pc) or not pc:IsLocalPlayerController() then return reset(self) end
    local state = pc:GetPalPlayerState()
    if not valid(state) or state:IsPlayerDead() or state:IsPlayerDying() then
        return reset(self)
    end
    local utility = StaticFindObject("/Script/Pal.Default__PalUtility")
    if not valid(utility) then return reset(self) end
    local first, count = bagContents(utility, pc, state)
    if not first then return reset(self) end

    local rows = {}
    if target(settings.PlayerStop) > START then
        local player = pc:GetDefaultPlayerCharacter()
        if valid(player) then
            sample(rows, utility:GetIndividualCharacterParameterByActor(player),
                settings.PlayerStop, "player")
        end
    end
    if target(settings.PartyStop) > START then
        local ok, err = pcall(party, rows, utility, pc, settings.PartyStop)
        if not ok then self:warn("party", err) end
    end

    local pending = self.pending
    local consumed = self.lastCount and count < self.lastCount
    local current, ready = {}, {}
    self.lastCount, self.pending = count, nil
    for _, row in ipairs(rows) do
        local meal = self.meals[row.key] or {}
        current[row.key] = meal
        local ack = pending and row.key == pending.key and row.pct > pending.before
        if pending and row.key == pending.key and not ack then
            pending.wait = pending.wait + 1
            if pending.wait < ACK_TICKS then
                self.pending = pending
            else
                -- Never keep draining the bag if a native request was rejected
                -- or failed to yield nutrition.
                meal.eating, meal.blocked = false, true
                self:warn("no-ack", "No satiety gain. Stopped extra servings for this meal.")
            end
        end
        -- Hunger may already have ticked down between a full meal and this
        -- sample. Never chase 100% with another serving every second.
        local reached = ack and pending.projected >= row.goal
            and (row.goal == 100 or row.pct >= row.goal - 1)
        if observe(meal, row, consumed, reached) then ready[#ready + 1] = row end
    end
    self.meals = current

    -- Share one request budget across the player and all current party Pals.
    if self.pending or #ready == 0 then return end
    for offset = 1, #ready do
        local i = (self.turn + offset - 1) % #ready + 1
        local row = ready[i]
        local nutrition = request(self, first, row)
        if nutrition then
            self.turn = i
            self.pending = {
                key = row.key, before = row.pct, wait = 0,
                projected = row.pct + nutrition * 100 / row.capacity
            }
            if settings.Debug then
                self.ctx.log("DEBUG", ("FeedBag %s %.1f%% -> %d%%, requested one serving")
                    :format(row.role, row.pct, row.goal))
            end
            return
        end
    end
end

function FeedBag:tick()
    local cfg = self.ctx.get()
    if not cfg.Enabled or not cfg.FeedBagEnabled or not self.ctx.isHost()
        or (target(cfg.PlayerStop) == START and target(cfg.PartyStop) == START) then
        return reset(self)
    end
    local ok, err = pcall(update, self, cfg)
    if not ok then
        reset(self)
        self:warn("native interface", err)
    end
end

FeedBag.onWorldChanged = reset
FeedBag.stop = reset

return FeedBag
