local _, addon = ...
local white='Interface\\Buttons\\WHITE8X8'
local edge='Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up'
local selected, inspector, outline, controls, picker
local editing, updating=false,false
local handles=setmetatable({},{__mode='k'})
local components=setmetatable({},{__mode='k'})
local coordinates={
 {label='X',axis='position',index=1},
 {label='Y',axis='position',index=2},
 {label='Width',axis='size',index=1},
 {label='Height',axis='size',index=2},
}

local function panel(frame,r,g,b,a)
 frame:SetBackdrop({bgFile=white,edgeFile=white,edgeSize=1})
 frame:SetBackdropColor(r,g,b,a)
 frame:SetBackdropBorderColor(.82,.65,.36,.95)
end
local function text(parent,font,value)
 local label=addon.NewUIFontString(parent,'OVERLAY',font)
 label:SetText(value)
 return label
end
local function button(parent,value,width,click)
 local control=CreateFrame('Button',nil,parent,'UIPanelButtonTemplate')
 addon.StyleUIButton(control)
 control:SetSize(width,22)
 control:SetText(value)
 control:SetScript('OnClick',click)
 return control
end
local function cursor()
 local x,y=GetCursorPosition()
 local scale=UIParent:GetEffectiveScale()
 return x/scale,y/scale
end
local function plain(value)
 return not (issecretvalue and issecretvalue(value))
end
local function usable(spec)
 local region=spec and spec.region
 return region and not (region.IsForbidden and region:IsForbidden())
end
local function geometry(spec)
 if not usable(spec) then return end
 local region=spec.region
 local x,y,width,height
 if spec.getPosition then
  x,y=spec.getPosition()
 else
  local left,top=region:GetLeft(),region:GetTop()
  local centerX,centerY=UIParent:GetCenter()
  if not (plain(left) and plain(top) and left and top and centerX and centerY) then return end
  local scale=region:GetEffectiveScale()/UIParent:GetEffectiveScale()
  x,y=left*scale-centerX,top*scale-centerY
 end
 if spec.getSize then width,height=spec.getSize()
 else width,height=region:GetSize() end
 if plain(x) and plain(y) and plain(width) and plain(height) and x and y and width and height then
  return x,y,width,height
 end
end
local function round(value)
 return math.floor(value+.5)
end

local function editValue(row,value)
 if updating or not (editing and selected and row) or InCombatLockdown() then return end
 if type(value)~='number' or value~=value then return end
 local x,y,width,height=geometry(selected)
 if not x then return end
 local screenWidth,screenHeight=UIParent:GetSize()
 local axis,index=row.axis,row.index
 local limit=index==1 and screenWidth or screenHeight
 if axis=='position' and selected.setPosition then
  value=math.max(-limit,math.min(limit,value))
  if math.abs((index==1 and x or y)-value)<.01 then return end
  selected.setPosition(index==1 and value or x,index==2 and value or y)
 elseif axis=='size' and selected.setSize then
  value=math.max(1,math.min(limit,value))
  if math.abs((index==1 and width or height)-value)<.01 then return end
  selected.setSize(index==1 and value or width,index==2 and value or height)
 end
end

local function refreshLayerControls()
 local key=selected and selected.layerKey
 local enabled=key and addon.GetLayoutLayer and addon.ChangeLayoutLayer
 inspector.layers:SetShown(not not enabled)
 if not enabled then return end
 local rank,pinned=addon.GetLayoutLayer(key)
 local caption=rank~=0 and ('Layer %+d'):format(rank) or 'Default layer'
 if pinned then caption=rank~=0 and ('Pinned · Layer %+d'):format(rank) or 'Pinned above HUD windows' end
 inspector.layers.status:SetText(caption)
 inspector.layers.pin:SetText(pinned and 'Unpin' or 'Keep on top')
 inspector.layers.reset:SetEnabled(rank~=0 or pinned)
