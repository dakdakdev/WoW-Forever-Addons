"""Verify that a plain world tooltip can discard stale dimensions."""

from pathlib import Path

from lupa.lua51 import LuaRuntime


SETUP = r'''
local methods={}
local frameType={__index=methods}
function CreateFrame(kind,name)
 local frame=setmetatable({kind=kind,name=name,hooks={},scale=1,shown=false,padding={0,0,0,0}},frameType)
 if name then _G[name]=frame end
 return frame
end
function methods:RegisterEvent() end
function methods:SetScript(key,callback) self[key]=callback end
function methods:HookScript(key,callback) self.hooks[key]=callback end
function methods:IsForbidden() return self.forbidden end
function methods:IsProtected() return self.protected end
function methods:IsShown() return self.shown end
function methods:GetPadding() return unpack(self.padding) end
function methods:SetPadding(right,bottom,left,top)
 assert(not self.protected and not self.forbidden,'style touched a protected tooltip')
 assert(type(right)=='number' and type(bottom)=='number' and type(left)=='number' and type(top)=='number',
  'style passed a restricted value to the geometry API')
 self.padding={right,bottom,left,top}
 self.paddingWrites=(self.paddingWrites or 0)+1
end
function methods:ClearPadding()
 self:SetPadding(0,0,0,0)
 self.clearPaddingCalls=(self.clearPaddingCalls or 0)+1
end
function methods:SetText(value) self.text=value end
function methods:GetSize()
 local right,bottom,left,top=self:GetPadding()
 return math.max(self.minimumWidth or 0,self.contentWidth+right+left),self.contentHeight+bottom+top
end
function methods:GetWidth() return self.width or (self:GetSize()) end
function methods:GetMinimumWidth() return self.minimumWidth or 0,self.forcedWidth or false end
function methods:SetMinimumWidth(width,force)
 assert(not self.protected and not self.forbidden and type(width)=='number',
  'invalid or restricted tooltip minimum width')
 self.minimumWidth,self.forcedWidth=width,force
end
function methods:GetScale() return self.scale end
function methods:SetScale(value) self.scale=math.floor(value*10^6+.5)/10^6 end
function methods:GetPrimaryTooltipInfo() return self.infoList and self.infoList[1] end
function methods:GetProcessingTooltipInfo() return self.processingInfo end
function methods:GetPrimaryTooltipData()
 local primary=self:GetPrimaryTooltipInfo()
 return primary and primary.tooltipData
end
function methods:IsTooltipType(kind)
 local data=self:GetPrimaryTooltipData()
 return data and data.type==kind
end
function methods:SetSize() error('Dak must leave tooltip bounds to Blizzard') end
function methods:SetWidth() error('Dak must leave tooltip bounds to Blizzard') end
function methods:SetHeight() error('Dak must leave tooltip bounds to Blizzard') end
function methods:SetOwner() error('Dak must leave tooltip ownership to Blizzard') end
function methods:SetPoint() error('Dak must leave the unit tooltip anchor to Blizzard') end
function methods:ClearAllPoints() error('Dak must leave the unit tooltip anchor to Blizzard') end
function methods:Show()
 if self.shown then return end
 self.shown=true
 self.showCalls=(self.showCalls or 0)+1
 if self.nativeShow then self:nativeShow() end
 if self.hooks.OnShow then self.hooks.OnShow(self) end
end

local callbacks={}
Enum={TooltipDataType={Unit=2,Item=0}}
TooltipDataProcessor={AllTypes='ALL'}
function TooltipDataProcessor.AddTooltipPostCall(kind,callback)
 callbacks[kind]=callbacks[kind] or {}
 table.insert(callbacks[kind],callback)
end
function methods:ProcessNativeTooltip(kind,append,backdropStyle,info)
 info=info or {append=append,tooltipData={type=kind},backdropStyle=backdropStyle,getterName=self.getterName}
 if append then table.insert(self.infoList,info) else self.infoList={info} end
 self.processingInfo=info
 for _,key in ipairs({'ALL',kind}) do
  for _,callback in ipairs(callbacks[key] or {}) do callback(self,info.tooltipData) end
 end
 self:Show()
 if self.nativeAfterBuild then self:nativeAfterBuild(info) end
end

local loaded={}
function SetAddonLoaded(name,value) loaded[name]=value end
C_AddOns={IsAddOnLoaded=function(name) return loaded[name] end}
function InCombatLockdown() return combat==true end
secret={}
function issecretvalue(value) return value==secret end
addon={OptionEnabled=function(key) return key=='tooltips' and enabled end,
 OptionValue=function(key) if key=='tooltipScale' then return scaleOption end end}
enabled=true
GameTooltip=CreateFrame('GameTooltip','GameTooltip')
ShoppingTooltip1=CreateFrame('GameTooltip','ShoppingTooltip1')
GameTooltip.contentWidth,GameTooltip.contentHeight=142,54
GameTooltip.StatusBar={SetWidth=function() error('Dak must leave the native unit health bar alone') end}
'''


DEFERRED_REFLOW_SETUP = r'''
local deferred={}
C_Timer={After=function(delay,callback)
 assert(delay==0,'tooltip repair must run on the next frame')
 deferred[#deferred+1]=callback
end}
function PendingTooltipChecks() return #deferred end
function AdvanceFrame()
 local frame=deferred
 deferred={}
 for _,callback in ipairs(frame) do callback() end
end
function hooksecurefunc(target,method,callback)
 if type(target)=='string' then target,method,callback=_G,target,method end
 local original=target[method]
 target[method]=function(...)
  local result=original(...)
  callback(...)
  return result
 end
end
function GameTooltip_InsertFrame(tooltip,frame)
 local width=frame:GetWidth()
 if tooltip:GetMinimumWidth()<width then tooltip:SetMinimumWidth(width) end
 tooltip.insertedFrames=tooltip.insertedFrames or {}
 frame:Show()
 table.insert(tooltip.insertedFrames,frame)
end
'''


