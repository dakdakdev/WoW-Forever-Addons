"""Check inspector changes against the native action bar runtime and profiles."""

from pathlib import Path

from lupa.lua51 import LuaRuntime
from test_installer_action import ACTION_BAR_MOCK, ISOLATED_ACTION_BAR_BOUNDARIES, NATIVE_ACTION_BAR_BOUNDARIES


LAYOUT_MOCK = r'''
local methods=getmetatable(UIParent).__index
local function anchorOffset(point,width,height)
 local x=point:find('LEFT') and 0 or point:find('RIGHT') and width or width/2
 local y=point:find('TOP') and 0 or point:find('BOTTOM') and height or height/2
 return x,y
end
local function bounds(frame)
 local ratio=frame:GetEffectiveScale()/UIParent:GetEffectiveScale()
 local width,height=frame:GetWidth()*ratio,frame:GetHeight()*ratio
 local point,relative,target,x,y
 if frame:GetNumPoints()>0 then point,relative,target,x,y=frame:GetPoint(1) end
 if not relative then
  if not frame.parent then return 0,height,width,height,ratio end
  local left,top=bounds(frame.parent)
  return left,top,width,height,ratio
 end
 local left,top,relativeWidth,relativeHeight=bounds(relative)
 local dx,dy=anchorOffset(point,width,height)
 local rx,ry=anchorOffset(target,relativeWidth,relativeHeight)
 return left+rx+x*ratio-dx,top-ry+y*ratio+dy,width,height,ratio
end
function methods:GetLeft()
 local left,_,_,_,ratio=bounds(self)
 return left/ratio
end
function methods:GetTop()
 local _,top,_,_,ratio=bounds(self)
 return top/ratio
end
function methods:GetCenter()
 local left,top,width,height,ratio=bounds(self)
 return (left+width/2)/ratio,(top-height/2)/ratio
end
function methods:HookScript(script,callback)
 local prior=self.scripts[script]
 self.scripts[script]=function(...)
  if prior then prior(...) end
  callback(...)
 end
end
local setSize=methods.SetSize
function methods:SetSize(width,height)
 local changed=math.abs(width-self.w)>.001 or math.abs(height-self.h)>.001
 setSize(self,width,height)
 if changed and self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self,width,height) end
end
function methods:Show()
 local wasShown=self.shown
 self.shown=true
 if not wasShown and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function methods:Hide()
 local wasShown=self.shown
 self.shown=false
 if wasShown and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function UnitFullName() return 'Dak','Forever' end
function geterrorhandler() return function(message) error(message) end end
specs={}
function addon.AttachLayoutHandles(spec)
 specs[spec.layerKey]=spec
 return CreateFrame('Frame',nil,UIParent)
end
function addon.SnapToGrid(x,y) return x,y end
function settle()
 for _=1,20 do
  if #deferred==0 then return end
  flush()
 end
 assert(#deferred==0,'bar geometry kept requeueing itself')
end
function pixels(frame)
 local left,top,width,height=bounds(frame)
 return left,top,width,height
end
'''


