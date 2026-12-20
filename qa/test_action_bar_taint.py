"""Check Dak's boundary around the shared Blizzard action-button dispatcher."""

from pathlib import Path

from lupa.lua51 import LuaRuntime


NATIVE_BOUNDARY = r'''
addon={}
local enabled=true
function addon.OptionEnabled(key)
 return enabled and (key=='buttonBar' or key=='buttonBarMenuButtons' or key=='buttonBarPetStance')
end
local combat, gamepad = false, false
function InCombatLockdown() return combat end
InputUtil={IsGamepadUIEnabled=function() return gamepad end}
UIParent={GetSize=function() return 1600,900 end,GetEffectiveScale=function() return 1 end}
local previous={
 MainActionBar={actionScale=95,actionRows=2,x=-230,y=-390},
 MultiBarBottomLeft={actionScale=110,actionButtons=8,x=-200,y=-340},
 PetActionBar={width=360,height=34,scale=.8,x=-230,y=-290},
 StanceBar={width=160,height=28,x=-100,y=-290},
}
DakUnitFramesDB={nativeLayout=previous}

local watchers,deferred={},{}
function CreateFrame(_,_,parent)
 local frame={registered={},scripts={},parent=parent}
 function frame:RegisterEvent(event) self.registered[event]=true end
 function frame:UnregisterEvent(event) self.registered[event]=nil end
 function frame:SetScript(name,callback) self.scripts[name]=callback end
 function frame:Show() end
 function frame:Hide() end
 function frame:ClearAllPoints() end
 function frame:SetPoint() end
 function frame:SetSize() end
 watchers[#watchers+1]=frame
 return frame
end
C_Timer={After=function(_,callback) deferred[#deferred+1]=callback end}
local function dispatchAddon(event,...)
 for _,frame in ipairs(watchers) do
  if frame.registered[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame,event,...) end
 end
end
local function settle()
 for _=1,20 do
  if #deferred==0 then return end
  local pending=deferred
  deferred={}
  for _,callback in ipairs(pending) do callback() end
 end
 error('action bar lifecycle kept scheduling addon work')
end
function addon.AttachLayoutHandles(spec)
 assert(spec.layerKey=='MicroMenu','Dak exposed stock hotbar '..spec.layerKey..' in Move / Resize')
 return CreateFrame('Frame')
end

-- Model native ownership across the whole dispatcher. Gamepad buttons share
-- this frame list with normal buttons, so all dispatch paths must stay clean.
local native, access = false, {}
local function nativeOnly(operation)
 if native then return end
 access[#access+1]=operation
 error('Dak accessed stock hotbar state: '..operation,2)
end
local function protected(name,values)
 return setmetatable({}, {
  __index=function(_,key)
   nativeOnly(name..'.'..tostring(key))
   return values[key]
  end,
  __newindex=function(_,key,value)
   nativeOnly(name..'.'..tostring(key)..' write')
   values[key]=value
  end,
 })
end
function hooksecurefunc(object,method)
 nativeOnly('hook '..(type(object)=='string' and object or method))
end

local start,duration,rate={},{},{}
function issecretvalue(value) return value==start or value==duration or value==rate end
local cooldownCalls={}
local function stockCooldown(name)
 return protected(name,{
  SetCooldown=function(_,a,b,c)
   assert(native and a==start and b==duration and c==rate)
   cooldownCalls[name]=(cooldownCalls[name] or 0)+1
  end,
 })
end
function ActionButton_ApplyCooldown(cooldown,info)
 nativeOnly('ActionButton_ApplyCooldown')
 cooldown:SetCooldown(info.startTime,info.duration,info.modRate)
end
local function stockOnEvent(button,event,slot)
 if event=='ACTIONBAR_UPDATE_COOLDOWN' then
  ActionButton_ApplyCooldown(button.cooldown,{startTime=start,duration=duration,modRate=rate})
 elseif event=='ACTIONBAR_SLOT_CHANGED' and (slot==0 or slot==button.action) and button.bar then
  button.bar:UpdateShownButtons()
 end
end
ActionBarActionButtonMixin=protected('ActionBarActionButtonMixin',{OnEvent=stockOnEvent})
GamepadActionBarButtonFlyoutMixin=protected('GamepadActionBarButtonFlyoutMixin',{
 OnEvent=function(self,...) ActionBarActionButtonMixin.OnEvent(self,...) end,
})
GamepadActionBarStandardButtonMixin=protected('GamepadActionBarStandardButtonMixin',{
 OnEvent=function(self,...) GamepadActionBarButtonFlyoutMixin.OnEvent(self,...) end,
})
local frames={}
local function SetShown(self,shown)
 assert(native and type(shown)=='boolean')
 self.shown=shown
end
local function CreateStockBar(name,slot)
 local buttons,shown={},{}
 local bar=protected(name,{
  actionButtons=buttons,numButtonsShowable=1,shownButtonContainers=shown,
  UpdateShownButtons=function(self)
   for key in pairs(shown) do shown[key]=nil end
   for index,button in ipairs(self.actionButtons) do
    local visible=button.index<=self.numButtonsShowable
        and not button.statehidden and (button.showGrid or button.hasAction)
    button:SetShown(visible)
    local showContainer=visible or index<=self.numButtonsShowable
    button.container:SetShown(showContainer)
    if showContainer then shown[#shown+1]=button.container end
   end
  end,
 })
 local buttonName=name..'Button1'
 local button=protected(buttonName,{
  bar=bar,container=protected(buttonName..'Container',{SetShown=SetShown}),
  SetShown=SetShown,OnEvent=stockOnEvent,index=1,action=slot,hasAction=true,
  cooldown=stockCooldown(buttonName..'Cooldown'),
 })
 buttons[1]=button
 frames[#frames+1]=button
 _G[buttonName]=button
 _G[name]=bar
 return button
end
local multi=CreateStockBar('MultiBarBottomLeft',61)
local right=CreateStockBar('MultiBarRight',25)
CreateStockBar('MainActionBar',1)
CreateStockBar('MultiBarBottomRight',49)
CreateStockBar('PetActionBar',4)
CreateStockBar('StanceBar',5)
OverrideActionBar=protected('OverrideActionBar',{})
local overrideName='OverrideActionBarButton1'
OverrideActionBarButton1=protected(overrideName,{
 action=161,cooldown=stockCooldown(overrideName..'Cooldown'),OnEvent=stockOnEvent,
})
local gamepadName='GamepadMainActionBarFramePageUnitTopCenteredAnchorTopBarActionButton2'
local gamepadButton=protected(gamepadName,{
 action=2,cooldown=stockCooldown(gamepadName..'Cooldown'),
 OnEvent=function(self,...) GamepadActionBarStandardButtonMixin.OnEvent(self,...) end,
})
_G[gamepadName]=gamepadButton
GamepadMainActionBarFrame=protected('GamepadMainActionBarFrame',{})
frames[#frames+1]=OverrideActionBarButton1
frames[#frames+1]=gamepadButton
local function NativeDispatch(self,event,...)
 for _,button in pairs(self.frames) do button:OnEvent(event,...) end
end
local dispatcher=protected('ActionBarButtonEventsFrame',{frames=frames,OnEvent=NativeDispatch})
ActionBarButtonEventsFrame=dispatcher

local function nativeEvent(event,...)
 native=true
 assert(ActionBarButtonEventsFrame==dispatcher and dispatcher.OnEvent==NativeDispatch)
 assert(dispatcher.frames==frames and #frames==8 and frames[8]==gamepadButton)
 dispatcher:OnEvent(event,...)
 native=false
end

function CheckActionBarLifecycle()
 addon.InitializeButtonBar()
 addon.InitializeNativeLayout()
 addon.ShowNativeLayout()
 addon.HideNativeLayout()
 dispatchAddon('PLAYER_ENTERING_WORLD')
 settle()

 combat=true
 dispatchAddon('PLAYER_REGEN_DISABLED')
 nativeEvent('ACTIONBAR_SLOT_CHANGED',61)
 native=true
 assert(multi.shown and multi.container.shown)
 multi.statehidden=true
 right.hasAction=false
 native=false
 nativeEvent('ACTIONBAR_SLOT_CHANGED',0)
 native=true
 assert(not multi.shown and multi.container.shown and not right.shown and right.container.shown)
 native=false

 gamepad=true
 dispatchAddon('GAME_PAD_ACTIVE_CHANGED')
 dispatchAddon('ADDON_LOADED','Blizzard_GamepadActionBars')
 for _=1,3 do nativeEvent('ACTIONBAR_UPDATE_COOLDOWN') end
 assert(cooldownCalls[overrideName..'Cooldown']==3 and cooldownCalls[gamepadName..'Cooldown']==3)
 combat=false
 dispatchAddon('PLAYER_REGEN_ENABLED')
 addon.RefreshButtonBar()
 addon.ApplyNativeLayout()
 settle()
 nativeEvent('ACTIONBAR_UPDATE_COOLDOWN')
 assert(cooldownCalls[overrideName..'Cooldown']==4 and cooldownCalls[gamepadName..'Cooldown']==4)

 gamepad=false
 dispatchAddon('GAME_PAD_ACTIVE_CHANGED')
 enabled=false
 addon.RefreshButtonBar()
 enabled=true
 addon.RefreshButtonBar()
 addon.ApplyNativeLayout()
 settle()
 nativeEvent('ACTIONBAR_SLOT_CHANGED',0)
 assert(DakUnitFramesDB.nativeLayout==previous)
 assert(previous.MainActionBar.actionRows==2 and previous.MultiBarBottomLeft.actionButtons==8
     and previous.PetActionBar.width==360 and previous.StanceBar.x==-100)
 assert(#access==0,table.concat(access,', '))
end

function CheckSavedHotbarProfiles()
 DakUnitFramesDB.nativeLayout.MultiBar6={actionScale=125,actionRows=3}
 addon.InitializeProfiles()
 local copied=assert(addon.CreateProfileCopy('Legacy hotbar geometry'))
 local decoded=assert(addon.ExportProfile(copied))
 local imported=assert(addon.ImportProfile(decoded,'Imported hotbar geometry'))
 local saved=DakUnitFramesDB.profileStore.profiles[imported].nativeLayout
 assert(saved.MultiBarBottomLeft.actionButtons==8)
 assert(saved.MultiBar6.actionScale==125 and saved.MultiBar6.actionRows==3 and saved.MultiBar6.x==nil)
 assert(saved.StanceBar.x==-100 and saved.PetActionBar.width==360)
 addon.ApplyNativeLayout()
 assert(#access==0,table.concat(access,', '))
end
'''


def verify_action_bar_taint(buttonbar_source, native_layout_source, profiles_source):
    lua = LuaRuntime()
    lua.execute(NATIVE_BOUNDARY)
    addon = lua.globals().addon
    lua.execute(profiles_source, "DakUnitFrames", addon)
    lua.execute(native_layout_source, "DakUnitFrames", addon)
    lua.execute(buttonbar_source, "DakUnitFrames", addon)
    lua.globals().CheckActionBarLifecycle()
    lua.globals().CheckSavedHotbarProfiles()
    print("PASS: stock slots, gamepad and override cooldown dispatch, and saved hotbar geometry stay with Blizzard")


if __name__ == "__main__":
    source = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    names = ("ButtonBar", "NativeLayout", "Profiles")
    verify_action_bar_taint(*((source / f"{name}.lua").read_text() for name in names))