DEFERRED_REFLOW = r'''
addon.InitializeTooltips()
local tip=GameTooltip
local unit,item=Enum.TooltipDataType.Unit,Enum.TooltipDataType.Item
local function stale()
 tip.padding={220,230,3,4}
end
local function expectPadding(tooltip,r,b,l,t)
 local aR,aB,aL,aT=tooltip:GetPadding()
 assert(aR==r and aB==b and aL==l and aT==t,'unexpected tooltip padding after native layout')
end
local function visibleRegion()
 local region=CreateFrame('Frame')
 region:Show()
 return region
end

-- Native sizing runs after the data post-call. A still-visible tooltip may
-- shed the old item card at the end of a rebuild without firing OnShow again.
tip.ItemTooltip=visibleRegion()
tip.nativeShow=stale
tip:ProcessNativeTooltip(item)
expectPadding(tip,220,230,3,4)
tip.nativeAfterBuild=function(self,info)
 if info.tooltipData.type==unit then self.ItemTooltip.shown=false end
end
tip:ProcessNativeTooltip(unit)
AdvanceFrame()
assert(tip.showCalls==1,'tooltip repair must not force a native Show')
expectPadding(tip,0,0,3,4)
local w,h=tip:GetSize()
assert(w==145 and h==58,'a short unit still occupies the previously reserved item space')
tip.nativeAfterBuild=nil

-- The first Show of this hover can also add reservations after its data call.
tip.shown=false
tip:ProcessNativeTooltip(unit)
AdvanceFrame()
expectPadding(tip,0,0,3,4)
tip.nativeShow=nil

-- A pending repair belongs to the last primary rebuild. It must never
-- affect a newer tooltip or a primary unit with a newly appended section.
stale()
tip:ProcessNativeTooltip(unit)
tip:ProcessNativeTooltip(item)
AdvanceFrame()
expectPadding(tip,220,230,3,4)
tip:ProcessNativeTooltip(unit)
tip:SetText('Anchor hint')
AdvanceFrame()
expectPadding(tip,220,230,3,4)
assert(tip.text=='Anchor hint','raw tooltip text changed')
tip:ProcessNativeTooltip(unit)
tip:ProcessNativeTooltip(item,true)
AdvanceFrame()
expectPadding(tip,220,230,3,4)
tip:ProcessNativeTooltip(item)
tip:ProcessNativeTooltip(unit,true)
AdvanceFrame()
expectPadding(tip,220,230,3,4)
tip:ProcessNativeTooltip(unit)
tip:ProcessNativeTooltip(unit,true)
AdvanceFrame()
expectPadding(tip,220,230,3,4)

tip:ProcessNativeTooltip(unit)
tip:ProcessNativeTooltip(unit)
assert(PendingTooltipChecks()==1,'rapid unit rebuilds queued more than one pending repair')
AdvanceFrame()
expectPadding(tip,0,0,3,4)

-- Do not clear intentionally padded or decorated unit cards.
for _,field in ipairs({'ItemTooltip','BottomFontString','widgetContainer'}) do
 stale()
 tip[field]=visibleRegion()
 tip:ProcessNativeTooltip(unit)
 AdvanceFrame()
 expectPadding(tip,220,230,3,4)
 tip[field].shown=false
end
tip.insertedFrames={visibleRegion()}
tip:ProcessNativeTooltip(unit)
AdvanceFrame()
expectPadding(tip,220,230,3,4)
tip.insertedFrames[1].shown=false
tip:ProcessNativeTooltip(unit,nil,{padding={right=220,bottom=230,left=3,top=4}})
AdvanceFrame()
expectPadding(tip,220,230,3,4)
tip.ItemTooltip=visibleRegion()
for _,field in ipairs({'Tooltip','FollowerTooltip','Icon','IconBorder'}) do
 tip.ItemTooltip[field]=CreateFrame('Frame')
end
tip.ItemTooltip.Tooltip:Show()
tip:ProcessNativeTooltip(unit)
AdvanceFrame()
expectPadding(tip,220,230,3,4)
tip.ItemTooltip.Tooltip.shown=false
tip:ProcessNativeTooltip(unit)
AdvanceFrame()
expectPadding(tip,0,0,3,4)
assert(tip.ItemTooltip.shown,'repair must leave the native embedded wrapper alone')
tip.ItemTooltip.shown=false
stale()
tip.IsEmbedded=true
tip:ProcessNativeTooltip(unit)
AdvanceFrame()
expectPadding(tip,220,230,3,4)
tip.IsEmbedded=false

-- Ownership and restrictions may change in the interval before the check.
for _,field in ipairs({'protected','forbidden'}) do
 tip:ProcessNativeTooltip(unit)
 tip[field]=true
 AdvanceFrame()
 expectPadding(tip,220,230,3,4)
 tip[field]=false
end
tip:ProcessNativeTooltip(unit)
tip.shown=false
AdvanceFrame()
expectPadding(tip,220,230,3,4)
tip.shown=true
tip:ProcessNativeTooltip(unit)
enabled=false
AdvanceFrame()
expectPadding(tip,220,230,3,4)
enabled=true
SetAddonLoaded('TipTac',true)
addon.RefreshTooltips()
tip:ProcessNativeTooltip(unit)
AdvanceFrame()
expectPadding(tip,220,230,3,4)
SetAddonLoaded('TipTac',false)
addon.RefreshTooltips()

ShoppingTooltip1.padding={40,60,3,4}
ShoppingTooltip1:ProcessNativeTooltip(unit)
AdvanceFrame()
expectPadding(ShoppingTooltip1,40,60,3,4)

-- Public native ClearPadding discards an opaque reservation without the
-- add-on comparing the restricted dimensions or injecting new dimensions.
tip.padding={220,secret,3,4}
local clears=tip.clearPaddingCalls or 0
combat=true
tip:ProcessNativeTooltip(unit)
AdvanceFrame()
expectPadding(tip,0,0,0,0)
assert(tip.clearPaddingCalls==clears+1,'opaque padding must be reset with the native ClearPadding call')
combat=false
tip.padding={0,-2,3,4}
local writes=tip.paddingWrites
tip:ProcessNativeTooltip(unit)
AdvanceFrame()
expectPadding(tip,0,-2,3,4)
assert(tip.paddingWrites==writes,'padding that does not expand the right or bottom needs no write')

-- GetScale returns the native quantized result, so a refresh must not compound the setting.
tip:SetScale(.91337)
scaleOption=115
addon.RefreshTooltips()
local adjusted=tip:GetScale()
assert(math.abs(adjusted-.91337*1.15)<.000001)
addon.RefreshTooltips()
addon.RefreshTooltips()
assert(tip:GetScale()==adjusted,'repeated refreshes enlarged a tooltip after native rounding')
enabled=false
addon.RefreshTooltips()
assert(tip:GetScale()==.91337,'disabling the skin must restore the native scale')
'''