EDITOR_RUNTIME_CHECKS = r'''
local function close(actual,wanted,message)
 assert(math.abs(actual-wanted)<.05,(message or 'geometry')..': '..actual..' vs '..wanted)
end
local function dimension(frame,expectedWidth,expectedHeight)
 local _,_,width,height=pixels(frame)
 close(width,expectedWidth,'bar width')
 close(height,expectedHeight,'bar height')
end
UIParent:SetSize(640,360)
local plan={rows={'MainActionBar','MultiBarBottomLeft','MultiBarRight','MultiBarBottomRight'},side='MultiBarLeft',
 centerX=320,bottom=5,buttonSize=18,buttonGap=2,gap=3,sideButtonSize=12,sideButtonGap=1,sideGap=4,sideCount=4,hideUnused=true}
local mainCount=secureLayout and MainActionBar.numButtonsShowable or 12
local sideCount=secureLayout and MultiBarLeft.numButtonsShowable or 4
local mainWidth=mainCount*plan.buttonSize+(mainCount-1)*plan.buttonGap
local sideHeight=sideCount*plan.sideButtonSize+(sideCount-1)*plan.sideButtonGap
if secureLayout then nativeBarShown(MultiBarLeft,true) end
addon.InitializeProfiles()
assert(addon.ApplyInstallerActionBars(plan))
addon.InitializeNativeLayout()
addon.ShowNativeLayout()
settle()
local main,side=MainActionBar,MultiBarLeft
local mainSpec,sideSpec=assert(specs.MainActionBar),assert(specs.MultiBarLeft)
local scale,rows,buttons,maximum=mainSpec.getActionBarSettings()
assert(scale==100 and rows==1 and buttons==mainCount)
assert(secureLayout and maximum==nil or not secureLayout and maximum==12)
dimension(main,mainWidth,18)
dimension(side,12,sideHeight)

-- In the previous version these narrow frames grew fourfold and 1.5-fold
-- because the height and width inputs each imposed an unrelated minimum.
local resizeSide=assert(sideSpec.createResize())
local proposedHeight=sideHeight*.85
resizeSide(12,proposedHeight)
settle()
local firstResize=sideSpec.getActionBarSettings()
assert(firstResize<100,'reducing a narrow bar\'s height grew its scale')
resizeSide(12,proposedHeight)
settle()
assert(sideSpec.getActionBarSettings()==firstResize,'the same corner sample compounded its scale')
local resizeMain=assert(mainSpec.createResize())
resizeMain(mainWidth-4,18)
settle()
assert(mainSpec.getActionBarSettings()<100,'reducing a short bar\'s width grew its scale')
sideSpec.reset()
mainSpec.reset()
settle()
dimension(main,mainWidth,18)
dimension(side,12,sideHeight)

sideSpec.setActionBarSetting('scale',50)
mainSpec.setActionBarSetting('scale',90)
settle()
dimension(side,6,sideHeight*.5)
dimension(main,mainWidth*.9,16.2)
assert(sideSpec.getActionBarSettings()==50 and mainSpec.getActionBarSettings()==90)
local sideSaved=DakUnitFramesDB.nativeLayout.MultiBarLeft
assert(sideSaved and not sideSaved.x and not sideSaved.y and not sideSaved.width and not sideSaved.height,
 'a scale-only edit must stay anchored by the preset rather than saving an unrelated pixel rectangle')

mainSpec.setActionBarSetting('rows',2)
mainSpec.setActionBarSetting('buttons',8)
settle()
scale,rows,buttons,maximum=mainSpec.getActionBarSettings()
local editedCount=secureLayout and mainCount or 8
local editedColumns=math.ceil(editedCount/2)
local editedWidth=(editedColumns*plan.buttonSize+(editedColumns-1)*plan.buttonGap)*.9
assert(scale==90 and rows==2 and buttons==editedCount)
assert(secureLayout and maximum==nil or not secureLayout and maximum==12)
dimension(main,editedWidth,34.2)
local left,_,width=pixels(main)
close(left+width/2,320,'changing the bar shape shifted its preset center')
local first,last=main.actionButtons[1],main.actionButtons[editedCount]
close(select(3,pixels(first)),16.2,'rendered icon scale')
assert(first.action==1 and last.action==editedCount and main.actionButtons[editedCount+1].action==editedCount+1)
assert(last.container:IsShown() and not main.actionButtons[editedCount+1].container:IsShown())

mainSpec.setPosition(-220,-30)
settle()
left=select(1,pixels(main))
close(left,100,'explicit bar position')
local saved=DakUnitFramesDB.nativeLayout.MainActionBar
assert(saved.actionScale==90 and saved.actionRows==2)
if secureLayout then
 assert(saved.actionButtons==nil,'the Buttons control wrote Blizzard-owned state')
 saved.actionButtons=8 -- Previously saved counts still round trip through profile storage.
else
 assert(saved.actionButtons==8)
end
assert(not saved.width and not saved.height)
local payload=assert(addon.ExportProfile())
local profile=assert(addon.ImportProfile(payload,'QA custom action bars'))
local imported=DakUnitFramesDB.profileStore.profiles[profile].nativeLayout
assert(imported.MainActionBar.actionScale==saved.actionScale and imported.MainActionBar.actionRows==saved.actionRows
 and imported.MainActionBar.actionButtons==saved.actionButtons and imported.MainActionBar.x==saved.x
 and imported.MainActionBar.y==saved.y)
assert(imported.MultiBarLeft.actionScale==sideSaved.actionScale and not imported.MultiBarLeft.x)

-- Native relayout callbacks must converge without reapplying a scale multiplier.
local top
left,top=pixels(main)
for i=1,4 do
 if secureLayout then nativeBarGrid(main,mainCount) else main:UpdateGridLayout() end
 event('UI_SCALE_CHANGED')
 settle()
 dimension(main,editedWidth,34.2)
 dimension(side,6,sideHeight*.5)
 local refreshedLeft,refreshedTop=pixels(main)
 close(refreshedLeft,left,'bar drifted horizontally after a native layout refresh')
 close(refreshedTop,top,'bar drifted vertically after a native layout refresh')
end

combat=true
mainSpec.setActionBarSetting('scale',175)
mainSpec.setActionBarSetting('rows',4)
mainSpec.setActionBarSetting('buttons',12)
mainSpec.setPosition(-100,100)
settle()
assert(saved.actionScale==90 and saved.actionRows==2 and saved.actionButtons==8)
dimension(main,editedWidth,34.2)
combat=false

addon.ResetActionBarLayout()
settle()
assert(not DakUnitFramesDB.nativeLayout.MainActionBar and not DakUnitFramesDB.nativeLayout.MultiBarLeft)
dimension(main,mainWidth,18)
dimension(side,12,sideHeight)
assert(mainSpec.getActionBarSettings()==100 and sideSpec.getActionBarSettings()==100)

-- An older profile's pixel size becomes a bounded percent once, and its
-- separate x/y anchor survives the conversion.
DakUnitFramesDB.nativeLayout.MultiBarLeft={x=119,y=45,width=50,height=212.5}
addon.ApplyNativeLayout()
settle()
local legacy=DakUnitFramesDB.nativeLayout.MultiBarLeft
assert(legacy.actionScale==200 and not legacy.width and not legacy.height)
assert(legacy.x==119 and legacy.y==45)
dimension(side,24,sideHeight*2)
addon.ApplyNativeLayout()
settle()
dimension(side,24,sideHeight*2)
if secureLayout then assertNativeActionBarBoundaries() end
'''


