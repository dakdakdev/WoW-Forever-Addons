local _,addon=...

local window
local unpack=unpack or table.unpack
local white='Interface\\Buttons\\WHITE8X8'
local windowWidth,windowHeight=744,603
local railWidth,previewWidth,previewHeight=188,488,274
local scopes={
 {id='units',label='Unit Frames only',width=158},
 {id='both',label='Unit Frames + Nameplates',width=208},
 {id='plates',label='Nameplates only',width=158},
 {id='all',label='Everything',width=152},
}
local ink={.93,.95,1,1}
local muted={.67,.73,.83,1}
local gold={.97,.79,.44,1}
local resetInk={1,.73,.68,1}
local border={.25,.31,.41,1}
local greenHealth={.28,.72,.34}
local schemes={
 action={base={.26,.20,.11,1},hover={.34,.27,.16,1},edge={.71,.56,.32,1},text=gold},
 choice={base={.09,.12,.17,1},hover={.13,.18,.25,1},edge=border,text=ink},
 quiet={base={.08,.10,.15,1},hover={.12,.16,.22,1},edge=border,text=muted},
 reset={base={.17,.10,.12,1},hover={.23,.13,.15,1},edge={.42,.25,.28,1},text=resetInk},
}
local dak={id='dak',name='Dak Mode',description='Centered player and target frames with utility windows at the edges.'}

local function box(frame,fill,edge)
 frame:SetBackdrop({bgFile=white,edgeFile=white,edgeSize=1})
 frame:SetBackdropColor(unpack(fill))
 frame:SetBackdropBorderColor(unpack(edge))
end

local function label(parent,text,size,color)
 local region=addon.NewUIFontString(parent,'OVERLAY',nil,size)
 region:SetText(text or '')
 region:SetTextColor(unpack(color or ink))
 region:SetJustifyH('LEFT')
 return region
end

local function paintButton(button)
 local scheme=button.scheme
 local fill=button.hovered and scheme.hover or scheme.base
 local edge=button.selected and schemes.action.edge or scheme.edge
 if button.selected and button.scheme==schemes.choice then fill=schemes.action.base end
 button:SetBackdropColor(unpack(fill))
 button:SetBackdropBorderColor(unpack(edge))
 button.caption:SetTextColor(unpack(button.selected and gold or scheme.text))
 button:SetAlpha(button:IsEnabled() and 1 or .50)
end

local function makeButton(parent,text,width,height,style,callback)
 local button=CreateFrame('Button',nil,parent,'BackdropTemplate')
 button:SetSize(width,height)
 button:SetBackdrop({bgFile=white,edgeFile=white,edgeSize=1})
 button.scheme=schemes[style]
 button.caption=label(button,text,12)
 button.caption:SetPoint('CENTER')
 button:SetFontString(button.caption)
 button:SetText(text)
 button:SetScript('OnClick',callback)
 button:SetScript('OnEnter',function(self) self.hovered=true;paintButton(self) end)
 button:SetScript('OnLeave',function(self) self.hovered=false;paintButton(self) end)
 paintButton(button)
 return button
end

local function enable(button,enabled)
 button:SetEnabled(not not enabled)
 paintButton(button)
end

local function setStatus(text)
 window.message=text
 window.status:SetText(text or (InCombatLockdown() and 'Layout changes are available after combat.' or ''))
end

local function paintHealth(marker,green)
 if green and not marker.healthGradient then
  local texture=marker:CreateTexture(nil,'ARTWORK')
  texture:SetPoint('TOPLEFT',1,-1)
  texture:SetPoint('BOTTOMRIGHT',-1,1)
  if texture.SetGradient and CreateColor then
   texture:SetColorTexture(1,1,1,1)
   texture:SetGradient('VERTICAL',CreateColor(.09,.32,.14,1),CreateColor(.31,.74,.37,1))
  else
   texture:SetColorTexture(greenHealth[1],greenHealth[2],greenHealth[3],1)
  end
  marker.healthGradient=texture
 end
 if marker.healthGradient then marker.healthGradient:SetShown(green) end
