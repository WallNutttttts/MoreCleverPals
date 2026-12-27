-- Load the actual package entry point using only the sandbox's Mods directory.
local C=dofile(SCRIPTS.."Config.lua")
local mods=TEST_TMP.."Mods/"
local shared=mods.."shared/"
local ini=shared.."MoreCleverPals.ini"
local user=shared.."MoreCleverPals_user.lua"
local schema=shared.."DarnMenu_schema_MoreCleverPals.lua"
local logs,hook={},{}
local run,travel,refresh
local enabled,playing,authority=false,false,false
local function valid() return true end
local settings={IsValid=valid, GetAddress=function() return 3 end,
    FullStomachPalStartEatFood=49,BaseCampWorkerFinishEatingFullStomach=55}
local world={IsValid=valid, GetAddress=function() return 10 end}
local util={IsValid=valid,GetGameSetting=function(_,w) assert(w==world) return settings end,
    GetMapObjectManager=function() end,GetWorkProgressManager=function() end}
local pawn={IsValid=valid,K2_GetActorLocation=function() return {X=-293259,Y=38660} end}
local learned={CopperPit=true,StonePit=true}
function FName(id) return {ToString=function() return id end} end
local tech={IsValid=valid,IsUnlockBuildObject=function(_,id) return learned[id:ToString()]==true end}
local ps={IsValid=valid,GetAddress=function() return 18 end,GetTechnologyData=function() return tech end,
    IsPlayerDead=function() return true end}
local pc={IsValid=function() return enabled end,IsLocalPlayerController=valid,
    GetWorld=function() return world end,HasAuthority=function() return authority end,
    GetDefaultPlayerCharacter=function() if playing then return pawn end end,
    GetPalPlayerState=function() if playing then return ps end end}
local instance={IsValid=valid,GetAddress=function() return 20 end}
local inviteSource={IsValid=valid,GetOuter=function() return instance end,
    GetInviteCode=function() return "TEST-ONLY" end}
local stale={IsValid=valid,IsLocalPlayerController=valid,
    GetWorld=function() return world end,GetDefaultPlayerCharacter=function() end}
function util:IsOpenListenServer() return true end
function util:IsMultiplayer() return true end
function util:GetPalGameInstance() return instance end
function FindAllOf(s)
    if s=="PalPlayerController" and enabled then return {stale,pc} end
    if s=="PocketpairUserSubsystem" then return {inviteSource} end
    return {}
end
function StaticFindObject(s)
    if s=="/Script/Pal.Default__PalUtility" then return util end
    if s:find("ChangeActionEat",1,true) then return {IsValid=valid} end
end
function RegisterHook(s,h) hook[s]=h return 45,46 end
function RegisterLoadMapPreHook(f) travel=f end
function ExecuteInGameThread(f) f() end
function LoopInGameThreadWithDelay(ms,f)
    if ms==200 then refresh=f else assert(ms==1000) run=f end
end
function print(s) logs[#logs+1]=s end
local function boot()
    dofile(mods.."MoreCleverPals/Scripts/main.lua")
    assert(run and travel and refresh and C.read(ini))
end
assert(C.write(mods.."mods.txt","DarnMenu : 1\n; SmartPalFeeding : 1\nSmartPalFeeding : 0\n"))
boot()
run()
assert(C.parse(C.read(ini)).BaseStop==90)
assert(C.read(shared.."DarnMenu_schema_index.lua"):match("MoreCleverPals"))
assert(C.read(schema):match("据点帕鲁进食"))
assert(not C.read(schema):find("OreMin"))
enabled=true
run() run() run()
playing=true
run() run() run()
assert(settings.FullStomachPalStartEatFood==49,"visitor should be ignored")
authority=true
run()
assert(settings.FullStomachPalStartEatFood==50 and settings.BaseCampWorkerFinishEatingFullStomach==90)
assert(C.read(schema):find("OreMin") and not C.read(schema):find("Ore2Min"))
learned.CopperPit_2=true
run() run()
assert(C.read(schema):find("Ore2Min"))
assert(C.write(user,'return {Language="en",BaseStop=87,BaseStart=41}\n'))
for i=1,5 do refresh() end
assert(settings.BaseCampWorkerFinishEatingFullStomach==90,"HUD must not poll menu or run gameplay ticks")
run()
assert(settings.FullStomachPalStartEatFood==41 and settings.BaseCampWorkerFinishEatingFullStomach==87)
assert(C.parse(C.read(ini)).BaseStop==87 and C.read(schema):find("Base meals",1,true))
local prev=C.read(ini)
assert(C.write(ini,prev:gsub("BaseStop=87","BaseStop=93"),prev))
run()
assert(settings.BaseCampWorkerFinishEatingFullStomach==87)
run()
assert(settings.BaseCampWorkerFinishEatingFullStomach==93)
assert(C.read(user):match("BaseStop = 93"))
assert(C.write(user,'return {Enabled=false}\n'))
run()
assert(settings.FullStomachPalStartEatFood==49 and settings.BaseCampWorkerFinishEatingFullStomach==55)
assert(C.write(user,'return {Enabled=true}\n'))
run()
assert(settings.BaseCampWorkerFinishEatingFullStomach==93)

-- A respawn pauses host actions without retiring the current session code.
local request,signal=shared.."MoreCleverPals.request",shared.."MoreCleverPals.invite"
local now=1900000000
os.time=function() return now end
local function pollHost()
    now=now+1
    assert(C.write(request,tostring(now).."\n"))
    run()
end
assert(C.write(user,'return {InviteEnabled=true}\n'))
pollHost() pollHost()
assert(C.read(signal):find("TEST-ONLY",1,true))
playing=false
pollHost()
assert(not C.read(signal) and settings.BaseCampWorkerFinishEatingFullStomach==55)
playing=true
pollHost() pollHost()
assert(C.read(signal),"a respawn must not retire the same session code")
enabled=false
pollHost()
assert(not C.read(signal))
enabled=true
for i=1,4 do pollHost() end
assert(C.read(signal),"a replaced controller must not retire the same session code")
for i=1,5 do pollHost() end
assert(settings.FullStomachPalStartEatFood==41 and settings.BaseCampWorkerFinishEatingFullStomach==93)
travel()
refresh()
assert(settings.BaseCampWorkerFinishEatingFullStomach==55)
assert(not C.read(signal))
pollHost() pollHost()
assert(not C.read(signal),"a real level transition must retire the old code")
travel()
assert(os.remove(request))
assert(C.write(mods.."mods.txt","DarnMenu : 1\nSmartPalFeeding : 1\n"))
boot()
run()
assert(settings.FullStomachPalStartEatFood==49)
local summary=table.concat(logs)
assert(summary:match("SmartPalFeeding enabled"))
assert(not summary:match("%[ERROR%]"),summary)