end
local function refreshControls()
 if not (inspector and selected and inspector:IsShown()) then return end
 local x,y,width,height=geometry(selected)
 if not x then return end
 local screenW,screenH=UIParent:GetSize()
 local values={x,y,width,height}
 inspector.note:SetText(selected.note or 'UI pixels from screen center. Y increases upward.')
 updating=true
 for index,row in ipairs(coordinates) do
  local control=controls[index]
  local value=round(values[index])
  local limit=row.index==1 and screenW or screenH
  local position=row.axis=='position'
  local lower=position and -limit/2 or 1
  local upper=position and limit/2 or limit
  local enable=type(selected[position and 'setPosition' or 'setSize'])=='function' and lower<upper
  if (not enable or control.spec~=selected) and control.entry:HasFocus() then control.entry:ClearFocus() end
  control.spec=selected
  control.slider:SetEnabled(enable)
  control.entry:SetEnabled(enable)
  control.slider:SetMinMaxValues(math.min(lower,value),math.max(lower+1,upper,value))
  control.slider:SetValue(value)
  if not control.entry:HasFocus() then control.entry:SetText(tostring(value)) end
 end
 inspector.reset:SetEnabled(selected.reset~=nil)
 refreshLayerControls()
 updating=false
end

local function createInspector()
 inspector=CreateFrame('Frame','DakUILayoutInspector',UIParent,'BackdropTemplate')
 inspector:SetSize(332,254)
 inspector:SetPoint('TOPRIGHT',UIParent,'TOPRIGHT',-18,-24)
 inspector:SetFrameStrata('FULLSCREEN_DIALOG')
 inspector:SetClampedToScreen(true)
 inspector:SetMovable(true)
 inspector:EnableMouse(true)
 inspector:RegisterForDrag('LeftButton')
 inspector:SetScript('OnDragStart',function(self) if not InCombatLockdown() then self:StartMoving() end end)
 inspector:SetScript('OnDragStop',function(self) self:StopMovingOrSizing() end)
 panel(inspector,.066667,.094118,.133333,.98)
 inspector.title=text(inspector,'GameFontNormal','')
 inspector.title:SetPoint('TOPLEFT',11,-10)
 inspector.note=text(inspector,'GameFontHighlightSmall','')
 inspector.note:SetPoint('TOPLEFT',11,-29)
 inspector.note:SetPoint('RIGHT',-12,0)
 inspector.note:SetJustifyH('LEFT')
 local close=CreateFrame('Button',nil,inspector,'UIPanelCloseButton')
 close:SetPoint('TOPRIGHT',-1,0)
 close:SetScript('OnClick',function() addon.ClearLayoutSelection() end)
 controls={}
 for index,row in ipairs(coordinates) do
  local y=-64-(index-1)*27
  local caption=text(inspector,'GameFontHighlightSmall',row.label)
  caption:SetPoint('TOPLEFT',11,y)
  local slider=CreateFrame('Slider',nil,inspector,'OptionsSliderTemplate')
  slider:SetSize(128,15)
  slider:SetPoint('TOPLEFT',62,y+2)
  slider:SetValueStep(1)
  slider:SetObeyStepOnDrag(true)
  local entry=CreateFrame('EditBox',nil,inspector,'InputBoxTemplate')
  addon.SetUIFont(entry)
  entry:SetSize(65,21)
  entry:SetPoint('LEFT',slider,'RIGHT',13,0)
  entry:SetAutoFocus(false)
  entry:SetMaxLetters(8)
  controls[index]={slider=slider,entry=entry}
  slider:SetScript('OnValueChanged',function(_,value)
   if updating then return end
   if not entry:HasFocus() then entry:SetText(tostring(round(value))) end
   editValue(row,value)
   if not IsMouseButtonDown('LeftButton') then refreshControls() end
  end)
  slider:HookScript('OnMouseUp',function(self)
   editValue(row,self:GetValue())
   refreshControls()
  end)
  entry:SetScript('OnEnterPressed',function(self)
   editValue(row,tonumber(self:GetText()))
   self:ClearFocus()
   refreshControls()
  end)
  entry:SetScript('OnEscapePressed',function(self) self:ClearFocus();refreshControls() end)
 end
 local layers=CreateFrame('Frame',nil,inspector)
 layers:SetPoint('BOTTOMLEFT',9,36)
 layers:SetSize(313,47)
 inspector.layers=layers
 layers.status=text(layers,'GameFontHighlightSmall','')
 layers.status:SetPoint('TOPLEFT',3,0)
 local function layerButton(caption,width,x,action)
  local control=button(layers,caption,width,function()
   if selected and selected.layerKey and addon.ChangeLayoutLayer then
    addon.ChangeLayoutLayer(selected.layerKey,action)
    refreshLayerControls()
   end
  end)
  control:SetPoint('BOTTOMLEFT',x,0)
  return control
 end
 layers.pin=layerButton('Keep on top',95,0,'pin')
 layerButton('Forward',62,99,'forward')
 layerButton('Back',53,165,'back')
 layers.reset=layerButton('Reset layer',89,222,'reset')
 inspector.reset=button(inspector,'Reset layout',101,function()
  if selected and selected.reset and not InCombatLockdown() then selected.reset();refreshControls() end
 end)
 inspector.reset:SetPoint('BOTTOMLEFT',9,9)
 button(inspector,'Module options',112,function()
  if selected and addon.OpenModuleOptions then addon.OpenModuleOptions(selected.page) end
 end):SetPoint('BOTTOMRIGHT',-9,9)
 local elapsed=0
 inspector:SetScript('OnUpdate',function(_,delta)
  elapsed=elapsed+delta
  if elapsed<.12 or IsMouseButtonDown('LeftButton') then return end
  elapsed=0
  if not usable(selected) or not selected.region:IsVisible() then addon.ClearLayoutSelection()
  else refreshControls() end
 end)

 outline=CreateFrame('Frame',nil,UIParent,'BackdropTemplate')
 outline:SetFrameStrata('TOOLTIP')
 outline:EnableMouse(false)
 panel(outline,0,0,0,0)
 outline:SetBackdropBorderColor(1,.81,.31,1)
