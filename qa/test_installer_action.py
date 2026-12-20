"""Check applied installer geometry against native action bar lifecycle."""

from lupa.lua51 import LuaRuntime


ACTION_BAR_MOCK = r'''
addon={}
function InCombatLockdown() return combat==true end
options={buttonBar=true}
function addon.OptionEnabled(key) return options[key] end
DakUnitFramesDB={nativeLayout={}}
local frame={}; frames={}; deferred={}; callbacks={}
function CreateFrame(_,name,parent)
 local object=setmetatable({parent=parent,scale=1,w=45,h=45,alpha=1,shown=true,
  events={},scripts={},points={},callbacks={}}, {__index=frame})
 if name then _G[name]=object end
 frames[#frames+1]=object
 return object
end
function frame:GetEffectiveScale() return self.scale*(self.parent and self.parent:GetEffectiveScale() or 1) end
function frame:GetScale() return self.scale end
function frame:SetScale(scale) assert(not combat); self.scale=scale end
function frame:GetSize() return self.w,self.h end
function frame:GetWidth() return self.w end
function frame:GetHeight() return self.h end
function frame:SetSize(w,h) assert(not combat); self.w=w;self.h=h end
function frame:IsShown() return self.shown end
frame.IsShownBase=frame.IsShown
function frame:SetShown(shown) assert(not combat);self.shown=shown;self.isShownExternal=shown end
function frame:SetShownBase(shown) assert(not combat);self.shown=shown end
function frame:GetAlpha() return self.alpha end
function frame:SetAlpha(alpha) assert(not combat);self.alpha=alpha end
function frame:RegisterEvent(event) self.events[event]=true end
function frame:SetScript(event,callback) self.scripts[event]=callback end
function frame:GetNumPoints() return #self.points end
function frame:GetPoint(index) return unpack(self.points[index]) end
function frame:ClearAllPoints() assert(not combat);self.points={} end
function frame:SetPoint(...) assert(not combat);self.points[#self.points+1]={...} end
frame.ClearAllPointsBase=frame.ClearAllPoints
frame.SetPointBase=frame.SetPoint
function frame:UpdateShownButtons()
 for i,button in ipairs(self.actionButtons) do button.container.shown=i<=self.numButtonsShowable end
end
function frame:UpdateGridLayout() self.stockUpdates=(self.stockUpdates or 0)+1 end
function event(name)
 for _,row in ipairs(frames) do
  if row.events[name] and row.scripts.OnEvent then row.scripts.OnEvent(row,name) end
 end
end
function hooksecurefunc(object,method,callback)
 if type(object)=='string' then object,method,callback=_G,object,method end
 local base=object[method]
 object[method]=function(...) base(...);callback(...) end
end
C_Timer={After=function(_,callback) deferred[#deferred+1]=callback end}
function flush()
 local pending=deferred;deferred={}
 for _,callback in ipairs(pending) do callback() end
end
EventRegistry={RegisterCallback=function(_,name,callback) callbacks[name]=callback end}
EditModeManagerFrame={IsEditModeActive=function() return editing end}
InputUtil={IsGamepadUIEnabled=function() return gamepad end}
UIParent=CreateFrame('Frame');UIParent:SetScale(.75);UIParent:SetSize(1600,900)
OverrideActionBar=CreateFrame('Frame');OverrideActionBar:SetShown(false)
function stockBar(name,width,height,scale,icons,shown)
 local bar=CreateFrame('Frame',name,UIParent)
 bar:SetScale(scale);bar:SetSize(width,height)
 bar:SetPoint('CENTER',UIParent,'CENTER',120,55)
 bar:SetShown(shown);bar.numButtonsShowable=icons;bar.numRows=2;bar.isHorizontal=false
 bar.addButtonsToRight=false;bar.addButtonsToTop=true;bar.visibility='OutOfCombat'
 bar.EndCaps=CreateFrame('Frame');bar.EndCaps:SetAlpha(.72)
 bar.actionButtons={}
 for i=1,12 do
  local container=CreateFrame('Frame',nil,bar);container:SetScale(.84)
  container:SetPoint('CENTER',bar,'CENTER',2*i,-10)
  local button=CreateFrame('Button',nil,container)
  button.container=container;button.action=i
  bar.actionButtons[i]=button
 end
 bar:UpdateShownButtons()
 return bar
end
MainActionBar=stockBar('MainActionBar',378,33,1.2,10,true)
MultiBarBottomLeft=stockBar('MultiBarBottomLeft',100,30,.85,7,false)
MultiBarRight=stockBar('MultiBarRight',89,41,1.4,3,false)
MultiBarBottomRight=stockBar('MultiBarBottomRight',69,54,.71,5,true)
MultiBarLeft=stockBar('MultiBarLeft',96,53,.66,7,false)
MultiBar6=stockBar('MultiBar6',120,35,1.1,12,true)
function MultiActionBar_Update()
 MultiBarBottomLeft:SetShown(false)
 MultiBar6:SetShown(true)
end
'''


