"""Exercise the layout inspector's Lua widgets, including older hotbar controls."""

from pathlib import Path

from lupa.lua51 import LuaRuntime


MOCK = r'''
addon,frames={},{}
combat,mouse,shift=false,false,false
cursorX,cursorY=100,100
local methods={}
local function noop() end
function methods:SetScript(event,callback) self[event]=callback end
methods.HookScript=methods.SetScript
function methods:SetText(value) self.text=value end
function methods:GetText() return self.text end
function methods:HasFocus() return self.focused==true end
function methods:ClearFocus() self.focused=false end
function methods:SetSize(width,height) self.width,self.height=width,height end
function methods:SetHeight(height) self.height=height end
function methods:GetSize() return self.width,self.height end
function methods:GetCenter() return self.width/2,self.height/2 end
function methods:GetLeft() return self.left end
function methods:GetTop() return self.top end
function methods:GetEffectiveScale() return 1 end
function methods:GetFrameLevel() return 1 end
function methods:SetShown(shown) self.shown=shown end
function methods:IsShown() return self.shown end
methods.IsVisible=methods.IsShown
function methods:Hide() self:SetShown(false) end
function methods:Show() self:SetShown(true) end
function methods:SetEnabled(enabled) self.enabled=enabled end
function methods:SetMinMaxValues(min,max)
 assert(min<max)
 self.min,self.max=min,max
 if self.value then self:SetValue(self.value) end
end
function methods:SetValue(value)
 self.value=math.max(self.min,math.min(self.max,value))
 if self.OnValueChanged then self:OnValueChanged(self.value) end
end
function methods:GetValue() return self.value end
function CreateFrame(kind,name,parent)
 local frame=setmetatable({kind=kind,parent=parent,shown=true},{__index=function(_,key)
  return methods[key] or key:match('^[A-Z]') and noop or nil
 end})
 if name then _G[name]=frame end
 frames[#frames+1]=frame
 return frame
end
function methods:CreateTexture() return CreateFrame('Texture',nil,self) end
function addon.NewUIFontString(parent) return CreateFrame('FontString',nil,parent) end
addon.StyleUIButton,addon.SetUIFont=noop,noop
UIParent=CreateFrame('Frame','UIParent')
UIParent:SetSize(1200,800)
function GetCursorPosition() return cursorX,cursorY end
function InCombatLockdown() return combat end
function IsMouseButtonDown() return mouse end
function IsShiftKeyDown() return shift end
'''


CHECKS = r'''
local bar=CreateFrame('Frame')
bar:SetSize(400,40)
bar.left,bar.top=500,200
local calls,gestures,resizeCalls={},{},0
local values={scale=92,rows=2,buttons=8}
local spec={region=bar,name='Main action bar',page='Action Bars',
 getActionBarSettings=function() return values.scale,values.rows,values.buttons,not secureLayout and 12 or nil end,
 setActionBarSetting=function(setting,value)
  calls[#calls+1]={setting,value}
  values[setting]=value
  values.rows=math.min(values.rows,values.buttons)
 end,
 setPosition=function(x,y) bar.left,bar.top=x+600,y+400 end,
 setSize=function() resizeCalls=resizeCalls+1 end,
 createResize=function()
  local samples={}
  gestures[#gestures+1]=samples
  return function(w,h) samples[#samples+1]={w,h} end
 end,
}
addon.SetLayoutInspectorEditing(true)
local handle=addon.AttachLayoutHandles(spec)
handle:OnMouseDown('LeftButton')
handle:OnMouseUp('LeftButton')
local inspector=assert(DakUILayoutInspector)
assert(inspector:IsShown() and inspector.height==(secureLayout and 254 or 281) and #calls==0)
local sliders,entries,captions={},{},{}
local editModeNote
for _,frame in ipairs(frames) do
 if frame.parent==inspector then
  if frame.kind=='Slider' then sliders[#sliders+1]=frame end
  if frame.kind=='EditBox' then entries[#entries+1]=frame end
  if frame.kind=='FontString' then
   captions[frame.text]=frame
   if frame.text and frame.text:find('Edit Mode',1,true) then editModeNote=frame.text end
  end
 end
end
assert(captions['Scale %']:IsShown() and captions.Rows:IsShown())
assert(entries[3]:GetText()=='92' and entries[4]:GetText()=='2')
assert(sliders[3].min==45 and sliders[3].max==200 and sliders[4].max==8)
if secureLayout then
 assert(not captions.Buttons and not entries[5] and editModeNote and editModeNote:find('(8)',1,true))
else
 assert(captions.Buttons:IsShown() and entries[5]:GetText()=='8' and sliders[5].max==12)
end
entries[3]:SetText('250');entries[3]:OnEnterPressed()
assert(values.scale==200 and calls[1][1]=='scale' and entries[3]:GetText()=='200')
mouse=true
sliders[4]:SetValue(6)
assert(values.rows==6 and calls[2][1]=='rows')
mouse=false
sliders[4]:OnMouseUp()
assert(#calls==2, 'slider release reapplied the same rows')
if secureLayout then
 values.buttons,values.rows=1,1
 addon.SelectLayout(spec)
 assert(not sliders[4].enabled and not entries[4].enabled and entries[4]:GetText()=='1')
 assert(#calls==2)
 values.buttons=8
 addon.SelectLayout(spec)
else
 entries[5]:SetText('3');entries[5]:OnEnterPressed()
 assert(values.buttons==3 and calls[3][1]=='buttons' and sliders[4].max==3 and entries[4]:GetText()=='3')
 entries[5]:SetText('1');entries[5]:OnEnterPressed()
 assert(not sliders[4].enabled and not entries[4].enabled and entries[4]:GetText()=='1')
 spec.setActionBarSetting('buttons',12)
end

shift=true
handle.grip:OnDragStart()
cursorX,cursorY=120,105
handle.grip:OnUpdate()
cursorX,cursorY=125,109
handle.grip:OnUpdate()
handle.grip:OnDragStop()
assert(#gestures==1 and #gestures[1]==2 and resizeCalls==0)
assert(gestures[1][1][1]==420 and gestures[1][1][2]==35)
assert(gestures[1][2][1]==425 and gestures[1][2][2]==31)

combat=true
local before=#calls
entries[3]:SetText('130');entries[3]:OnEnterPressed()
handle.grip:OnDragStart()
assert(#calls==before and #gestures==1 and values.scale==200)
combat=false

local ordinary=CreateFrame('Frame')
ordinary:SetSize(175,55)
ordinary.left,ordinary.top=175,420
entries[3].focused=true
entries[3]:SetText('110')
local regularSpec={region=ordinary,name='Objective tracker',
 setSize=function(w,h) ordinary:SetSize(w,h) end}
addon.SelectLayout(regularSpec)
assert(inspector.height==254 and entries[3]:GetText()=='175' and entries[4]:GetText()=='55')
assert(not entries[3]:HasFocus() and (not entries[5] or not entries[5]:IsShown()))
entries[4]:SetText('65');entries[4]:OnEnterPressed()
assert(ordinary.height==65 and #calls==before)
addon.SelectLayout(spec)
assert((secureLayout or entries[5]:IsShown()) and entries[3]:GetText()=='200')
'''


