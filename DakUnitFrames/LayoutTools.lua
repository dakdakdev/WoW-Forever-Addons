local _, addon = ...
local includes=addon.IncludesComponent or function() return true end
local popup, active
local windowPreviews=false
local previews={}
local raidCapacities={raid10=10,raid20=20,raid40=40}
local backgrounds={{.56,.77,.91},{.79,.60,.42},{.98,.58,.75},{.58,.73,.47},{.85,.66,.97}}
local white='Interface\\Buttons\\WHITE8X8'
local groupPage='Party & Raid'
local function label(parent,font,text)
 local t=addon.NewUIFontString(parent,'OVERLAY',font)
 t:SetText(text)
 return t
end
local function action(parent,text,width,click)
 local b=CreateFrame('Button',nil,parent,'UIPanelButtonTemplate')
 addon.StyleUIButton(b)
 b:SetSize(width,22)
 b:SetText(text)
 b:SetScript('OnClick',click)
 return b
end
local function cursor()
 local x,y=GetCursorPosition()
 local scale=UIParent:GetEffectiveScale()
 return x/scale,y/scale
end
local function updatePreview(frame)
 local w,h,left,top,columns,rows,count=addon.GetGroupLayout(frame.kind,frame.capacity or true)
 frame:ClearAllPoints()
 frame:SetPoint('TOPLEFT',UIParent,'TOPLEFT',left,-top)
 frame:SetSize(columns*w+(columns-1)*4,rows*h+(rows-1)*3)
 local brightness=(addon.OptionValue('groupHealthBrightness') or 72)/100
 local stroke=addon.OptionEnabled('groupGoldBorder') and addon.RoundedBarGoldStroke or addon.RoundedBarStroke
 for i,cell in ipairs(frame.cells) do
  cell:SetShown(i<=count)
  if i<=count then
   cell:SetSize(w,h)
   cell:ClearAllPoints()
   cell:SetPoint('TOPLEFT',frame,'TOPLEFT',math.floor((i-1)/5)*(w+4),-((i-1)%5)*(h+3))
   local rgb=backgrounds[(i-1)%5+1]
   if i==3 and addon.GroupDispelTint then
    cell.health:SetStatusBarColor(unpack(addon.GroupDispelTint))
   else
    cell.health:SetStatusBarColor(rgb[1],rgb[2],rgb[3],.67*brightness)
   end
   addon.SetRoundedBarOutline(cell.health,stroke)
  end
 end
end
local function savePosition(frame,left,top)
 DakUnitFramesDB.groupPositions=DakUnitFramesDB.groupPositions or {}
 DakUnitFramesDB.groupPositions[frame.layoutKey]={left,top}
end

local function saveCellSize(frame,width,height)
 local raid=frame.kind=='raid'
 width=math.max(raid and 48 or 100,math.min(raid and 160 or 300,math.floor(width+.5)))
 height=math.max(raid and 24 or 28,math.min(raid and 80 or 100,math.floor(height+.5)))
 addon.SetOptionValue(frame.layoutKey..'CellWidth',width)
 addon.SetOptionValue(frame.layoutKey..'CellHeight',height)
end

local function previewSpec(frame)
 return {
  region=frame,
  name='Party frames',
  page=groupPage,layerKey=frame.kind,
  setPosition=function(x,y)
   if InCombatLockdown() then return end
   savePosition(frame,UIParent:GetWidth()/2+x,UIParent:GetHeight()/2-y)
   updatePreview(frame)
  end,
  setSize=function(width,height)
   if InCombatLockdown() then return end
   local _,_,_,_,columns,rows=addon.GetGroupLayout(frame.kind,frame.capacity or true)
   saveCellSize(frame,(width-(columns-1)*4)/columns,(height-(rows-1)*3)/rows)
   updatePreview(frame)
  end,
  reset=function()
   if InCombatLockdown() then return end
   local saved=DakUnitFramesDB.groupPositions
   if saved then saved[frame.layoutKey]=nil end
   addon.SetOptionValue(frame.layoutKey..'CellWidth',0)
   addon.SetOptionValue(frame.layoutKey..'CellHeight',0)
   updatePreview(frame)
  end,
 }
end