def verify_installer_action_bars(source, *, custom_layouts=False, secure_layout=False, isolated_layout=False):
    lua = LuaRuntime()
    lua.execute(ACTION_BAR_MOCK)
    if secure_layout:
        lua.execute(NATIVE_ACTION_BAR_BOUNDARIES)
    if isolated_layout:
        lua.execute(ISOLATED_ACTION_BAR_BOUNDARIES)
        lua.globals().isolatedLayout = True
    lua.execute(source, 'DakUnitFrames', lua.globals().addon)
    if secure_layout:
        lua.execute(SECURE_LAYOUT_CHECKS)
        print('PASS: action bar geometry and reversible layouts leave native visibility, grid fields and cooldown dispatch intact')
        if isolated_layout:
            lua.execute(ISOLATED_LAYOUT_CHECKS)
            print('PASS: native action bar Lua methods and hooks remain intact through normal and temporary layouts')
        return
    lua.execute(r'''
local function close(actual,wanted) assert(math.abs(actual-wanted)<.001,tostring(actual)..' ~= '..tostring(wanted)) end
local function ratio(frame) return frame:GetEffectiveScale()/UIParent:GetEffectiveScale() end
local function point(frame,index)
 local a,b,c,d,e=frame:GetPoint(index or 1)
 return a,b,c,d*ratio(frame),e*ratio(frame)
end
local function read(frame)
 local a,b,c,x,y=point(frame)
 assert(a=='TOPLEFT' and b==UIParent and c=='BOTTOMLEFT')
 return x,y
end
local function verify()
 for i,bar in ipairs({MainActionBar,MultiBarBottomLeft,MultiBarRight,MultiBarBottomRight}) do
  assert(bar:IsShown() and bar.numButtonsShowable==12 and bar.isHorizontal and bar.numRows==1)
  local left,top=read(bar)
  close(left,601);close(top,70+(i-1)*44)
  close(bar:GetWidth()*ratio(bar),398);close(bar:GetHeight()*ratio(bar),32)
  local slot=bar.actionButtons[12]
  assert(slot.action==12 and slot:GetScale()==1)
  close(slot:GetWidth()*ratio(slot),32)
  local a,b,c,offset,dy=point(slot.container)
  assert(a=='TOPLEFT' and b==bar and c=='TOPLEFT')
  close(offset,366);close(dy,0);close(bar.EndCaps:GetAlpha(),0)
 end
 local side=MultiBarLeft
 assert(side:IsShown() and not side.isHorizontal and side.numButtonsShowable==4)
 local left,top=read(side)
 close(left,1004);close(top,124)
 local slot=side.actionButtons[4]
 close(slot:GetWidth()*ratio(slot),20)
 local a,b,c,x,y=point(slot.container)
 close(x,0);close(y,-66)
 assert(not side.actionButtons[5].container.shown and not MultiBar6:IsShown())
end
local plan={rows={'MainActionBar','MultiBarBottomLeft','MultiBarRight','MultiBarBottomRight'},side='MultiBarLeft',
 centerX=800,bottom=38,buttonSize=32,buttonGap=14/11,gap=12,sideButtonSize=20,sideButtonGap=2,sideGap=5,sideCount=4,hideUnused=true}
local main=MainActionBar
assert(addon.ApplyInstallerActionBars(plan));verify()
local enter=callbacks['EditMode.Enter'];editing=true;enter()
local a,b,c,d,e=main:GetPoint(1)
assert(a=='CENTER' and b==UIParent and c=='CENTER' and d==120 and e==55)
assert(main.numButtonsShowable==10 and main.numRows==2 and not main.isHorizontal and main.visibility=='OutOfCombat')
assert(not MultiBarBottomLeft:IsShown() and MultiBar6:IsShown());close(main.actionButtons[1].container:GetScale(),.84)
editing=false;callbacks['EditMode.Exit']();flush();verify()
MultiActionBar_Update();assert(not MultiBarBottomLeft:IsShown());flush();verify()
combat=true;event('PLAYER_REGEN_ENABLED');flush();verify();combat=false
OverrideActionBar:SetShown(true);event('UPDATE_OVERRIDE_ACTIONBAR');flush()
assert(MultiBar6:IsShown() and not MultiBarBottomLeft:IsShown())
OverrideActionBar:SetShown(false);event('UPDATE_OVERRIDE_ACTIONBAR');flush();verify()
gamepad=true;event('GAME_PAD_ACTIVE_CHANGED');flush();assert(main.numButtonsShowable==10)
gamepad=false;event('GAME_PAD_ACTIVE_CHANGED');flush();verify()
addon.RestoreInstallerActionBars()
assert(not addon.IsInstallerActionBarConfigured('MainActionBar') and main.numButtonsShowable==10 and main.numRows==2)
close(main.EndCaps:GetAlpha(),.72);close(main.actionButtons[1].container:GetScale(),.84)
close(main:GetWidth(),378);close(main:GetHeight(),33)
assert(MultiBar6:IsShown() and not MultiBarBottomLeft:IsShown())
''')
    print('PASS: installer action bars exact native center, side sizes, gaps, redraw, combat, stock restoration, override and gamepad')
    if custom_layouts:
        lua.execute(CUSTOM_LAYOUT_CHECKS)
        print('PASS: hotbar percentages, exact grid rows, button counts, legacy scale conversion, and stable stock/preset restores')


