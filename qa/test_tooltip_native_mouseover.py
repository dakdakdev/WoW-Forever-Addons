"""Check that Dak leaves the shared native hover and comparison lifecycle alone."""

from pathlib import Path

from lupa.lua51 import LuaRuntime


SETUP = r'''
local methods={}
local frameType={__index=methods}
local eventFrames={}
nativeInterference={}
local stock='Fonts/FRIZQT__.TTF'

local function record(frame,action)
 if frame and frame.nativeHover then
  nativeInterference[#nativeInterference+1]=frame.name..': '..action
 end
end

function CreateFrame(kind,name)
 local frame=setmetatable({kind=kind,name=name,count=0,hooks={},events={},scale=1},frameType)
 if name then _G[name]=frame end
 return frame
end
function methods:RegisterEvent(event) self.events[event]=true end
function methods:SetScript(key,callback)
 record(self,'SetScript '..key)
 self[key]=callback
 if key=='OnEvent' then eventFrames[#eventFrames+1]=self end
end
function methods:HookScript(key,callback)
 record(self,'HookScript '..key)
 self.hooks[key]=callback
end
function Dispatch(event)
 for _,frame in ipairs(eventFrames) do
  if frame.events[event] then frame:OnEvent(event) end
 end
end
function methods:IsForbidden() return self.forbidden end
function methods:IsProtected() return self.protected end
function methods:IsShown() return self.shown==true end
function methods:NumLines() return self.count end
function methods:GetScale() return self.scale end
function methods:SetScale(scale) record(self,'SetScale'); self.scale=scale end
function methods:GetOwner() return self.owner end
function methods:GetSize() record(self,'GetSize'); return self.width,self.height end
function methods:GetWidth() record(self,'GetWidth'); return self.width end
function methods:GetMinimumWidth() record(self,'GetMinimumWidth'); return 0,false end
function methods:GetPadding() record(self,'GetPadding'); return 0,0,0,0 end
function methods:GetAnchorType() return 'ANCHOR_NONE' end
function methods:GetEffectiveScale() return 1 end
function methods:GetPrimaryTooltipInfo() record(self,'GetPrimaryTooltipInfo'); return self.info end
function methods:GetProcessingTooltipInfo() record(self,'GetProcessingTooltipInfo'); return self.info end

for _,operation in ipairs({'SetWidth','SetHeight','SetSize','SetMinimumWidth','SetPadding','ClearPadding',
 'SetOwner','ClearAllPoints','SetPoint','Hide','SetFrameLevel','SetFrameStrata'}) do
 methods[operation]=function(self) record(self,operation) end
end

function methods:GetFont() return self.face,self.size,self.flags end
function methods:SetFont(face,size,flags)
 record(self,'SetFont')
 self.face,self.size,self.flags=face,size,flags
 return true
end
function methods:GetShadowColor() return unpack(self.shadow) end
function methods:SetShadowColor(...)
 record(self,'SetShadowColor')
 self.shadow={...}
end
function methods:GetShadowOffset() return unpack(self.offset) end
function methods:SetShadowOffset(...)
 record(self,'SetShadowOffset')
 self.offset={...}
end
function methods:GetCenterColor() return unpack(self.center) end
function methods:SetCenterColor(...)
 record(self,'SetCenterColor')
 self.center={...}
end
function methods:GetBorderColor() return unpack(self.border) end
function methods:SetBorderColor(...)
 record(self,'SetBorderColor')
 self.border={...}
end
local function nativeFont(region,size)
 region.face,region.size,region.flags=stock,size,''
 region.shadow,region.offset={0,0,0,.4},{0,0}
end
local function nativeLine(frame,left,right)
 frame.count=frame.count+1
 for column,content in pairs({Left=left,Right=right}) do
  local name=frame.name..'Text'..column..frame.count
  local region=_G[name] or CreateFrame('FontString',name)
  region.nativeHover=frame.nativeHover
  region.text=content
  region.color=column=='Left' and 'yellow' or 'money'
  region.justify=column=='Left' and 'LEFT' or 'RIGHT'
  nativeFont(region,frame.count==1 and 15 or 12)
 end
end
local function nativeShow(frame)
 if frame.shown then return end
 frame.shown=true
 if frame.hooks.OnShow then frame.hooks.OnShow(frame) end
end
function methods:Show()
 record(self,'Show')
 nativeShow(self)
end
function methods:AddLine(text) nativeLine(self,text) end
function methods:AddDoubleLine(left,right) nativeLine(self,left,right) end
function methods:SetText(text)
 self.count=0
 nativeLine(self,text)
end
function methods:ProcessInfo(info)
 self.count=0
 self.info=info
 nativeLine(self,info.title)
 nativeLine(self,info.body or 'Binds when equipped')
 nativeShow(self)
end

function hooksecurefunc(target,member,callback)
 if type(target)=='string' then
  if target=='GameTooltip_SetDefaultAnchor' or target=='GameTooltip_InsertFrame' then
   nativeInterference[#nativeInterference+1]='global hook '..target
  end
  target,member,callback=_G,target,member
 else
  record(target,'method hook '..member)
 end
 local native=assert(target[member],member)
 target[member]=function(...)
  native(...)
  callback(...)
 end
end
Enum={TooltipDataType={Unit=2,Item=0}}
TooltipDataProcessor={AllTypes='ALL'}
function TooltipDataProcessor.AddTooltipPostCall()
 nativeInterference[#nativeInterference+1]='global tooltip data postcall'
end
function GameTooltip_SetDefaultAnchor(frame,owner) frame.owner=owner end
function GameTooltip_InsertFrame() end
function SharedTooltip_SetBackdropStyle() end
secret={}
function issecretvalue(value) return value==secret end
C_Timer={After=function()
 nativeInterference[#nativeInterference+1]='deferred tooltip repair'
end}
function InCombatLockdown() return combat==true end
addon={
 OptionEnabled=function(key) return key=='tooltips' and enabled end,
 OptionValue=function(key)
  return ({tooltipOpacity=82,tooltipScale=125,tooltipAccent='gold'})[key]
 end,
 BindLayoutLayer=function(_,frame) record(frame,'BindLayoutLayer') end,
 UnbindLayoutLayer=function(frame) record(frame,'UnbindLayoutLayer') end,
}
enabled=true
UIParent=CreateFrame('Frame','UIParent')
UIParent.width,UIParent.height=1600,900
DakUnitFramesDB={tooltipLayout={x=110,y=-125}}

local function createTooltip(name,nativeHover)
 local frame=CreateFrame('GameTooltip',name)
 local slice=CreateFrame('Frame',name..'NineSlice')
 local header=CreateFrame('FontString',name..'CompareHeader')
 frame.nativeHover,slice.nativeHover,header.nativeHover=nativeHover,nativeHover,nativeHover
 frame.NineSlice=slice
 slice.center,slice.border={.1,.1,.1,.9},{.2,.2,.2,.8}
 frame.CompareHeader={Label=header}
 nativeFont(header,14)
 return frame
end

GameTooltip=createTooltip('GameTooltip',true)
ShoppingTooltip1=createTooltip('ShoppingTooltip1',true)
ShoppingTooltip2=createTooltip('ShoppingTooltip2',true)
ItemRefTooltip=createTooltip('ItemRefTooltip')
ItemRefShoppingTooltip1=createTooltip('ItemRefShoppingTooltip1')
ItemRefShoppingTooltip2=createTooltip('ItemRefShoppingTooltip2')
'''


