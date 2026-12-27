local Hud=dofile(SCRIPTS.."Coordinates.lua")
local function point(wx,wy,x,y)
    local a,b=Hud.project(wx,wy)
    assert(a==x and b==y,("%s,%s -> %s,%s"):format(wx,wy,a,b))
end
point(-123888,158000,0,0)
point(-293259,38660,-260,-369)
point(-123888-230,158000+229,0,-1)
point(-123888+14*459,158000+629*459,629,14)
point(-123888-1426*459,158000-423*459,-423,-1426)
point(518817,-647509,0,777)
assert(not Hud.project(nil,0) and not Hud.project(0/0,0) and not Hud.project(0,math.huge))

local function valid(o) return not o.dead end
local function obj(fields) fields.IsValid=valid return fields end
local function vec(x,y) return {X=x,Y=y} end
local cfg={Enabled=true,ShowCoordinates=true}
local coords,world=vec(-293259,38660),obj({})
local reads,searches,labels,logs=0,0,{},{}
local pawn=obj({K2_GetActorLocation=function() reads=reads+1 return coords end})
local pc=obj({GetAddress=function() return 41 end,GetDefaultPlayerCharacter=function() return pawn end})
local ctx={get=function() return cfg end,world=function() return world end,
    controller=function() return pc end,log=function(level,msg) logs[#logs+1]=level..msg end}
local debugHosts,layouts={},{}
function FindAllOf(k)
    searches=searches+1
    if k=="WBP_PalDebugInfo_C" then return debugHosts end
    assert(k=="WBP_PalOverallUILayout_C")
    return layouts
end
local cls=obj({})
function StaticFindObject(k) assert(k=="/Script/UMG.TextBlock") return cls end
function FText(t) return t end
local function store(key)
    return function(self,v) self[key]=v end
end
function StaticConstructObject(c,outer)
    assert(c==cls and outer:IsValid())
    local label=obj({Font={},outer=outer,updates=0,
        SetFont=store("Font"),SetVisibility=store("vis"),SetColorAndOpacity=store("color"),
        SetShadowColorAndOpacity=store("shadow"),SetShadowOffset=store("offset"),
        GetParent=function(self) return self.parent end,
        RemoveFromParent=function(self) self.parent=nil end,
        SetText=function(self,t) self.text=t self.updates=self.updates+1 end})
    labels[#labels+1]=label
    return label
end
local function host()
    local panel=obj({IsA=function(_,p) return p=="/Script/UMG.CanvasPanel" end})
    function panel:AddChildToCanvas(label)
        label.parent=self
        label.slot=obj({SetAnchors=store("anchors"),SetAlignment=store("align"),
            SetSize=store("size"),SetPosition=store("pos"),SetZOrder=store("z")})
        return label.slot
    end
    local slot=obj({
        IsA=function(_,p) return p=="/Script/UMG.CanvasPanelSlot" end,
        GetAlignment=function() return vec(0,0) end, GetPosition=function() return vec(6,3) end,
        GetSize=function() return vec(200,40) end, GetAutoSize=function() return true end,
        GetAnchors=function() return {Minimum=vec(0,0),Maximum=vec(0,0)} end})
    local rev=obj({Slot=slot,Text="Win LS v1.1.1",
        GetDesiredSize=function() return vec(150,21) end, GetParent=function() return panel end})
    return obj({WidgetTree=obj({RootWidget=panel}),RevisionText=rev,live=true,
        GetFullName=function() return "WBP_PalDebugInfo_C_0" end,
        GetOwningPlayer=function() return pc end,IsInViewport=function(self) return self.live end,
        GetParent=function() end})
end

local overlay=Hud.new(ctx)
world.dead=true
overlay:tick()
assert(searches==0)
world.dead=false
local template,other,old,live=host(),host(),host(),host()
template.GetFullName=function() return "Default__WBP_PalDebugInfo_C" end
template.GetOwningPlayer=function() error("accessed template") end
other.GetOwningPlayer=function() return obj({GetAddress=function() return 42 end}) end
old.live=false
debugHosts={template,other,old,live}
overlay:tick()
local label=assert(labels[1],table.concat(logs," | "))
assert(label.outer==live.WidgetTree and label.vis==4 and label.text=="X: -260    Y: -369")
assert(label.slot.pos.X==6 and label.slot.pos.Y==26 and label.Font.Size==15)
assert(label.shadow.A>0 and live.RevisionText.Text=="Win LS v1.1.1")
for i=1,20 do overlay:refreshHUD() end
assert(searches==1 and label.updates==1 and #labels==1)
-- Movement, a new character, and a temporary missing pawn.
coords.Y=coords.Y+459
overlay:refreshHUD()
assert(label.text=="X: -259    Y: -369")
local original=pawn
pawn=nil
overlay:refreshHUD()
assert(label.vis==1)
pawn=obj({K2_GetActorLocation=function() return vec(-123888,158000) end})
overlay:tick()
assert(label.vis==4 and label.text=="X: 0    Y: 0")
pawn.K2_GetActorLocation=function() error("transition") end
overlay:refreshHUD()
assert(label.vis==1)
pawn=original
overlay:tick()
assert(label.vis==4 and #labels==1)
for _,option in ipairs({"Enabled","ShowCoordinates"}) do
    cfg[option]=false
    local before=reads
    overlay:refreshHUD()
    overlay:tick()
    assert(label.vis==1 and reads==before)
    cfg[option]=true
    overlay:tick()
    assert(label.vis==4 and #labels==1)
end

live.live=false
local stretch=host()
stretch.RevisionText.Slot.GetAnchors=function() return {Minimum=vec(0,0),Maximum=vec(1,0)} end
debugHosts={live,stretch}
overlay:tick()
assert(label.vis==1 and labels[2].vis==4 and labels[2].slot.pos.Y==24)
assert(labels[2].slot.anchors.Maximum.X==0)
overlay:onWorldChanged()
assert(labels[2].vis==1)
local before=searches
overlay:refreshHUD()
assert(searches==before)
-- Version hidden by another mod, no HUD while streaming, then fallback to game layout.
debugHosts={}
overlay:tick()
for i=1,4 do overlay:tick() end
assert(searches==before+2)
layouts={host()}
overlay:tick()
assert(#labels==3 and labels[3].outer==layouts[1].WidgetTree)
assert(logs[#logs]:find("WBP_PalOverallUILayout_C"))
labels[3].dead=true
overlay:tick()
assert(#labels==4 and labels[4].vis==4)
overlay:stop()
assert(labels[4].vis==1)

-- A stale first result must not prevent a later live HUD from being selected.
local stale,usable=host(),host()
stale.GetOwningPlayer=function() error("retired widget") end
debugHosts,layouts={stale,usable},{}
local recovered=Hud.new(ctx)
recovered:tick()
assert(recovered.label and recovered.label.outer==usable.WidgetTree)
local oldLabel,replacement=recovered.label,host()
usable.GetOwningPlayer=stale.GetOwningPlayer
debugHosts={usable,replacement}
recovered:tick()
assert(oldLabel.vis==1 and recovered.label.outer==replacement.WidgetTree)
recovered:stop()

-- A failed slot setter after AddChildToCanvas must not leave a hidden child
-- behind on each retry.
local broken=host()
debugHosts={broken}
local panel=broken.WidgetTree.RootWidget
local add=panel.AddChildToCanvas
function panel:AddChildToCanvas(child)
    local slot=add(self,child)
    slot.SetPosition=function() error("unsupported layout") end
    return slot
end
local retry=Hud.new(ctx)
retry:tick()
assert(not retry.label and labels[#labels].parent==nil, "orphaned coordinate label")
panel.AddChildToCanvas=add
for i=1,5 do retry:tick() end
assert(retry.label and retry.label.vis==4)