NATIVE_ACTION_BAR_BOUNDARIES = r'''
local inNativeCallback
local violations={}
local function reject(operation)
 if inNativeCallback then return end
 violations[#violations+1]=operation
 error('addon touched native action bar state: '..operation)
end
function assertNativeActionBarBoundaries()
 assert(#violations==0,table.concat(violations,', '))
end
function geterrorhandler()
 return function(message) error(message) end
end
local function runNative(callback,...)
 local wasNative=inNativeCallback
 inNativeCallback=true
 callback(...)
 inNativeCallback=wasNative
end
local function protect(object,fields,label)
 local inherited=getmetatable(object).__index
 local keys,values={},{}
 for _,key in ipairs(fields) do
  keys[key],values[key]=true,rawget(object,key)
  rawset(object,key,nil)
 end
 setmetatable(object,{
  __index=function(_,key)
   if keys[key] then return values[key] end
   return inherited[key]
  end,
  __newindex=function(self,key,value)
   if keys[key] then
    reject(label..'.'..key)
    values[key]=value
   else
    rawset(self,key,value)
   end
  end,
 })
end
local function protectVisibility(object,label)
 for _,key in ipairs({'SetShown','SetShownBase','Show','Hide','EnableMouse','SetAttribute','SetParent'}) do
  local method=object[key]
  object[key]=function(self,...)
   reject(label..':'..key..'()')
   if method then return method(self,...) end
  end
 end
end
local barFields={'numButtons','numButtonsShowable','numRows','isHorizontal','addButtonsToRight','addButtonsToTop',
 'addButtonsToLeft','hideBarArt','visibility','isShownExternal','oldGridSettings','shownButtonContainers',
 'showAllButtons','actionButtons'}
local actionFields={'action','actionType','eventsRegistered','showGrid','bar','container','OnEvent'}
for _,name in ipairs({'MainActionBar','MultiBarBottomLeft','MultiBarRight','MultiBarBottomRight','MultiBarLeft','MultiBar6'}) do
 local bar=_G[name]
 protectVisibility(bar,name)
 for _,key in ipairs({'UpdateShownButtons','UpdateGridLayout','UpdateDividers','SetShowGrid','UpdateVisibility'}) do
  local method=bar[key]
  bar[key]=function(self,...)
   reject(name..':'..key..'()')
   if method then return method(self,...) end
  end
 end
 for index,button in ipairs(bar.actionButtons) do
  local label=name..'Button'..index
  protectVisibility(button,label)
  protectVisibility(button.container,label..'Container')
  protect(button,actionFields,label)
  protect(button.container,{},label..'Container')
 end
 protect(bar,barFields,name)
end
protectVisibility(OverrideActionBar,'OverrideActionBar')
local overrideButton=CreateFrame('Button','OverrideActionBarButton1',OverrideActionBar)
local cooldown=CreateFrame('Cooldown','OverrideActionBarButton1Cooldown',overrideButton)
local cooldownUpdates=0
function cooldown:SetCooldown(start,duration,rate)
 reject('OverrideActionBarButton1Cooldown:SetCooldown()')
 assert(start==31 and duration==2 and rate==1)
 cooldownUpdates=cooldownUpdates+1
end
function overrideButton:OnEvent(event)
 if event=='ACTIONBAR_UPDATE_COOLDOWN' then cooldown:SetCooldown(31,2,1) end
end
protectVisibility(overrideButton,'OverrideActionBarButton1')
protect(overrideButton,actionFields,'OverrideActionBarButton1')
ActionBarButtonEventsFrame={frames={overrideButton}}
function ActionBarButtonEventsFrame:RegisterFrame()
 reject('ActionBarButtonEventsFrame:RegisterFrame()')
end
function ActionBarButtonEventsFrame:OnEvent(event)
 reject('ActionBarButtonEventsFrame:OnEvent()')
 for _,button in ipairs(self.frames) do button:OnEvent(event) end
end
local nativeFrames,nativeDispatch=ActionBarButtonEventsFrame.frames,ActionBarButtonEventsFrame.OnEvent
function nativeCooldownUpdate()
 assert(ActionBarButtonEventsFrame.frames==nativeFrames and ActionBarButtonEventsFrame.OnEvent==nativeDispatch)
 assert(#nativeFrames==1 and nativeFrames[1]==overrideButton)
 local before=cooldownUpdates
 runNative(nativeDispatch,ActionBarButtonEventsFrame,'ACTIONBAR_UPDATE_COOLDOWN')
 assert(cooldownUpdates==before+1)
end
function nativeBarGrid(bar,count)
 runNative(function()
  bar.numButtonsShowable=count
  bar:UpdateShownButtons()
  bar:UpdateGridLayout()
 end)
end
function nativeBarShown(bar,shown) runNative(bar.SetShown,bar,shown) end
local nativeUpdate=MultiActionBar_Update
function MultiActionBar_Update() runNative(nativeUpdate) end
'''


