-- All file I/O is confined to the harness's temporary directory. No game,
-- network, external state, or real session identifiers are involved.
local Invite=dofile(SCRIPTS.."Invite.lua")
local path=TEST_TMP.."MoreCleverPals.invite"
local request=TEST_TMP.."MoreCleverPals.request"
local temp=path..".tmp"
local function write(p,text)
    local f=assert(io.open(p,"wb"))
    assert(f:write(text))
    assert(f:close())
end
local function read(p)
    local f=io.open(p,"rb")
    if not f then return nil end
    local text=f:read("*a")
    assert(f:close())
    return text
end
local function empty()
    assert(read(path)==nil and read(temp)==nil,"handoff should be absent")
end
local function obj(n)
    return {IsValid=function(self) return not self.dead end,GetAddress=function() return n end}
end
local now,reads=1900000000,0
os.time=function() return now end
local world,pc,instance=obj(1),obj(2),obj(3)
local utility,library,class,user,stale=obj(4),obj(5),obj(6),obj(7),obj(8)
local host,authority,localPlayer,listen,online=true,true,true,true,true
local ownWorld,outer=world,instance
local code,throw="DEMO-7q9",false
local logs={}
local cfg={Enabled=true,InviteEnabled=false}
local ctx={
    shared=TEST_TMP, get=function() return cfg end, world=function() return world end,
    controller=function() return pc end, isHost=function() return host end,
    log=function(level,msg) logs[#logs+1]=level.." "..msg end
}
function pc:IsLocalPlayerController() return localPlayer end
function pc:HasAuthority() return authority end
function pc:GetWorld() return ownWorld end
function utility:IsOpenListenServer(w) assert(w==world) return listen end
function utility:IsMultiplayer(w) assert(w==world) return online end
function utility:GetPalGameInstance(w) assert(w==world) return instance end
function library:GetGameInstanceSubsystem(w,c)
    assert(w==world and c==class)
    return user
end
function stale:GetOuter() return obj(999) end
function stale:GetInviteCode() reads=reads+1000 error("wrong session") end
function user:GetOuter() return outer end
function user:GetInviteCode()
    reads=reads+1
    if throw then error("private-mock-exception "..code) end
    return code
end
local api={
    ["/Script/Pal.Default__PalUtility"]=utility,
    ["/Script/Engine.Default__SubsystemBlueprintLibrary"]=library,
    ["/Script/PocketpairUser.PocketpairUserSubsystem"]=class,
}
function StaticFindObject(p) return api[p] end
local candidates={stale,user}
function FindAllOf(kind) assert(kind=="PocketpairUserSubsystem") return candidates end
write(path,"old")
write(temp,"old-temp")
local mod=Invite.new(ctx)
empty()
local function tick(delta,stamp)
    now=now+delta
    if stamp~=false then
        write(request,type(stamp)=="string" and stamp or (now+(stamp or 0)).."\n")
    end
    mod:tick()
end
local function record(expected,minutes,at)
    assert(not read(temp))
    assert(read(path)==("MCP1 %d %d %s\n"):format(at or now,minutes or 3,expected))
end

-- No companion heartbeat or host consent means no invite API calls.
tick(1)
cfg.InviteEnabled,cfg.Enabled=true,false
tick(1)
cfg.Enabled=true
assert(os.remove(request))
tick(1,false)
for _,bad in ipairs({-16,3,"",tostring(now),"abc\n","1\n2\n",("0"):rep(30).."\n"}) do
    tick(1,bad)
    empty()
end
host=false tick(1) host=true
authority=false tick(1) authority=true
localPlayer=false tick(1) localPlayer=true
listen=false tick(1) listen=true
online=false tick(1) online=true
ownWorld=obj(99) tick(1) ownWorld=world
outer=obj(100) tick(1) outer=instance
instance.dead=true tick(1) instance.dead=false
utility.dead=true tick(1) utility.dead=false
assert(reads==0)
empty()

-- Exact request age boundaries are accepted. Repeated reads within the same
-- second cannot stabilize an invite. Heartbeat renewal is every five seconds.
tick(1,-15)
tick(0,2)
assert(reads==2)
empty()
tick(1,2)
record(code)
local published=now
for _=1,4 do tick(1) record(code,3,published) end
tick(1)
record(code)
cfg.InviteMinutes=60
tick(1)
record(code,60)
cfg.InviteMinutes=1
tick(1)
record(code,1)
tick(16,false)
empty()
tick(1)
tick(10) empty() -- resumed game, same code, fresh companion request
tick(1,false) record(code,1)
tick(-1) empty() -- backwards clock
tick(1) record(code,1)
tick(1,"bad\n") empty()
local readCount=reads
for _,invalid in ipairs({0,61,1.5,"3"}) do
    cfg.InviteMinutes=invalid
    tick(1)
    empty()
end
assert(reads==readCount)
cfg.InviteMinutes=3

-- A rotation cancels the old record immediately. Test the actual FString API.
tick(1) tick(1) record(code)
code={ToString=function() return "MOCK-ABC123" end}
tick(1) empty()
tick(1) record("MOCK-ABC123")
for _,bad in ipairs({"","abc",("Z"):rep(33),"tool xyz","a\nbb","12\00034","CODE_01",
                      "1234 ","邀请码","None","nULl","NO-INVITE-CODE","invalid","XXXX","00-00","----"}) do
    code=bad
    tick(1) tick(1) empty()
end
code="AB12"
tick(1) tick(1) record(code)
cfg.InviteEnabled=false
tick(1) empty()
cfg.InviteEnabled=true
tick(1) tick(1) record(code)

-- The same subsystem survives travel. Never read the cached value in solo
-- play or republish it while the new listen server still reports the old code.
mod:onWorldChanged()
mod:onWorldChanged()
empty()
world=obj(21)
ownWorld=world
listen=false
readCount=reads
tick(1) tick(1) empty()
assert(reads==readCount)
listen=true
tick(1) tick(1) empty()
code="FAKE-SESSION-2"
tick(1) tick(1) record(code)
world=obj(22)
ownWorld=world
tick(1) tick(1) empty() -- world changed even without a travel hook
code="FAKE-SESSION-3"
library.dead=true
tick(1) tick(1) record(code)
candidates={stale}
tick(1) empty()
local duplicate=obj(23)
function duplicate:GetOuter() return instance end
candidates={user,duplicate}
readCount=reads
tick(1) empty()
assert(reads==readCount)
library.dead=false

-- Exceptions may carry a sensitive string. Never send it to the main logger
-- and never leave a previous record readable after failure.
tick(1) tick(1) record(code)
throw=true
tick(1) empty()
throw=false
local query=utility.IsOpenListenServer
utility.IsOpenListenServer=nil
tick(1) empty()
utility.IsOpenListenServer=query
tick(1) tick(1) record(code)
local rename=os.rename
os.rename=function() error("private-mock-exception "..code) end
tick(5) empty()
os.rename=rename
tick(1) tick(1) record(code)
local open,closed=io.open,false
io.open=function(p,mode)
    if p~=temp or mode~="wb" then return open(p,mode) end
    return {write=function() error("private-mock-exception "..code) end,
            close=function() closed=true return true end}
end
tick(5)
io.open=open
assert(closed)
empty()
tick(1) tick(1) record(code)
local remove=os.remove
os.remove=function(p) if p==path then return nil,"locked",13 end return remove(p) end
cfg.Enabled=false
tick(1)
os.remove=remove
tick(1) empty()
cfg.Enabled=true
tick(1) tick(1) record(code)
mod:stop()
tick(1) tick(1) empty()
do
    local dying=Invite.new(ctx)
    dying:tick()
    now=now+1
    dying:tick()
    record(code)
end
collectgarbage("collect")
empty()
assert(read(request),"companion request must not be removed by the mod")
local output=table.concat(logs,"\n")
assert(output:find("WARN",1,true))
for _,marker in ipairs({"private-mock-exception","FAKE-SESSION","DEMO-7q9","MOCK-ABC123","AB12"}) do
    assert(not output:find(marker,1,true),"log contains private data")
end
