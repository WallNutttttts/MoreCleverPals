local c=dofile('src/Scripts/Config.lua')
local path=TEST_TMP..'MoreCleverPals.ini'
assert(c.write(TEST_TMP..'index.txt','first',false))
assert(not c.write(TEST_TMP..'index.txt','second',false))
assert(c.read(TEST_TMP..'index.txt')=='first')
local logs,events={},{}
local function log(_,msg) logs[#logs+1]=msg end
local x=c.open(path,log,function(prev) events[#events+1]=prev end)
local d=c.read(path)
assert(x.get().Enabled and x.get().Language=="zh")
assert(x.get().ShowCoordinates==true and d:find("ShowCoordinates=true",1,true))
assert(x.get().InviteEnabled==false and x.get().InviteMinutes==3)
assert(d:find("InviteEnabled=false\n",1,true) and d:find("InviteMinutes=3\n",1,true))
assert(x.get().BaseStart==50 and x.get().BaseStop==90)
assert(x.get().PlayerStop==90 and x.get().PartyStop==90)
assert(x.get().LoggingMin==100 and x.get().StoneMin==100)
assert(c.parse("\239\187\191"..d:gsub("\n","\r\n")))
assert(not c.parse(d.."\nLoggingMin=1"))
assert(not c.parse(d:gsub("StoneMin=100","StoneMin=abc")))
assert(not c.parse(d..'Extra=x\n'))
assert(not c.parse(d..'ShowCoordinates=false\n'))
assert(not c.parse(d:gsub("ShowCoordinates=true","ShowCoordinates=yes")))
assert(not c.parse(d:gsub("InviteEnabled=false","InviteEnabled=1")))
assert(not c.parse(d.."InviteEnabled=true\n"))
for _,n in ipairs({"0","61","3.5","bad"}) do
    assert(not c.parse(d:gsub("InviteMinutes=3","InviteMinutes="..n)))
end
for _,bad in ipairs({{Enabled=1},{ShowCoordinates=0},{BaseStart=0},{BaseStop=50},{BaseStop=101},{PartyStop=49},
    {InviteEnabled="true"},{InviteMinutes=0},{InviteMinutes=61},{InviteMinutes="1"},{InviteMinutes=2.5},
    {PlayerStop=101},{StoneMin=0},{Language='missing'},{LoggingMin=1.1},{LoggingMin=10000}}) do
    assert(not x.apply(bad))
end
assert(#events==0 and c.read(path)==d)
assert(x.apply({Language="en", BaseStop=98, BaseStart=49, TransportEnabled=false}))
assert(events[1].Language=='zh' and x.get().BaseStart==49 and not x.get().TransportEnabled)
assert(c.parse(c.read(path)).BaseStop==98)
assert(c.write(path,"[MoreCleverPals]\nEnabled=true\n"))
assert(not x.poll() and not x.poll() and x.get().BaseStart==49)
assert(not x.apply({BaseStart=61}))
assert(c.write(path,d))
assert(not x.poll() and x.poll())
assert(x.get().BaseStart==50 and x.get().Language=='zh')
assert(not c.write(path, "corrupt","a stale snapshot"))
assert(c.write(path, d:gsub("StoneMin=100","StoneMin=987"),d))
assert(not x.apply({Enabled=false}))
assert(not x.poll() and x.poll() and x.get().StoneMin==987)
assert(x.apply({Enabled=false}))
assert(not c.open(path,log).get().Enabled)
assert(c.write(path,"junk"))
assert(not c.open(path,log).get().Enabled)

-- Loading a pre-coordinate INI preserves existing choices and the original bytes.
local old=c.encode(c.merge(nil,{Language="en",BaseStop=82,FeedBagEnabled=false,StoneMin=149,Debug=true}))
old=old:gsub("ShowCoordinates=true\n",""):gsub("; 在左上角[^\n]*\n","")
assert(c.write(path,old))
local upgraded=c.open(path,log)
assert(upgraded.get().ShowCoordinates and upgraded.get().Enabled and c.read(path)==old)
assert(upgraded.get().Language=="en" and upgraded.get().BaseStop==82 and upgraded.get().StoneMin==149)
assert(upgraded.get().FeedBagEnabled==false and upgraded.get().Debug==true)
assert(not c.parse(old:gsub("StoneMin=149\n","")))
assert(upgraded.apply({ShowCoordinates=false}))
local saved=c.open(path,log).get()
assert(saved.ShowCoordinates==false and saved.FeedBagEnabled==false and saved.StoneMin==149)
assert(c.write(path,old))
assert(not upgraded.poll() and upgraded.poll() and upgraded.get().ShowCoordinates==true)

-- Upgrade a real 0.0.3 shape, with or without the 0.0.3 optional coordinates field.
local before=table.concat({"[MoreCleverPals]","Language=en","Enabled=true","BaseFeedEnabled=true",
    "BaseStart=45","BaseStop=97","FeedBagEnabled=false","PlayerStop=51","PartyStop=77",
    "TransportEnabled=true","StoneMin=182","LoggingMin=59","Debug=false",""},"\n")
for _,suffix in ipairs({"","ShowCoordinates=false\n"}) do
    assert(c.write(path,before..suffix))
    local u=c.open(path,log)
    assert(u.get().ShowCoordinates==(suffix=="") and u.get().UnlockedOnly)
    assert(u.get().InviteEnabled==false and u.get().InviteMinutes==3)
    assert(u.get().OreMin==100 and u.get().Ore2Min==100 and u.get().StoneMin==182)
    assert(u.get().LoggingMin==59 and u.get().BaseStart==45 and u.get().PartyStop==77)
    assert(c.read(path)==before..suffix)
    assert(u.apply({OreMin=77,Ore2Min=198,UnlockedOnly=false}))
    local v=c.open(path,log).get()
    assert(v.OreMin==77 and v.Ore2Min==198 and not v.UnlockedOnly and v.StoneMin==182)
end

-- Pre-0.0.5 INIs keep their current settings. Only an explicit opt-in enables sharing.
local prior=c.encode(c.merge(nil,{Language="en",UnlockedOnly=false,StoneMin=355,OilMin=208}))
prior=prior:gsub("; 允许配套工具[^\n]*\nInviteEnabled=false\n","")
           :gsub("; 在线状态更新间隔[^\n]*\nInviteMinutes=3\n","")
assert(not prior:find("Invite",1,true))
assert(c.write(path,prior))
local upgrade=c.open(path,log)
assert(c.read(path)==prior and upgrade.get().InviteEnabled==false and upgrade.get().InviteMinutes==3)
assert(upgrade.get().Language=="en" and upgrade.get().OilMin==208 and upgrade.get().UnlockedOnly==false)
assert(upgrade.apply({InviteMinutes=1}))
assert(c.parse(c.read(path)).InviteMinutes==1 and upgrade.get().InviteEnabled==false)
assert(upgrade.apply({InviteEnabled=true,InviteMinutes=60}))
local optedIn=c.open(path,log).get()
assert(optedIn.InviteEnabled==true and optedIn.InviteMinutes==60 and optedIn.StoneMin==355)
assert(c.write(path,prior))
assert(not upgrade.poll() and upgrade.poll())
assert(upgrade.get().InviteEnabled==false and upgrade.get().InviteMinutes==3)
assert(c.parse(prior.."InviteMinutes=17\n").InviteEnabled==false)
assert(c.parse(prior.."InviteEnabled=true\n").InviteMinutes==3)
assert(not c.parse(d:gsub("OreMin=100\n","")))
assert(not c.parse(d:gsub("UnlockedOnly=true","UnlockedOnly=1")))
local used={}
for _,spec in ipairs(c.sites) do
    local k=spec.setting
    assert(not used[k] and c.merge()[k]==100)
    used[k]=true
    for _,n in ipairs({0,-1,1.2,10000,"10"}) do assert(not c.merge(nil,{[k]=n})) end
    for _,n in ipairs({1,9999}) do assert(c.parse(c.encode(c.merge(nil,{[k]=n})))[k]==n) end
end

-- Only a pending external edit calls for a retry. A stable invalid file must
-- remain intact until the user fixes it.
local bounded=c.open(path,log)
local savedIni=c.read(path)
local oversized=savedIni..";"..("x"):rep(131072)
assert(c.write(path,oversized,savedIni))
assert(#c.read(path,65537)==65537 and not c.parse(c.read(path,65537)))
assert(not c.write(path,"overwrite",savedIni))
local ok,_,retry=bounded.apply({ShowCoordinates=false})
assert(not ok and retry)
assert(not bounded.poll())
ok,_,retry=bounded.apply({ShowCoordinates=false})
assert(not ok and retry)
assert(not bounded.poll())
ok,_,retry=bounded.apply({ShowCoordinates=false})
assert(not ok and not retry and c.read(path)==oversized)
assert(c.write(path,"",oversized))
assert(c.read(path,1)=="" and not c.write(path,savedIni,false))
assert(not bounded.poll() and not bounded.poll())
assert(c.write(path,savedIni,"") and not bounded.poll())
assert(bounded.apply({ShowCoordinates=false}))

-- A failed swap restores both the original bytes and the in-memory state.
local rename=os.rename
local snapshot=c.read(path)
local tmp,bak=path..".morecleverpals.tmp",path..".morecleverpals.bak"
os.rename=function(from,to)
    if from==tmp and to==path then return nil,"simulated rename failure" end
    return rename(from,to)
end
ok,_,retry=bounded.apply({ShowCoordinates=true})
os.rename=rename
assert(not ok and not retry and not bounded.get().ShowCoordinates)
assert(c.read(path)==snapshot and not c.read(tmp) and not c.read(bak))
assert(bounded.apply({ShowCoordinates=true}) and c.parse(c.read(path)).ShowCoordinates)