MINIMUM_WIDTH_REFLOW = r'''
addon.InitializeTooltips()
local tip=GameTooltip
local unit,item=Enum.TooltipDataType.Unit,Enum.TooltipDataType.Item
local frame=CreateFrame('Frame')
frame.width=480
local function insert()
 tip:ProcessNativeTooltip(item)
 GameTooltip_InsertFrame(tip,frame)
end
local function release()
 frame.shown=false
 tip.insertedFrames=nil
end
local function rebuild()
 tip:ProcessNativeTooltip(unit)
 AdvanceFrame()
end

insert()
rebuild()
assert(tip:GetMinimumWidth()==480 and frame.shown,'active native content lost its width reservation')
release()
rebuild()
assert(tip:GetWidth()==142 and tip:GetMinimumWidth()==0,'native widget left an oversized width floor on the unit hover')

insert()
release()
tip:SetMinimumWidth(480,true)
rebuild()
local minimum,forced=tip:GetMinimumWidth()
assert(minimum==480 and forced,'forced width was removed')
tip:SetMinimumWidth(0)

insert()
release()
tip:SetMinimumWidth(510)
rebuild()
assert(tip:GetMinimumWidth()==510,'a different width floor was removed')
tip:SetMinimumWidth(0)

tip:SetMinimumWidth(357)
rebuild()
assert(tip:GetMinimumWidth()==357,'an unrelated minimum width was removed')
tip:SetMinimumWidth(0)

insert()
release()
local nativeBar=CreateFrame('StatusBar')
nativeBar:Show()
tip.statusBarPool={
 GetNumActive=function() return 1 end,
 EnumerateActive=function() return pairs({[nativeBar]=true}) end,
}
rebuild()
assert(tip:GetMinimumWidth()==480,'active native bars lost their width reserve')
'''


UNIT_BOUNDS = r'''
local tip=GameTooltip
local unit,item=Enum.TooltipDataType.Unit,Enum.TooltipDataType.Item
local resizeCalls=0
local showAttempts=0
local leftLines={}
local function font(width,height,shown)
 local line=CreateFrame('FontString')
 line.width,line.height,line.shown=width,height,shown
 function line:GetStringWidth()
  if self.denyWidth then error('cannot measure a restricted tooltip line') end
  return self.width
 end
 line.GetUnboundedStringWidth=line.GetStringWidth
 function line:GetStringHeight() return self.height end
 return line
end
for index,width in ipairs({126,55,48,91}) do
 leftLines[index]=font(width,13,true)
 _G['GameTooltipTextLeft'..index]=leftLines[index]
 _G['GameTooltipTextRight'..index]=font(0,13,false)
end
function tip:NumLines() return self.lineCount or #leftLines end
function tip:ClearLines()
 self.lineCount=0
 if self.hooks.OnTooltipCleared then self.hooks.OnTooltipCleared(self) end
end
function tip:GetSize()
 if self.denySize then error('cannot measure a restricted tooltip') end
 return self.renderedWidth,self.renderedHeight
end
local nativeShow=tip.Show
function tip:Show()
 showAttempts=showAttempts+1
 nativeShow(self)
end
local function nativeBounds(width,height)
 tip.renderedWidth,tip.renderedHeight=width,height
 if tip.hooks.OnSizeChanged then tip.hooks.OnSizeChanged(tip,width,height) end
end
local nativeSetPadding=tip.SetPadding
function tip:SetPadding(right,bottom,left,top)
 local r,b,l,t=self:GetPadding()
 nativeSetPadding(self,right,bottom,left,top)
 if self.reflowOnFlush and right==r and bottom==b and left==l and top==t then
  self.reflowPending=true
 end
end
function tip:GetWidth()
 if self.reflowPending then
  self.reflowPending=nil
  nativeBounds(166,71)
 end
 return (self:GetSize())
end
function tip:SetSize(width,height)
 resizeCalls=resizeCalls+1
 assert(not self.protected and not self.forbidden,'size repair touched a protected tooltip')
 assert(type(width)=='number' and type(height)=='number','size repair used restricted geometry')
 nativeBounds(width,height)
end
local function preserve(width,height,kind)
 local prior=resizeCalls
 tip:ProcessNativeTooltip(kind or unit)
 nativeBounds(width,height)
 local attempted=showAttempts
 AdvanceFrame()
 assert(resizeCalls==prior and tip.renderedWidth==width and tip.renderedHeight==height,
  'unrelated or unsupported tooltip bounds changed')
 assert(showAttempts==attempted,'size repair called Show on unrelated content')
end
local function verifyShrank(prior,attempted)
 assert(resizeCalls==prior+1,'stale native bounds must be repaired once')
 local width,height=tip:GetSize()
 assert(width>=126 and width<320 and height>=52 and height<160,
  'repaired tooltip must contain its visible text without retaining the stale rectangle')
 assert(showAttempts==attempted,'size repair called Show during combat')
 assert(tip.padding[1]==0 and tip.padding[2]==0,'the outer size case must start without padding')
end

addon.InitializeTooltips()
combat=true
tip.nativeAfterBuild=function() nativeBounds(740,590) end
tip:ProcessNativeTooltip(unit)
tip.nativeAfterBuild=nil
local attempted=showAttempts
AdvanceFrame()
verifyShrank(0,attempted)
AdvanceFrame()
assert(resizeCalls==1,'repair-created OnSizeChanged must not resize again')

-- Native layout can resize the still-current unit again without sending a
-- second tooltip data callback.
nativeBounds(740,590)
AdvanceFrame()
verifyShrank(1,attempted)
AdvanceFrame()

-- On clients where resetting the existing padding dirties the native
-- layout, measuring it should fix the cached bounds without a size write.
tip.reflowOnFlush=true
tip:ProcessNativeTooltip(unit)
nativeBounds(740,590)
attempted=showAttempts
AdvanceFrame()
assert(tip.renderedWidth==166 and tip.renderedHeight==71,'native reflow did not flush the stale bounds')
assert(resizeCalls==2 and showAttempts==attempted,'repair bypassed native reflow')
tip.reflowOnFlush=nil
AdvanceFrame()

preserve(166,71)
preserve(740,71)
preserve(166,590)
preserve(740,590,item)
tip.forcedWidth,tip.minimumWidth=true,740
preserve(740,590)
tip.forcedWidth,tip.minimumWidth=nil,nil
tip:ProcessNativeTooltip(unit)
nativeBounds(740,590)
tip:ProcessNativeTooltip(item,true)
AdvanceFrame()
assert(resizeCalls==2,'an appended tooltip lost its native dimensions')

tip.widgetContainer=CreateFrame('Frame')
tip.widgetContainer:Show()
preserve(740,590)
tip.widgetContainer=nil
tip.reflowOnFlush=true
tip.statusBarPool={GetNumActive=function() return 1 end}
preserve(740,590)
tip.statusBarPool={GetNumActive=function() return secret end}
preserve(740,590)
tip.statusBarPool=nil
tip.reflowOnFlush=nil
tip:ProcessNativeTooltip(unit)
nativeBounds(740,590)
tip.protected=true
AdvanceFrame()
assert(resizeCalls==2,'tooltip became protected before the queued repair')
tip.protected=nil
tip.forbidden=true
preserve(740,590)
tip.forbidden=nil
if combatCompaction then combat=false end
tip.denySize=true
preserve(740,590)
tip.denySize=nil
preserve(740,secret)
leftLines[1].width=secret
preserve(740,590)
leftLines[1].width=126
leftLines[1].denyWidth=true
preserve(740,590)
leftLines[1].denyWidth=nil
combat=true

-- Same-frame pointer movement must not apply a queued unit repair to new
-- item content or to native text that replaces the tracked tooltip.
tip:ProcessNativeTooltip(unit)
nativeBounds(740,590)
preserve(740,590,item)
tip:ProcessNativeTooltip(unit)
nativeBounds(740,590)
tip:SetText('Another tooltip')
AdvanceFrame()
assert(resizeCalls==2,'plain text replaced the unit before its pending repair')
tip:ProcessNativeTooltip(unit)
nativeBounds(740,590)
tip:ClearLines()
tip.lineCount=4
nativeBounds(740,590)
AdvanceFrame()
assert(resizeCalls==2,'manual lines added after ClearLines were treated as the previous unit')
'''