EXERCISE = r'''
local dak='Interface\\AddOns\\DakUnitFrames\\Media\\LiberationSans-Bold.ttf'
local stock='Fonts/FRIZQT__.TTF'
local unit={title='Blackhand Elite',body='Level 61',getterName='GetWorldCursor',tooltipData={type=2}}
local item={title='Master’s Bracers',tooltipData={type=0}}

addon.InitializeTooltips()

-- The client owns regular bag, comparison and world hovers through rebuilds.
GameTooltip_SetDefaultAnchor(GameTooltip,UIParent)
GameTooltip:ProcessInfo(item)
GameTooltip:AddDoubleLine('Auction','149g')
ShoppingTooltip1:ProcessInfo(item)
ShoppingTooltip2:ProcessInfo(item)
ShoppingTooltip1:AddLine('+21 Shadow Damage')
SharedTooltip_SetBackdropStyle(GameTooltip,nil,false)
GameTooltip:ProcessInfo(unit)
local hoverText=GameTooltipTextLeft1
assert(hoverText.face==stock and GameTooltipTextLeft2.size==12)
assert(ShoppingTooltip1TextLeft3.face==stock and ShoppingTooltip2TextLeft1.face==stock)

-- The native frame can reprocess the same info or create a fresh table
-- with the same cursor target. The addon never reads or writes its bounds.
combat=true
GameTooltip.width,GameTooltip.height=secret,secret
Dispatch('PLAYER_REGEN_DISABLED')
unit.body='100% Threat'
GameTooltip:ProcessInfo(unit)
GameTooltip:ProcessInfo({title=unit.title, body=unit.body, getterName=unit.getterName, tooltipData=secret})
assert(GameTooltip.shown and GameTooltip.owner==UIParent)
assert(GameTooltipTextLeft1==hoverText and hoverText.face==stock)
assert(GameTooltipTextLeft2.text=='100% Threat' and GameTooltip.scale==1)
combat=false
Dispatch('PLAYER_REGEN_ENABLED')
addon.RefreshTooltips()

-- Dedicated item links and their comparison cards still use the Dak skin.
local header=ItemRefShoppingTooltip1.CompareHeader.Label
ItemRefTooltip:ProcessInfo(item)
ItemRefTooltip:AddDoubleLine('Vendor','93s 71c')
ItemRefShoppingTooltip1:ProcessInfo(item)
ItemRefShoppingTooltip1:AddLine('+21 Shadow Damage')
ItemRefShoppingTooltip2:SetText('Alternate item')
assert(ItemRefTooltipTextLeft1.face==dak and ItemRefTooltipTextLeft1.size==15)
assert(ItemRefTooltipTextRight3.face==dak and ItemRefTooltipTextRight3.justify=='RIGHT')
assert(ItemRefTooltipTextRight3.text=='93s 71c' and ItemRefTooltipTextRight3.color=='money')
assert(ItemRefTooltip.scale==1.25 and ItemRefTooltip.NineSlice.center[4]==.82)
assert(header.face==dak and header.size==14)
assert(ItemRefShoppingTooltip1TextLeft3.face==dak and ItemRefShoppingTooltip2TextLeft1.face==dak)

-- A subsequent native rebuild of an already-visible link still gets styled.
ItemRefTooltip:ProcessInfo({title='Another link'})
assert(ItemRefTooltipTextLeft1.face==dak and ItemRefTooltipTextLeft1.text=='Another link')
combat=true
ItemRefTooltip:AddLine('Locked')
assert(ItemRefTooltipTextLeft3.face==stock)
combat=false
addon.RefreshTooltips()
assert(ItemRefTooltipTextLeft3.face==dak)

enabled=false
addon.RefreshTooltips()
assert(ItemRefTooltipTextLeft1.face==stock and ItemRefTooltipTextLeft1.shadow[4]==.4)
assert(ItemRefTooltip.scale==1 and ItemRefTooltip.NineSlice.center[4]==.9)
assert(header.face==stock and ItemRefShoppingTooltip2TextLeft1.face==stock)
ItemRefTooltip:AddDoubleLine('Auction','7g')
assert(ItemRefTooltipTextRight4.face==stock)
enabled=true
addon.RefreshTooltips()
assert(ItemRefTooltipTextRight4.face==dak)

assert(#nativeInterference==0, table.concat(nativeInterference,', '))
'''


def verify_tooltip_native_mouseover(typography_source, tooltip_source):
    lua = LuaRuntime()
    lua.execute(SETUP)
    addon = lua.globals().addon
    lua.execute(typography_source, "DakUnitFrames", addon)
    lua.execute(tooltip_source, "DakUnitFrames", addon)
    lua.execute(EXERCISE)
    print("PASS: native combat hovers and their comparisons stay untouched, while standalone item links retain the Dak skin")


if __name__ == "__main__":
    addon_dir = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_tooltip_native_mouseover((addon_dir / "Typography.lua").read_text(),
                                   (addon_dir / "Tooltips.lua").read_text())
