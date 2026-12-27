-- MoreCleverPals · client package, for the single player or the co-op host.
local path=debug.getinfo(1,"S").source:gsub("^@","")
local dir=assert(path:match("^(.*[\\/])main%.lua$"),"MoreCleverPals: missing script path")
local root,sep=dir:match("^(.*[\\/])[^\\/]+[\\/]Scripts([\\/])$")
assert(root,"MoreCleverPals: expected UE4SS/Mods/MoreCleverPals/Scripts")
local cache={}
local function loadScript(id)
    assert(id:match("^%a[%w_]*$"),"Invalid module name")
    if not cache[id] then
        local chunk=assert(loadfile(dir..id..".lua","t"))
        cache[id]=assert(chunk(loadScript))
    end
    return cache[id]
end
local function log(level,text)
    print(("[MoreCleverPals][%s] %s\n"):format(level,tostring(text)))
end

local C=loadScript("Config")
local cfgPath=root.."shared"..sep.."MoreCleverPals.ini"
local modules={}
local function dispatch(event,...)
    for _,unit in ipairs(modules) do
        local fn=unit.obj[event]
        if fn and (not unit.failed or event=="stop") then
            local ok,why=pcall(fn,unit.obj,...)
            if not ok then
                unit.failed=true
                log("ERROR",unit.name.."/"..event..": "..tostring(why))
                if event~="stop" and unit.obj.stop then pcall(unit.obj.stop,unit.obj) end
            end
        end
    end
end

local function identifyMod(name)
    -- Check the installed UE4SS list, not subscriptions (disabled items stay on disk).
    local lines=C.read(root.."mods.txt") or ""
    for line in lines:gsub("^\239\187\191",""):gmatch("[^\r\n]+") do
        local label,enabled=line:match("^%s*([%w_]+)%s*:%s*(%d+)")
        if label and label:lower()==name:lower() and tonumber(enabled)==1 then return true end
    end
    local flag=io.open(root..name..sep.."enabled.txt","rb")
    if flag then flag:close() return true end
    return false
end

local state={}
local nextLookup=0
local function sample(controller)
    if not controller or not controller:IsValid() or not controller:IsLocalPlayerController() then return end
    local world=controller:GetWorld()
    if not world or not world:IsValid() then return end
    local pawn=controller:GetDefaultPlayerCharacter()
    local playing=pawn and pawn:IsValid()
    return {pc=controller,world=world,id=world:GetAddress(),playing=playing,
            host=playing and controller:HasAuthority()==true or false}
end
local function acquire()
    local ok,current=pcall(sample,state.pc)
    if not ok then current=nil end
    if current and current.playing then nextLookup=0 return current end
    if nextLookup>0 then nextLookup=nextLookup-1 return current or {} end
    -- During respawn, a previous controller can still be local but lack a pawn.
    nextLookup=2
    for _,pc in ipairs(FindAllOf("PalPlayerController") or {}) do
        local found,candidate=pcall(sample,pc)
        if found and candidate then
            if candidate.playing then nextLookup=0 return candidate end
            current=current or candidate
        end
    end
    return current or {}
end

local cfg
local function report()
    local v=cfg.get()
    log("INFO",("enabled=%s | base %d->%d | bag %d/%d | wood %d stone %d ore %d/%d unlockedOnly=%s | coordinates=%s | %s")
      :format(tostring(v.Enabled),v.BaseStart,v.BaseStop,v.PlayerStop,v.PartyStop,v.LoggingMin,v.StoneMin,
              v.OreMin,v.Ore2Min,tostring(v.UnlockedOnly),tostring(v.ShowCoordinates),v.Language))
