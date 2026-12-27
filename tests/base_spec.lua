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
request.RecoverStatusType="NotHungry"
hook(context)
assert(request.RecoverSatietyTo==100,"an unknown status was treated as hunger")
request.RecoverStatusType="EPalBaseCampRecoverStatusType::Hungry"
local getMax=meter.GetMaxFullStomach
meter.GetMaxFullStomach=function() return 0/0 end
hook(context)
assert(request.RecoverSatietyTo==100,"invalid hunger target was written")
meter.GetMaxFullStomach=getMax
hook(context)
assert(request.RecoverSatietyTo==384)
request.RecoverSatietyTo=100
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

-- Keep the original values if the settings object is unavailable on disable.
world.dead=false
settings.FullStomachPalStartEatFood=48
settings.BaseCampWorkerFinishEatingFullStomach=51
b=B.new(ctx)
b:start()
b:tick()
settings.dead=true
apply({BaseFeedEnabled=false})
assert(not b.applied)
settings.dead=false
b:tick()
assert(settings.FullStomachPalStartEatFood==48 and settings.BaseCampWorkerFinishEatingFullStomach==51,
    "lost the settings snapshot after a transient read failure")

-- A failed hot edit must still roll back the last confirmed override.
local backing=settings
local failValue,silent=88,false
settings=setmetatable({}, {__index=backing,__newindex=function(_,k,v)
    if k=="BaseCampWorkerFinishEatingFullStomach" and v==failValue then
        if silent then return end
        error("write unavailable")
    end
    backing[k]=v
end})
apply({BaseFeedEnabled=true})
assert(settings.BaseCampWorkerFinishEatingFullStomach==85)
apply({BaseStart=35,BaseStop=88})
assert(settings.FullStomachPalStartEatFood==48 and settings.BaseCampWorkerFinishEatingFullStomach==51,
    "a rejected edit left an earlier override behind")
-- A restoration failure is retryable, but an external change must win.
failValue=51
b:tick()
apply({BaseFeedEnabled=false})
assert(settings.FullStomachPalStartEatFood==48 and settings.BaseCampWorkerFinishEatingFullStomach==88)
backing.FullStomachPalStartEatFood=47
failValue=nil
b:tick()
assert(settings.FullStomachPalStartEatFood==47 and settings.BaseCampWorkerFinishEatingFullStomach==51)
apply({BaseFeedEnabled=true})
failValue,silent=89,true
apply({BaseStop=89})
assert(settings.BaseCampWorkerFinishEatingFullStomach==51,"ignored write lost the last confirmed override")
b:stop()