COMBAT_COMPACTION_SETUP = r'''
local tip=GameTooltip
local unit,item=Enum.TooltipDataType.Unit,Enum.TooltipDataType.Item
local sizeWrites=0
local showAttempts=0
local rawReads=0
local lineWidths={114,126,82,61,91}
local function rejectRawRead()
 rawReads=rawReads+1
 error('Dak must not inspect restricted unit identity or tooltip text')
end
for index,width in ipairs(lineWidths) do
 local left,right=CreateFrame('FontString'),CreateFrame('FontString')
 left.shown=true
 function left:GetUnboundedStringWidth()
  if tip.denyTextSize then error('cannot measure a restricted tooltip line') end
  return tip.secretTextSize and secret or width
 end
 left.GetStringWidth=left.GetUnboundedStringWidth
 function left:GetStringHeight()
  if tip.denyTextSize then error('cannot measure a restricted tooltip line') end
  return tip.lineHeight or 13
 end
 left.GetText=rejectRawRead
 _G['GameTooltipTextLeft'..index]=left
 _G['GameTooltipTextRight'..index]=right
end
function tip:GetLeftLine(index) return _G['GameTooltipTextLeft'..index] end
function tip:GetRightLine(index) return _G['GameTooltipTextRight'..index] end
function tip:NumLines() return #lineWidths end
tip.GetUnit=rejectRawRead
tip.getterName='GetWorldCursor'

local backpack=CreateFrame('Frame','ContainerFrameCombinedBags')
backpack:Show()
local health=CreateFrame('StatusBar')
health.shown=true
local healthWrites=0
function health:SetSize() healthWrites=healthWrites+1 end
health.SetWidth=health.SetSize
health.SetHeight=health.SetSize
health.SetPoint=health.SetSize
health.ClearAllPoints=health.SetSize
tip.StatusBar=health

local function nativeBounds(width,height)
 tip.width,tip.height=width,height
 if tip.secretSizeEvent then width,height=secret,secret end
 if tip.hooks.OnSizeChanged then tip.hooks.OnSizeChanged(tip,width,height) end
end
local function flushNativeReflow(self)
 if self.reflowPending then
  self.reflowPending=nil
  nativeBounds(166,90)
 end
end
function tip:GetSize()
 flushNativeReflow(self)
 if self.denySize then error('cannot measure a restricted tooltip') end
 return self.secretWidth and secret or self.width,self.secretHeight and secret or self.height
end
function tip:GetWidth()
 local width=self:GetSize()
 return width
end
function tip:GetHeight()
 local _,height=self:GetSize()
 return height
end
local nativeSetPadding=tip.SetPadding
function tip:SetPadding(...)
 nativeSetPadding(self,...)
 if self.reflowOnFlush then self.reflowPending=true end
end
function tip:SetSize(width,height)
 assert(type(width)=='number' and type(height)=='number','size repair used restricted geometry')
 assert(self.paddingWrites and self.paddingWrites>self.paddingWritesBeforeBuild,
  'size repair must try native layout before writing dimensions')
 sizeWrites=sizeWrites+1
 local secretSizeEvent=self.secretSizeEvent
 if self.confirmSizeWrite then self.secretSizeEvent=false end
 nativeBounds(width,height)
 self.secretSizeEvent=secretSizeEvent
end
local nativeShow=tip.Show
function tip:Show()
 showAttempts=showAttempts+1
 nativeShow(self)
end

local function build(width,height,kind)
 tip.paddingWritesBeforeBuild=tip.paddingWrites or 0
 tip:ProcessNativeTooltip(kind or unit)
 nativeBounds(width,height)
 return showAttempts,sizeWrites
end
local function preserve(width,height,kind)
 local shows,writes=build(width,height,kind)
 AdvanceFrame()
 assert(sizeWrites==writes and tip.width==width and tip.height==height,
  'combat fallback changed valid, rich, or unrelated tooltip geometry')
 assert(showAttempts==shows,'combat fallback called Show')
end
local function shrink()
 local shows,writes=build(580,445)
 AdvanceFrame()
 assert(sizeWrites==writes+1,'the oversized five-line unit tooltip must shrink after the native build')
 assert(tip.width>=126 and tip.width<340 and tip.height>=65 and tip.height<235,
  'repaired dimensions must contain the visible lines without keeping the old rectangle')
 assert(showAttempts==shows and backpack.shown and health.shown and healthWrites==0 and tip.StatusBar==health,
  'unit tooltip compaction disturbed the tooltip, its native health bar, or the backpack')
end
'''