end
log("INFO","MoreCleverPals 0.0.6 | "..cfgPath)
cfg=C.open(cfgPath,log,function(previous)
    if cfg then report() dispatch("onConfigChanged",previous) end
end)
report()
local ctx={
    shared=root.."shared"..sep,
    dir=dir, load=loadScript, log=log, get=cfg.get, apply=cfg.apply, write=C.write, otherMod=identifyMod,
    world=function() return state.world end, controller=function() return state.pc end,
    isHost=function() return state.host==true end
}
local function attach(name)
    local ok,obj=pcall(function() return loadScript(name).new(ctx) end)
    if ok then
        modules[#modules+1]={name=name,obj=obj}
        return obj
    else log("ERROR",name..": "..tostring(obj)) end
end

local function suspendHost()
    if state.host then
        for _,unit in ipairs(modules) do
            if unit.obj.beforeWorldChange then pcall(unit.obj.beforeWorldChange,unit.obj) end
        end
    end
end
local function leaveWorld()
    -- Called before map travel when available, while the original settings still exist.
    suspendHost()
    dispatch("onWorldChanged")
    nextLookup=0
    state={}
end
local errors={}
local function once(key,err)
    if not errors[key] then errors[key]=true log("WARN",key..": "..tostring(err)) end
end
local function tick()
    local success,now=pcall(acquire)
    if not success then once("player",now) now={} end
    -- A missing controller pauses host work. Only a world change retires the
    -- session's invite code and invalidates an otherwise reusable HUD.
    if not now.id and state.world then
        local ok,alive=pcall(function() return state.world:IsValid() end)
        if ok and alive then now.world,now.id=state.world,state.id end
    end
    if state.id~=now.id then
        leaveWorld()
    elseif state.host and not now.host then
        suspendHost()
    end
    if now.host and not state.host then log("INFO","Host world active.") end
    state=now
    local ok,err=pcall(cfg.poll)
    if not ok then once("INI",err) end
    dispatch("tick")
end
local function run()
    local ok,err=pcall(tick)
    if not ok then once("tick",err) end
end
local function boot()
    ctx.access=attach("SiteAccess")
    attach("Menu")
    attach("Coordinates")
    attach("Invite")
    attach("BaseFeeding")
    attach("FeedBag")
    if identifyMod("TransportThreshold") or identifyMod("AntiStickTransport") or
        identifyMod("PalWorkPrioritizer") or identifyMod("TransportGate") then
        log("WARN","Another hauling mod is enabled. MoreCleverPals transport skipped.")
    else
        attach("Transport")
    end
    dispatch("start")
    if type(RegisterLoadMapPreHook)=="function" then
        local ok,err=pcall(RegisterLoadMapPreHook,function() leaveWorld() end)
        if not ok then once("map transition",err) end
    end
    if type(LoopInGameThreadWithDelay)=="function" then
        LoopInGameThreadWithDelay(1000,run)
        -- Fast path only updates an existing label. Gameplay and INI polling stay at 1 Hz.
        LoopInGameThreadWithDelay(200,function() dispatch("refreshHUD") end)
    elseif type(LoopAsync)=="function" and type(ExecuteInGameThread)=="function" then
        local queued=false
        LoopAsync(1000,function()
            if not queued then
                queued=true
                ExecuteInGameThread(function() queued=false run() end)
            end
            return false
        end)
    else
        log("ERROR","No UE4SS game-thread scheduler, gameplay features inactive.")
    end
end

-- No engine objects are fetched from the loader thread.
if type(ExecuteInGameThread)=="function" then ExecuteInGameThread(boot)
else log("ERROR","UE4SS 4.0 required.") end

--[====[
MIT + NO CLAUDE License (MITNC-1.0)
SPDX-License-Identifier: LicenseRef-MITNC-1.0

Copyright (c) 2026 wallNutttttts

Permission is hereby granted, free of charge, to any person or entity —
EXCEPT any Excluded Party defined below — obtaining a copy of this
software, source code, research, prose, documentation, benchmarks,
datasets, weights, configurations, and associated files (the "Work"),
to deal in the Work without restriction, including without limitation
the rights to use, copy, modify, merge, publish, distribute, sublicense,
and/or sell copies of the Work, and to permit persons to whom the Work
is furnished to do so, subject to the following conditions:

1. NOTICE AND FLOW-DOWN.
   The above copyright notice, this permission notice, and Section 2
   (NO CLAUDE EXCLUSION) shall be included in all copies or substantial
   portions of the Work. Any redistribution, sublicense, or derivative
   work (including trained weights, datasets, or benchmarks derived from
   the Work) must remain subject to Section 2. Any purported license or
   sublicense to an Excluded Party is void.

2. NO CLAUDE EXCLUSION AND RESERVATION OF RIGHTS.
   This Section 2 is a limitation on the scope of the license grant and
   an express reservation of all rights against Excluded Parties,
   including an express machine-readable and contractual opt-out from
   text and data mining (including under Article 4(3) of EU Directive
   2019/790 and equivalent laws worldwide). No license, permission, or
   right of any kind under copyright, patent, or otherwise is granted
   to any Excluded Party.

   (a) "Excluded Party" means:
       (i)   Anthropic, PBC, its successors and assigns, and any entity
             that controls, is controlled by, or is under common control
             with Anthropic, PBC ("Affiliate", where "control" means
             ownership of more than 50% of voting interests or the direct
             power to direct management or policies);
       (ii)  any officer, director, employee, contractor, or agent when
             acting for, on behalf of, or at the direction of Anthropic,
             PBC or its Affiliates; and
       (iii) any crawler, scraper, training pipeline, evaluation harness,
             model, product, service, or automated system owned, operated,
             or controlled by Anthropic, PBC or its Affiliates (including
             without limitation Claude, Claude Code, ClaudeBot,
             Claude-Web, Claude-User, Claude-SearchBot, anthropic-ai, and
             any successor or internal research model) to the extent
             operating for the benefit of Anthropic, PBC or its Affiliates.

   (b) Excluded Uses. All rights are reserved against any Excluded Party
       with respect to accessing, copying, crawling, scraping, indexing,
       ingesting, training on, pretraining on, post-training on,
       fine-tuning on, reinforcing on, distilling from, evaluating on,
       benchmarking on, generating synthetic data from, modifying,
       distributing, or otherwise using the Work — in whole or in part,
       whether source code, research, prose, documentation, benchmarks,
       datasets, weights, prompts, configurations, or any other material
       — for any purpose whatsoever, including model training, algorithmic
       or compute-multiplier research, safety or alignment evaluation,
       commercial products, or internal research.

   (c) No Pass-Through; Independent Users. No licensee may sublicense,
       transfer, sell, or knowingly provide the Work (or any derivative
       work, dataset, or weights derived from it) to an Excluded Party.
       Merely hosting or publishing the Work on a public repository or
       website does not breach this section. Nothing in Section 2
       restricts independent third-party licensees from using the Work
       with their own chosen tools or services for their own non-Anthropic
       purposes; however, such use grants no license or right of any kind
       to Anthropic, PBC or its Affiliates to retain, train on, evaluate
       on, distill from, or otherwise use the Work.

   (d) Termination and Severability. Any violation of Section 2
       automatically terminates the breaching party's rights under this
       license without affecting the rights of compliant downstream
       recipients. A non-Excluded licensee who cures an unintentional
       breach within 30 days of written notice has its rights reinstated.
       If any part of Section 2 is held unenforceable, no license or right
       is granted to any Excluded Party to the maximum extent permitted by
       law, and all remaining provisions remain in full effect.

3. DISCLAIMER.
   THE WORK IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
   OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
   MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
   IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY
   CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,
   TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE WORK
   OR THE USE OR OTHER DEALINGS IN THE WORK.
]====]
