"""Verify the Forever minimap skin and projection geometry against native frames."""

from pathlib import Path

from lupa.lua51 import LuaRuntime
from test_taxi_timer import TAXI_NATIVE_MOCK


def _load_minimap(minimap_source, typography_source):
    lua = LuaRuntime()
    lua.execute(r'''
local methods={}
local function noop() end
local mt={__index=function(_,key)
 return methods[key] or ((key:match('^Set') or key:match('^Register') or key=='Hide'
    or key=='HookScript' or key=='ClearAllPoints' or key=='EnableMouse') and noop or nil)
end}
local frames={}
allMinimapTestFrames=frames
function CreateFrame(kind,name,parent)
 local frame=setmetatable({kind=kind,parent=parent,width=64,height=24,alpha=1,level=2,events={},scripts={},hooks={}},mt)
 if name then _G[name]=frame end
 frames[#frames+1]=frame
 return frame
end
function methods:CreateTexture() return CreateFrame('Texture',nil,self) end
function methods:CreateFontString() return CreateFrame('FontString',nil,self) end
function methods:GetParent() return self.parent end
function methods:SetSize(w,h) self.width,self.height=w,h end
function methods:SetHeight(h) self.height=h end
function methods:SetWidth(w) self.width=w end
function methods:GetHeight() return self.height end
function methods:GetWidth() return self.width end
function methods:GetSize() return self.width,self.height end
function methods:GetEffectiveScale() return 1 end
function methods:GetFrameLevel() return self.level end
function methods:SetFrameLevel(n) self.level=n end
function methods:IsShown() return self.shown~=false end
function methods:SetShown(shown)
 if self:IsShown()==shown then return end
 self.shown=shown
 local event=shown and 'OnShow' or 'OnHide'
 if self.scripts[event] then self.scripts[event](self) end
 for _,callback in ipairs(self.hooks[event] or {}) do callback(self) end
end
function methods:Show() self:SetShown(true) end
function methods:Hide() self:SetShown(false) end
function methods:GetCenter() return 960,540 end
function methods:GetNumPoints() return 0 end
function methods:ClearAllPoints() self.point=nil end
function methods:SetPoint(...) self.point={...} end
function methods:SetAlpha(alpha) self.alpha=alpha end
function methods:GetAlpha() return self.alpha end
function methods:EnableMouse(enabled) self.mouse=enabled end
function methods:IsMouseEnabled() return self.mouse~=false end
function methods:SetScript(key,callback) self.scripts[key]=callback end
function methods:HookScript(key,callback)
 self.hooks[key]=self.hooks[key] or {}
 table.insert(self.hooks[key],callback)
end
function methods:RegisterEvent(event) self.events[event]=true end
function methods:SetBackdropBorderColor(...) self.border={...} end
function methods:GetFont() return self.font or 'Fonts\\FRIZQT__.TTF',12,'' end
function methods:SetFont(font,size) self.font,self.fontSize=font,size end
function methods:SetText(value) self.text=value end
function methods:SetFormattedText(format,...) self:SetText(format:format(...)) end
function methods:SetWordWrap(enabled) self.wordWrap=enabled end
function methods:GetUnboundedStringWidth() return #(self.text or '')*(self.fontSize or 11)*.55 end
function methods:GetStringWidth()
 local naturalWidth=self:GetUnboundedStringWidth()
 if self.wordWrap==false then return math.min(self.width,naturalWidth) end
 return naturalWidth
end
function methods:SetTextColor(...) self.color={...} end
function methods:GetTextColor() return unpack(self.color or {1,1,1,1}) end
function methods:IsMouseOver() return hovered end
function hooksecurefunc(frame,key,callback)
 local previous=frame[key]
 frame[key]=function(...) previous(...);callback(...) end
end
function dispatch(event,name)
 for _,frame in ipairs(frames) do
  if frame.events[event] then frame.scripts.OnEvent(frame,event,name) end
 end
end
function GetGameTime() return 13,20 end
function InCombatLockdown() return false end
UIParent=CreateFrame('Frame')
UIParent:SetSize(1920,1080)
MinimapCluster=CreateFrame('Frame',nil,UIParent)
MinimapCluster.MinimapContainer=CreateFrame('Frame',nil,MinimapCluster)
Minimap=CreateFrame('Frame',nil,MinimapCluster.MinimapContainer)
Minimap:SetPoint('CENTER',MinimapCluster.MinimapContainer,'CENTER',0,0)
Minimap.ZoomHitArea=CreateFrame('Frame',nil,Minimap)
Minimap.ZoomIn=CreateFrame('Button',nil,Minimap)
Minimap.ZoomOut=CreateFrame('Button',nil,Minimap)
zone=CreateFrame('Button',nil,MinimapCluster)
MinimapCluster.ZoneTextButton=zone
zone.StateTexture=zone:CreateTexture()
zone.AddTexture=zone:CreateTexture()
function zone:OnButtonStateChanged()
 self.StateTexture:SetAlpha(1)
 self.AddTexture:SetAlpha(.1)
end
MinimapZoneText=zone:CreateFontString()
MinimapZoneText:SetText('Trade District')
MinimapZoneText:SetTextColor(.1,1,.1)
MinimapCluster.Tracking=CreateFrame('Frame',nil,MinimapCluster)
local tracking=CreateFrame('Button',nil,MinimapCluster.Tracking)
MinimapCluster.Tracking.Button=tracking
GameTimeFrame=CreateFrame('Button',nil,MinimapCluster)
nativeClick=noop
for _,frame in ipairs({zone,tracking,GameTimeFrame}) do frame:SetScript('OnClick',nativeClick) end
function makeClock()
 TimeManagerClockButton=CreateFrame('Button',nil,MinimapCluster)
 TimeManagerClockButton:SetPoint('RIGHT',zone,'RIGHT',-3,-1)
 TimeManagerClockButton:SetScript('OnClick',nativeClick)
 TimeManagerClockTicker=TimeManagerClockButton:CreateFontString()
 TimeManagerClockTicker:SetText('1:20')
end
function getPlate()
 for _,frame in ipairs(frames) do
  if frame.parent==DakUIMinimapHeader and frame.point and frame.point[2]==zone then return frame end
 end
end
options={minimapKeepAddonButtons=true}
addon={
 OptionValue=function(key) return options[key] end,
 OptionEnabled=function(key) return options[key]==true end,
}
''')
    addon = lua.globals().addon
    lua.execute(typography_source, "DakUnitFrames", addon)
    lua.execute(minimap_source, "DakUnitFrames", addon)
    return lua