local function drag(control,frame,resize)
 control:EnableMouse(true)
 control:RegisterForDrag('LeftButton')
 control:SetScript('OnMouseDown',function(self,button)
  self.layoutPressed=button
  self.layoutDragged=false
 end)
 control:SetScript('OnMouseUp',function(self,button)
  local click=self.layoutPressed==button and not self.layoutDragged
  self.layoutPressed=nil
  if InCombatLockdown() or not click then return end
  if button=='LeftButton' then
   if addon.SelectLayout then addon.SelectLayout(frame.layoutSpec) end
  elseif button=='RightButton' and addon.OpenModuleOptions then
   addon.OpenModuleOptions(groupPage)
  end
 end)
 control:SetScript('OnDragStart',function(self)
  if InCombatLockdown() then return end
  self.layoutDragged=true
  local x,y=cursor()
  local lastX,lastY=x,y
  local w,h,left,top,columns,rows=addon.GetGroupLayout(frame.kind,frame.capacity or true)
  self:SetScript('OnUpdate',function()
   if InCombatLockdown() then self:SetScript('OnUpdate',nil);return end
   local nx,ny=cursor()
   if nx==lastX and ny==lastY then return end
   lastX,lastY=nx,ny
   if resize then
    local wantedW=math.floor(w+(nx-x)/columns+.5)
    local wantedH=math.floor(h-(ny-y)/rows+.5)
    if not IsShiftKeyDown() then
     wantedW=math.floor(wantedW/4+.5)*4
     wantedH=math.floor(wantedH/2+.5)*2
    end
    saveCellSize(frame,wantedW,wantedH)
   else
    local moveX,moveY=left+nx-x,-top+ny-y
    if not IsShiftKeyDown() then
     local cx,cy=UIParent:GetWidth()/2,UIParent:GetHeight()/2
     moveX,moveY=addon.SnapToGrid(moveX-cx,moveY+cy)
     moveX,moveY=moveX+cx,moveY-cy
    end
    savePosition(frame,moveX,-moveY)
   end
   updatePreview(frame)
  end)
 end)
 local function stop(self) self:SetScript('OnUpdate',nil) end
 control:SetScript('OnDragStop',stop)
 control:HookScript('OnHide',function(self)
  stop(self)
  self.layoutPressed=nil
 end)
end
local function makePreview(kind)
 local frame=CreateFrame('Frame',nil,UIParent)
 frame.kind=kind
 frame.layoutSpec=previewSpec(frame)
 frame.cells={}
 frame:SetFrameStrata('HIGH')
 if addon.TrackLayoutComponent then addon.TrackLayoutComponent(frame,frame.layoutSpec) end
 frame:SetClampedToScreen(true)
 local count=kind=='raid' and 40 or 5
 for i=1,count do
  local cell=CreateFrame('Frame',nil,frame)
  cell.health,cell.power=addon.CreateGroupBars(cell)
  cell.health:SetValue(1)
  cell.power:SetValue(1)
  cell.power:SetStatusBarColor(.13,.53,1,.9)
  local name=label(cell.health,'GameFontHighlightSmall',(kind=='raid' and 'Raid ' or 'Party ')..i)
  name:SetPoint('TOPLEFT',4,-4)
  local health=label(cell.health,'GameFontHighlightSmall',i==3 and '72%' or '100%')
  health:SetPoint('BOTTOMRIGHT',-4,1)
  frame.cells[i]=cell
 end
 local title=label(frame,'GameFontNormal','')
 title:SetPoint('BOTTOMLEFT',frame,'TOPLEFT',0,3)
 frame.title=title
 local grip=CreateFrame('Frame',nil,frame)
 grip:SetSize(18,18)
 grip:SetPoint('BOTTOMRIGHT')
 local mark=grip:CreateTexture(nil,'OVERLAY')
 mark:SetTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up')
 mark:SetAllPoints()
 drag(frame,frame,false)
 drag(grip,frame,true)
 frame:Hide()
 return frame
end
local function showGroup(key)
 local previous=active and previews[raidCapacities[active] and 'raid' or 'party']
 if previous and active~=key and addon.ClearLayoutSelection then addon.ClearLayoutSelection(previous) end
 for _,frame in pairs(previews) do frame:Hide() end
 active=key
 if key then
  -- All raid tiers share the same preview cells and layering preference.
  local capacity=raidCapacities[key]
  local kind=capacity and 'raid' or 'party'
  local frame=previews[kind] or makePreview(kind)
  previews[kind]=frame
  frame.layoutKey,frame.capacity=key,capacity
  frame.layoutSpec.name=capacity and capacity..'-player raid frames' or 'Party frames'
  frame.title:SetText(capacity and 'Raid '..capacity..' preview' or 'Party 5 preview')
  updatePreview(frame)
  frame:Show()
 end
 for preview,button in pairs(popup.groupButtons) do
  if preview==active then
   if button.LockHighlight then button:LockHighlight() end
  elseif button.UnlockHighlight then
   button:UnlockHighlight()
  end
 end
 if addon.RefreshLayoutComponents then addon.RefreshLayoutComponents() end
