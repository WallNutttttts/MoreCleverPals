-- Native interfaces are mocked. These checks exercise scheduling, not the game runtime.
local FeedBag = dofile('src/Scripts/FeedBag.lua')
local function valid() return true end

local function actor(address, current, max)
    return {
        IsValid = valid, current = current, max = max, address = address,
        GetAddress = function(self) return self.address end,
        GetPalId = function(self) return { owner = self } end,
        GetFullStomach = function(self) return self.current end,
        GetMaxFullStomach = function(self) return self.max end,
        IsDead = function(self) return self.dead or false end
    }
end

local function setup()
    local s = {
        cfg = { Enabled = true, FeedBagEnabled = true, PlayerStop = 90, PartyStop = 80 },
        host = true, localPc = true, calls = {}, warnings = 0, unlocked = 1,
        player = actor(1, 49, 100), pal = actor(2, 480, 480)
    }
    local function stack(n, food)
        return {
            IsValid = valid, n = n, food = food,
            IsEmpty = function(self) return self.n == 0 end,
            GetStackCount = function(self) return self.n end,
            TryGetStaticItemData = function(self, out)
                out.OutStaticItemData = {
                    IsValid = valid,
                    IsA = function(_, class) return class == '/Script/Pal.PalStaticConsumeItemData' end,
                    GetRestoreSatiety = function() return self.food end
                }
                return true
            end,
            CanUseItemToCharacter = function(_, id) return not id.owner.reject end,
            RequestUseToCharacter = function(self, id, quantity)
                assert(quantity == 1 and self.n > 0)
                local a = id.owner
                table.insert(s.calls, a.address)
                if not s.stuck then
                    self.n = self.n - 1
                    a.current = math.min(a.max, a.current + self.food)
                end
            end
        }
    end
    s.slots = { stack(20, 21), stack(5, 70) }
    local bag = {
        IsValid = valid, Num = function() return #s.slots end,
        Get = function(_, i) assert(i >= 0 and i < s.unlocked) return s.slots[i + 1] end
    }
    local inventory = {
        IsValid = valid, MyInventoryInfo = { FoodEquipContainerId = {}, CommonContainerId = {} },
        GetUnlockedFoodEquipSlotNum = function() return s.unlocked end
    }
    local manager = { IsValid = valid, GetContainer = function(_, id)
        assert(id == inventory.MyInventoryInfo.FoodEquipContainerId)
        return bag
    end }
    local state = {
        IsValid = valid, GetInventoryData = function() return inventory end,
        IsPlayerDead = function() return s.player.dead or false end,
        IsPlayerDying = function() return false end
    }
    local pc = {
        IsValid = valid, IsLocalPlayerController = function() return s.localPc end,
        GetPalPlayerState = function() return state end,
        GetDefaultPlayerCharacter = function() return s.player end
    }
    local holder = {
        IsValid = valid, GetMaxOtomoNum = function() return 5 end,
        GetOtomoIndividualHandle = function(_, i)
            if i == 0 then
                return { IsValid = valid, TryGetIndividualParameter = function() return s.pal end }
            end
        end
    }
    local utility = {
        IsValid = valid,
        GetItemContainerManager = function(_, owner) assert(owner == pc) return manager end,
        GetIndividualCharacterParameterByActor = function(_, a) return a end,
        GetOtomoHolderComponent = function(_, owner) assert(owner == pc) return holder end
    }
    StaticFindObject = function(path)
        assert(path == '/Script/Pal.Default__PalUtility')
        if s.broken then error('missing interface') end
        return utility
    end
    s.mod = FeedBag.new({
        controller = function() return pc end, isHost = function() return s.host end,
        get = function() return s.cfg end,
        log = function(level) if level == 'WARN' then s.warnings = s.warnings + 1 end end
    })
    function s:tick(n)
        for _ = 1, n or 1 do
            local before = #self.calls
            self.mod:tick()
            assert(#self.calls <= before + 1)
        end
    end
    return s
end

local s = setup()
s:tick()
assert(#s.calls == 0)
s:tick(6)
assert(s.player.current == 91 and s.slots[1].n == 18 and s.warnings == 0)

-- A full stomach can tick down before the next sample. Avoid eating every second.
for _, goal in ipairs({90, 100}) do
    s = setup()
    s.cfg.PlayerStop = goal
    s.slots[1].food = goal - s.player.current
    s:tick(2)
    assert(s.player.current == goal)
    s.player.current = goal - 0.5
    s:tick(5)
    assert(#s.calls == 1 and s.slots[1].n == 19)
end

-- The native meal can begin and cross the threshold between two samples.
s = setup()
s.player.current = 50.5
s:tick(3)
assert(#s.calls == 0)
s.player.current, s.slots[1].n = 70, 19
s:tick(3)
assert(s.player.current == 91 and #s.calls == 1)

-- The same increase without bag consumption must not start a new meal.
s = setup()
s.player.current = 50.5
s:tick()
s.player.current = 70
s:tick(3)
assert(#s.calls == 0)

-- Separate goals, turns and real maximum values. A whole serving may overshoot.
s = setup()
s.pal.current = 239
s:tick(15)
assert(s.player.current == 91 and s.pal.current == 386 and #s.calls == 9)
assert(s.calls[1] == 1 and s.calls[2] == 2 and s.calls[3] == 1)

-- 50 means the native routine alone owns that role.
s = setup()
s.cfg.PlayerStop, s.pal.current = 50, 239
s:tick(12)
assert(s.player.current == 49 and s.pal.current == 386)
s.cfg.PlayerStop, s.cfg.PartyStop, s.pal.current = 90, 50, 100
s:tick(6)
assert(s.player.current == 91 and s.pal.current == 100)

-- Goal changes and leaving the world must interrupt a meal.
s = setup()
s:tick(2)
s.cfg.PlayerStop = 65
s:tick(3)
assert(s.player.current == 70)
s.player.current, s.cfg.PlayerStop = 50, 100
s:tick()
s.mod:onWorldChanged()
s:tick(3)
assert(s.player.current == 71)

for _, flag in ipairs({'host', 'localPc'}) do
    s = setup()
    s[flag] = false
    s:tick(3)
    assert(#s.calls == 0)
end
for _, flag in ipairs({'Enabled', 'FeedBagEnabled'}) do
    s = setup()
    s.cfg[flag] = false
    s:tick(3)
    assert(#s.calls == 0)
end

s = setup()
s.unlocked = 0
s:tick(3)
s.unlocked, s.slots[1].n = 1, 0
s:tick(3)
assert(#s.calls == 0)
s.unlocked = 2
s:tick(3)
assert(s.slots[2].n == 4 and s.player.current == 100)

s = setup()
s.player.dead = true
s:tick(3)
s.player.dead, s.player.reject, s.pal.current, s.pal.dead = false, true, 239, true
s:tick(3)
s.player.reject, s.slots[1].food = false, 0
s:tick(3)
assert(#s.calls == 0)

s = setup()
s.stuck = true
s:tick(14)
assert(#s.calls == 1 and s.warnings == 1)

-- An unreadable bag is not proof that a pending serving was rejected.
for _, fault in ipairs({'broken', 'empty', 'native'}) do
    s = setup()
    s.stuck = true
    local slot = s.slots[1]
    if fault == 'native' then
        local submit = slot.RequestUseToCharacter
        function slot:RequestUseToCharacter(...)
            submit(self, ...)
            error('result unavailable after dispatch')
        end
    end
    s:tick(2)
    assert(#s.calls == 1)
    if fault == 'broken' then s.broken = true end
    if fault == 'empty' then slot.n = 0 end
    s:tick()
    s.broken, slot.n = false, 20
    s:tick(8)
    assert(#s.calls == 1, fault .. ': retried an unconfirmed serving')
    s.broken = true
    s:tick()
    s.broken = false
    s:tick(3)
    assert(#s.calls == 1, fault .. ': resumed a blocked meal')
end

-- A delayed acknowledgement can still resume the same meal.
s = setup()
s.stuck = true
s:tick(2)
s.slots[1].n = 0
s:tick()
s.stuck, s.player.current, s.slots[1].n = false, 70, 19
s:tick(5)
assert(#s.calls == 2 and s.player.current == 91 and s.slots[1].n == 18)

-- Losing a party handle for one sample must not cause another request.
s = setup()
s.player.current, s.pal.current, s.stuck = 100, 239, true
s:tick(2)
local absent = s.pal
s.pal = nil
s:tick()
s.pal = absent
s:tick(8)
assert(#s.calls == 1 and s.calls[1] == 2)

s = setup()
s.cfg.Debug = true
s.slots[1].TryGetStaticItemData = function(_, out) out.Renamed = {} return true end
s:tick(4)
assert(#s.calls == 0 and s.warnings == 1)

s = setup()
s.broken = true
s:tick(5)
assert(#s.calls == 0 and s.warnings == 1)
s.broken = false
s:tick(5)
assert(s.player.current == 91)