NATIVE_ACTION_BAR_CHECKS = r'''
local panel=CreateFrame('Frame')
panel:SetSize(175,55)
panel.left,panel.top=575,450
local moves,resizes=0,0
local function obsoleteControl() error('inspector controls native action bars') end
local spec={region=panel,name='Objective tracker',page='Objectives',
 getActionBarSettings=obsoleteControl,setActionBarSetting=obsoleteControl,alignRows=obsoleteControl,
 createResize=obsoleteControl,prepareDrag=obsoleteControl,createDragSnap=obsoleteControl,
 setPosition=function(x,y) moves=moves+1;panel.left,panel.top=x+600,y+400 end,
 setSize=function(width,height) resizes=resizes+1;panel:SetSize(width,height) end,
}
addon.SetLayoutInspectorEditing(true)
local handle=assert(addon.AttachLayoutHandles(spec))
handle:OnMouseDown('LeftButton')
handle:OnMouseUp('LeftButton')
local inspector=assert(DakUILayoutInspector)
assert(inspector:IsShown() and inspector.height==254 and not inspector.alignRows)
local sliders,entries,captions={},{},{}
for _,frame in ipairs(frames) do
 if frame.parent==inspector then
  if frame.kind=='Slider' then sliders[#sliders+1]=frame end
  if frame.kind=='EditBox' then entries[#entries+1]=frame end
  if frame.kind=='FontString' then captions[frame.text]=frame end
 end
end
assert(#sliders==4 and #entries==4 and captions.X and captions.Y and captions.Width and captions.Height)
assert(not captions['Scale %'] and not captions.Rows and not captions.Buttons)
assert(entries[1]:GetText()=='-25' and entries[2]:GetText()=='50')
assert(entries[3]:GetText()=='175' and entries[4]:GetText()=='55')
entries[1]:SetText('-37');entries[1]:OnEnterPressed()
assert(panel.left==563 and moves==1)
sliders[4]:SetValue(65)
assert(panel.height==65 and resizes==1)

shift=true
handle.grip:OnDragStart()
cursorX,cursorY=120,105
handle.grip:OnUpdate()
handle.grip:OnDragStop()
assert(panel.width==195 and panel.height==60 and resizes==2)

combat=true
entries[3]:SetText('250');entries[3]:OnEnterPressed()
handle.grip:OnDragStart()
assert(resizes==2 and not rawget(handle.grip,'OnUpdate'))
combat=false
entries[3].focused=true
local fixed=CreateFrame('Frame')
fixed:SetSize(70,30)
fixed.left,fixed.top=400,200
addon.SelectLayout({region=fixed,name='Fixed'})
assert(not entries[3]:HasFocus() and not entries[3].enabled and entries[3]:GetText()=='70')
assert(not entries[1].enabled and not sliders[2].enabled)
'''


def verify_action_bar_controls(layout_inspector_source, *, secure_layout=False, native_action_bars=False):
    lua = LuaRuntime()
    lua.execute(MOCK)
    lua.globals().secureLayout = secure_layout
    lua.execute(layout_inspector_source, "DakUnitFrames", lua.globals().addon)
    lua.execute(NATIVE_ACTION_BAR_CHECKS if native_action_bars else CHECKS)
    if native_action_bars:
        print("PASS: layout inspector retains window geometry controls with native action bars")
    elif secure_layout:
        print("PASS: hotbar scale and row controls, read-only native button count, stable grip gesture, and combat guard")
    else:
        print("PASS: hotbar scale, rows and button controls, bounded input, stable grip gesture, and combat guard")


if __name__ == "__main__":
    verify_action_bar_controls(Path("DakUnitFrames/LayoutInspector.lua").read_text(), native_action_bars=True)