end

function addon.SelectLayout(spec)
 if not editing or InCombatLockdown() or not usable(spec) or not spec.region:IsVisible() or not geometry(spec) then return end
 selected=spec
 if not inspector then createInspector() end
 outline:ClearAllPoints()
 outline:SetAllPoints(spec.region)
 outline:Show()
 inspector.title:SetText(spec.name)
 inspector:Show()
 refreshControls()
end

function addon.ClearLayoutSelection(region)
 if region and (not selected or selected.region~=region) then return end
 selected=nil
 if outline then outline:Hide() end
 if inspector then
  inspector:StopMovingOrSizing()
  inspector:Hide()
 end
end

function addon.SetLayoutInspectorEditing(active)
 editing=active
 if not active then
  addon.ClearLayoutSelection()
  if picker then picker:Hide() end
 end
end

function addon.TrackLayoutComponent(widget,spec)
 components[widget]=spec
 if spec.layerKey and addon.BindLayoutLayer then addon.BindLayoutLayer(spec.layerKey,widget,true) end
end

function addon.BindLayoutClicks(widget,spec)
 local startX,startY
 widget:EnableMouse(true)
 widget:HookScript('OnMouseDown',function(_,mouse)
  if mouse=='LeftButton' then startX,startY=cursor() end
 end)
 widget:HookScript('OnMouseUp',function(_,mouse)
  if not editing or InCombatLockdown() then return end
  if mouse=='RightButton' then
   if addon.OpenModuleOptions then addon.OpenModuleOptions(spec.page) end
  elseif mouse=='LeftButton' and startX then
   local x,y=cursor()
   if math.abs(x-startX)<5 and math.abs(y-startY)<5 then addon.SelectLayout(spec) end
   startX,startY=nil,nil
  end
 end)
end

local function bindDrag(widget,handle,resize)
 widget:EnableMouse(true)
 widget:RegisterForDrag('LeftButton')
 widget:SetScript('OnDragStart',function(self)
  local spec=handle.spec
  if not editing or InCombatLockdown() then return end
  if resize and not spec.setSize or not resize and not spec.setPosition then return end
  local x,y,width,height=geometry(spec)
  if not x then return end
  addon.SelectLayout(spec)
  local startX,startY=cursor()
  local lastX,lastY,lastShift
  local function update(self)
   if not editing or InCombatLockdown() then self:SetScript('OnUpdate',nil);return end
   local nx,ny=cursor()
   local shift=IsShiftKeyDown()
   if nx==lastX and ny==lastY and shift==lastShift then return end
   lastX,lastY,lastShift=nx,ny,shift
   local dx,dy=nx-startX,ny-startY
   if resize then
    local w,h=width+dx,height-dy
    if not shift then w,h=4*round(w/4),4*round(h/4) end
    spec.setSize(math.max(1,w),math.max(1,h))
   else
    local left,top=x+dx,y+dy
    if not shift and not spec.freePosition and addon.SnapToGrid then left,top=addon.SnapToGrid(left,top) end
    spec.setPosition(left,top)
   end
  end
  self:SetScript('OnUpdate',update)
 end)
 local function stop(self)
  self:SetScript('OnUpdate',nil)
  refreshControls()
 end
 widget:SetScript('OnDragStop',stop)
 widget:HookScript('OnHide',stop)