SECURE_LAYOUT_CHECKS = r'''
local function close(actual,wanted)
 assert(math.abs(actual-wanted)<.002,tostring(actual)..' ~= '..tostring(wanted))
end
local function ratio(frame) return frame:GetEffectiveScale()/UIParent:GetEffectiveScale() end
local function dimensions(bar,width,height)
 close(bar:GetWidth()*ratio(bar),width)
 close(bar:GetHeight()*ratio(bar),height)
end
local function assertNativeState()
 for _,state in ipairs({{MainActionBar,true,10},{MultiBarBottomLeft,false,7},{MultiBarRight,false,3},
  {MultiBarBottomRight,true,5},{MultiBarLeft,false,7},{MultiBar6,true,12}}) do
  local frame,shown,count=unpack(state)
  assert(frame:IsShown()==shown and frame.numButtonsShowable==count)
  assert(not frame.isHorizontal and frame.numRows==2 and frame.visibility=='OutOfCombat')
  for index,action in ipairs(frame.actionButtons) do
   assert(action.action==index and action.container:IsShown()==(index<=count))
  end
 end
 assertNativeActionBarBoundaries()
end
local plan={rows={'MainActionBar','MultiBarBottomLeft','MultiBarRight','MultiBarBottomRight'},side='MultiBarLeft',
 centerX=800,bottom=38,buttonSize=32,buttonGap=2,gap=12,sideButtonSize=20,sideButtonGap=2,sideGap=5,sideCount=4,hideUnused=true}
local main=MainActionBar
assert(addon.ApplyInstallerActionBars(plan));assertNativeState()
local function verifyMain()
 dimensions(main,338,32)
 local a,b,c,x,y=main:GetPoint(1)
 assert(a=='TOPLEFT' and b==UIParent and c=='BOTTOMLEFT')
 close(x*ratio(main),631);close(y*ratio(main),70)
 close(main.actionButtons[10]:GetWidth()*ratio(main.actionButtons[10]),32)
 local layout=assert(addon.GetActionBarLayout('MainActionBar'))
 assert(layout.buttons==10 and layout.rows==1)
end
verifyMain()
local function confirmStock()
 dimensions(main,378*1.2,33*1.2)
 local point,parent,relative,x,y=main:GetPoint(1)
 assert(point=='CENTER' and parent==UIParent and relative=='CENTER')
 close(x,120);close(y,55)
 close(main.actionButtons[1].container:GetScale(),.84)
 assertNativeState()
end

editing=true;callbacks['EditMode.Enter']()
if isolatedLayout then dimensions(main,338,32);flush() end
confirmStock()
editing=false;callbacks['EditMode.Exit']();flush();verifyMain()
MultiActionBar_Update()
if isolatedLayout then callbacks.ActionBarShownSettingUpdated() end
flush();verifyMain();assertNativeState()
nativeBarShown(OverrideActionBar,true)
event('UPDATE_OVERRIDE_ACTIONBAR');flush()
if isolatedLayout then dimensions(main,338,32) else confirmStock() end
nativeCooldownUpdate()
nativeBarShown(OverrideActionBar,false)
event('UPDATE_OVERRIDE_ACTIONBAR');flush();verifyMain()
nativeCooldownUpdate()

local layouts=DakUnitFramesDB.nativeLayout
layouts.MainActionBar={actionScale=125,actionRows=3,actionButtons=7,x=-260,y=-300}
assert(addon.RefreshActionBarLayout())
local function verifyCustom()
 local layout=assert(addon.GetActionBarLayout('MainActionBar'))
 assert(layout.scale==125 and layout.rows==3 and layout.buttons==10)
 assert(layouts.MainActionBar.actionButtons==7)
 dimensions(main,167.5,125)
 local a,b,c,x,y=main:GetPoint(1)
 assert(a=='TOPLEFT' and b==UIParent and c=='CENTER')
 close(x*ratio(main),-260);close(y*ratio(main),-300)
 for index,action in ipairs(main.actionButtons) do
  assert(action.action==index and action.container:IsShown()==(index<=10))
 end
end
verifyCustom()
for iteration=1,8 do addon.RefreshActionBarLayout();flush();verifyCustom() end
combat=true
event('ACTIONBAR_PAGE_CHANGED');flush()
assert(not addon.RefreshActionBarLayout())
combat=false
event('PLAYER_REGEN_ENABLED');flush();verifyCustom()

-- A legitimate native layout change determines the next rendered count.
nativeBarGrid(main,9)
event('DISPLAY_SIZE_CHANGED');flush()
local current=assert(addon.GetActionBarLayout('MainActionBar'))
assert(current.buttons==9 and current.rows==3)
assert(not main.actionButtons[10].container:IsShown())
dimensions(main,125,125)
nativeBarGrid(main,10)
event('DISPLAY_SIZE_CHANGED');flush();verifyCustom()

layouts.MainActionBar=nil
addon.RestoreInstallerActionBars()
confirmStock()
nativeCooldownUpdate()
'''


