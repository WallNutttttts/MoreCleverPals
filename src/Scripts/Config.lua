-- Only a data file is read. No INI entry is evaluated as Lua.
local C = {}
local INI_LIMIT = 65536
-- One ordered catalog for the INI, translated menu, unlock checks and production.
-- Building IDs and technology row names are distinct, even for the two log sites.
C.sites = {
    {setting="LoggingMin", id="StationDeforest2", product="Wood", tech="Product_StationDeforest", zh="伐木场", en="Logging Site"},
    {setting="StoneMin", id="StonePit", product="Stone", tech="Product_StonePit", zh="采石场", en="Stone Pit"},
    {setting="OreMin", id="CopperPit", product="CopperOre", tech="Product_CopperPit", zh="金属采矿场", en="Ore Mining Site"},
    {setting="Ore2Min", id="CopperPit_2", product="CopperOre", tech="Product_CopperPit_2", zh="金属采矿场Ⅱ", en="Ore Mining Site II"},
    {setting="CoalMin", id="CoalPit", product="Coal", tech="Product_CoalPit", zh="石炭采矿场", en="Coal Quarry"},
    {setting="Logging2Min", id="StationDeforest3", product="Wood_Fine", tech="Product_StationDeforest2", zh="伐木场Ⅱ", en="Logging Site II"},
    {setting="SulfurMin", id="SulfurPit", product="Sulfur", tech="Product_SulfurPit", zh="硫磺采矿场", en="Sulfur Quarry"},
    {setting="OilMin", id="OilPump", product="CrudeOil", tech="OilPump", zh="原油提炼机", en="Crude Oil Extractor"},
    {setting="HighPressureOilMin", id="OilPump02", product="CrudeOil", tech="OilPump02", zh="高压型原油提炼机", en="High-Pressure Oil Extractor"},
    {setting="QuartzMin", id="QuartzPit", product="Quartz", tech="Product_QuartzPit", zh="纯水晶采矿场", en="Pure Quartz Quarry"},
    {setting="HexoliteMin", id="CrystalPit", product="RainbowCrystal", tech="CrystalPit", zh="六棱晶矿采矿场", en="Hexolite Quartz Quarry"},
    {setting="CoralumMin", id="ManganesePit_2", product="ManganeseOre", tech="ManganesePit_2", zh="珊瑚采矿场", en="Coralum Quarry"},
    {setting="SoraliteMin", id="SkyIslandOrePit", product="SkyIslandOre", tech="SkyIslandOrePit", zh="烈阳金属采矿场", en="Soralite Quarry"},
    {setting="SynthesizerMin", id="AncientMultiProduct", multi=true, tech="AncientMultiProduct", zh="古代文明物质生成器", en="Ancient Material Synthesizer"},
}
local order = {
    "Language","Enabled","ShowCoordinates","BaseFeedEnabled","BaseStart","BaseStop","FeedBagEnabled",
    "PlayerStop","PartyStop","TransportEnabled","UnlockedOnly"
}
local defaults = {
    Language="zh", Enabled=true, ShowCoordinates=true, BaseFeedEnabled=true, BaseStart=50, BaseStop=90,
    FeedBagEnabled=true, PlayerStop=90, PartyStop=90,
    TransportEnabled=true, UnlockedOnly=true, InviteEnabled=false, InviteMinutes=3, Debug=false
}
local ranges = {
    BaseStart={1,99}, BaseStop={2,100}, PlayerStop={50,100}, PartyStop={50,100},
    InviteMinutes={1,60},
}
local comments = {
    Language="zh 中文 / en English",
    ShowCoordinates="在左上角显示地图坐标 / Show map coordinates in the upper-left corner",
    BaseFeedEnabled="据点帕鲁停止进食的饱食度须高于开始值 / Base meals require a higher stop threshold than start threshold",
    FeedBagEnabled="饲料袋的目标值设为 50 时沿用游戏默认行为 / Set a feed bag target to 50 for normal feeding",
    TransportEnabled="各设施独立计算库存，单位为件 / Each facility counts its own stock in items",
    UnlockedOnly="仅显示和管理已解锁设施 / Show and manage unlocked sites only",
    InviteEnabled="允许配套工具读取房主邀请码 / Allow the companion app to read the host's invite code",
    InviteMinutes="在线状态更新间隔（分钟），邀请码变更后尽快上传 / Online status interval in minutes. New codes upload promptly.",
    Debug="排查问题时开启 / Enable for diagnostics"
}
for _,site in ipairs(C.sites) do
    order[#order+1]=site.setting
    defaults[site.setting]=100
    ranges[site.setting]={1,9999}
    comments[site.setting]=site.zh.." / "..site.en
end
order[#order+1]="InviteEnabled"
order[#order+1]="InviteMinutes"
order[#order+1]="Debug"
function C.merge(source, patch)
    local result = {}
    for name, v in pairs(source or defaults) do result[name]=v end
    for name, v in pairs(patch or {}) do
        local range = ranges[name]
        if defaults[name] == nil then return nil, "Unknown setting "..tostring(name) end
        if type(v) ~= type(defaults[name]) then return nil, "Wrong type for "..name end
        if range and (v%1 ~= 0 or v<range[1] or v>range[2]) then
            return nil, name.." must be "..range[1]..".."..range[2]
        end
        if name == "Language" and v ~= "zh" and v ~= "en" then return nil, "Language must be zh or en" end
        result[name] = v
    end
    if result.BaseStart >= result.BaseStop then return nil, "BaseStart must be lower than BaseStop" end
    return result
end

function C.parse(data)
    if type(data) ~= "string" or #data>INI_LIMIT then return nil,"Expected a small text file" end
    local values, section = {}, false
    for line in data:gsub("^\239\187\191",""):gmatch("[^\r\n]+") do
        line = line:match("^%s*(.-)%s*$")
        if line == "[MoreCleverPals]" and not section then
            section=true
        elseif line ~= "" and not line:match("^[;#]") then
            local k,v=line:match("^([%w_]+)%s*=%s*([^%s;#]+)%s*$")
            if not k or not section then return nil,"Malformed INI or missing [MoreCleverPals]" end
            if values[k] ~= nil then return nil,"Duplicate setting "..k end
            if ranges[k] then
                v=tonumber(v)
                if not v then return nil,"Bad number for "..k end
            elseif type(defaults[k])=="boolean" then
                if v:lower() ~= "true" and v:lower() ~= "false" then return nil,"Invalid boolean "..k end
                v = v:lower()=="true"
            end
            values[k]=v
        end
    end
    -- Preserve older files byte for byte until the next save. Sharing is opt-in.
    if values.ShowCoordinates==nil then values.ShowCoordinates=defaults.ShowCoordinates end
    if values.InviteEnabled==nil then values.InviteEnabled=defaults.InviteEnabled end
    if values.InviteMinutes==nil then values.InviteMinutes=defaults.InviteMinutes end
    -- Don't silently reset one missing threshold in a partially written newer INI.
    local legacy=values.UnlockedOnly==nil
    for i=3,#C.sites do
        if values[C.sites[i].setting]~=nil then legacy=false break end
    end
    if legacy then
        values.UnlockedOnly=defaults.UnlockedOnly
        for i=3,#C.sites do
            local k=C.sites[i].setting
            values[k]=defaults[k]
        end
    end
    for _,k in ipairs(order) do
        if values[k]==nil then return nil,"Missing setting "..k end
    end
    return C.merge(nil,values)
end

function C.encode(t)
    local lines={"; MoreCleverPals | UTF-8", "[MoreCleverPals]"}
    for _,name in ipairs(order) do
        if comments[name] then lines[#lines+1]="; "..comments[name] end
        lines[#lines+1]=name.."="..tostring(t[name])
    end
    return table.concat(lines,"\n").."\n"
end

function C.read(path, limit)
    local f, err, code=io.open(path,"rb")
    if not f then return nil,err,code end
    local s, reason = f:read(limit or "*a")
    f:close()
    -- A bounded read at EOF returns nil even for an existing empty file.
    if not s and not reason then s="" end
    return s, reason
end
local function store(path, data)
    local f, err=io.open(path,"wb")
    if not f then return false,err end
    local ok, reason=f:write(data)
    local closed, closeErr=f:close()
    if not ok or not closed or C.read(path,#data+1)~=data then
        return false,reason or closeErr or "File verification failed"
    end
    return true
end

-- Compare-and-replace. On Windows rename cannot replace an existing destination.
-- Only touch this mod's own staging files. Keep a recoverable copy on failed swap.
function C.write(path,data,expected)
    -- One extra byte detects a longer file without loading an unrelated edit.
    local limit=type(expected)=="string" and #expected+1 or (expected==false and 1 or nil)
    local old,err,code=C.read(path,limit)
    if not old and (code~=2 and err) then return false,err end
    if (expected==false and old~=nil) or (type(expected)=="string" and old~=expected) then
        return false,"File changed, please retry"
    end
    if old==data then return true end
    if not os or not os.rename or not os.remove then
        local ok, why=store(path,data)
        if not ok and old then store(path,old) end
        return ok,why
    end
    local tmp,backup = path..".morecleverpals.tmp",path..".morecleverpals.bak"
    if not old and C.read(backup,1) then return false,"Check recovery file "..backup end
    local ok,why=store(tmp,data)
    if not ok then return false,why end
    if C.read(path,old and #old+1 or 1)~=old then os.remove(tmp) return false,"Concurrent edit" end
    if old then
        if C.read(backup,1) then os.remove(tmp) return false,"Check recovery file "..backup end
        ok,why=os.rename(path,backup)
        if not ok then os.remove(tmp) return false,why end
    end
    ok,why=os.rename(tmp,path)
    if not ok then
        if old then os.rename(backup,path) end
        os.remove(tmp)
        return false,why
    end
    if C.read(path,#data+1)~=data then return false,"Verify file "..path end
    if old then os.remove(backup) end
    return true
end

function C.open(path, log, changed)
    local live, current, lastRejected, observed, pending = C.merge(), nil, nil, nil, nil
    local externalInvalid = false
    local function commit(v,s)
        local prev=live
        current, live, observed, pending, lastRejected,externalInvalid=s,v,s,nil,nil,false
        if changed then changed(prev) end
    end
    local function load(data)
        local nextConfig,why=C.parse(data)
        if not nextConfig then
            if lastRejected~=why then log("WARN","INI rejected: "..why) end
            lastRejected,externalInvalid=why,true
            return false
        end
        commit(nextConfig,data)
        return true
    end
    local first,reason,code = C.read(path,INI_LIMIT+1)
    if first then
        if not load(first) then live.Enabled=false end
    elseif code==2 then
        local value=C.encode(live)
        local ok,why=C.write(path,value,false)
        if ok then current,observed=value,value
        else log("ERROR","Cannot initialize INI: "..tostring(why)) live.Enabled=false end
    else
        log("ERROR","INI read failure: "..tostring(reason))
        live.Enabled=false
    end
    local function poll()
        local value=C.read(path,INI_LIMIT+1)
        if not value or value==current then
            pending=nil
            if value==current and current then observed,externalInvalid=current,false end
            return false
        end
        if value==observed then pending=nil return false end
        -- Accept only two consecutive identical snapshots during editing.
        if value~=pending then pending=value return false end
        pending,observed=nil,value
        return load(value)
    end
    local function apply(patch)
        -- The menu can be saved between our two INI polls. Let the caller keep
        -- that edit pending until the incoming INI has been accepted or rejected.
        if pending then return false,"Waiting for the INI edit to finish",true end
        if externalInvalid or not current then return false,"Correct the INI before saving from the menu" end
        local nextConfig,why=C.merge(live,patch)
        if not nextConfig then return false,why end
        local data=C.encode(nextConfig)
        local ok,problem=C.write(path,data,current)
        if not ok then
            local latest=C.read(path,INI_LIMIT+1)
            return false,problem,latest~=nil and latest~=current
        end
        if data~=current then commit(nextConfig,data) end
        return true
    end
    return { get=function() return live end, poll=poll, apply=apply }
end
return C