end
local function setWindowPreviews(shown)
 windowPreviews=shown
 popup.windows:SetText(shown and 'Hide window previews' or 'Show window previews')
 if addon.SetNativeWindowPreviews then addon.SetNativeWindowPreviews(shown) end
 if addon.SetLootRollLayoutPreview then addon.SetLootRollLayoutPreview(shown) end
 if shown and addon.OptionEnabled('tooltips') then
  if addon.ShowTooltipLayout then addon.ShowTooltipLayout() end
 elseif addon.HideTooltipLayout then
  addon.HideTooltipLayout()
 end
 if addon.RefreshLayoutComponents then addon.RefreshLayoutComponents() end
end
local function buildPopup()
 local frame=CreateFrame('Frame','DakUILayoutWindow',UIParent,'BackdropTemplate')
 frame:SetFrameStrata('FULLSCREEN_DIALOG')
 frame:SetSize(624,includes('units') and 96 or 67)
 frame:SetPoint('TOP',UIParent,'TOP',0,-20)
 frame:SetBackdrop({bgFile=white,edgeFile=white,edgeSize=1})
 frame:SetBackdropColor(.066667,.094118,.133333,.98)
 frame:SetBackdropBorderColor(.82,.63,.29,1)
 local text=label(frame,'GameFontNormal','Dak UI layout')
 text:SetPoint('TOPLEFT',12,-10)
 local msg=label(frame,'GameFontHighlightSmall','Left-click to inspect. Right-click for options.')
 msg:SetPoint('LEFT',text,'RIGHT',12,0)
 frame.groupButtons={}
 if includes('units') then
  label(frame,'GameFontHighlightSmall','Group preview'):SetPoint('TOPLEFT',12,-39)
  for index,preview in ipairs({'party','raid10','raid20','raid40'}) do
   local caption=raidCapacities[preview] and 'Raid '..raidCapacities[preview] or 'Party 5'
   local button=action(frame,caption,74,function()
    if InCombatLockdown() then return end
    if active==preview then showGroup(nil) else showGroup(preview) end
   end)
   button:SetPoint('TOPLEFT',111+(index-1)*78,-34)
   frame.groupButtons[preview]=button
  end
 end
 action(frame,'Components',94,function()
  if addon.ShowLayoutComponents then addon.ShowLayoutComponents() end
 end):SetPoint('BOTTOMLEFT',9,10)
 if includes('all') then
  frame.windows=action(frame,'Show window previews',145,function()
   if not InCombatLockdown() then setWindowPreviews(not windowPreviews) end
  end)
  frame.windows:SetPoint('BOTTOMLEFT',108,10)
 end
 action(frame,'Lock',63,function() addon.FinishLayout(false) end):SetPoint('BOTTOMRIGHT',-133,10)
 action(frame,'Lock + Options',119,function() addon.FinishLayout(true) end):SetPoint('BOTTOMRIGHT',-9,10)
 return frame
end

function addon.RefreshGroupLayoutPreview()
 local frame=active and previews[raidCapacities[active] and 'raid' or 'party']
 if frame and frame:IsShown() then updatePreview(frame) end
end

function addon.ShowLayoutTools()
 if InCombatLockdown() then return end
 if not popup then popup=buildPopup() end
 windowPreviews=false
 if popup.windows then popup.windows:SetText('Show window previews') end
 popup:Show()
 if not includes('units') then return end
 if addon.SetGroupLayoutPreview then addon.SetGroupLayoutPreview(true) end
 if addon.InGroupRaid() and addon.OptionEnabled('raidFrames') then
  showGroup('raid'..addon.GetRaidLayoutCapacity())
 elseif addon.OptionEnabled('partyFrames') then
  showGroup('party')
 elseif addon.OptionEnabled('raidFrames') then
  showGroup('raid20')
 else
  showGroup(nil)
 end
 if includes('all') and addon.SetMinimapEditing then addon.SetMinimapEditing(true) end
 if includes('all') and addon.SetLootRollLayoutEditing then addon.SetLootRollLayoutEditing(true) end
end

function addon.HideLayoutTools(inCombat)
 if popup then
  popup:Hide()
  showGroup(nil)
 end
 if not includes('units') then return end
 if includes('all') and addon.SetMinimapEditing then addon.SetMinimapEditing(false) end
 if includes('all') and addon.SetLootRollLayoutEditing then addon.SetLootRollLayoutEditing(false) end
 if addon.SetGroupLayoutPreview then addon.SetGroupLayoutPreview(false) end
 if not inCombat and addon.ApplyGroupLayout then addon.ApplyGroupLayout() end
end
