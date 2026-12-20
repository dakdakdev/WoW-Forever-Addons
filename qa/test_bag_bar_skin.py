"""Verify native Forever bag slots receive the same square chrome as menu buttons."""

from pathlib import Path

from lupa.lua51 import LuaRuntime

from test_installer_action import ACTION_BAR_MOCK


def verify_bag_bar_skin(bag_source, button_source):
    lua = LuaRuntime()
    lua.execute(ACTION_BAR_MOCK)
    lua.execute(r'''
local frame=getmetatable(UIParent).__index
function frame:GetParent() return self.parent end
function frame:GetFrameLevel() return self.level or 0 end
function frame:SetFrameLevel(level) self.level=level end
function frame:EnableMouse(mouse) self.mouse=mouse end
function frame:SetAllPoints(anchor) self.allPoints=anchor or self.parent end
function frame:SetWidth(width) self.w=width end
function frame:SetHeight(height) self.h=height end
function frame:UnregisterEvent(event) self.events[event]=nil end
function frame:Show() self:SetShown(true) end
function frame:Hide() self:SetShown(false) end
function frame:SetColorTexture(...) self.color={...} end
function frame:SetTextColor(...) self.textColor={...} end
function frame:SetText(text) self.text=text end
function frame:SetDesaturation(value) self.saturation=value end
function frame:GetDesaturation() return self.saturation or 0 end
function frame:SetVertexColor(...) self.vertexColor={...} end
function frame:GetVertexColor() return unpack(self.vertexColor or {1,1,1,1}) end
function frame:CreateTexture()
 local texture=CreateFrame('Texture',nil,self)
 self.textures=self.textures or {}
 self.textures[#self.textures+1]=texture
 return texture
end
function addon.NewUIFontString(parent) return CreateFrame('FontString',nil,parent) end
function addon.OptionValue(key) return options[key] end
local installed={}
C_AddOns={IsAddOnLoaded=function(name) return installed[name] end}
function addonLoaded(name,loaded)
 installed[name]=loaded
 for _,widget in ipairs(frames) do
  if widget.events.ADDON_LOADED and widget.scripts.OnEvent then
   widget.scripts.OnEvent(widget,'ADDON_LOADED',name)
  end
 end
end

BagsBar=CreateFrame('Frame','BagsBar',UIParent)
BagSlotCluster=CreateFrame('Frame','BagSlotCluster',BagsBar)
GamepadBagBar=CreateFrame('Frame','GamepadBagBar',UIParent)
BagsBar.BorderArt=CreateFrame('Texture',nil,BagsBar)
BagsBar.BorderArt:SetAlpha(.73)
function nativeClick() return 'bag opened' end
function nativeDrag() return 'bag dragged' end
function bag(name,parent,w,h)
 local button=CreateFrame('Button',name,parent)
 button:SetSize(w or 45,h or 45)
 button.normal=CreateFrame('Texture',nil,button)
 button.pushed=CreateFrame('Texture',nil,button)
 button.highlight=CreateFrame('Texture',nil,button)
 button.SlotHighlightTexture=CreateFrame('Texture',nil,button)
 button.icon=CreateFrame('Texture',nil,button)
 button.normal:SetAlpha(.91)
 button.pushed:SetAlpha(.72)
 button.highlight:SetAlpha(.4)
 button.highlight:SetVertexColor(.94,.82,.72,.83)
 button.SlotHighlightTexture:Hide()
 function button:GetNormalTexture() return self.normal end
 function button:GetPushedTexture() return self.pushed end
 function button:GetHighlightTexture() return self.highlight end
 button:SetScript('OnClick',nativeClick)
 button:SetScript('OnReceiveDrag',nativeDrag)
 return button
end
MainMenuBarBackpackButton=bag('MainMenuBarBackpackButton',BagsBar)
MainMenuBarBackpackButton.FreeSlots=CreateFrame('FontString',nil,MainMenuBarBackpackButton)
MainMenuBarBackpackButton.FreeSlots:SetAlpha(.64)
CharacterBag0Slot=bag('CharacterBag0Slot',BagSlotCluster)
ReagentBag=bag('CharacterReagentBag0Slot',BagSlotCluster)
KeyRingButton=bag('KeyRingButton',BagsBar,33,45)
local hiddenBag=bag('CharacterBag3Slot',BagSlotCluster)
hiddenBag:Hide()
gamepadBag=bag(nil,GamepadBagBar)
function newPool()
 local pool={active={}}
 function pool:EnumerateActive() return pairs(self.active) end
 return pool
end
BagsBar.HorizontalDividersPool=newPool()
function BagsBar:UpdateDividers()
 local divider=CreateFrame('Frame',nil,self)
 divider:SetAlpha(.83)
 self.HorizontalDividersPool.active[divider]=true
 self.latestDivider=divider
end
BagsBar:UpdateDividers()
local bagButtons={MainMenuBarBackpackButton,CharacterBag0Slot,ReagentBag,KeyRingButton,hiddenBag,gamepadBag}
MainMenuBarBagManager={EnumerateBagButtons=function() return ipairs(bagButtons) end}
C_Container={CalculateTotalNumberOfFreeBagSlots=function() return freeSlots end}
''')
    lua.execute(bag_source, 'DakUnitFrames', lua.globals().addon)
    lua.execute(button_source, 'DakUnitFrames', lua.globals().addon)
    lua.execute(r'''
options.bagBar=true
options.bagBarFreeSlots=true
options.bagBarLowSpaceColor=true
freeSlots=2
local bag=MainMenuBarBackpackButton
local badge
assert(addon.InitializeBagBar())
for _,widget in ipairs(frames) do
 if widget:GetParent()==bag and widget.count then badge=widget end
end
assert(badge and badge.shown and not badge.mouse and badge.count.text==2 and badge.count.textColor[1]==1)
assert(bag.FreeSlots:GetAlpha()==0 and bag.icon:GetAlpha()==1)
assert(bag.normal:GetAlpha()==0 and bag.pushed:GetAlpha()==0)
local edge=bag.textures[2]
assert(edge.shown and edge.color[1]==.37 and edge.color[2]==.49 and edge.color[3]==.63 and edge.color[4]==.82)
assert(edge:GetHeight()==1 and edge.points[1][1]=='TOPLEFT' and edge.points[1][2]==1)
assert(not BagsBar.textures[2].shown and BagsBar.textures[1].allPoints==BagsBar)
assert(BagsBar.BorderArt:GetAlpha()==0 and BagsBar.latestDivider:GetAlpha()==0)
assert(not CharacterBag3Slot.shown and CharacterBag3Slot.textures[2].shown)
assert(KeyRingButton.w==33 and KeyRingButton.textures[2].shown and ReagentBag.textures[2].shown)
assert(gamepadBag.normal:GetAlpha()==.91 and not gamepadBag.textures)
assert(bag.scripts.OnClick==nativeClick and bag.scripts.OnReceiveDrag==nativeDrag)
assert(bag.highlight:GetAlpha()==.4 and bag.highlight:GetDesaturation()==1)
assert(not bag.SlotHighlightTexture.shown)
bag.SlotHighlightTexture:Show()
assert(bag.SlotHighlightTexture.shown and bag.SlotHighlightTexture:GetDesaturation()==1)

BagsBar:UpdateDividers()
assert(BagsBar.latestDivider:GetAlpha()==0)
freeSlots=12
event('BAG_UPDATE_DELAYED')
assert(badge.count.text==12 and badge.count.textColor[1]==.93)
freeSlots=nil
event('BAG_UPDATE_DELAYED')
assert(not badge.shown and bag.FreeSlots:GetAlpha()==.64)

options.buttonBarGoldBorder=true
options.buttonBarBorderOpacity=.39
addon.RefreshBagBar()
assert(edge==bag.textures[2] and edge.color[1]==.76 and edge.color[4]==.39 and #bag.textures==5)
options.bagBar=false
combat=true
addon.RefreshBagBar()
assert(edge.shown and bag.normal:GetAlpha()==0)
combat=false
event('PLAYER_REGEN_ENABLED')
assert(not edge.shown and bag.normal:GetAlpha()==.91 and bag.pushed:GetAlpha()==.72)
assert(BagsBar.BorderArt:GetAlpha()==.73 and BagsBar.latestDivider:GetAlpha()==.83)
assert(bag.highlight:GetDesaturation()==0 and bag.highlight:GetVertexColor()==.94)
assert(bag.SlotHighlightTexture.shown and bag.SlotHighlightTexture:GetDesaturation()==0)

options.bagBar=true
addon.RefreshBagBar()
assert(edge.shown and bag.normal:GetAlpha()==0)
addonLoaded('Dominos',true)
assert(not edge.shown and bag.normal:GetAlpha()==.91 and bag.scripts.OnReceiveDrag==nativeDrag)
''')
    print('PASS: bag slots match the button bar while preserving native bag controls and state')


if __name__ == '__main__':
    root = Path('DakUnitFrames')
    verify_bag_bar_skin((root / 'BagBar.lua').read_text(), (root / 'ButtonBar.lua').read_text())