end

local function paintPreview(plan)
 local plane=window.plane
 local markers=window.markers
 for _,marker in pairs(markers) do marker:Hide() end
 if not (plan and plan.preview and plan.width>0 and plan.height>0) then plane:Hide();return end
 local closeUp=window.scope=='plates'
 local scale=math.min((previewWidth-28)/plan.width,(previewHeight-28)/plan.height)
 local width,height=plan.width*scale,plan.height*scale
 if closeUp then width,height=previewWidth-28,previewHeight-28 end
 plane:SetSize(width,height)
 plane:Show()
 window.axis:SetShown(not closeUp)
 window.sampleLabel:SetShown(closeUp)
 for index,rect in ipairs(plan.preview) do
  local left=math.max(0,rect.x)
  local top=math.max(0,rect.y)
  local right=math.min(plan.width,rect.x+rect.w)
  local bottom=math.min(plan.height,rect.y+rect.h)
  if right>left and bottom>top then
   local marker=markers[index]
   if not marker then
    marker=CreateFrame('Frame',nil,plane,'BackdropTemplate')
    marker:SetBackdrop({bgFile=white,edgeFile=white,edgeSize=1})
    marker.caption=label(marker,'',9)
    marker.caption:SetPoint('CENTER')
    marker.caption:SetMaxLines(1)
    markers[index]=marker
   end
   local w,h=(right-left)*scale,(bottom-top)*scale
   local x,y=left*scale,top*scale
   if closeUp and rect.id=='nameplates' then
    -- Use the same magnification across presets so size changes stay visible.
    w,h=rect.w*1.5,rect.h*1.5
    x,y=(width-w)/2,(height-h)/2
   end
   marker:SetSize(w,h)
   marker:SetPoint('TOPLEFT',plane,'TOPLEFT',x,-y)
   local green=window.healthStyle=='green' and (rect.id=='player' or rect.id=='target' or rect.id=='targettarget')
   local color=green and greenHealth or rect.color or {.43,.56,.73}
   marker:SetBackdropColor(color[1]*.59,color[2]*.59,color[3]*.59,.96)
   marker:SetBackdropBorderColor(color[1],color[2],color[3],.82)
   paintHealth(marker,green and w>2 and h>2)
   local name=rect.label
   marker.caption:SetText(name or '')
   marker.caption:SetShown(type(name)=='string' and name~='' and h>=13 and w>=6+marker.caption:GetStringWidth())
   marker:Show()
  end
 end
end

local function updateControls()
 local ready=not InCombatLockdown()
 local choosing=not window.confirmation:IsShown()
 local units=window.scope~='plates'
 for _,button in ipairs(window.scopeButtons) do
  button.selected=button.scope==window.scope
  enable(button,choosing)
 end
 local ai=window.selected~=dak
 window.dak.selected=not ai
 window.ai.selected=ai
 enable(window.dak,choosing)
 enable(window.ai,choosing)
 window.presetList:SetShown(ai)
 for _,button in ipairs(window.presetButtons) do
  button.selected=button.preset==window.selected
  enable(button,choosing)
 end
 enable(window.shuffle,choosing)
 window.healthLabel:SetShown(units)
 for _,button in ipairs(window.healthChoices) do
  button.selected=button.healthStyle==window.healthStyle
  button:SetShown(units)
  enable(button,units and choosing)
 end
 enable(window.apply,ready and window.plan and choosing)
 enable(window.reset,ready and choosing)
 enable(window.confirm,ready)
 setStatus(window.message)
end