COMBAT_COMPACTION = r'''
addon.InitializeTooltips()
tip.secretTextSize=true
preserve(580,445)
combat=true
tip.widgetContainer=CreateFrame('Frame')
tip.widgetContainer:Show()
tip.widgetContainer.shownWidgetCount=0
tip.insertedFrames={tip.widgetContainer}
tip.lineHeight=36
shrink()
assert(tip.height>=#lineWidths*tip.lineHeight,
 'restricted text width must not discard the readable text height')
tip.lineHeight=nil

-- A denied size getter can use the native resize event as evidence, but
-- it should get only one estimated size per tooltip build.
tip.denySize=true
tip.secretTextSize=false
tip.denyTextSize=true
shrink()
local prior=sizeWrites
nativeBounds(580,445)
AdvanceFrame()
AdvanceFrame()
assert(sizeWrites==prior,'an opaque native tooltip was compacted twice in the same build')
shrink()
tip.secretSizeEvent=true
preserve(580,445)
tip.secretSizeEvent=false
tip.denySize=false
tip.denyTextSize=false
tip.secretWidth,tip.secretHeight=true,true
shrink()
tip.secretHeight=false
shrink()
tip.secretWidth,tip.secretHeight=false,false

tip.secretTextSize=true
tip.reflowOnFlush=true
for _,denySize in ipairs({false,true}) do
 tip.denySize=denySize
 local shows,writes=build(580,445)
 AdvanceFrame()
 assert(tip.width==166 and tip.height==90 and sizeWrites==writes and showAttempts==shows,
  'combat fallback overwrote successful native reflow')
end
tip.reflowOnFlush=false
tip.denySize=false
preserve(166,90)
tip.secretWidth=true
preserve(580,90)
tip.secretWidth=false
tip.secretHeight=true
preserve(166,445)
tip.secretHeight=false
preserve(580,445,item)
tip.getterName='GetUnit'
preserve(580,445)
tip.getterName='GetWorldCursor'
tip.widgetContainer.shownWidgetCount=1
preserve(580,445)
tip.widgetContainer.shownWidgetCount=secret
preserve(580,445)
tip.widgetContainer.shownWidgetCount=0
tip.statusBarPool={GetNumActive=function() return 1 end}
preserve(580,445)
tip.statusBarPool=nil
tip.progressBarPool={GetNumActive=function() return 1 end}
preserve(580,445)
tip.progressBarPool=nil
tip.minimumWidth,tip.forcedWidth=580,true
preserve(580,445)
tip.minimumWidth,tip.forcedWidth=nil,nil

local _,prior=build(580,445)
tip:ProcessNativeTooltip(item,true)
AdvanceFrame()
assert(sizeWrites==prior,'appended item data was treated as a short unit-only build')
assert(rawReads==0,'unit compaction tried to read raw unit identity or tooltip text')
'''


COMBAT_TRANSITION_SETUP = r'''
local frames={}
local newFrame=CreateFrame
function CreateFrame(...)
 local frame=newFrame(...)
 frames[#frames+1]=frame
 frame.events={}
 function frame:RegisterEvent(event) self.events[event]=true end
 return frame
end
local function dispatch(event)
 for _,frame in ipairs(frames) do
  if frame.events[event] and frame.OnEvent then
   frame:OnEvent(event)
  end
 end
end
local function enterCombat()
 combat=true
 dispatch('PLAYER_REGEN_DISABLED')
end

local hideAttempts,rebuilds=0,0
function tip:Hide()
 hideAttempts=hideAttempts+1
 self.shown=false
 if self.hooks.OnHide then self.hooks.OnHide(self) end
end
local nativeBuild=tip.ProcessNativeTooltip
function tip:ProcessNativeTooltip(...)
 rebuilds=rebuilds+1
 nativeBuild(self,...)
end
function tip:NumLines()
 if self.denyLineCount then error('tooltip line count is restricted in combat') end
 return self.secretLineCount and secret or self.lineCount or #lineWidths
end

local function openBeforeCombat()
 combat=false
 tip.denySize,tip.denyTextSize,tip.secretSizeEvent=false,false,false
 tip.lineCount=nil
 local shows,writes=build(166,90)
 AdvanceFrame()
 assert(sizeWrites==writes and tip.width==166 and tip.height==90,
  'the pre-combat hover should start at its normal dimensions')
 return shows,writes,tip:GetPrimaryTooltipInfo()
end

addon.InitializeTooltips()
'''