ISOLATED_ACTION_BAR_BOUNDARIES = r'''
local hooks={}
local globalUpdate=MultiActionBar_Update
local function trackBaseMethod(frame,method)
 local native=frame[method]
 frame[method]=function(self,...)
  assert(not temporaryController, 'Dak resized or reanchored a bar owned by a temporary controller')
  return native(self,...)
 end
end

function isolateBar(bar)
 bar.SetScaleBase=bar.SetScale
 for _,method in ipairs({'SetScaleBase','SetPointBase','ClearAllPointsBase','SetSize'}) do
  trackBaseMethod(bar,method)
 end
 for _,method in ipairs({'SetScale','SetPoint','ClearAllPoints'}) do
  bar[method]=function() error('Dak called the Edit Mode Lua override '..method) end
 end
 local nativeMethods={}
 for _,method in ipairs({'SetPoint','SetScale','SetShown','UpdateGridLayout','UpdateShownButtons'}) do
  nativeMethods[method]=bar[method]
 end
 hooks[bar]=nativeMethods
 for _,button in ipairs(bar.actionButtons) do
  for _,method in ipairs({'SetScale','SetPointBase','ClearAllPointsBase'}) do
   trackBaseMethod(button.container,method)
  end
 end
end

for _,bar in ipairs({MainActionBar,MultiBarBottomLeft,MultiBarRight,MultiBarBottomRight,MultiBarLeft,MultiBar6}) do
 isolateBar(bar)
end

function assertNoActionBarHooks()
 assert(MultiActionBar_Update==globalUpdate)
 for bar,methods in pairs(hooks) do
  for method,original in pairs(methods) do assert(bar[method]==original, method..' was hooked') end
  assert(not next(bar.scripts), 'Dak hooked a native action bar script')
 end
end

C_ActionBar={}
for _,name in ipairs({'HasOverrideActionBar','HasVehicleActionBar','HasTempShapeshiftActionBar','IsPossessBarVisible'}) do
 C_ActionBar[name]=function() return temporaryController==name end
end
C_PetBattles={ IsInBattle=function() return temporaryController=='PetBattle' end }
'''


