-- Local, read-only player HUD. Never bind to or change the game's version text.
local Coordinates = {}
Coordinates.__index = Coordinates
local COLLAPSED, PASSIVE = 1, 4

-- Map axes are reversed relative to the UE world axes. The World Tree is
-- outside the northern edge of the main map and has a separate projection.
-- Calibration and test points are documented in docs/coordinates.md.
function Coordinates.project(x,y)
    if type(x)~="number" or type(y)~="number" or
       not (math.abs(x)<1e8 and math.abs(y)<1e8) then return end
    local east,north,units = y-158000,x+123888,459
    if x>349385 and x<=689148 and y>=-818197 and y<=-476399 then
        east,north,units = y+647509,x+517733,1334
    end
    return math.floor(east/units+0.5),math.floor(north/units+0.5)
end

local function valid(o)
    return o and o:IsValid()
end
local function canvas(o)
    return valid(o) and o:IsA("/Script/UMG.CanvasPanel")
end

-- Read the sibling's offset in UMG units. Never copy stretch anchors to
-- a fixed-size slot. A layout that doesn't expose the offset uses a small inset.
local function below(revision)
    local slot=revision.Slot
    if not valid(slot) or not slot:IsA("/Script/UMG.CanvasPanelSlot") then return end
    local anchors=slot:GetAnchors()
    if anchors.Minimum.X~=0 or anchors.Maximum.X~=0 or
       anchors.Minimum.Y~=0 or anchors.Maximum.Y~=0 then return end
    local pos,align,size=slot:GetPosition(),slot:GetAlignment(),slot:GetSize()
    local desired=revision:GetDesiredSize()
    local width,height=size.X,size.Y
    if slot:GetAutoSize() and desired.Y>0 then width,height=desired.X,desired.Y end
    local x=pos.X-align.X*width
    local y=pos.Y-align.Y*height+height+2
    if x>=0 and x<=80 and y>=14 and y<=50 then return math.max(3,x),y end
end

local function active(host,pc)
    if not valid(host) then return false end
    local name=host:GetFullName()
    if name:find("Default__",1,true) or name:find("REINST_",1,true) or
       name:find("SKEL_",1,true) or name:find("TRASHCLASS_",1,true) then return false end
    if not valid(host.WidgetTree) or not valid(host.WidgetTree.RootWidget) then return false end
    local owner=host:GetOwningPlayer()
    if valid(owner) and owner:GetAddress()~=pc:GetAddress() then return false end
    -- IsInViewport only covers top-level widgets. A nested HUD has a live parent.
    return host:IsInViewport() or (valid(owner) and valid(host:GetParent()))
end

local function candidate(host,pc,kind)
    if not active(host,pc) then return end
    if kind=="WBP_PalDebugInfo_C" then
        local revision=host.RevisionText
        local panel=valid(revision) and revision:GetParent()
        if canvas(panel) then
            local ok,x,y=pcall(below,revision)
            if ok and x then return panel,x,y end
            return panel,4,24
        end
    end
    local root=host.WidgetTree.RootWidget
    if canvas(root) then return root,4,24 end
    if kind=="WBP_PalOverallUILayout_C" and canvas(host.CanvasPanel_3) then
        return host.CanvasPanel_3,4,24
    end
end
local function target(pc,kind)
    for _,host in ipairs(FindAllOf(kind) or {}) do
        -- An outgoing widget may be in the same result list as its replacement.
        local ok,panel,x,y=pcall(candidate,host,pc,kind)
        if ok and panel then return host,panel,x,y end
    end
end

local function attach(panel,label,x,y)
    local slot=panel:AddChildToCanvas(label)
    if not valid(slot) then return false end
    slot:SetAnchors({Minimum={X=0,Y=0},Maximum={X=0,Y=0}})
    slot:SetAlignment({X=0,Y=0})
    slot:SetPosition({X=x,Y=y})
    slot:SetSize({X=270,Y=30})
    slot:SetZOrder(5)
    return true
end