COMBAT_TRANSITION = r'''
local shows,writes,primary=openBeforeCombat()
local priorRebuilds=rebuilds
tip.denySize,tip.denyTextSize=true,true
-- The same hover grows as the client switches to combat. The geometry
-- becomes restricted and the client never announces a usable size change.
tip.width,tip.height=580,445
enterCombat()
AdvanceFrame()
assert(sizeWrites==writes+1 and tip.width==166 and tip.height==90,
 'combat onset must restore the last compact bounds of the already-visible world-unit tooltip')
assert(tip:GetPrimaryTooltipInfo()==primary and showAttempts==shows and hideAttempts==0 and rebuilds==priorRebuilds,
 'repair must preserve the original hover through combat without Show, Hide, or a rebuild')
AdvanceFrame()
assert(sizeWrites==writes+1 and PendingTooltipChecks()==0,'combat onset must not poll or repeatedly resize the tooltip')

-- The native size change can arrive after the combat event. The one
-- public dimension and the cached bounds identify the same oversized card.
shows,writes,primary=openBeforeCombat()
enterCombat()
AdvanceFrame()
assert(sizeWrites==writes and tip.width==166 and tip.height==90,
 'the combat event should leave a still-compact hover alone')
tip.denyTextSize=true
tip.secretWidth=true
tip.secretSizeEvent=true
nativeBounds(580,445)
AdvanceFrame()
assert(sizeWrites==writes+1 and tip.width==166 and tip.height==90 and tip:GetPrimaryTooltipInfo()==primary,
 'the existing hover must recover when native layout expands after the combat event')
tip.secretWidth=false

-- Blizzard can clear lines and rebuild a stationary hover using its existing
-- primary info table. The same native hover still owns the compact snapshot.
shows,writes,primary=openBeforeCombat()
priorRebuilds=rebuilds
enterCombat()
tip.denySize,tip.denyTextSize,tip.secretSizeEvent=true,true,true
tip.infoList={}
tip.hooks.OnTooltipCleared(tip)
tip:ProcessNativeTooltip(unit,nil,nil,primary)
nativeBounds(580,445)
tip.confirmSizeWrite=stalledCombatRecovery
AdvanceFrame()
tip.confirmSizeWrite=nil
assert(sizeWrites==writes+1 and tip.width==166 and tip.height==90 and tip:GetPrimaryTooltipInfo()==primary,
 'clearing lines for a native refresh must keep the snapshot bound to the same primary tooltip')
assert(rebuilds==priorRebuilds+1 and showAttempts==shows+1 and hideAttempts==0,
 'repair must allow the native refresh without initiating another')

-- No saved size may cross to another primary record, even to another unit
-- with the same number of lines, or to a card that gains richer content.
for _,kind in ipairs({item,unit}) do
 shows,writes=openBeforeCombat()
 enterCombat()
 tip.denySize,tip.denyTextSize,tip.secretSizeEvent=true,true,true
 build(232,113,kind)
 AdvanceFrame()
 assert(sizeWrites==writes and tip.width==232 and tip.height==113,
  'a newly hovered tooltip inherited the previous hover dimensions')
end
shows,writes=openBeforeCombat()
tip.statusBarPool={GetNumActive=function() return 1 end}
tip.denySize,tip.denyTextSize,tip.secretSizeEvent=true,true,true
nativeBounds(580,445)
enterCombat()
AdvanceFrame()
assert(sizeWrites==writes and tip.width==580 and tip.height==445,
 'the combat transition must preserve a world tooltip with native decorations')
tip.statusBarPool=nil

shows,writes=openBeforeCombat()
tip.minimumWidth,tip.forcedWidth=580,true
tip.denySize,tip.denyTextSize=true,true
tip.width,tip.height=580,445
enterCombat()
AdvanceFrame()
assert(sizeWrites==writes and tip.width==580 and tip.height==445,
 'the combat transition must preserve an explicitly forced minimum width')
tip.minimumWidth,tip.forcedWidth=nil,nil

shows,writes=openBeforeCombat()
tip.lineCount=#lineWidths+(stalledCombatRecovery and 2 or 1)
tip.denySize,tip.denyTextSize=true,true
tip.width,tip.height=580,445
enterCombat()
AdvanceFrame()
assert(sizeWrites==writes and tip.width==580 and tip.height==445,
 'the combat transition must not apply a cached size after the unit tooltip gains a line')

assert(healthWrites==0 and health.shown and backpack.shown and rawReads==0,
 'combat onset must preserve the native health bar, backpack, and restricted content')
'''