ISOLATED_LAYOUT_CHECKS = r'''
assertNoActionBarHooks()
local main=MainActionBar
local function near(actual,expected)
 assert(math.abs(actual-expected)<.002,tostring(actual)..' ~= '..tostring(expected))
end
local function screenPosition(bar)
 local _,_,_,x,y=bar:GetPoint(1)
 local ratio=bar:GetEffectiveScale()/UIParent:GetEffectiveScale()
 return x*ratio,y*ratio
end

local initialX,initialY=screenPosition(main)
local layouts=DakUnitFramesDB.nativeLayout
layouts.MainActionBar={actionScale=125}
assert(addon.RefreshActionBarLayout())
near(main:GetScale(),1.5)
local x,y=screenPosition(main)
near(x,initialX);near(y,initialY)

for controller,nativeEvent in pairs({HasOverrideActionBar='UPDATE_OVERRIDE_ACTIONBAR',
 HasVehicleActionBar='UPDATE_VEHICLE_ACTIONBAR',HasTempShapeshiftActionBar='ACTIONBAR_PAGE_CHANGED',
 IsPossessBarVisible='UPDATE_POSSESS_BAR',PetBattle='PET_BATTLE_CLOSE',Attached='UPDATE_VEHICLE_ACTIONBAR'}) do
 temporaryController=controller
 if controller=='Attached' then main.attachedFrame={} end
 assert(not addon.GetActionBarLayout('MainActionBar'))
 layouts.MainActionBar.actionScale=150
 assert(not addon.RefreshActionBarLayout())
 event(nativeEvent);flush()
 near(main:GetScale(),1.5)
 nativeCooldownUpdate()
 temporaryController,main.attachedFrame=nil,nil
 event(nativeEvent);flush()
 near(main:GetScale(),1.8)
 layouts.MainActionBar.actionScale=125
 assert(addon.RefreshActionBarLayout())
end

layouts.MainActionBar=nil
addon.RestoreInstallerActionBars()
near(main:GetScale(),1.2)
x,y=screenPosition(main)
near(x,initialX);near(y,initialY)
assertNoActionBarHooks()
assertNativeActionBarBoundaries()
'''


