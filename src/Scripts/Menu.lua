-- UE4SS/DarnMenu bridge. MoreCleverPals.ini remains authoritative.
-- No external Lua settings file is ever executed by MoreCleverPals.
local import = ...
local Config = import("Config")
local defaults = Config.merge()
local Menu = {}
Menu.__index = Menu

function Menu.schema(language, visible)
    local function tr(chinese, english)
        if language == "en" then return english end
        return chinese
    end
    local function toggle(key, label, help)
        return {path=key, label=label, kind="bool", help=help, live=true}
    end
    local function number(key, label, min, max, help)
        return {path=key, label=label, kind="number", integer=true,
            min=min, max=max, step=1, help=help, live=true}
    end
    local function section(title, options) return {title=title, options=options} end
    local stockHelp = tr("各设施独立计数。设为 1 可取消起搬限制。此设置不影响单次搬运量。",
                         "Each site counts its own stock. Set to 1 to remove the minimum. Carrying capacity stays unchanged.")
    local feedHelp = tr("设为 50 时沿用游戏默认行为。高于 50 时从饲料袋补充食物，最后一份可能使饱食度超过目标。",
                        "Set to 50 for normal feeding. Higher targets use extra servings from the feed bag. The last serving may exceed the target.")
    local hauling = {
        toggle("TransportEnabled", tr("启用起搬数量", "Use collection minimums"),
            tr("按设施设置开始搬运的库存量。", "Set how much each site must store before hauling starts.")),
    }
    for _,site in ipairs(Config.sites) do
        if not visible or visible[site.setting] then
            hauling[#hauling+1] = number(site.setting, tr(site.zh.."起搬数量", site.en.." minimum"),
                1, 9999, stockHelp)
        end
    end
    local page = {
        schemaVersion=4, tab="MoreCleverPals", order=100,
        target="MoreCleverPals_user", live=true, defaults={},
        note=tr("点击“应用”后，退出整个 Esc 菜单并返回游戏。稍后重新打开菜单即可刷新语言和设施列表。",
                "Click Apply and close the Esc menu. Resume play briefly, then reopen the menu to refresh the language and site list."),
        sections={
            section(tr("常规", "General"), {
                {path="Language", label="语言 / Language", kind="enum", live=true,
                 values={{value="zh",label="简体中文"},{value="en",label="English"}},
                 help=tr("仅切换此模组的设置页面。", "Only changes this mod’s settings page.")},
                toggle("Enabled", tr("启用模组", "Enable MoreCleverPals"),
                    tr("保留以下设置，统一暂停或恢复模组功能。",
                       "Pause or resume all features without losing your settings.")),
                toggle("ShowCoordinates", tr("显示坐标", "Show coordinates"),
                    tr("在屏幕左上角显示当前位置的地图坐标。",
                       "Show your current map coordinates in the upper-left corner.")),
                toggle("UnlockedOnly", tr("仅管理已解锁设施", "Unlocked sites only"),
                    tr("隐藏并跳过未解锁的设施。联机以房主的科技为准。关闭后可管理全部设施。",
                       "Hide and skip locked sites. Co-op uses the host's unlocks. Turn off to manage all sites.")),
            }),
            section(tr("据点帕鲁进食", "Base meals"), {
                toggle("BaseFeedEnabled", tr("管理据点进食", "Manage base meals"),
                    tr("使用据点饲料箱里的食物。", "Uses food from the base feed box.")),
                number("BaseStart", tr("开始进食 (%)", "Start eating (%)"), 1, 99,
                    tr("饱食度降至此值时，帕鲁会前往进食。此值须低于停止进食的设定值。",
                       "Pals seek food at this hunger level. Set it below the stop threshold.")),
                number("BaseStop", tr("停止进食 (%)", "Stop eating (%)"), 2, 100,
                    tr("此值须高于开始进食的设定值，否则本次更改不会生效。",
                       "Set this above the start threshold. Otherwise, the changes will not take effect.")),
            }),
            section(tr("随身饲料袋", "Feed bag"), {
                toggle("FeedBagEnabled", tr("管理自动进食", "Manage automatic meals"),
                    tr("玩家和队伍帕鲁分别设置。", "Choose separate targets for yourself and your party.")),
                number("PlayerStop", tr("玩家吃到 (%)", "Player target (%)"), 50, 100, feedHelp),
                number("PartyStop", tr("队伍帕鲁吃到 (%)", "Party Pal target (%)"), 50, 100, feedHelp),
            }),
            section(tr("分批搬运", "Batch hauling"), hauling),
            section(tr("邀请码分享", "Invite code sharing"), {
                toggle("InviteEnabled", tr("允许读取邀请码", "Allow invite code access"),
                    tr("允许配套工具读取房主的邀请码。请在工具中设置房间口令，并使用 GitHub CLI 或令牌授权。",
                       "Allow the companion app to read the host's invite code. Set a room PIN and use GitHub CLI or a token in the app.")),
                number("InviteMinutes", tr("在线状态更新间隔（分钟）", "Keepalive interval (minutes)"), 1, 60,
                    tr("工具按此间隔更新在线状态。邀请码更换后会尽快上传，无需等待下次更新。",
                       "The app refreshes online status at this interval. New invite codes upload as soon as possible.")),
            }),
            section(tr("诊断", "Diagnostics"), {
                toggle("Debug", tr("详细日志", "Detailed logging"),
                    tr("开启后将诊断信息写入 UE4SS.log，便于排查问题。",
                       "Write additional diagnostic information to UE4SS.log for troubleshooting.")),
            }),
        },
    }
    -- Restore Defaults submits every key in this map, even without a control.
    for _,group in ipairs(page.sections) do
        for _,opt in ipairs(group.options) do page.defaults[opt.path]=defaults[opt.path] end
    end
    return page