STALLED_COMBAT_RECOVERY = r'''
local nativeResize,nativeHide=tip.SetSize,tip.Hide
local resizeFailure,resizeAttempts,denyHide=nil,0,false
function tip:SetSize(width,height)
 resizeAttempts=resizeAttempts+1
 assert(type(width)=='number' and type(height)=='number','repair passed a restricted size to the tooltip')
 if resizeFailure=='blocked' then error('tooltip dimensions are restricted in combat') end
 if resizeFailure~='ignored' then nativeResize(self,width,height) end
end
function tip:Hide()
 assert(combat and self.shown and not (self.protected or self.forbidden),
  'recovery dismissed a protected, hidden, or out-of-combat tooltip')
 if denyHide then
  hideAttempts=hideAttempts+1
  error('native tooltip dismissal is restricted')
 end
 nativeHide(self)
 self.infoList={}
 self.padding={0,0,0,0}
end

local function settle()
 for _=1,4 do AdvanceFrame() end
 assert(PendingTooltipChecks()==0,'tooltip recovery kept scheduling checks')
end

local function expectDismissal(hides,shows,builds)
 settle()
 assert(hideAttempts==hides+1 and not tip.shown,'the unrecoverable giant tooltip stayed open in combat')
 assert(showAttempts==shows and rebuilds==builds,'recovery requested another native Show or tooltip rebuild')
 assert(healthWrites==0 and backpack.shown and rawReads==0,
  'recovery touched the health bar, backpack, or restricted text')
 nativeBounds(tip.width,tip.height)
 settle()
 assert(hideAttempts==hides+1,'a later size notification dismissed the same tooltip twice')
end

for _,mode in ipairs({'ignored','blocked'}) do
 openBeforeCombat()
 local hides,shows,builds,attempts=hideAttempts,showAttempts,rebuilds,resizeAttempts
 resizeFailure=mode
 enterCombat()
 nativeBounds(580,445)
 expectDismissal(hides,shows,builds)
 assert(resizeAttempts==attempts+1,'recovery skipped the resize attempt or kept retrying it')

 -- Blizzard can display another unit card immediately, while combat is still active.
 resizeFailure=nil
 build(166,90)
 settle()
 assert(tip.shown and tip.width==166 and tip.height==90 and hideAttempts==hides+1,
  'a regular world tooltip could not reopen natively during the same combat')
end

-- The pre-combat snapshot can be the only usable geometry when a
-- stationary hover becomes restricted. A successful call alone proves nothing.
openBeforeCombat()
local hides,shows,builds=hideAttempts,showAttempts,rebuilds
tip.denySize,tip.denyTextSize,tip.secretSizeEvent=true,true,true
enterCombat()
nativeBounds(580,445)
expectDismissal(hides,shows,builds)

-- Adding one threat line can enlarge a stationary hover, including when
-- Blizzard rebuilds the lines while retaining the same primary info.
for _,nativeRefresh in ipairs({false,true}) do
 local _,_,primary=openBeforeCombat()
 hides,shows,builds=hideAttempts,showAttempts,rebuilds
 tip.denyTextSize=true
 tip.lineCount=#lineWidths+1
 enterCombat()
 if nativeRefresh then
  tip.infoList={}
  tip.hooks.OnTooltipCleared(tip)
  tip:ProcessNativeTooltip(unit,nil,nil,primary)
  shows,builds=shows+1,builds+1
 end
 nativeBounds(580,445)
 settle()
 assert(tip.shown and tip:GetPrimaryTooltipInfo()==primary and tip.width==166
  and tip.height>=114 and tip.height<230 and hideAttempts==hides
  and showAttempts==shows and rebuilds==builds,'same-hover compaction did not leave room for a new native threat line')
end

-- An inaccessible native line count permits dismissal of the exact stuck
-- hover, but provides no basis for a guessed resize or dismissing a healthy tip.
for _,field in ipairs({'denyLineCount','secretLineCount'}) do
 openBeforeCombat()
 hides,shows,builds=hideAttempts,showAttempts,rebuilds
 local attempts=resizeAttempts
 tip[field]=true
 enterCombat()
 settle()
 assert(tip.shown and hideAttempts==hides and resizeAttempts==attempts,
  'a compact tooltip was disturbed when its line count became restricted')
 tip.denySize,tip.secretSizeEvent=true,true
 nativeBounds(580,445)
 expectDismissal(hides,shows,builds)
 assert(resizeAttempts==attempts,'recovery guessed a tooltip size without a readable native line count')
 tip[field]=nil
end

-- A previously confirmed correction can be overwritten by a later native
-- resize without another tooltip build or a new primary information table.
openBeforeCombat()
hides,shows,builds=hideAttempts,showAttempts,rebuilds
enterCombat()
nativeBounds(580,445)
settle()
assert(tip.shown and tip.width<300 and tip.height<230 and hideAttempts==hides,
 'a repaired hover was unnecessarily dismissed')
resizeFailure='ignored'
nativeBounds(580,445)
expectDismissal(hides,shows,builds)
resizeFailure=nil

-- A client refusal must not leave an active repair that tries to Hide
-- the same tooltip on every subsequent size event.
openBeforeCombat()
hides,shows,builds=hideAttempts,showAttempts,rebuilds
resizeFailure,denyHide='ignored',true
enterCombat()
nativeBounds(580,445)
settle()
assert(tip.shown and hideAttempts==hides+1,'a blocked native Hide should be attempted once')
nativeBounds(600,465)
settle()
assert(tip.shown and hideAttempts==hides+1 and showAttempts==shows and rebuilds==builds,
 'recovery retried a blocked native Hide or tried to forcibly reopen the tooltip')
resizeFailure,denyHide=nil,false

-- A replacement tooltip can open between the attempted write and its
-- verification. Public size is not a license to dismiss unrelated content.
for _,kind in ipairs({item,unit}) do
 openBeforeCombat()
 hides=hideAttempts
 resizeFailure='ignored'
 enterCombat()
 nativeBounds(580,445)
 AdvanceFrame()
 assert(tip.shown and hideAttempts==hides,'recovery must allow a frame for native layout to finish')
 build(232,113,kind)
 settle()
 assert(tip.shown and tip.width==232 and tip.height==113 and hideAttempts==hides,
  'recovery dismissed a tooltip that replaced the oversized unit hover')
end

-- Even the same tooltip can acquire additional content or become protected
-- while a deferred size check is waiting.
for _,field in ipairs({'minimumWidth','lineCount','protected','forbidden','statusBarPool'}) do
 openBeforeCombat()
 hides=hideAttempts
 enterCombat()
 nativeBounds(580,445)
 AdvanceFrame()
 if field=='minimumWidth' then tip.minimumWidth,tip.forcedWidth=580,true
 elseif field=='lineCount' then tip.lineCount=#lineWidths+2
 elseif field=='statusBarPool' then tip.statusBarPool={GetNumActive=function() return 1 end}
 else tip[field]=true end
 settle()
 assert(tip.shown and hideAttempts==hides,'recovery dismissed a tooltip after a change in '..field)
 tip[field],tip.forcedWidth=nil,nil
end
resizeFailure=nil

-- A waiting fallback must expire when combat ends.
openBeforeCombat()
hides=hideAttempts
enterCombat()
resizeFailure='ignored'
nativeBounds(580,445)
AdvanceFrame()
combat=false
dispatch('PLAYER_REGEN_ENABLED')
settle()
assert(tip.shown and hideAttempts==hides,'recovery dismissed a tooltip after combat had ended')
resizeFailure=nil

-- A newly opened hover alone cannot justify a fallback when the native
-- dimensions are secret and there is no pre-combat snapshot for its info.
openBeforeCombat()
hides=hideAttempts
enterCombat()
tip.denySize,tip.denyTextSize,tip.secretSizeEvent=true,true,true
build(166,90)
settle()
assert(tip.shown and hideAttempts==hides,'recovery dismissed an unmeasurable fresh unit tooltip')
'''