end

function addon.AttachLayoutHandles(spec)
 if not usable(spec) then return end
 local handle=handles[spec.region]
 if handle then
  -- Specs may be regenerated for a native frame after it loads. Keep the
  -- closure's table identity so previously registered click hooks stay valid.
  for key,value in pairs(spec) do handle.spec[key]=value end
  handle:Show()
  return handle
 end
 handle=CreateFrame('Frame',nil,UIParent,'BackdropTemplate')
 handle.spec=spec
 handle:SetFrameStrata('HIGH')
 handle:SetClampedToScreen(false)
 handle:SetAllPoints(spec.region)
 panel(handle,.08,.25,.41,.42)
 local name=text(handle,'GameFontNormalSmall',spec.name)
 name:SetPoint('TOP',0,-2)
 addon.BindLayoutClicks(handle,spec)
 bindDrag(handle,handle,false)
 if spec.setSize then
  local grip=CreateFrame('Frame',nil,handle)
  grip:SetSize(18,18)
  grip:SetPoint('BOTTOMRIGHT',handle,'BOTTOMRIGHT',3,-3)
  grip:SetFrameLevel(handle:GetFrameLevel()+1)
  local mark=grip:CreateTexture(nil,'OVERLAY')
  mark:SetAllPoints()
  mark:SetTexture(edge)
  addon.BindLayoutClicks(grip,spec)
  bindDrag(grip,handle,true)
  handle.grip=grip
 end
 handles[spec.region]=handle
 addon.TrackLayoutComponent(handle,spec)
 return handle
end


local function createPicker()
 local frame=CreateFrame('Frame','DakUILayoutComponents',UIParent,'BackdropTemplate')
 frame:SetSize(244,328)
 frame:SetPoint('TOPLEFT',UIParent,'TOPLEFT',18,-58)
 frame:SetFrameStrata('FULLSCREEN_DIALOG')
 frame:EnableMouse(true)
 frame:SetClampedToScreen(true)
 panel(frame,.066667,.094118,.133333,.98)
 text(frame,'GameFontNormal','Layout components'):SetPoint('TOPLEFT',12,-11)
 local close=CreateFrame('Button',nil,frame,'UIPanelCloseButton')
 close:SetPoint('TOPRIGHT',-1,0)
 close:SetScript('OnClick',function() frame:Hide() end)
 local scroll=CreateFrame('ScrollFrame',nil,frame,'UIPanelScrollFrameTemplate')
 scroll:SetPoint('TOPLEFT',10,-34)
 scroll:SetPoint('BOTTOMRIGHT',-27,10)
 local child=CreateFrame('Frame',nil,scroll)
 child:SetSize(203,1)
 scroll:SetScrollChild(child)
 frame.scroll,frame.child,frame.rows=scroll,child,{}
 frame:Hide()
 return frame
end

local function populatePicker()
 local items={}
 for widget,spec in pairs(components) do
  if widget:IsShown() and usable(spec) and spec.region:IsVisible() then
   items[#items+1]=spec
  end
 end
 table.sort(items,function(a,b) return a.name<b.name end)
 for index,spec in ipairs(items) do
  local row=picker.rows[index]
  if not row then
   row=button(picker.child,'',200,function(self)
    if self.spec then addon.SelectLayout(self.spec) end
   end)
   row:SetPoint('TOPLEFT',1,-(index-1)*24)
   row:RegisterForClicks('LeftButtonUp','RightButtonUp')
   row:SetScript('OnClick',function(self,mouse)
    if not self.spec then return end
    if mouse=='RightButton' and addon.OpenModuleOptions then addon.OpenModuleOptions(self.spec.page)
    else addon.SelectLayout(self.spec) end
   end)
   picker.rows[index]=row
  end
  row.spec=spec
  row:SetText(spec.name)
  row:Show()
 end
 for index=#items+1,#picker.rows do picker.rows[index]:Hide() end
 picker.child:SetHeight(math.max(1,#items*24))
end

function addon.RefreshLayoutComponents()
 if editing and picker and picker:IsShown() then populatePicker() end
end

function addon.ShowLayoutComponents()
 if not editing or InCombatLockdown() then return end
 if not picker then picker=createPicker() end
 if picker:IsShown() then
  picker:Hide()
 else
  populatePicker()
  picker.scroll:SetVerticalScroll(0)
  picker:Show()
 end
end
