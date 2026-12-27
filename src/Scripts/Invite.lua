-- The opt-in companion requests a local, short-lived handoff. Never log a
-- native exception, a string returned by the subsystem, or the record itself.
local Invite={}
Invite.__index=Invite

local function valid(obj)
    return obj and obj:IsValid()
end

local function same(a,b)
    return valid(a) and valid(b) and a:GetAddress()==b:GetAddress()
end

local function erase(path)
    if not path then return true end
    local ok,removed,_,errno=pcall(function() return os.remove(path) end)
    return ok and (removed or errno==2) -- ENOENT
end

local function clear(self)
    self.candidate,self.observed,self.written,self.minutes=nil,nil,nil,nil
    if self.dirty then
        local main,temp=erase(self.path),erase(self.tmp)
        self.dirty=not (main and temp) -- retry if a reader briefly locked a file
    end
end

local function requested(path,now)
    local file=io.open(path,"rb")
    if not file then return false end
    local line=file:read(24)
    file:close()
    if not line or #line>=24 then return false end
    local stamp=line:match("^([0-9]+)\r?\n$")
    local t=stamp and tonumber(stamp)
    return t and now-t<=15 and t-now<=2
end

local function publish(self,now,minutes,code)
    self.dirty=true
    local file=io.open(self.tmp,"wb")
    if not file then return false end
    local ok,written=pcall(file.write,file,("MCP1 %d %d %s\n"):format(now,minutes,code))
    local closed=file:close()
    if not ok or not written or not closed then return false end
    -- Same-directory rename publishes complete records only. Windows' C
    -- runtime requires a missing destination. Never keep a plaintext backup.
    if not os.rename(self.tmp,self.path) then
        if not erase(self.path) or not os.rename(self.tmp,self.path) then return false end
    end
    self.written,self.minutes=now,minutes
    return true
end

local placeholders={
    NONE=true,NULL=true,UNKNOWN=true,EMPTY=true,INVALID=true,OFFLINE=true,
    FAILED=true,ERROR=true,UNAVAILABLE=true,DISABLED=true,PENDING=true,
    WAITING=true,LOADING=true,NOCODE=true,NOINVITECODE=true,INVITECODE=true,
    NOTAVAILABLE=true,NOTREADY=true,UNDEFINED=true,PLACEHOLDER=true,
    UNINITIALIZED=true,NOTSET=true,INVALIDCODE=true,INVALIDINVITECODE=true,
}
local function normalize(value)
    if value==nil then return end
    local code=type(value)=="string" and value or value:ToString()
    if type(code)~="string" or #code<4 or #code>32 or
       not code:match("^[a-zA-Z0-9][a-zA-Z0-9%-]*[a-zA-Z0-9]$") then return end
    local compact=code:upper():gsub("%-","")
    if placeholders[compact] or compact:match("^0+$") or compact:match("^X+$") then return end
    return code
end

local function fromWorld(world)
    local lib=StaticFindObject("/Script/Engine.Default__SubsystemBlueprintLibrary")
    local cls=StaticFindObject("/Script/PocketpairUser.PocketpairUserSubsystem")
    if valid(lib) and valid(cls) then
        return lib:GetGameInstanceSubsystem(world,cls)
    end
end

-- This is a GameInstanceSubsystem. Resolving it by class alone can select a
-- previous world. The fallback requires a unique instance with the same outer.
local function currentSubsystem(world,instance)
    local ok,sub=pcall(fromWorld,world)
    if ok and valid(sub) then
        if same(sub:GetOuter(),instance) then return sub end
        return nil
    end
    local selected
    for _,obj in ipairs(FindAllOf("PocketpairUserSubsystem") or {}) do
        if valid(obj) and same(obj:GetOuter(),instance) then
            if selected then return nil end
            selected=obj
        end
    end
    return selected
end

local function readCode(ctx,world)
    local pc=ctx.controller()
    if not valid(pc) or not pc:IsLocalPlayerController() or not pc:HasAuthority()
        or not same(pc:GetWorld(),world) then return end
    local pal=StaticFindObject("/Script/Pal.Default__PalUtility")
    if not valid(pal) then return nil,"api" end
    -- Both are BlueprintPure queries. Authority alone also matches single player.
    if pal:IsOpenListenServer(world)~=true or pal:IsMultiplayer(world)~=true then return end
    local instance=pal:GetPalGameInstance(world)
    if not valid(instance) then return end
    local user=currentSubsystem(world,instance)
    if not user then return nil,"api" end
    return normalize(user:GetInviteCode())
end

function Invite.new(ctx)
    local self=setmetatable({ctx=ctx,dirty=true},Invite)
    if type(ctx.shared)=="string" and ctx.shared:match("[/\\]$") then
        local path=ctx.shared.."MoreCleverPals."
        self.path,self.tmp,self.request=path.."invite",path.."invite.tmp",path.."request"
    end
    clear(self) -- discard stale records even when disabled after a crash
    return self
end

function Invite:onWorldChanged()
    -- A game instance can survive map travel with the previous session's code.
    self.retired=self.seen or self.retired
    self.world,self.seen=nil,nil
    clear(self)
end

local function poll(self)
    local ctx=self.ctx
    local cfg=ctx.get()
    if cfg.Enabled~=true or cfg.InviteEnabled~=true or ctx.isHost()~=true then return end
    local minutes=cfg.InviteMinutes
    if minutes==nil then minutes=3 end
    if type(minutes)~="number" or minutes%1~=0 or minutes<1 or minutes>60 then return end
    local world=ctx.world()
    if not valid(world) then return end
    local id=world:GetAddress()
    if self.world and self.world~=id then self:onWorldChanged() end
    self.world=id
    if not self.request or not (os and os.time and os.remove and os.rename) then return "io" end
    local now=os.time()
    if not requested(self.request,now) then return end
    local code,reason=readCode(ctx,world)
    if not code or code:upper()==self.retired then return reason end
    self.seen=code:upper()
    -- Require a second sample from a later tick. After a long pause or a
    -- clock reset, stale samples do not count towards a fresh handoff.
    if code~=self.candidate or now<self.observed or now-self.observed>5 then
        clear(self)
        self.candidate=code
    elseif now>self.observed and (not self.written or now-self.written>=5 or minutes~=self.minutes) then
        if not publish(self,now,minutes,code) then return "io" end
    end
    self.observed=now
    return true
end

function Invite:tick()
    if self.stopped then return end
    local ok,status=pcall(poll,self)
    if not ok then status="api" end
    if status~=true then
        clear(self)
        if self.dirty then status="io" end
    end
    if status and status~=true and self.warning~=status then
        local msg=status=="io" and "Invite: local handoff unavailable" or "Invite: session data unavailable"
        pcall(self.ctx.log,"WARN",msg)
    end
    self.warning=status
end

function Invite:stop()
    self.stopped=true
    clear(self)
    self.seen,self.retired=nil,nil
end
-- A normal Lua shutdown can precede map cleanup. File I/O only here.
Invite.__gc=Invite.stop

return Invite