local function showPlan()
 local preset=window.selected
 local plan,message=addon.GetInstallerPreviewPlan(preset.id,window.seed,window.scope)
 window.plan=plan
 window.previewName:SetText(preset.name)
 local description=preset.description
 if window.scope=='units' then
  description='Includes player, target, target of target, party and raid frames, plus cast bars. Blizzard or another addon handles nameplates.'
 elseif window.scope=='both' then
  description='Includes player, target, target of target, party and raid frames, cast bars, enemy nameplates and friendly player nameplates.'
 elseif window.scope=='plates' then
  description='Styles enemy nameplates and friendly player health bars.'
  local options=plan and plan.profile and plan.profile.options
  if options and options.nameplateWidth and options.nameplateHeight then
   local threat=options.nameplateThreatPalette=='amber' and 'amber' or 'bright orange'
   description=('Enemy bars are %d × %d with %s threat highlighting. Friendly player bars use class colors.'):format(
    options.nameplateWidth,options.nameplateHeight,threat)
  end
 end
 window.previewDescription:SetText(description)
 paintPreview(plan)
 setStatus(not plan and (message or 'Layout preview is unavailable.') or nil)
 updateControls()
end

local function selectPreset(preset,shuffle)
 if preset~=window.selected or shuffle then
  window.selected=preset
  window.seed=preset~=dak and math.random(1,1000000000) or nil
 end
 window.confirmation:Hide()
 showPlan()
end

local function shufflePreset()
 local last=#window.presets
 if last==0 then return end
 local index=math.random(1,last)
 if last>1 and window.presets[index]==window.selected then index=index%last+1 end
 selectPreset(window.presets[index],true)
end

local function applyPlan()
 if InCombatLockdown() or not window.plan or window.confirmation:IsShown() then return end
 local applied,reason=addon.ApplyInstallerPlan(window.plan,window.healthStyle,window.scope)
 if applied then window:Hide() else setStatus(reason or 'The layout could not be applied.') end
end

local function confirmReset()
 if InCombatLockdown() then return end
 local reset,reason=addon.ResetInstallerLayout()
 if reset then window:Hide() else setStatus(reason or 'The Blizzard layout could not be restored.') end
end

local function fitWindow()
 local width,height=UIParent:GetSize()
 if width>0 and height>0 then
  window:SetScale(math.max(.1,math.min(1,(width-20)/windowWidth,(height-20)/windowHeight)))
 end
end