end

-- Deterministic Lua table literals. Arrays keep their order, keys are internal constants.
local function encode(v)
    if type(v) == "string" then return string.format("%q", v) end
    if type(v) ~= "table" then return tostring(v) end
    local lines, keys = {}, {}
    for i, value in ipairs(v) do lines[i] = encode(value) end
    for k in pairs(v) do if type(k)=="string" then keys[#keys+1]=k end end
    table.sort(keys)
    for _, k in ipairs(keys) do lines[#lines+1] = k .. " = " .. encode(v[k]) end
    return "{\n" .. table.concat(lines, ",\n") .. "\n}"
end

-- Read the two simple data shapes we share with DarnMenu: an array of page
-- identifiers and a flat map of our settings. Refuse expressions or nested tables.
local function parse(text, index)
    local i = text:sub(1,3)=="\239\187\191" and 4 or 1
    local function skip()
        while true do
            i = text:match("^%s*()", i)
            local eq = text:match("^%-%-%[(=*)%[",i)
            local after
            if eq then
                local _,last = text:find("]"..eq.."]", i+4+#eq, true)
                -- An unfinished block comment must never swallow the trailing table.
                if not last then return end
                after = last+1
            else
                after = text:match("^%-%-[^\n]*()", i)
            end
            if not after then return end
            i = after
        end
    end
    local function match(pattern)
        skip()
        local value, nextPos = text:match("^(" .. pattern .. ")()", i)
        if nextPos then i = nextPos end
        return value
    end
    local function quoted()
        local s = match('"[^"\\\r\n]+"') or match("'[^'\\\r\n]+'")
        if s then return s:sub(2,-2) end
    end
    if not match("return") or not match("{") then return nil end
    local t, comma, explicitKeys = {}, false, nil
    while true do
        skip()
        if text:sub(i,i)=="}" then
            local endPos = i
            i = i+1
            match(";")
            skip()
            if i <= #text then return nil end
            return t, endPos, comma, explicitKeys
        end
        if not comma and next(t) then return nil end
        local key, value
        if index then
            key = #t + 1
            local explicit = match("%[") ~= nil
            if explicitKeys~=nil and explicitKeys~=explicit then return nil end
            explicitKeys = explicit
            if explicit then
                if tonumber(match("%d+"))~=key or not match("%]") or not match("=") then return nil end
            end
            value = quoted()
            if not value then return nil end
        else
            if match("%[") then
                key = quoted()
                if not match("%]") then return nil end
            else
                key = match("[%a_][%w_]*")
            end
            if not key or defaults[key]==nil or t[key]~=nil or not match("=") then return nil end
            if match("true") then value=true
            elseif match("false") then value=false
            else value=quoted() or tonumber(match("%d+%.?%d*")) end
            if type(value)~=type(defaults[key]) then return nil end
        end
        t[key] = value
        comma = match("[,;]") ~= nil
    end
end

local function read(path)
    local f, message, code = io.open(path, "rb")
    if not f then
        if code == 2 then return nil end
        return nil, message or "open failed"
    end
    local data = f:read(262145)
    f:close()
    if not data or #data>262144 then return nil, "empty or oversized file" end
    return data
end

local function put(ctx, path, text, last)
    local old, err = read(path)
    if err then return false, err end
    -- DarnMenu saved an edit that tick() has not yet read.
    if last and old and old~=last then return true, nil, true end
    if old == text then return true end
    return ctx.write(path, text, old or false)
end

function Menu.new(ctx)
    return setmetatable({ctx=ctx}, Menu)
end

local function visibleSites(ctx)
    if ctx.access then return ctx.access:visible() end
end

function Menu:refreshPage(visible)
    local lang = self.ctx.get().Language
    local parts = {lang}
    for _,site in ipairs(Config.sites) do
        if not visible or visible[site.setting] then parts[#parts+1]=site.setting end
    end
    local signature = table.concat(parts,"|")
    if self.signature==signature then return true end
    local text = "return " .. encode(Menu.schema(lang,visible)) .. "\n"
    local ok, err = put(self.ctx, self.page, text)
    if ok then self.signature=signature end
    return ok, err
end

function Menu:mirror()
    local ctx, cfg = self.ctx, self.ctx.get()
    local ready, reason = self:refreshPage(visibleSites(ctx))
    if not ready then return false, reason end
    -- The editable file always contains every site, including hidden ones.
    local user = {}
    for k, v in pairs(defaults) do
        if cfg[k] == nil then user[k] = v else user[k] = cfg[k] end
    end
    local raw = "return " .. encode(user) .. "\n"
    local ok, err, pending = put(ctx, self.user, raw, self.last)
    if not ok then return false, err end
    if not pending then self.last, self.mirrored = raw, user end
    return true
end

function Menu:register()
    local old, err = read(self.index)
    if err then return false, err end
    if not old then
        if read(self.index..".bak") or read(self.index..".tmp") then
            return false, "index missing but a recovery copy exists"
        end
        return self.ctx.write(self.index, 'return { "MoreCleverPals" }\n', false)
    end
    local names, pos, comma, explicitKeys = parse(old, true)
    if not names then return false, "unknown shared index format, left untouched" end
    for _, name in ipairs(names) do if name:lower()=="morecleverpals" then return true end end
    local divider = (#names==0 or comma) and "" or ","
    local key = explicitKeys and string.format("[%d] = ", #names+1) or ""
    local patched = old:sub(1,pos-1) .. divider .. '\n    ' .. key .. '"MoreCleverPals",\n' .. old:sub(pos)
    return self.ctx.write(self.index, patched, old)
end

function Menu:start()
    self.stopped, self.active, self.checkIn, self.signature = false, false, 30, nil
    local root, sep = self.ctx.dir:match("^(.*[\\/])[^\\/]+[\\/]Scripts([\\/])$")
    if not root then
        self.ctx.log("WARN", "Cannot locate UE4SS Mods directory. INI controls remain available.")
        return
    end
    local installed = io.open(root .. "DarnMenu" .. sep .. "Scripts" .. sep .. "main.lua", "rb")
    if not installed then
        if self.status~="missing" then
            self.ctx.log("WARN", "DarnMenu required. Install and enable it. INI controls remain available.")
            self.status = "missing"
        end
        return
    end
    installed:close()
    local shared = root .. "shared" .. sep
    self.user = shared .. "MoreCleverPals_user.lua"
    self.page = shared .. "DarnMenu_schema_MoreCleverPals.lua"
    self.index = shared .. "DarnMenu_schema_index.lua"
    local ok, err = self:mirror()
    if ok then ok,err=self:register() end
    self.active = ok
    if ok then
        self.ctx.log("INFO", "MoreCleverPals settings registered for DarnMenu.")
        self.status = "active"
    elseif self.status ~= tostring(err) then
        self.ctx.log("WARN", "DarnMenu unavailable, use INI. " .. tostring(err))
        self.status = tostring(err)
    end
end

function Menu:onConfigChanged()
    if not self.active then return end
    local ok, err = self:mirror()
    if not ok then
        self.active = false
        self.ctx.log("WARN", "DarnMenu sync paused. " .. tostring(err))
    end
end

function Menu:tick()
    if self.stopped then return end
    self.checkIn = (self.checkIn or 1)-1
    if self.checkIn<=0 then
        self.checkIn = 30
        -- A late DarnMenu install, a pruned index, or an update which rebuilt shared/.
        if not self.active or not read(self.page) or not read(self.user) then
            self:start()
            return
        end
        local ok, err = self:register()
        if not ok and self.status~=tostring(err) then
            self.ctx.log("WARN", "DarnMenu index check skipped. " .. tostring(err))
            self.status = tostring(err)
        elseif ok then self.status="active" end
    end
    if not self.active then return end
    local visible=visibleSites(self.ctx)
    local ready, reason=self:refreshPage(visible)
    if not ready then
        self.active=false
        self.ctx.log("WARN", "DarnMenu page refresh paused. "..tostring(reason))
        return
    end
    local raw = read(self.user)
    if not raw or raw == self.last then return end
    local patch = parse(raw, false)
    if not patch or not next(patch) then
        self.last = raw
        self.ctx.log("WARN", "Ignored malformed DarnMenu values. INI unchanged.")
        return
    end
    local previous = self.last
    self.last = raw
    -- An older Esc instance can still submit defaults for now-hidden sites.
    if visible then
        for _,site in ipairs(Config.sites) do
            if not visible[site.setting] then patch[site.setting]=nil end
        end
    end
    -- Keep unrelated pending edits. An independent INI change wins a conflict.
    local cfg = self.ctx.get()
    local edits = {}
    for name, value in pairs(patch) do
        if value~=cfg[name] and (not self.mirrored or cfg[name]==self.mirrored[name]) then
            edits[name]=value
        end
    end
    if next(edits) then
        local ok, err, retry = self.ctx.apply(edits)
        if not ok and retry then
            -- Re-read the pending menu save against the next stable INI.
            self.last=previous
            return
        end
        if not ok then self.ctx.log("WARN", "DarnMenu update rejected. " .. tostring(err)) end
    end
    -- Restore hidden or rejected values even if no setting was applied.
    if self.last==raw then self:onConfigChanged() end
end

function Menu:stop()
    self.stopped, self.active = true, false
end

return Menu