def verify_unit_tooltip_padding(tooltip_source, verify_deferred=False, verify_minimum_width=False,
                                verify_unit_bounds=False, verify_combat_compaction=False,
                                verify_combat_transition=False, verify_stalled_combat_recovery=False):
    lua = LuaRuntime()
    lua.execute(SETUP)
    if verify_deferred:
        lua.execute(DEFERRED_REFLOW_SETUP)
        lua.execute(tooltip_source, "DakUnitFrames", lua.globals().addon)
        lua.execute(DEFERRED_REFLOW)
        print("PASS: unit tooltip sizing after native layout, hover replacement, decorations and stable scale")
        if verify_minimum_width:
            lua = LuaRuntime()
            lua.execute(SETUP + DEFERRED_REFLOW_SETUP)
            lua.execute(tooltip_source, "DakUnitFrames", lua.globals().addon)
            lua.execute(MINIMUM_WIDTH_REFLOW)
            print("PASS: stale native widget minimum widths clear without changing active, forced, or unrelated widths")
        if verify_unit_bounds:
            lua = LuaRuntime()
            lua.execute(SETUP + DEFERRED_REFLOW_SETUP)
            lua.globals().combatCompaction = verify_combat_compaction
            lua.execute(tooltip_source, "DakUnitFrames", lua.globals().addon)
            lua.execute(UNIT_BOUNDS)
            print("PASS: oversized native unit bounds recover after layout without touching rich or restricted tooltips")
        if verify_combat_compaction:
            lua = LuaRuntime()
            lua.execute(SETUP + DEFERRED_REFLOW_SETUP)
            lua.execute(tooltip_source, "DakUnitFrames", lua.globals().addon)
            lua.execute(COMBAT_COMPACTION_SETUP + COMBAT_COMPACTION)
            print("PASS: short in-combat unit tooltips compact with opaque geometry and preserve native content")
        if verify_combat_transition:
            lua = LuaRuntime()
            lua.execute(SETUP + DEFERRED_REFLOW_SETUP)
            lua.globals().stalledCombatRecovery = verify_stalled_combat_recovery
            lua.execute(tooltip_source, "DakUnitFrames", lua.globals().addon)
            lua.execute(COMBAT_COMPACTION_SETUP + COMBAT_TRANSITION_SETUP + COMBAT_TRANSITION)
            print("PASS: a visible world-unit tooltip stays compact through combat with a stationary cursor")
        if verify_stalled_combat_recovery:
            lua = LuaRuntime()
            lua.execute(SETUP + DEFERRED_REFLOW_SETUP)
            lua.execute(tooltip_source, "DakUnitFrames", lua.globals().addon)
            lua.execute(COMBAT_COMPACTION_SETUP + COMBAT_TRANSITION_SETUP + STALLED_COMBAT_RECOVERY)
            print("PASS: an unrecoverable giant combat tooltip is dismissed once and native tooltips can reopen")
        return
    lua.execute(tooltip_source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r'''
    addon.InitializeTooltips()
    local tip=GameTooltip
    local unit,item=Enum.TooltipDataType.Unit,Enum.TooltipDataType.Item
    local function stale()
     tip.padding={220,230,3,4}
    end
    local function expectPadding(tooltip,r,b,l,t)
     local actualRight,actualBottom,actualLeft,actualTop=tooltip:GetPadding()
     assert(actualRight==r and actualBottom==b and actualLeft==l and actualTop==t,'unexpected tooltip padding')
    end
    local function visibleRegion()
     local region=CreateFrame('Frame')
     region:Show()
     return region
    end

    -- Native OnShow reserves space for an item card. The next hover reuses the visible frame.
    tip.ItemTooltip=visibleRegion()
    tip.nativeShow=stale
    tip:ProcessNativeTooltip(item)
    expectPadding(tip,220,230,3,4)
    tip.ItemTooltip.shown=false
    tip:ProcessNativeTooltip(unit)
    assert(tip.showCalls==1,'the native OnShow callback must not repeat for a visible tooltip')
    expectPadding(tip,0,0,3,4)
    local w,h=tip:GetSize()
    assert(w==145 and h==58,'world unit tooltip should fit the native content after padding is cleared')

    -- A unit segment appended to a different primary tooltip is not a unit hover.
    stale()
    tip:ProcessNativeTooltip(item)
    tip:ProcessNativeTooltip(unit,true)
    expectPadding(tip,220,230,3,4)
    tip:ProcessNativeTooltip(unit)
    expectPadding(tip,0,0,3,4)
    stale()
    tip:ProcessNativeTooltip(unit,true)
    expectPadding(tip,220,230,3,4)

    for _,field in ipairs({'ItemTooltip','BottomFontString','widgetContainer'}) do
     tip[field]=visibleRegion()
     tip:ProcessNativeTooltip(unit)
     expectPadding(tip,220,230,3,4)
     tip[field].shown=false
    end
    tip.insertedFrames={visibleRegion()}
    tip:ProcessNativeTooltip(unit)
    expectPadding(tip,220,230,3,4)
    tip.insertedFrames[1].shown=false
    tip.IsEmbedded=true
    tip:ProcessNativeTooltip(unit)
    expectPadding(tip,220,230,3,4)
    tip.IsEmbedded=false

    ShoppingTooltip1.padding={40,60,3,4}
    ShoppingTooltip1:ProcessNativeTooltip(unit)
    expectPadding(ShoppingTooltip1,40,60,3,4)
    for _,field in ipairs({'protected','forbidden'}) do
     tip[field]=true
     tip:ProcessNativeTooltip(unit)
     expectPadding(tip,220,230,3,4)
     tip[field]=false
    end
    tip.padding={220,secret,3,4}
    tip:ProcessNativeTooltip(unit)
    expectPadding(tip,220,secret,3,4)
    tip.padding={0,-2,3,4}
    local writes=tip.paddingWrites
    tip:ProcessNativeTooltip(unit)
    expectPadding(tip,0,-2,3,4)
    assert(tip.paddingWrites==writes,'padding which does not expand the right or bottom needs no write')

    stale()
    enabled=false
    tip:ProcessNativeTooltip(unit)
    expectPadding(tip,220,230,3,4)
    enabled=true
    SetAddonLoaded('TipTac',true)
    addon.RefreshTooltips()
    tip:ProcessNativeTooltip(unit)
    expectPadding(tip,220,230,3,4)
    SetAddonLoaded('TipTac',false)
    addon.RefreshTooltips()
    combat=true
    tip:ProcessNativeTooltip(unit)
    expectPadding(tip,0,0,3,4)
    combat=false

    -- GetScale returns the native quantized result, so a refresh must not compound the setting.
    tip:SetScale(.91337)
    scaleOption=115
    addon.RefreshTooltips()
    local adjusted=tip:GetScale()
    assert(math.abs(adjusted-.91337*1.15)<.000001)
    addon.RefreshTooltips()
    addon.RefreshTooltips()
    assert(tip:GetScale()==adjusted,'repeated refreshes enlarged a tooltip after native rounding')
    enabled=false
    addon.RefreshTooltips()
    assert(tip:GetScale()==.91337,'disabling the skin must restore the native scale')
    ''')
    print("PASS: native world unit tooltip padding refresh, protected and embedded exceptions, and stable scale")


if __name__ == "__main__":
    addon = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_unit_tooltip_padding((addon / "Tooltips.lua").read_text(), verify_deferred=True, verify_minimum_width=True,
                                verify_unit_bounds=True, verify_combat_compaction=True, verify_combat_transition=True,
                                verify_stalled_combat_recovery=True)