local function makeWindow()
 local frame=CreateFrame('Frame','DakUIInstallerWindow',UIParent,'BackdropTemplate')
 frame:Hide()
 frame:SetSize(windowWidth,windowHeight)
 frame:SetPoint('CENTER')
 frame:SetFrameStrata('FULLSCREEN_DIALOG')
 frame:SetClampedToScreen(true)
 frame:EnableMouse(true)
 box(frame,{.055,.075,.11,.99},{.51,.42,.28,1})
 if UISpecialFrames then UISpecialFrames[#UISpecialFrames+1]=frame:GetName() end

 local header=CreateFrame('Frame',nil,frame)
 header:SetPoint('TOPLEFT',1,-1)
 header:SetPoint('TOPRIGHT',-1,-1)
 header:SetHeight(72)
 header:EnableMouse(true)
 frame:SetMovable(true)
 header:RegisterForDrag('LeftButton')
 header:SetScript('OnDragStart',function() frame:StartMoving() end)
 header:SetScript('OnDragStop',function() frame:StopMovingOrSizing() end)
 label(header,'Install Dak UI',25):SetPoint('TOPLEFT',21,-17)
 label(header,'Choose what to install for this character. Use Blizzard Edit Mode for action bars.',12,muted):SetPoint('TOPLEFT',22,-50)
 local divider=header:CreateTexture(nil,'ARTWORK')
 divider:SetPoint('BOTTOMLEFT',21,0)
 divider:SetPoint('BOTTOMRIGHT',-21,0)
 divider:SetHeight(1)
 divider:SetColorTexture(unpack(border))
 local close=makeButton(header,'×',28,27,'quiet',function() frame:Hide() end)
 close:SetPoint('TOPRIGHT',-20,-17)

 frame.scopeButtons={}
 local left=22
 for index,scope in ipairs(scopes) do
  local button=makeButton(frame,scope.label,scope.width,36,'choice',function(self)
   if frame.scope==self.scope then return end
   frame.scope=self.scope
   showPlan()
  end)
  button.scope=scope.id
  button:SetPoint('TOPLEFT',left,-88)
  frame.scopeButtons[index]=button
  left=left+scope.width+8
 end

 frame.dak=makeButton(frame,'Dak Mode',railWidth,44,'choice',function() selectPreset(dak) end)
 frame.dak:SetPoint('TOPLEFT',22,-142)
 frame.ai=makeButton(frame,'AI Configure Mode',railWidth,44,'choice',function()
  if frame.selected==dak then shufflePreset() end
 end)
 frame.ai:SetPoint('TOPLEFT',frame.dak,'BOTTOMLEFT',0,-8)

 local list=CreateFrame('Frame',nil,frame)
 list:SetPoint('TOPLEFT',frame.ai,'BOTTOMLEFT',0,-13)
 list:SetSize(railWidth,250)
 frame.presetList=list
 frame.presets=addon.GetInstallerPresets()
 frame.presetButtons={}
 for index,preset in ipairs(frame.presets) do
  local button=makeButton(list,preset.name,railWidth,27,'choice',function(self) selectPreset(self.preset) end)
  button.preset=preset
  button:SetPoint('TOPLEFT',0,-(index-1)*34)
  frame.presetButtons[index]=button
 end
 local shuffle=makeButton(list,'Shuffle',railWidth,29,'quiet',shufflePreset)
 shuffle:SetPoint('TOPLEFT',0,-#frame.presets*34-7)
 frame.shuffle=shuffle

 frame.previewName=label(frame,dak.name,19)
 frame.previewName:SetPoint('TOPLEFT',234,-142)
 frame.previewDescription=label(frame,'',12,muted)
 frame.previewDescription:SetPoint('TOPLEFT',frame.previewName,'BOTTOMLEFT',0,-8)
 frame.previewDescription:SetWidth(previewWidth-8)
 frame.previewDescription:SetWordWrap(true)
 frame.previewDescription:SetMaxLines(3)
 local viewport=CreateFrame('Frame',nil,frame,'BackdropTemplate')
 viewport:SetPoint('TOPLEFT',234,-232)
 viewport:SetSize(previewWidth,previewHeight)
 box(viewport,{.042,.055,.081,1},border)
 local plane=CreateFrame('Frame',nil,viewport,'BackdropTemplate')
 plane:SetPoint('CENTER')
 box(plane,{.065,.087,.13,1},{.31,.39,.52,1})
 frame.plane=plane
 frame.markers={}
 local axis=plane:CreateTexture(nil,'BACKGROUND')
 axis:SetPoint('TOP',0,-2)
 axis:SetPoint('BOTTOM',0,2)
 axis:SetWidth(1)
 axis:SetColorTexture(.5,.62,.81,.16)
 frame.axis=axis
 frame.sampleLabel=label(plane,'Enemy nameplate at 150% size',11,muted)
 frame.sampleLabel:SetPoint('CENTER',plane,'CENTER',0,-48)

 local footer=frame:CreateTexture(nil,'ARTWORK')
 footer:SetPoint('BOTTOMLEFT',22,61)
 footer:SetPoint('BOTTOMRIGHT',-22,61)
 footer:SetHeight(1)
 footer:SetColorTexture(unpack(border))
 frame.status=label(frame,'',11,resetInk)
 frame.status:SetPoint('TOPLEFT',viewport,'BOTTOMLEFT',0,-10)
 frame.status:SetWidth(previewWidth)
 frame.status:SetWordWrap(true)
 frame.status:SetMaxLines(2)
 frame.reset=makeButton(frame,'Reset to Default',150,33,'reset',function()
  frame.confirmation:Show()
  setStatus()
  updateControls()
 end)
 frame.reset:SetPoint('BOTTOMLEFT',22,14)
 frame.apply=makeButton(frame,'Apply & Reload',154,33,'action',applyPlan)
 frame.apply:SetPoint('BOTTOMRIGHT',-22,14)
 frame.healthLabel=label(frame,'Unit frame health',11,muted)
 frame.healthLabel:SetPoint('BOTTOMLEFT',255,44)
 frame.healthChoices={}
 local healthChoices={{'green','Blizzard Green'},{'class','Class Colors'}}
 for index,choice in ipairs(healthChoices) do
  local button=makeButton(frame,choice[2],114,26,'choice',function(self)
   frame.healthStyle=self.healthStyle
   paintPreview(frame.plan)
   updateControls()
  end)
  button.healthStyle=choice[1]
  button:SetPoint('BOTTOMLEFT',255+(index-1)*120,13)
  frame.healthChoices[index]=button
 end

 local confirmation=CreateFrame('Frame',nil,frame,'BackdropTemplate')
 confirmation:SetPoint('TOPLEFT',viewport,'TOPLEFT')
 confirmation:SetPoint('BOTTOMRIGHT',viewport,'BOTTOMRIGHT')
 confirmation:SetFrameLevel(viewport:GetFrameLevel()+8)
 confirmation:EnableMouse(true)
 box(confirmation,{.08,.10,.14,1},{.49,.31,.31,1})
 local confirmTitle=label(confirmation,'Restore your Blizzard layout?',18)
 confirmTitle:SetPoint('TOPLEFT',19,-23)
 local confirmText=label(confirmation,'Dak UI will switch this character to its Blizzard layout and reload. Your Dak profiles are saved for later.',13,muted)
 confirmText:SetPoint('TOPLEFT',confirmTitle,'BOTTOMLEFT',0,-13)
 confirmText:SetWidth(previewWidth-42)
 confirmText:SetWordWrap(true)
 frame.confirm=makeButton(confirmation,'Reset & Reload',145,33,'reset',confirmReset)
 frame.confirm:SetPoint('BOTTOMRIGHT',-19,19)
 local cancel=makeButton(confirmation,'Cancel',95,33,'quiet',function()
  confirmation:Hide()
  setStatus()
  updateControls()
 end)
 cancel:SetPoint('RIGHT',frame.confirm,'LEFT',-8,0)
 confirmation:Hide()
 frame.confirmation=confirmation

 frame.selected=dak
 for _,event in ipairs({'PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED','DISPLAY_SIZE_CHANGED','UI_SCALE_CHANGED'}) do
  frame:RegisterEvent(event)
 end
 frame:SetScript('OnEvent',function(self,event)
  if not self:IsShown() then return end
  if event=='DISPLAY_SIZE_CHANGED' or event=='UI_SCALE_CHANGED' then
   fitWindow()
   showPlan()
  else
   updateControls()
  end
 end)
 frame:SetScript('OnHide',function(self)
  self:StopMovingOrSizing()
  self.confirmation:Hide()
  self.message=nil
 end)
 return frame
end

function addon.OpenInstaller()
 if not window then window=makeWindow() end
 if not window:IsShown() then
  local options=DakUnitFramesDB and DakUnitFramesDB.options
  local layout=DakUnitFramesDB and DakUnitFramesDB.installerLayout
  window.selected,window.seed=dak,nil
  if layout then
   for _,preset in ipairs(window.presets) do
    if preset.id==layout.preset then window.selected,window.seed=preset,layout.seed;break end
   end
  end
  window.scope=addon.GetInstallScope and addon.GetInstallScope() or 'all'
  window.healthStyle=options and options.unitFrameHealthStyle=='class' and 'class' or 'green'
 end
 if addon.HideOptions then addon.HideOptions() end
 if addon.HideProfiles then addon.HideProfiles() end
 fitWindow()
 showPlan()
 window:Show()
end

function addon.HideInstaller()
 if window then window:Hide() end
end