def verify_minimap_header(minimap_source, typography_source, *, status_in_header=False, zone_status_removed=False):
    lua = _load_minimap(minimap_source, typography_source)
    lua.globals().testStatusInHeader = status_in_header
    lua.globals().testZoneStatusRemoved = zone_status_removed
    lua.execute(r'''
local zoneName="Tradesmen's Terrace"
MinimapZoneText:SetText(zoneName)
local zoneStatus,pvpReads='friendly',0
C_PvP={GetZonePVPInfo=function() pvpReads=pvpReads+1; return zoneStatus end}
local function checkSingleLineTitle()
 assert(not DakUIMinimapHeader.zoneStatus and pvpReads==0,'minimap still builds or reads a separate PvP status')
 local titlePoint=assert(MinimapZoneText.point)
 assert(titlePoint[2]==zone and titlePoint[5]==0 and MinimapZoneText.wordWrap==false,
  'zone name should be vertically centered on one line')
end
ElvUI={{private={general={minimap={enable=true}}}}}
assert(not addon.InitializeMinimap({}) and zone.StateTexture.alpha==1)
ElvUI=nil
assert(addon.InitializeMinimap({}))
local plate=assert(getPlate())
assert(plate.border[1]==DakUFMinimapFooter.border[1])
assert(zone.StateTexture.alpha==0 and zone.AddTexture.alpha==0)
assert(MinimapZoneText.font==DakUFMinimapFooter.clock.font and MinimapZoneText.font:find('LiberationSans'))
assert(MinimapZoneText.text==zoneName and MinimapZoneText.color[2]==1)
assert(zone.scripts.OnClick==nativeClick)
assert(MinimapCluster.Tracking.Button.scripts.OnClick==nativeClick)
assert(GameTimeFrame.scripts.OnClick==nativeClick)
local widthWithoutClock=MinimapZoneText.width
makeClock()
TimeManagerClockButton:SetAlpha(.7)
TimeManagerClockButton:EnableMouse(false)
local clockLevel=TimeManagerClockButton.level
dispatch('ADDON_LOADED','Blizzard_TimeManager')
assert(TimeManagerClockButton.point[2]==zone and TimeManagerClockButton.scripts.OnClick==nativeClick)
assert(TimeManagerClockTicker.text=='1:20')
if testZoneStatusRemoved then
 checkSingleLineTitle()
 assert(not TimeManagerClockButton:IsShown() and MinimapZoneText.width==widthWithoutClock)
 assert(DakUFMinimapFooter.clock:IsShown() and DakUFMinimapFooter.clock.text=='13:20')
 zoneStatus='contested'
 MinimapZoneText:SetTextColor(1,.75,.2)
 dispatch('ZONE_CHANGED')
 checkSingleLineTitle()
 assert(MinimapZoneText.text==zoneName and MinimapZoneText.color[2]==.75,
  'zone name or its native tint changed')
elseif testStatusInHeader then
 local status=assert(DakUIMinimapHeader.zoneStatus,'PvP status missing from the minimap header')
 assert(status.kind=='FontString' and status:IsShown() and status.text=='Friendly')
 assert(status.font==MinimapZoneText.font and status.fontSize<MinimapZoneText.fontSize)
 assert(status.point[2]==zone and MinimapZoneText.point[2]==zone
  and status.point[4]==MinimapZoneText.point[4] and status.point[5]<MinimapZoneText.point[5],
  'PvP status should align below the zone title')
 for i=1,3 do assert(status.color[i]==MinimapZoneText.color[i],'status tint does not match the zone title') end
 assert(not TimeManagerClockButton:IsShown() and MinimapZoneText.width==widthWithoutClock)
 TimeManagerClockButton:Show()
 assert(not TimeManagerClockButton:IsShown(),'native clock became visible again')
 assert(DakUFMinimapFooter.clock:IsShown() and DakUFMinimapFooter.clock.text=='13:20')

 zoneStatus='contested'
 MinimapZoneText:SetTextColor(1,.75,.2)
 dispatch('ZONE_CHANGED')
 assert(status:IsShown() and status.text=='Contested')
 for i=1,3 do assert(status.color[i]==MinimapZoneText.color[i]) end
 options.minimapHideZoneStatus=true
 addon.RefreshMinimap()
 assert(not status:IsShown() and MinimapZoneText.point[5]==0)
 options.minimapHideZoneStatus=false
 addon.RefreshMinimap()
 assert(status:IsShown() and status.text=='Contested')
 zoneStatus=nil
 dispatch('ZONE_CHANGED_INDOORS')
 assert(not status:IsShown() and MinimapZoneText.text==zoneName and MinimapZoneText.point[5]==0)

 options.minimapHideClock=true
 addon.RefreshMinimap()
 assert(not DakUFMinimapFooter.clock:IsShown() and not TimeManagerClockButton:IsShown())
 options.minimapHideClock=false
 addon.RefreshMinimap()
 assert(DakUFMinimapFooter.clock:IsShown() and not TimeManagerClockButton:IsShown())
 zoneStatus='friendly'
 MinimapZoneText:SetTextColor(.1,1,.1)
else
 assert(TimeManagerClockTicker.font==MinimapZoneText.font)
 assert(MinimapZoneText.width<widthWithoutClock)
end
hovered=true
zone:OnButtonStateChanged()
assert(zone.StateTexture.alpha==0 and zone.AddTexture.alpha==0 and plate.border[1]==.62)
options.minimapGoldBorder=true
addon.RefreshMinimap()
assert(plate.border[1]==.82 and DakUFMinimapFooter.border[1]==.82)
options.minimapWidth,options.minimapSize=107,107
addon.RefreshMinimap()
assert(MinimapZoneText.width>0)
if testZoneStatusRemoved then
 checkSingleLineTitle()
elseif testStatusInHeader then
 assert(not DakUIMinimapHeader.zoneStatus:IsShown() and MinimapZoneText.point[5]==0)
end
options.minimapWidth,options.minimapSize=224,224
addon.RefreshMinimap()
if testZoneStatusRemoved then
 checkSingleLineTitle()
elseif testStatusInHeader then
 assert(DakUIMinimapHeader.zoneStatus:IsShown() and MinimapZoneText.point[5]>0)
end
assert(TimeManagerClockButton.alpha==.7 and not TimeManagerClockButton.mouse and TimeManagerClockButton.level==clockLevel)
''')
    if status_in_header or zone_status_removed:
        preloaded = _load_minimap(minimap_source, typography_source)
        preloaded.execute(r'''
makeClock()
ElvUI={{private={general={minimap={enable=true}}}}}
assert(not addon.InitializeMinimap({}) and TimeManagerClockButton:IsShown())
ElvUI=nil
assert(addon.InitializeMinimap({}) and not TimeManagerClockButton:IsShown())
assert(DakUFMinimapFooter.clock:IsShown() and DakUFMinimapFooter.clock.text=='13:20')
''')
        if zone_status_removed:
            print("PASS: single-line zone title, native tint, responsive sizing, and a single footer clock")
        else:
            print("PASS: minimap zone status under the zone title, matching tint, option toggles, and a single footer clock")
    else:
        print("PASS: minimap header chrome, native zone and clock fonts, interaction, lazy loading and fit")


