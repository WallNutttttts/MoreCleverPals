local C=dofile(SCRIPTS.."Config.lua")
local B=dofile(SCRIPTS.."BaseFeeding.lua")
local cfg=C.merge()
local host,external,authority=true,false,true
local function obj(t)
    t.IsValid=function(o) return not o.dead end
    return t
end
local world=obj({})
local settings=obj({
    GetAddress=function() return 55 end,
    FullStomachPalStartEatFood=48,BaseCampWorkerFinishEatingFullStomach=51
})
local util=obj({GetGameSetting=function(_,v) assert(v==world) return settings end})
local installed, hook, count, unhook=false,nil,0,0
function StaticFindObject(path)
    if path=="/Script/Pal.Default__PalUtility" then return util end
    if path:match(":ChangeActionEat$") and installed then return obj({}) end
end
function RegisterHook(path,fn)
    assert(path:match(":ChangeActionEat$"))
    hook,count=fn,count+1
    return 4,5
end
function UnregisterHook(_,pre,post) assert(pre==4 and post==5) unhook=unhook+1 end
local messages={}
local ctx={
    get=function() return cfg end, world=function() return world end,
    isHost=function() return host end,
    log=function(_,s) messages[#messages+1]=s end,
    otherMod=function(name) assert(name=="SmartPalFeeding") return external end
}
local b=B.new(ctx)
local function apply(patch)
    local old=cfg
    cfg=assert(C.merge(old,patch))
    b:onConfigChanged(old)
end
b:start()
b:tick()
assert(settings.FullStomachPalStartEatFood==50 and settings.BaseCampWorkerFinishEatingFullStomach==90)
assert(not hook)
installed=true
for i=1,15 do b:tick() end
assert(count==1)
local meter=obj({GetMaxFullStomach=function() return 480 end})
local actor=obj({HasAuthority=function() return authority end, GetCharacterParameterComponent=function() return meter end})
local request={RecoverStatusType=0, RecoverSatietyTo=240}
local act=obj({GetCharacter=function() return actor end,HungeryParameter=request})
local context={get=function() return act end}
hook(context)
assert(request.RecoverSatietyTo==432)
apply({BaseStart=30, BaseStop=80})
assert(settings.FullStomachPalStartEatFood==30 and settings.BaseCampWorkerFinishEatingFullStomach==80)
request.RecoverSatietyTo,request.RecoverStatusType=100,1
hook(context)
assert(request.RecoverSatietyTo==100,"sickness was changed")
request.RecoverStatusType=0
authority=false
hook(context)
assert(request.RecoverSatietyTo==100)
authority=true
hook(context)
assert(request.RecoverSatietyTo==384)
apply({BaseFeedEnabled=false})
assert(settings.FullStomachPalStartEatFood==48 and settings.BaseCampWorkerFinishEatingFullStomach==51)
request.RecoverSatietyTo=0
hook(context)
assert(request.RecoverSatietyTo==0)
settings.BaseCampWorkerFinishEatingFullStomach=0.51
apply({BaseFeedEnabled=true})
assert(settings.BaseCampWorkerFinishEatingFullStomach==0.80)
b:onWorldChanged()
assert(settings.BaseCampWorkerFinishEatingFullStomach==0.51)
host=false
b:tick()
assert(settings.FullStomachPalStartEatFood==48)
host=true
b:tick()
assert(settings.FullStomachPalStartEatFood==30)
settings.FullStomachPalStartEatFood=74 -- another mod wins
apply({BaseStop=85})
assert(b.blocked and settings.FullStomachPalStartEatFood==74)
assert(settings.BaseCampWorkerFinishEatingFullStomach==0.51)
b:stop()
assert(unhook==1)
external=true
b=B.new(ctx)
b:start()
b:tick()
assert(b.blocked and not b.applied and count==1)
external=false
world.dead=true
b=B.new(ctx)
b:start()
b:tick()
assert(not b.applied and count==1)