local function mount(pc)
    local kind="WBP_PalDebugInfo_C"
    local ok,host,panel,x,y=pcall(target,pc,kind)
    if not ok or not host then
        kind="WBP_PalOverallUILayout_C"
        host,panel,x,y=target(pc,kind)
    end
    if not host then return nil,"waiting for HUD canvas" end
    local cls=StaticFindObject("/Script/UMG.TextBlock")
    if not valid(cls) then return nil,"TextBlock unavailable" end
    local label=StaticConstructObject(cls,host.WidgetTree,0,0,0,nil,false,false,nil)
    if not valid(label) then return nil,"TextBlock creation failed" end
    label:SetVisibility(COLLAPSED)
    local font=label.Font
    font.Size=15
    label:SetFont(font)
    label:SetColorAndOpacity({SpecifiedColor={R=1,G=1,B=1,A=1},ColorUseRule=0})
    label:SetShadowColorAndOpacity({R=0,G=0,B=0,A=0.95})
    label:SetShadowOffset({X=1,Y=1})
    local attached,ready=pcall(attach,panel,label,x,y)
    if not attached or not ready then
        -- AddChildToCanvas can succeed before one of the slot setters fails.
        pcall(function()
            if valid(label) and valid(label:GetParent()) then label:RemoveFromParent() end
        end)
        return nil,"could not configure the coordinate label"
    end
    return label,kind,host
end

function Coordinates.new(ctx)
    return setmetatable({ctx=ctx, retry=0},Coordinates)
end

function Coordinates:hide()
    if self.last and valid(self.label) then self.label:SetVisibility(COLLAPSED) end
    self.last=nil
end

function Coordinates:onWorldChanged()
    -- Hide only our own text. The game owns and releases the old widget tree.
    pcall(self.hide,self)
    self.label,self.host,self.last,self.warn,self.retry=nil,nil,nil,nil,0
end
Coordinates.stop=Coordinates.onWorldChanged

local function readPosition(ctx)
    local cfg,pc=ctx.get(),ctx.controller()
    if not cfg.Enabled or not cfg.ShowCoordinates or not valid(pc) or not valid(ctx.world()) then return end
    local pawn=pc:GetDefaultPlayerCharacter()
    if not valid(pawn) then return end
    local pos=pawn:K2_GetActorLocation()
    if pos then return Coordinates.project(pos.X,pos.Y) end
end

function Coordinates:paint(x,y)
    if not x then self:hide() return end
    local line=("X: %d    Y: %d"):format(x,y)
    if line==self.last then return end
    self.label:SetText(FText(line))
    if not self.last then self.label:SetVisibility(PASSIVE) end
    self.last=line
end

local function attached(self)
    return valid(self.label) and valid(self.label:GetParent()) and active(self.host,self.ctx.controller())
end

-- Discover widgets on the slow tick only, and only while playing.
local function update(self,slow)
    local x,y=readPosition(self.ctx)
    if not x then self:hide() return end
    if not slow then
        if valid(self.label) and valid(self.host) then self:paint(x,y) end
        return
    end
    local ok,live=pcall(attached,self)
    if not ok or not live then
        pcall(self.hide,self)
        self.label,self.host,self.last=nil,nil,nil
        if self.retry>0 then self.retry=self.retry-1 return end
        local ok,label,why,host=pcall(mount,self.ctx.controller())
        if not ok or not label then
            local reason=tostring(ok and why or label)
            if reason~=self.warn then self.ctx.log("WARN","Coordinates: "..reason) end
            self.warn,self.retry=reason,4
            return
        end
        self.label,self.host,self.warn=label,host,nil
        self.ctx.log("INFO","Coordinates: attached to "..why)
    end
    self:paint(x,y)
end

-- Character and widget lifetimes can change independently during respawn.
-- A transient read failure shouldn't disable this module for the entire session.
local function guarded(self,slow)
    local ok,err=pcall(update,self,slow)
    if ok then return end
    pcall(self.hide,self)
    self.last=nil
    if self.warn~=tostring(err) then
        self.warn=tostring(err)
        self.ctx.log("WARN","Coordinates: "..self.warn)
    end
end
function Coordinates:refreshHUD()
    if self.last then guarded(self,false) end
end
function Coordinates:tick()
    guarded(self,true)
end

return Coordinates