def verify_minimap_footer(minimap_source, typography_source, timer_source, *,
                          remaining=False, status_in_header=False, zone_status_removed=False):
    lua = _load_minimap(minimap_source, typography_source)
    lua.globals().testRemaining = remaining
    lua.globals().testStatusInHeader = status_in_header
    lua.globals().testZoneStatusRemoved = zone_status_removed
    if remaining:
        lua.execute(TAXI_NATIVE_MOCK)
        lua.execute("addon.ForeverTaxiRouteTimes={Alliance={[501]={[507]=123}}}")
    lua.execute(timer_source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r'''
local native=CreateFrame('Frame',nil,MinimapCluster.MinimapContainer)
MinimapCluster.MinimapContainer.PlayerCoords=native
native.CoordText=native:CreateFontString()
native.CoordText:SetText('61.0, 17.8')
local neighbor=CreateFrame('Frame',nil,MinimapCluster.MinimapContainer)
function SetCVar() error('minimap renderer must not change Blizzard coordinate settings') end

local mapAvailable,mapReads=true,0
C_Map={
 GetBestMapForUnit=function()
  mapReads=mapReads+1
  return mapAvailable and (testRemaining and 1414 or 1) or nil
 end,
 GetPlayerMapPosition=function() return {GetXY=function() return .61,.178 end} end,
}
C_PvP={GetZonePVPInfo=function() return 'friendly' end}
local inFlight,now=false,100
function UnitOnTaxi(unit) assert(unit=='player'); return inFlight end
function GetTime() return now end

-- Verify the footer's actual anchors and glyph widths leave all visible readouts disjoint.
local function verifySpacing(footer)
 local function horizontalRegion(region)
  if region==footer then return 0,Minimap:GetWidth()+4 end
  local point,relative,target,offset=unpack(assert(region.point))
  if type(relative)=='number' then relative,target,offset=footer,point,relative end
  local anchor,width=horizontalRegion(relative)
  local function edge(at,extent)
   return at=='LEFT' and 0 or at=='RIGHT' and extent or extent/2
  end
  local extent=region.kind=='FontString' and region:GetStringWidth() or region:GetWidth()
  return anchor+edge(target,width)+offset-edge(point,extent),extent
 end
 local readouts={}
 for _,region in ipairs({footer.context,footer.coordinates,footer.clock,footer.dayNight,DakUFMinimapLauncher}) do
  if region:IsShown() then
   local x,width=horizontalRegion(region)
   readouts[#readouts+1]={x=x,right=x+width}
  end
 end
 table.sort(readouts,function(a,b) return a.x<b.x end)
 local right=0
 for _,readout in ipairs(readouts) do
  assert(readout.x>=right and readout.right<=Minimap:GetWidth()+4,'footer readouts overlap or leave the footer')
  right=readout.right
 end
end

local function verifyIdleContext(footer)
 if testZoneStatusRemoved then
  assert(not footer.context:IsShown() and footer.context.text=='')
  assert(not DakUIMinimapHeader.zoneStatus)
 elseif testStatusInHeader then
  assert(not footer.context:IsShown() and footer.context.text=='')
  local status=DakUIMinimapHeader.zoneStatus
  assert(status and status:IsShown() and status.text=='Friendly')
 else
  assert(footer.context:IsShown() and footer.context.text=='Friendly')
 end
end

options.minimapSize,options.minimapCoordinates=244,false
ElvUI={{private={general={minimap={enable=true}}}}}
assert(not addon.InitializeMinimap({options=options}) and native:IsShown())
ElvUI=nil
assert(addon.InitializeMinimap({options=options}))
local footer=DakUFMinimapFooter
assert(not native:IsShown() and native.CoordText.text=='61.0, 17.8' and neighbor:IsShown())
assert(not footer.coordinates:IsShown() and footer.coordinates.text=='' and mapReads==0)
verifyIdleContext(footer)
options.minimapCoordinates=true
addon.RefreshMinimap()
assert(not native:IsShown() and footer.coordinates:IsShown() and footer.coordinates.text=='61.0, 17.8')
assert(footer.clock:IsShown() and footer.dayNight:IsShown())
verifySpacing(footer)

if testRemaining then
 dispatch('TAXIMAP_OPENED')
 TakeTaxiNode(3)
end
inFlight=true
dispatch('PLAYER_CONTROL_LOST')
footer.scripts.OnUpdate(footer,.5)
assert(footer.context:IsShown() and footer.context.text==(testRemaining and 'Flight 2:03' or 'Flight 0:00'))
if testZoneStatusRemoved then
 assert(not DakUIMinimapHeader.zoneStatus)
elseif testStatusInHeader then
 assert(DakUIMinimapHeader.zoneStatus:IsShown() and DakUIMinimapHeader.zoneStatus.text=='Friendly')
end
now=testRemaining and 123 or 223
local time=testRemaining and '1:40' or '2:03'
footer.scripts.OnUpdate(footer,.5)
assert(footer.context.text=='Flight '..time and footer.coordinates:IsShown())
verifySpacing(footer)

options.minimapSize=139
addon.RefreshMinimap()
assert(footer.context:IsShown() and footer.context.text==time and footer.coordinates:IsShown())
assert(not footer.clock:IsShown() and not footer.dayNight:IsShown())
verifySpacing(footer)
options.minimapSize=75
addon.RefreshMinimap()
assert(footer.context:IsShown() and footer.context.text==time and not footer.coordinates:IsShown())
verifySpacing(footer)

options.minimapSize=244
addon.RefreshMinimap()
assert(footer.context.text=='Flight '..time and footer.coordinates:IsShown())
assert(footer.clock:IsShown() and footer.dayNight:IsShown())
inFlight=false
dispatch('PLAYER_CONTROL_GAINED')
footer.scripts.OnUpdate(footer,.5)
verifyIdleContext(footer)
mapAvailable=false
footer.scripts.OnUpdate(footer,.5)
assert(not footer.coordinates:IsShown() and footer.coordinates.text=='')
mapAvailable=true
options.minimapCoordinates=false
addon.RefreshMinimap()
assert(not native:IsShown() and not footer.coordinates:IsShown() and neighbor:IsShown())
verifySpacing(footer)
''')
    mode = "remaining" if remaining else "elapsed"
    print(f"PASS: single minimap coordinate readout, taxi {mode} time and non-overlapping footer states")