CUSTOM_LAYOUT_CHECKS = r'''
local function close(actual,wanted)
 assert(math.abs(actual-wanted)<.002,tostring(actual)..' ~= '..tostring(wanted))
end
local function ratio(frame) return frame:GetEffectiveScale()/UIParent:GetEffectiveScale() end
local function bounds(frame) return frame:GetWidth()*ratio(frame),frame:GetHeight()*ratio(frame) end
local function offset(frame)
 local a,b,c,x,y=frame:GetPoint(1)
 return a,b,c,x*ratio(frame),y*ratio(frame)
end
local main,side=MainActionBar,MultiBarLeft
local function data(bar) return assert(addon.GetActionBarLayout(bar==main and 'MainActionBar' or 'MultiBarLeft')) end
local layouts=DakUnitFramesDB.nativeLayout
local plan={rows={'MainActionBar','MultiBarBottomLeft'},side='MultiBarLeft',
 centerX=800,bottom=38,buttonSize=32,buttonGap=2,gap=12,sideButtonSize=20,sideButtonGap=2,sideGap=5,sideCount=4,hideUnused=true}
assert(addon.SupportsActionBarLayout('MainActionBar') and addon.SupportsActionBarLayout('MultiBar7'))
assert(not addon.SupportsActionBarLayout('PetActionBar') and not addon.GetActionBarLayout('StanceBar'))
assert(data(main).scale==100 and data(main).rows==5 and data(main).buttons==10 and data(main).maxButtons==12)
assert(addon.ApplyInstallerActionBars(plan))
assert(data(main).rows==1 and data(main).buttons==12 and data(side).rows==4 and data(side).buttons==4)
layouts.MainActionBar={actionScale=125,actionRows=5}
layouts.MultiBarLeft={actionScale=80}
assert(addon.RefreshActionBarLayout())
local function verifyFiveRows()
 local layout=data(main)
 assert(layout.scale==125 and layout.rows==5 and layout.buttons==12 and main.numRows==5)
 local width,height=bounds(main)
 close(width,125);close(height,210)
 close(layout.width,width);close(layout.height,height)
 local _,_,anchor,x,y=offset(main)
 assert(anchor=='BOTTOMLEFT')
 close(x+width/2,800);close(y-height,38)
 for slot,row in ipairs({0,0,0,1,1,1,2,2,3,3,4,4}) do
  local button=main.actionButtons[slot]
  local _,_,_,_,dy=offset(button.container)
  close(dy,-row*42.5)
  close(button:GetWidth()*ratio(button),40)
  assert(button.action==slot)
 end
end
verifyFiveRows()
for pass=1,25 do addon.RefreshActionBarLayout();flush();verifyFiveRows() end
local layout=data(side)
 assert(layout.scale==80 and layout.rows==4 and layout.buttons==4 and not side.isHorizontal)
 local _,_,_,x4,y4=offset(side.actionButtons[4].container)
 close(x4,0);close(y4,-52.8)
layouts.MainActionBar={actionScale=80,actionRows=3,actionButtons=7,x=-260,y=-320}
assert(addon.RefreshActionBarLayout())
local _,_,anchor,x,y=offset(main)
assert(anchor=='CENTER');close(x,-260);close(y,-320)
main:ClearAllPoints();main:SetPoint('CENTER',UIParent,'CENTER',0,0);flush()
local _,_,anchor,x,y=offset(main)
assert(anchor=='CENTER');close(x,-260);close(y,-320)
assert(data(main).rows==3 and data(main).buttons==7 and main.actionButtons[7].container.shown)
assert(not main.actionButtons[8].container.shown)
combat=true
layouts.MainActionBar.actionScale=110
assert(not addon.RefreshActionBarLayout())
close(main.actionButtons[1]:GetWidth()*ratio(main.actionButtons[1]),25.6)
combat=false
event('PLAYER_REGEN_ENABLED');flush()
close(main.actionButtons[1]:GetWidth()*ratio(main.actionButtons[1]),35.2)
local legacy={x=-260,y=-320,width=822,height=64}
layouts.MainActionBar=legacy
assert(addon.RefreshActionBarLayout())
assert(legacy.actionScale==200 and not legacy.width and not legacy.height)
close(main.actionButtons[1]:GetWidth()*ratio(main.actionButtons[1]),64)
assert(addon.RefreshActionBarLayout())
close(main.actionButtons[1]:GetWidth()*ratio(main.actionButtons[1]),64)
layouts.MainActionBar=nil;layouts.MultiBarLeft=nil
addon.RestoreInstallerActionBars()
close(main:GetScale(),1.2);close(main:GetWidth(),378);assert(main.numRows==2 and main.numButtonsShowable==10)
local stockLegacy={x=-200,y=70,width=567,height=49.5}
layouts.MainActionBar=stockLegacy
assert(addon.RefreshActionBarLayout())
assert(stockLegacy.actionScale==125 and not stockLegacy.width and not stockLegacy.height)
for pass=1,25 do addon.RefreshActionBarLayout();flush();close(main:GetScale(),1.5) end
local stockAnchor=select(3,main:GetPoint(1))
assert(stockAnchor=='CENTER' and data(main).scale==125 and main.numRows==2 and main.numButtonsShowable==10)
local point,_,anchor,x,y=offset(main)
assert(point=='TOPLEFT' and anchor=='CENTER');close(x,-200);close(y,70)
layouts.MainActionBar=nil
assert(addon.RefreshActionBarLayout())
close(main:GetScale(),1.2);close(main:GetWidth(),378)
local point,_,anchor,rawX,rawY=main:GetPoint(1)
assert(point=='CENTER' and anchor=='CENTER');close(rawX,120);close(rawY,55)
layouts.MultiBarLeft={actionRows=2,actionButtons=7,actionScale=90}
assert(addon.RefreshActionBarLayout())
assert(not side:IsShown() and not side.isHorizontal and data(side).rows==2 and data(side).buttons==7)
local _,_,_,x2,y2=offset(side.actionButtons[2].container)
local _,_,_,x3,y3=offset(side.actionButtons[3].container)
close(x2,0);assert(y2<0 and x3>0);close(y3,0)
editing=true;callbacks['EditMode.Enter']()
assert(not addon.GetActionBarLayout('MultiBarLeft') and not side:IsShown() and side.numRows==2)
editing=false;callbacks['EditMode.Exit']();flush()
assert(data(side).rows==2 and side.numRows==4)
layouts.MultiBarLeft=nil
assert(addon.RefreshActionBarLayout())
close(side:GetWidth(),96)
assert(not side:IsShown() and side.numRows==2)
'''
