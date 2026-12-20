"""Check the tracker stays compact only while a bag covers it."""

from pathlib import Path

from lupa.lua51 import LuaRuntime

from test_auction_drag import WINDOW_MOCK


def verify_objective_bag_compaction(typography_source, objective_source):
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(r'''
local Frame=getmetatable(UIParent).__index
function Frame:GetFrameLevel() return self.level or 0 end
function Frame:SetFrameLevel(level) self.level=level end
function Frame:SetBackdrop(backdrop) self.backdrop=backdrop end
function Frame:SetBackdropColor(...) self.fill={...} end
function Frame:SetBackdropBorderColor(...) self.border={...} end
function Frame:GetRect() return self.x,self.y,self.width,self.height end
function Frame:GetLeft() return self.x end
function Frame:GetRight() return self.x and self.x+self.width end
function Frame:GetBottom() return self.y end
function Frame:GetTop() return self.y and self.y+self.height end
function Frame:IsVisible() return self:IsShown() and (not self.parent or self.parent:IsVisible()) end
function Frame:IsForbidden() return false end
function Frame:IsProtected() return false end

function hooksecurefunc(object,key,after)
 local original=object[key]
 object[key]=function(...) original(...);after(...) end
end
function InCombatLockdown() return combat end
EditModeManagerFrame={IsEditModeActive=function() return editMode end}
function fire(event,...)
 for _,frame in ipairs(all) do
  if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame,event,...) end
 end
end

local tickers={}
C_Timer={NewTicker=function(interval,callback)
 assert(interval>0)
 local ticker={callback=callback}
 function ticker:Cancel() self.cancelled=true end
 tickers[#tickers+1]=ticker
 return ticker
end}
function tick()
 for _,ticker in ipairs(tickers) do
  if not ticker.cancelled then ticker.callback(ticker) end
 end
end

options={objectives=true,objectivesPanel=true,objectivesHeaders=false}
addon={OptionEnabled=function(key) return options[key] end,OptionValue=function(key) return options[key] end}
local tracker=widget(UIParent)
ObjectiveTrackerFrame=tracker
tracker.NineSlice=widget(tracker)
tracker.NineSlice.x,tracker.NineSlice.y=900,350
tracker.NineSlice.width,tracker.NineSlice.height,tracker.NineSlice.scale=200,350,.8
tracker.NineSlice:SetAlpha(.7)
tracker.Header=widget(tracker)
tracker.Header.MinimizeButton=widget(tracker.Header)
tracker.Header.MinimizeButton:SetScript('OnClick',function() end)
tracker:SetPoint('TOPRIGHT',UIParent,'TOPRIGHT',-120,-80)
local function noNativeLayout() error('compaction tried to change the native layout') end
tracker.SetCollapsed=noNativeLayout
tracker.MarkDirty=noNativeLayout
tracker.SetPoint=noNativeLayout
tracker.ClearAllPoints=noNativeLayout
tracker.SetHeight=noNativeLayout
tracker.SetSize=noNativeLayout
tracker.SetWidth=noNativeLayout
function tracker:IsCollapsed() return self.collapsed==true end
function tracker:SetBackgroundAlpha(alpha) self.NineSlice:SetAlpha(alpha) end

local function makeModule(active)
 local module=widget(tracker)
 module.displayable=active
 module:SetShown(active)
 function module:IsDisplayable() return self.displayable end
 function module:GetContentsHeight() return self.displayable and 100 or 0 end
 function module:EnumerateActiveBlocks() end
 function module:Show()
  assert(not combat or native,'compaction restored a native module in combat')
  Frame.Show(self)
 end
 function module:Hide()
  assert(not combat or native,'compaction hid a native module in combat')
  Frame.Hide(self)
 end
 return module
end
questModule,worldModule,otherModule=makeModule(true),makeModule(true),makeModule(false)
tracker.modules={questModule,worldModule,otherModule}
function tracker:Update()
 assert(native,'compaction invoked the native tracker update')
 for _,module in ipairs(self.modules) do module:SetShown(module.displayable and not self.collapsed) end
end
function stockUpdate()
 native=true
 tracker:Update()
 native=false
end

-- In local coordinates the combined bag is entirely to the right of the
-- tracker. Their different effective scales cause an overlap onscreen.
local function makeBag(x,y,w,h,scale)
 local bag=widget(UIParent)
 bag.x,bag.y,bag.width,bag.height,bag.scale=x,y,w,h,scale
 bag:Hide()
 return bag
end
ContainerFrameCombinedBags=makeBag(1124,140,150,380,.64)
ContainerFrame1=makeBag(900,180,200,170,.8)
ContainerFrame2=makeBag(894,180,200,174,.8)
NUM_CONTAINER_FRAMES=7
''')
    addon = lua.globals().addon
    lua.execute(typography_source, "DakUnitFrames", addon)
    lua.execute(objective_source, "DakUnitFrames", addon)
    lua.execute(r'''
local tracker=ObjectiveTrackerFrame
local header=tracker.Header
local originalClick=header.MinimizeButton.scripts.OnClick
local combined,touching,split=ContainerFrameCombinedBags,ContainerFrame1,ContainerFrame2
addon.InitializeObjectives()

local panel
for _,frame in ipairs(all) do
 if frame.parent==tracker and frame.backdrop then panel=frame end
end
assert(panel and panel:IsShown(), 'there must be a Dak tracker panel to compact')

local function assertExpanded()
 assert(questModule:IsShown() and worldModule:IsShown() and not otherModule:IsShown(),
  'only the originally visible modules should be displayed')
 assert(panel:IsShown() and header:IsShown(), 'the tracker panel and header should be visible')
end
local function assertCompact()
 assert(not questModule:IsShown() and not worldModule:IsShown() and not otherModule:IsShown(),
  'overlapping bags should hide the tracker details')
 assert(not panel:IsShown() and header:IsShown(), 'the compact tracker should retain only its header')
 assert(header.MinimizeButton.scripts.OnClick==originalClick and not tracker:IsCollapsed(),
  'compaction took ownership of the native minimize button or its state')
end

assertExpanded()
touching:Show()
tick()
assertExpanded()
combined:Show()
tick()
assertCompact()

stockUpdate()
tick()
assertCompact()
split:Show()
combined:Hide()
tick()
assertCompact()
split:Hide()
tick()
assertExpanded()
touching:Hide()

combat=true
split:Show()
tick()
assertExpanded()
combat=false
fire('PLAYER_REGEN_ENABLED')
tick()
assertCompact()

-- A native manual collapse during compaction should stay collapsed.
tracker.collapsed=true
stockUpdate()
split:Hide()
tick()
assert(tracker:IsCollapsed() and not questModule:IsShown() and not worldModule:IsShown())
tracker.collapsed=false
stockUpdate()
tick()
assertExpanded()

combined:Show()
tick()
assertCompact()
worldModule.displayable=false
stockUpdate()
tick()
combined:Hide()
tick()
assert(questModule:IsShown() and not worldModule:IsShown(), 'a native hidden module was incorrectly restored')
worldModule.displayable=true
stockUpdate()
assertExpanded()

combined:Show()
worldModule.slideInfo={}
tick()
assert(worldModule:IsShown() and not questModule:IsShown(), 'compaction interrupted a native slide')
worldModule.slideInfo=nil
tick()
assertCompact()

editMode=true
tick()
assertExpanded()
editMode=false
tick()
assertCompact()

options.objectivesCompactWithBags=false
addon.RefreshObjectives()
tick()
assertExpanded()
options.objectivesCompactWithBags=true
addon.RefreshObjectives()
tick()
assertCompact()
options.objectives=false
addon.RefreshObjectives()
tick()
assert(questModule:IsShown() and worldModule:IsShown() and not otherModule:IsShown(),
 'disabling the tracker skin stranded native tracker details')
assert(not panel:IsShown() and tracker.NineSlice:GetAlpha()==.7)
assert(header.MinimizeButton.scripts.OnClick==originalClick)
''')
    print("PASS: bag overlap compacts only tracker details and restores the native view safely")


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_objective_bag_compaction(*(root.joinpath(name).read_text() for name in ("Typography.lua", "Objectives.lua")))