PET_ACTION_BAR_CHECKS = r'''
local pet=stockBar('PetActionBar',140,40,1,10,true)
local stance=stockBar('StanceBar',150,50,1,4,true)
isolateBar(pet)
isolateBar(stance)
options.buttonBarPetStance=true
local layouts=DakUnitFramesDB.nativeLayout
layouts.PetActionBar={x=-270,y=-25,width=70,height=20}
layouts.StanceBar={x=-270,y=-60,width=75,height=25}
addon.ApplyNativeLayout()
settle()
assert(pet:GetScale()==.5 and stance:GetScale()==.5)
local oldPetLeft,oldPetTop=pixels(pet)
local oldStanceLeft=pixels(stance)

temporaryController='IsPossessBarVisible'
layouts.PetActionBar.x=-190
layouts.StanceBar.x=-190
addon.ApplyNativeLayout()
event('UPDATE_POSSESS_BAR');settle()
assert(pixels(pet)==oldPetLeft and pixels(stance)==oldStanceLeft)
temporaryController=nil
event('UPDATE_POSSESS_BAR');settle()
local newPetLeft,newPetTop=pixels(pet)
assert(newPetLeft==oldPetLeft+80 and newPetTop==oldPetTop and pixels(stance)==oldStanceLeft+80)

addon.ResetActionBarLayout()
settle()
assert(pet:GetScale()==1 and stance:GetScale()==1)
assertNoActionBarHooks()
'''


def verify_hotbar_layout_integration(button_bar_source, native_layout_source, profiles_source, *, secure_layout=False,
                                     isolated_layout=False):
    lua = LuaRuntime()
    lua.execute(ACTION_BAR_MOCK)
    lua.execute(LAYOUT_MOCK)
    if secure_layout:
        lua.execute(NATIVE_ACTION_BAR_BOUNDARIES)
    if isolated_layout:
        lua.execute(ISOLATED_ACTION_BAR_BOUNDARIES)
    lua.globals().secureLayout = secure_layout
    addon = lua.globals().addon
    for source in (profiles_source, button_bar_source, native_layout_source):
        lua.execute(source, "DakUnitFrames", addon)
    lua.execute(EDITOR_RUNTIME_CHECKS)
    if isolated_layout:
        lua.execute(PET_ACTION_BAR_CHECKS)
    if secure_layout:
        print("PASS: hotbar scale and rows through the layout editor while Blizzard controls buttons and visibility")
    else:
        print("PASS: compact hotbar scale, rows and buttons through the layout editor, native refresh, profiles, combat and reset")


if __name__ == "__main__":
    verify_hotbar_layout_integration(
        *(Path(f"DakUnitFrames/{name}.lua").read_text() for name in ("ButtonBar", "NativeLayout", "Profiles")),
        secure_layout=True, isolated_layout=True,
    )