def verify_minimap_projection(minimap_source, typography_source, installer_layouts_source, *, mail_in_corner=False,
                              queue_in_corner=False):
    lua = _load_minimap(minimap_source, typography_source)
    lua.globals().testMailInCorner = mail_in_corner
    lua.globals().testQueueInCorner = queue_in_corner
    lua.execute(installer_layouts_source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r'''
local indicator,mail,crafting
local hasMail=false
if testMailInCorner then
 indicator=CreateFrame('Frame',nil,MinimapCluster)
 MinimapCluster.IndicatorFrame=indicator
 indicator:SetPoint('TOPRIGHT',zone,'TOPLEFT',-5,-1)
 mail=CreateFrame('Frame',nil,indicator)
 indicator.MailFrame=mail
 mail:SetSize(20,15)
 mail:Hide()
 crafting=CreateFrame('Frame',nil,indicator)
 indicator.CraftingOrderFrame=crafting
 function indicator:Layout()
  local left=0
  for _,child in ipairs({self.MailFrame,self.CraftingOrderFrame}) do
   if child:IsShown() and not child.ignoreInLayout then
    child:ClearAllPoints()
    child:SetPoint('TOPLEFT',self,'TOPLEFT',left,0)
    left=left+child:GetWidth()
   end
  end
 end
 mail:SetScript('OnEvent',function(self)
  self:SetShown(hasMail)
  self:GetParent():Layout()
 end)
 mail:SetScript('OnEnter',nativeClick)
 mail:RegisterEvent('UPDATE_PENDING_MAIL')
 indicator:Layout()
end
local function checkMail()
 if not mail then return end
 local from,relative,to,x,y=unpack(assert(mail.point))
 assert(from=='TOPLEFT' and relative==Minimap and to=='TOPLEFT' and x==4 and y==-4,
  'mail indicator must follow the native map top-left edge')
 assert(mail:GetParent()==indicator and mail:IsShown()==hasMail and mail:GetAlpha()==1,
  'mail placement must preserve native layout events and visibility')
 assert(mail.ignoreInLayout and mail:GetFrameLevel()>Minimap:GetFrameLevel())
 assert(mail:GetWidth()==20 and mail:GetHeight()==15 and mail.scripts.OnEnter==nativeClick)
 assert(crafting.point[2]==indicator and not crafting.ignoreInLayout,'mail placement changed the crafting indicator layout')
end
local callbacks,timers={},{}
local queueShown,queueForbidden,nativeEditing,combat=false,false,false,false
local nativeQueueReset,queueParent,queueClick,queueHover
local function flushTimers()
 for _=1,5 do
  if #timers==0 then return end
  local batch=timers
  timers={}
  for _,fn in ipairs(batch) do fn() end
 end
 assert(#timers==0,'minimap schedules queue placement indefinitely')
end
local function makeQueueButton()
 local button=CreateFrame('Button','QueueStatusButton',UIParent)
 local nativeAnchor=false
 local rawClear,rawSet=button.ClearAllPoints,button.SetPoint
 function button:IsForbidden() return queueForbidden end
 function button:GetNumPoints()
  assert(not queueForbidden,'addon attempted to read a forbidden queue button')
  return self.point and 1 or 0
 end
 function button:GetPoint() if self.point then return unpack(self.point) end end
 function button:ClearAllPointsBase()
  assert(not combat,'addon cleared the queue button anchor during combat')
  rawClear(self)
 end
 function button:SetPointBase(...)
  assert(not combat,'addon moved the queue button anchor during combat')
  rawSet(self,...)
 end
 function button:ClearAllPoints()
  assert(nativeAnchor,'addon cleared the native edit-mode anchor')
  rawClear(self)
 end
 function button:SetPoint(...)
  assert(nativeAnchor,'addon invoked the native edit-mode anchor wrapper')
  rawSet(self,...)
 end
 function button:UpdateDefaultAnchor()
  nativeAnchor=true
  self:ClearAllPoints()
  self:SetPoint('CENTER',MinimapCluster.MinimapContainer,'CENTER',-58,-54)
  nativeAnchor=false
 end
 nativeQueueReset=button.UpdateDefaultAnchor
 EventRegistry:RegisterCallback('Minimap.OnScaleUpdated',nativeQueueReset,button)
 nativeQueueReset(button)
 queueParent=button:GetParent()
 queueClick,queueHover=nativeClick,function() end
 button:SetSize(45,45)
 button:Hide()
 button:SetScript('OnClick',queueClick)
 button:SetScript('OnEnter',queueHover)
end
local function checkQueue()
 if not testQueueInCorner or not QueueStatusButton then return end
 local eye=QueueStatusButton
 local from,relative,to,x,y=unpack(assert(eye.point))
 assert(from=='BOTTOMLEFT' and relative==Minimap and to=='BOTTOMLEFT' and x==4 and y==4,
  'LFG eye must follow the native map bottom-left edge')
 assert(eye:GetParent()==queueParent and eye:IsShown()==queueShown and eye:GetAlpha()==1,
  'LFG eye placement must preserve native ownership and visibility')
 assert(eye.scripts.OnClick==queueClick and eye.scripts.OnEnter==queueHover,
  'LFG eye placement must preserve native click and hover handlers')
 assert(eye:GetWidth()==45 and eye:GetHeight()==45,'LFG eye placement resized the native button')
end
if testQueueInCorner then
 C_Timer={After=function(_,callback) timers[#timers+1]=callback end}
 EventRegistry={RegisterCallback=function(_,event,callback,owner)
  callbacks[event]=callbacks[event] or {}
  callbacks[event][#callbacks[event]+1]={callback,owner}
 end,TriggerEvent=function(_,event)
  for _,entry in ipairs(callbacks[event] or {}) do entry[1](entry[2]) end
 end}
 EditModeManagerFrame={IsEditModeActive=function() return nativeEditing end}
end
local function checkSquare(label)
 local width,height=Minimap:GetSize()
 assert(width==height and width>0,label..' must use a square native viewport')
 checkMail()
 flushTimers()
 checkQueue()
end
local cursorX,cursorY=0,0
function InCombatLockdown() return combat end
function GetCursorPosition() return cursorX,cursorY end
function IsShiftKeyDown() return true end
function addon.SetOptionValue(key,value) options[key]=value end
local nativeSetSize=Minimap.SetSize
function Minimap:SetSize(w,h)
 assert(w==h,'a resize passed rectangular dimensions to the native minimap')
 nativeSetSize(self,w,h)
end
function Minimap:SetClampedToScreen(enabled) self.clamped=enabled end
function Minimap:SetMaskTexture(texture) self.mask=texture end
local zoom,zoomLevels,zoomWrites=2,6,0
function Minimap:GetZoom() return zoom end
function Minimap:GetZoomLevels() return zoomLevels end
function Minimap:SetZoom(level)
 assert(level>=0 and level<zoomLevels,'minimap redraw requested an unavailable zoom')
 zoom,zoomWrites=level,zoomWrites+1
end
function MinimapCluster:UpdateMinimapConfig()
 self.MinimapContainer:SetSize(215,226)
 Minimap:SetMaskTexture('ui-hud-minimap-frame-generic-mask')
end
local editSurface
function addon.TrackLayoutComponent(_,spec) editSurface=spec end

options.minimapWidth,options.minimapHeight=245,186
assert(addon.InitializeMinimap({options=options}))
checkSquare('legacy rectangle setting')
if testQueueInCorner then
 makeQueueButton()
 dispatch('ADDON_LOADED','Blizzard_QueueStatusFrame')
 flushTimers()
 checkQueue()
 queueShown=true
 QueueStatusButton:Show()
 checkQueue()
 queueForbidden=true
 nativeQueueReset(QueueStatusButton)
 addon.RefreshMinimap()
 flushTimers()
 assert(QueueStatusButton.point[2]==MinimapCluster.MinimapContainer,'addon moved a forbidden queue button')
 queueForbidden=false
 -- Registering the native listener after Dak forces it to run last here.
 EventRegistry:TriggerEvent('Minimap.OnScaleUpdated')
 flushTimers()
 checkQueue()
 nativeEditing=true
 nativeQueueReset(QueueStatusButton)
 EventRegistry:TriggerEvent('Minimap.OnScaleUpdated')
 flushTimers()
 assert(QueueStatusButton.point[2]==MinimapCluster.MinimapContainer,'LFG eye layout fought Blizzard Edit Mode')
 nativeEditing=false
 EventRegistry:TriggerEvent('EditMode.Exit')
 flushTimers()
 checkQueue()
end
if mail then
 hasMail=true
 dispatch('UPDATE_PENDING_MAIL')
 checkMail()
end
assert(Minimap:GetWidth()==186 and options.minimapSize==186
 and not options.minimapWidth and not options.minimapHeight,
 'legacy rectangular size should preserve its shorter viewport extent')
local customMask=Minimap.mask
assert(customMask and Minimap.clamped and Minimap:GetParent()==MinimapCluster.MinimapContainer)
local zoomWritesAfterInit=zoomWrites
assert(zoom==2 and zoomWritesAfterInit==2,'initial resize should redraw and restore native zoom')
addon.RefreshMinimap()
assert(zoomWrites==zoomWritesAfterInit,'unchanged minimap refreshed native zoom')
options.minimapSize=0
addon.RefreshMinimap()
checkSquare('auto')
assert(Minimap:GetWidth()==166,'reset did not return to automatic viewport sizing')
assert(zoom==2 and zoomWrites==zoomWritesAfterInit+2,'minimap resize changed native zoom')
local leftTop=Minimap.point
MinimapCluster:UpdateMinimapConfig()
checkSquare('native rotation update')
assert(Minimap.mask==customMask and Minimap:GetParent()==MinimapCluster.MinimapContainer)
assert(Minimap.point[1]==leftTop[1] and Minimap.point[2]==leftTop[2]
 and Minimap.point[3]==leftTop[3],'rotation changed the map anchor')

zoom,zoomLevels=0,1
local onlyZoomWrites=zoomWrites
editSurface.setSize(150,205)
checkSquare('inspector height edit')
assert(zoomWrites==onlyZoomWrites,'a single zoom level was nudged')
zoom,zoomLevels=5,6
editSurface.setSize(211,120)
checkSquare('inspector width edit')
assert(options.minimapSize==Minimap:GetWidth(),'inspector did not save a single minimap side length')
assert(zoom==5,'minimap resize changed maximum native zoom')
local grip
for _,child in ipairs({Minimap.ZoomIn,Minimap.ZoomOut}) do
 assert(not child or not child.scripts.OnDragStart,'stock zoom button became a mover')
end
-- Grip is the registered drag control used by the minimap layout inspector.
addon.SetMinimapEditing(true)
for _,frame in ipairs(allMinimapTestFrames) do
 if frame.parent==Minimap and frame.width==20 and frame.scripts.OnDragStart then grip=frame; break end
end
assert(grip,'minimap resize grip is missing')
grip.scripts.OnDragStart(grip)
cursorX,cursorY=-25,-17
grip.scripts.OnUpdate(grip)
checkSquare('diagonal grip drag')
grip.scripts.OnDragStop(grip)
local savedGripSize=Minimap:GetWidth()
dispatch('PLAYER_ENTERING_WORLD')
checkSquare('saved size after event')
assert(Minimap:GetWidth()==savedGripSize and options.minimapSize==savedGripSize,
 'grip resize did not persist across a native event')

local mapScale=Minimap.GetEffectiveScale
function Minimap:GetEffectiveScale() return mapScale(self)*1.35 end
UIParent:SetSize(450,290)
options.minimapSize=395
combat=true
local widthBeforeCombat=Minimap:GetWidth()
if testQueueInCorner then nativeQueueReset(QueueStatusButton) end
dispatch('UI_SCALE_CHANGED')
flushTimers()
assert(Minimap:GetWidth()==widthBeforeCombat,'minimap resized in combat')
if testQueueInCorner then
 assert(QueueStatusButton.point[2]==MinimapCluster.MinimapContainer,'LFG eye layout changed during combat')
end
combat=false
dispatch('PLAYER_REGEN_ENABLED')
checkSquare('post-combat viewport clamp')
assert(Minimap:GetHeight()*Minimap:GetEffectiveScale()+49<=UIParent:GetHeight(),
 'visible minimap plus its header/footer leaves the viewport')
if mail then
 hasMail=false
 dispatch('UPDATE_PENDING_MAIL')
 checkMail()
end
if testQueueInCorner then
 function Minimap:GetLeft() return 120 end
 function Minimap:GetTop() return 220 end
 function MinimapCluster:GetLeft() return 120 end
 function MinimapCluster:GetTop() return 240 end
 editSurface.setPosition(-150,15)
 assert(MinimapCluster.point[1]=='TOPLEFT' and MinimapCluster.point[2]==UIParent,
  'the minimap inspector did not move the native cluster')
 checkQueue()
end

local presetIDs={'dak'}
for _,preset in ipairs(addon.GetInstallerPresets()) do presetIDs[#presetIDs+1]=preset.id end
for _,screen in ipairs({{640,360},{1366,768},{1920,1080},{3440,1440},{3840,2160}}) do
 for _,preset in ipairs(presetIDs) do
  local plan=assert(addon.BuildInstallerLayout(preset,screen[1],screen[2],'PRIEST',17))
  local map=plan.minimap
  assert(map.width==map.height and map.width>0,preset..' installer viewport is rectangular')
  assert(plan.profile.options.minimapSize==map.width,preset..' installer setting does not match its map image')
  local shell
  for _,rect in ipairs(plan.preview) do if rect.id=='minimap' then shell=rect; break end end
  assert(shell and shell.w==map.width+4 and shell.h>map.height
   and shell.y<map.y,'installer preview does not match the native viewport and its chrome')
  assert(shell.x>=0 and shell.y>=0 and shell.x+shell.w<=screen[1]
   and shell.y+shell.h<=screen[2],'installer minimap shell leaves the viewport')
 end
end
''')
    for legacy_width, legacy_height, expected_size, expected_display in ((200, 0, 148, 148), (0, 0, 0, 166)):
        legacy = _load_minimap(minimap_source, typography_source)
        legacy.globals().legacyWidth = legacy_width
        legacy.globals().legacyHeight = legacy_height
        legacy.globals().expectedSize = expected_size
        legacy.globals().expectedDisplay = expected_display
        legacy.execute(r'''
options.minimapWidth,options.minimapHeight=legacyWidth,legacyHeight
assert(addon.InitializeMinimap({options=options}))
assert(Minimap:GetWidth()==expectedDisplay and Minimap:GetHeight()==expectedDisplay)
assert(options.minimapSize==expectedSize and not options.minimapWidth and not options.minimapHeight)
''')
    print("PASS: square native minimap through settings, grip and inspector resizing, rotation, combat, scaling, and installer presets")
    if mail_in_corner:
        print("PASS: mail follows the minimap corner through resizes and native mail layout")
    if queue_in_corner:
        print("PASS: native LFG eye follows minimap moves and resizes, with late loading, Edit Mode, and combat coverage")


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    minimap = (root / "Minimap.lua").read_text()
    typography = (root / "Typography.lua").read_text()
    verify_minimap_header(minimap, typography, status_in_header=True, zone_status_removed=True)
    verify_minimap_projection(minimap, typography, (root / "InstallerLayouts.lua").read_text(), mail_in_corner=True,
                              queue_in_corner=True)
    verify_minimap_footer(minimap, typography, (root / "TaxiTimer.lua").read_text(),
                          remaining=True, status_in_header=True, zone_status_removed=True)
