local addonName, addon = ...
local frames, movers = {}, {}
local targetAuraButtons=setmetatable({}, {__mode='k'})
local unlocked = false
local toggleButton
local activeDrag
local layoutPending = false
local nameplateController
local updateExecute
local includes=addon.IncludesComponent or function() return true end
local frameLabels = {player='Player', target='Target', targettarget='Target of Target'}
local sizePeer = {player='target', target='player'}
local snapDistance = 8
local white = 'Interface\\Buttons\\WHITE8X8'
local targetAuraGroups=addon.TargetAuraGroups or {
 {key='personal',filter='HARMFUL|PLAYER',newLine=true},
 {key='buffs',filter='HELPFUL',byExpiration=true,newLine=true},
}
local function plain(v) return not (issecretvalue and issecretvalue(v)) end
local function label(parent,size)
 return addon.NewUIFontString(parent,'OVERLAY',nil,size,true)
end
local function styleBar(bar,outlined)
 local bg=bar:CreateTexture(nil,'BACKGROUND')
 bg:SetAllPoints()
 bg:SetColorTexture(.066667,.094118,.133333,.95)
 bar.background=bg
 local mask=bar:CreateMaskTexture(nil,'ARTWORK')
 mask:SetAllPoints(); mask:SetTexture('Interface\\AddOns\\DakUnitFrames\\Media\\RoundMask.tga','CLAMPTOBLACKADDITIVE','CLAMPTOBLACKADDITIVE')
 bar:GetStatusBarTexture():AddMaskTexture(mask)
 bg:AddMaskTexture(mask)
 bar.mask=mask
 if outlined and addon.SetRoundedBarOutline then addon.SetRoundedBarOutline(bar,addon.RoundedBarStroke) end
end
local function makeBar(parent,w,h,y,outlined)
 local b=CreateFrame('StatusBar',nil,parent)
 b:SetSize(w,h);b:SetPoint('TOPLEFT',0,y)
 b:SetStatusBarTexture(white)
 styleBar(b,outlined)
 return b
end
local function position(unit)
 local f=frames[unit]
 local _,defaultPosition=addon.GetDefaultLayout(unit)
 local p=DakUnitFramesDB.positions[unit] or defaultPosition
 local y=p[2]
 if unit=='targettarget' and not unlocked and addon.OptionEnabled('alignSmallTarget') then
  -- Derive the displayed height from the saved anchors. Never write the
  -- alignment back, so the original position remains editable and reversible.
  local _,base=addon.GetDefaultLayout('target')
  local target=DakUnitFramesDB.positions.target or base
  y=target[2]-frames.target:GetHeight()+f:GetHeight()
 end
 f:ClearAllPoints(); f:SetPoint('TOPLEFT',UIParent,'CENTER',p[1],y)
end
local function barSize(value, fallback, lower, upper)
 if type(value)~='number' or value~=value then return fallback end
 return math.floor(math.min(upper,math.max(lower,value))+.5)
end
local function auraSize()
 return addon.OptionValue and addon.OptionValue('targetAuraSize') or 24
end
local function positionUnitName(frame,width,compact)
 local inset=not compact and frame.leaderNameInset or 0
 frame.health.nameLeftInset=inset
 local showLevel=frame.levelText and addon.OptionEnabled('showUnitLevels')
 frame.health.levelInset=showLevel and 30 or 0
 if frame.levelText then
  frame.levelText:SetShown(showLevel)
  frame.levelText:ClearAllPoints()
  if compact then frame.levelText:SetPoint('BOTTOMRIGHT',frame.health,'TOPRIGHT',-6,2)
  else frame.levelText:SetPoint('TOPRIGHT',frame.health,'TOPRIGHT',-6,-4) end
 end
 frame.name:ClearAllPoints()
 if compact then
  frame.name:SetPoint('BOTTOMLEFT',frame.health,'TOPLEFT',6,2)
 else
  frame.name:SetPoint('TOPLEFT',frame.health,'TOPLEFT',6+inset,-4)
 end
 if frame.health.FitAbsorbPredictionName then frame.health.FitAbsorbPredictionName()
 else frame.name:SetWidth(width-12-inset-frame.health.levelInset) end
end
local function refreshPlayerLeader(frame)
 if not frame.leaderIcon then return end
 local inset=addon.RefreshGroupLeaderIcon(frame.leaderIcon,'player') and 16 or 0
 if frame.leaderNameInset~=inset then
  frame.leaderNameInset=inset
  positionUnitName(frame,frame.health:GetWidth(),frame.health:GetHeight()<34)
 end
end
local function applySize(frame, requested)
 local base=addon.GetDefaultLayout(frame.unit)
 requested=requested or base
 local width=barSize(requested[1],base[1],frame.power and 140 or 72,600)
 local health=barSize(requested[2],base[2],16,320)
 local power=frame.power and barSize(requested[3],base[3],4,80)
 local compact=health<34
 frame:SetSize(width,health+(power and power+3 or 0))
 frame.health:SetSize(width,health)
 if frame.power then
  positionUnitName(frame,width,compact)
  frame.power:SetSize(width,power)
 else
  frame.name:SetWidth(width-4)
 end
 if frame.executeLabel then frame.executeLabel:SetShown(health>=46) end
 if frame.auras then
  local gap=compact and 17 or 3
  if frame.auraGap~=gap then
   frame.auras:SetPoint('BOTTOMLEFT',frame.health,'TOPLEFT',0,gap)
   frame.auraGap=gap
  end
  local size=auraSize()
  local count=math.max(1,math.min(10,math.floor((width+4)/(size+4))))
  if frame.auraCount~=count then
   frame.auras:SetFlowLayoutMaximumLineSize(count*(size+4)-4)
   for _,group in ipairs(targetAuraGroups) do
    frame.auras:SetAuraGroupMaxFrameCount(group.key,group.priority and math.min(3,count) or count)
   end
   frame.auraCount=count
  end
 end
 if frames.targettarget and not unlocked and addon.OptionEnabled('alignSmallTarget') then position('targettarget') end
 if frame.executeTick then updateExecute(frame) end
 return {width,health,power}
end
local function dimensions(frame)
 return {frame.health:GetWidth(),frame.health:GetHeight(),frame.power and frame.power:GetHeight()}
end
local function saveSize(frame,size)
 DakUnitFramesDB.sizes[frame.unit]=applySize(frame,size)
end
local function snap(value,peerValue)
 if math.abs(value-peerValue)<=snapDistance then return peerValue end
 return value
end
local function cursor()
 local x,y=GetCursorPosition()
 local scale=UIParent:GetEffectiveScale()
 return x/scale,y/scale
end
local function stopDrag(control)
 if activeDrag and (not control or activeDrag.control==control) then
  activeDrag.control:SetScript('OnUpdate',nil)
  activeDrag=nil
 end
end
local function addDrag(control,frame,mode)
 control:EnableMouse(true)
 control:RegisterForDrag('LeftButton')
 control:SetScript('OnDragStart',function(self)
  if not unlocked or InCombatLockdown() then return end
  stopDrag()
  local x,y=cursor()
  local initial
  if mode=='move' then
   local cx,cy=UIParent:GetCenter()
   local left,top=frame:GetLeft(),frame:GetTop()
   if not (cx and cy and left and top) then return end
   initial={left-cx,top-cy}
  else
   initial=dimensions(frame)
  end
  activeDrag={control=self}
  local peer=frames[sizePeer[frame.unit]]
  local lastX,lastY,lastBypass=x,y,nil
  self:SetScript('OnUpdate',function()
   if InCombatLockdown() then stopDrag(self);return end
   local nowX,nowY=cursor()
   local bypass=IsShiftKeyDown()
   if nowX==lastX and nowY==lastY and bypass==lastBypass then return end
   lastX,lastY,lastBypass=nowX,nowY,bypass
   local dx,dy=nowX-x,nowY-y
   if mode=='move' then
    local left,top=initial[1]+dx,initial[2]+dy
    if not bypass then left,top=addon.SnapToGrid(left,top) end
    DakUnitFramesDB.positions[frame.unit]={left,top}
    position(frame.unit)
   else
    local size
    if mode=='health' then
     local width,height=initial[1]+dx,initial[2]-dy
     if peer and not bypass then
      width=snap(width,peer.health:GetWidth())
      height=snap(height,peer.health:GetHeight())
     end
     size={width,height,initial[3]}
    else
     local height=initial[3]-dy
     if peer and not bypass then height=snap(height,peer.power:GetHeight()) end
     size={initial[1],initial[2],height}
    end
    saveSize(frame,size)
   end
  end)
 end)
 control:SetScript('OnDragStop',stopDrag)
end
local function resizeGrip(mover,frame,region,point,mode,tip)
 local grip=CreateFrame('Frame',nil,mover)
 grip:SetSize(18,16)
 grip:SetPoint(point,region,point)
 local mark=grip:CreateTexture(nil,'OVERLAY')
 mark:SetAllPoints()
 mark:SetTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up')
 if point=='BOTTOMLEFT' then mark:SetTexCoord(1,0,0,1) end
 grip:SetScript('OnEnter',function(self)
  GameTooltip:SetOwner(self,'ANCHOR_TOP')
  GameTooltip:SetText(tip)
  GameTooltip:Show()
 end)
 grip:SetScript('OnLeave',function() GameTooltip:Hide() end)
 addDrag(grip,frame,mode)
end
local function addSizeMatch(mover,frame)
 local peer=sizePeer[frame.unit]
 local button=CreateFrame('Button',nil,mover,'UIPanelButtonTemplate')
 addon.StyleUIButton(button)
 button:SetSize(108,22)
 button:SetPoint('TOP',mover,'BOTTOM',0,-22)
 button:SetText('Match '..frameLabels[peer])
 button:SetScript('OnClick',function()
  if not unlocked or InCombatLockdown() then return end
  stopDrag()
  saveSize(frame,dimensions(frames[peer]))
 end)
end
updateExecute=function(frame)
 if not frame.executeTick then return end
 local unit=frame.unit
 local rule=addon.GetExecuteRule()
 local active=rule and not addon.OptionEnabled('hideExecute') and UnitExists(unit) and UnitCanAttack('player',unit) and not UnitIsDeadOrGhost(unit)
 if not active then
  frame.executeTick:Hide()
  frame.execute:SetAlpha(0)
  frame.executeCore:SetAlpha(0)
  frame.executeLabel:SetAlpha(0)
  return
 end

 local width=frame.health:GetWidth()
 if frame.executeRule~=rule then
  local curve=C_CurveUtil.CreateColorCurve()
  curve:SetType(Enum.LuaCurveType.Step)
  curve:AddPoint(0,CreateColor(1,1,1,0))
  curve:AddPoint(.000000001,CreateColor(1,.81,.26,1))
  curve:AddPoint(rule.threshold+(rule.strict and 0 or .00000002),CreateColor(1,1,1,0))
  frame.executeRule,frame.executeCurve=rule,curve
  frame.executeLabel:SetText(rule.label)
 end
 if frame.executeWidth~=width or frame.executePlacement~=rule.threshold then
  frame.executeTick:ClearAllPoints()
  frame.executeTick:SetPoint('BOTTOM',frame.health,'BOTTOMLEFT',width*rule.threshold,0)
  frame.executeWidth,frame.executePlacement=width,rule.threshold
 end
 local _,_,_,alpha=UnitHealthPercent(unit,false,frame.executeCurve):GetRGBA()
 frame.executeTick:Show()
 frame.execute:SetAlpha(alpha)
 frame.executeCore:SetAlpha(alpha)
 frame.executeLabel:SetAlpha(alpha)
end
local function refreshUnitIndicators(frame,unit,maxHealth)
 if addon.RefreshAbsorbPrediction then addon.RefreshAbsorbPrediction(frame.health,unit,maxHealth) end
 if frame.unit=='target' and addon.RefreshIncomingResurrection then addon.RefreshIncomingResurrection(frame.health,unit) end
end

local function updateLevel(frame)
 if not frame.levelText or not frame.health.levelInset or frame.health.levelInset==0 then return end
 local value=UnitExists(frame.unit) and UnitLevel and UnitLevel(frame.unit)
 if not plain(value) or (type(value)=='number' and value>0) then
  frame.levelText:SetFormattedText('%d',value)
 else
  frame.levelText:SetText(value==-1 and '??' or '')
 end
end

local function updateFrameName(frame)
 if frame.unit~='targettarget' and addon.SetUnitDisplayName then
  addon.SetUnitDisplayName(frame.name,frame.unit)
 else
  frame.name:SetText(UnitName(frame.unit))
 end
end

local function update(f)
 local u=f.unit
 updateExecute(f)
 if not UnitExists(u) then
  if addon.RefreshIncomingHealPrediction then addon.RefreshIncomingHealPrediction(f.health,nil) end
  refreshUnitIndicators(f,nil)
  return
 end
 local health,maxHealth=UnitHealth(u),UnitHealthMax(u)
 f.health:SetMinMaxValues(0,maxHealth)
 f.health:SetValue(health)
 if addon.RefreshIncomingHealPrediction then addon.RefreshIncomingHealPrediction(f.health,u,maxHealth) end
 refreshUnitIndicators(f,u,maxHealth)
 if addon.OptionEnabled('abbreviatedHealth') and AbbreviateNumbers then
  f.hp:SetFormattedText('%s / %s',AbbreviateNumbers(health),AbbreviateNumbers(maxHealth))
 else
  f.hp:SetFormattedText('%d / %d',health,maxHealth)
 end
 f.percent:SetFormattedText('%.0f%%',UnitHealthPercent(u,true,CurveConstants.ScaleTo100))
 updateFrameName(f)
 local gradient=addon.SetUnitFrameHealthStyle
  and addon.SetUnitFrameHealthStyle(f.health,addon.OptionValue and addon.OptionValue('unitFrameHealthStyle'))
 local color=not gradient and UnitIsPlayer(u) and addon.GetUnitClassColor(u)
 if gradient then f.health:SetStatusBarColor(1,1,1)
 elseif color then f.health:SetStatusBarColor(color:GetRGB())
 else
  local r=UnitReaction(u,'player')
  if plain(r) and r then
   if r<=3 then f.health:SetStatusBarColor(.898039,.180392,.207843)
   elseif r==4 then f.health:SetStatusBarColor(.780392,.67451,.313725)
   else f.health:SetStatusBarColor(.211765,.65098,.341176) end
  else f.health:SetStatusBarColor(.898039,.180392,.207843) end
 end
 if f.power then
  f.power:SetMinMaxValues(0,UnitPowerMax(u));f.power:SetValue(UnitPower(u))
  local _,kind=UnitPowerType(u)
  local pc=plain(kind) and PowerBarColor[kind]
  if pc and kind=='MANA' and addon.OptionEnabled('softerUnitMana') then
   f.power:SetStatusBarColor(36/255,106/255,221/255)
  elseif pc then f.power:SetStatusBarColor(pc.r,pc.g,pc.b) end
 end

end

local function refreshTargetAuras(frame, targetChanged)
 local container=frame.auras
 if not container then return end
 local exists=UnitExists(frame.unit)
 local show=plain(exists) and exists==true and not addon.OptionEnabled('hideTargetAuras')
 local mode
 if show and addon.TargetDispelMode and container.SetAuraGroupFilterString and container.SetAuraGroupCandidateFilters then
  mode=addon.TargetDispelMode()
 end
 local changed=mode~=frame.dispelMode
 if not changed and show==frame.aurasShown and not (targetChanged and show) then return end

 -- The target token stays the same across swaps, and a new target may never
 -- fire UNIT_AURA. Disable the groups to release their old icons before the
 -- native container reparses the current target on its next update.
 for _,group in ipairs(targetAuraGroups) do container:SetAuraGroupEnabled(group.key,false) end
 if changed then
  addon.ConfigureTargetDispel(container,mode)
  frame.dispelMode=mode
 end
 if show then
  for _,group in ipairs(targetAuraGroups) do
   local active=not group.purge or mode~=nil
   if group.key=='otherDispel' then active=mode~=nil and mode~='restricted' end
   container:SetAuraGroupEnabled(group.key,active)
  end
 end
 container:SetShown(show)
 frame.aurasShown=show
end

local function refreshPriest(frame)
 if addon.RefreshPriestCues and frame.unit~='targettarget' then
  local unit=frame.unit
  addon.RefreshPriestCues(frame,UnitExists(unit) and unit or nil)
 end
end

local function refreshTargetAlpha(frame)
 if addon.RefreshSpellReach then addon.RefreshSpellReach(frame,unlocked) end
 local opacity=addon.OptionValue and addon.OptionValue('unitFrameOpacity') or 100
 local alpha=opacity/100
 if not unlocked and addon.OptionEnabled('dimOutOfRangeTarget')
  and addon.IsTargetOutOfSpellRange and addon.IsTargetOutOfSpellRange() then
  alpha=alpha*.7
 end
 if alpha~=frame.rangeAlpha then
  frame:SetAlpha(alpha)
  frame.rangeAlpha=alpha
 end
end

local function create(unit)
 local small=unit=='targettarget'
 local size=addon.GetDefaultLayout(unit)
 local width,height,power=size[1],size[2],size[3]
 local f=CreateFrame('Button','DakUF_'..unit,UIParent,'SecureUnitButtonTemplate')
 frames[unit]=f;f.unit=unit
 f:SetAttribute('unit',unit);f:SetAttribute('*type1','target');f:SetAttribute('*type2','togglemenu')
 f:RegisterForClicks('AnyUp');RegisterUnitWatch(f)
 f:SetScript('OnEnter',function(self)
  if addon.OptionEnabled('combatHideTooltips') and InCombatLockdown() then return end
  GameTooltip:SetOwner(self,'ANCHOR_TOP')
  GameTooltip:SetUnit(unit)
 end)
 f:SetScript('OnLeave',function(self)
  if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
 end)
 f.health=makeBar(f,width,height,0,true)
 if addon.InitializeIncomingHealPrediction then addon.InitializeIncomingHealPrediction(f.health) end
 if unit=='target' and addon.InitializeIncomingResurrection then addon.InitializeIncomingResurrection(f.health,26) end
 local text=CreateFrame('Frame',nil,f.health);text:SetAllPoints();text:SetFrameLevel(f.health:GetFrameLevel()+4)
 f.name=addon.NewUIFontString(text,'OVERLAY',nil,small and 11 or 12,small)
 f.name:SetJustifyH('LEFT');f.name:SetWordWrap(false)
 if unit=='player' and addon.CreateGroupLeaderIcon then f.leaderIcon=addon.CreateGroupLeaderIcon(text,12,6,-3) end
 f.hp=label(text,small and 10 or 11)
 f.percent=label(text,11)
 if not small and addon.InitializeAbsorbPrediction then addon.InitializeAbsorbPrediction(f.health,text,f.name) end
 if small then
  f.name:SetPoint('BOTTOMLEFT',f.health,'TOPLEFT',2,2)
  f.hp:Hide()
  f.percent:SetPoint('RIGHT',-6,0)
 else
  f.levelText=addon.NewUIFontString(text,'OVERLAY',nil,12,false)
  f.levelText:SetWidth(25)
  f.levelText:SetJustifyH('RIGHT')
  f.levelText:SetWordWrap(false)
  f.hp:SetPoint('BOTTOMLEFT',f.health,'BOTTOMLEFT',6,3)
  f.hp:SetPoint('BOTTOMRIGHT',f.health,'BOTTOMRIGHT',-50,3)
  f.hp:SetJustifyH('LEFT');f.hp:SetWordWrap(false)
  f.percent:SetPoint('BOTTOMRIGHT',f.health,'BOTTOMRIGHT',-6,3)
  f.percent:SetWidth(38);f.percent:SetJustifyH('RIGHT');f.percent:SetWordWrap(false)
  f.power=makeBar(f,width,power,0,true)
  f.power:ClearAllPoints();f.power:SetPoint('TOPLEFT',f.health,'BOTTOMLEFT',0,-3)
  f.power:SetStatusBarColor(.13,.53,1)
 end
 if unit=='target' then
  local tick=text:CreateTexture(nil,'ARTWORK')
  tick:SetColorTexture(1,.81,.26,.35)
  tick:SetSize(2,6)
  tick:Hide()
  f.executeTick=tick

  local glow=text:CreateTexture(nil,'OVERLAY')
  glow:SetTexture('Interface\\AddOns\\DakUnitFrames\\Media\\ExecuteGlow.tga')
  glow:SetBlendMode('ADD')
  glow:SetSize(24,26)
  glow:SetPoint('BOTTOM',tick,'BOTTOM',0,-6)
  glow:SetAlpha(0)
  f.execute=glow

  local core=text:CreateTexture(nil,'OVERLAY',nil,1)
  core:SetColorTexture(1,.83,.30,1)
  core:SetSize(2,7)
  core:SetPoint('BOTTOM',tick,'BOTTOM')
  core:SetAlpha(0)
  f.executeCore=core

  local caption=label(text,10)
  caption:SetTextColor(1,.81,.26)
  caption:SetPoint('BOTTOM',tick,'TOP',0,10)
  caption:SetAlpha(0)
  f.executeLabel=caption
 end
 f.cast=addon.CreateCastBar(f,makeBar,label)
 applySize(f,DakUnitFramesDB.sizes[unit])
 refreshPlayerLeader(f)
 position(unit)
 f:SetScript('OnEvent',function(self,event,which)
  if event=='ADDON_RESTRICTION_STATE_CHANGED' then
   -- The old restriction state remains active until dispatch finishes.
   if not self.auraRefreshQueued then
    self.auraRefreshQueued=true
    C_Timer.After(0,function()
     self.auraRefreshQueued=nil
     refreshTargetAuras(self)
    end)
   end
   return
  end
  if event=='UNIT_PET' then refreshTargetAuras(self); return end
  if event=='UNIT_LEVEL' or event=='PLAYER_LEVEL_UP' then updateLevel(self); return end
  if event=='PLAYER_ENTERING_WORLD' or event=='PLAYER_TARGET_CHANGED' or event=='UNIT_NAME_UPDATE' then updateLevel(self) end
  if event=='PARTY_LEADER_CHANGED' or event=='GROUP_ROSTER_UPDATE' then
   refreshPlayerLeader(self)
   return
  end
  if event=='PLAYER_ENTERING_WORLD' then refreshPlayerLeader(self) end
  if event=='PLAYER_ENTERING_WORLD' or event=='UNIT_FACTION' or event=='PLAYER_TARGET_CHANGED' then
   refreshPriest(self)
  end
  if event=='UNIT_HEAL_PREDICTION' then
   if addon.RefreshIncomingHealPrediction then addon.RefreshIncomingHealPrediction(self.health,unit) end
   return
  end
  if event=='UNIT_ABSORB_AMOUNT_CHANGED' then
   if addon.RefreshAbsorbPrediction then
    if plain(which) and type(which)=='string' and which~=unit then
     local same=UnitIsUnit(which,unit)
     if plain(same) and not same then return end
    end
    addon.RefreshAbsorbPrediction(self.health,unit)
   end
   return
  end
  if event=='INCOMING_RESURRECT_CHANGED' then
   if addon.RefreshIncomingResurrection then addon.RefreshIncomingResurrection(self.health,unit) end
   return
  end
  if unit=='target' and (event=='PLAYER_TARGET_CHANGED' or event=='PLAYER_ENTERING_WORLD') then
   if event=='PLAYER_ENTERING_WORLD' and addon.InvalidateTargetRangeSpells then addon.InvalidateTargetRangeSpells() end
   refreshTargetAuras(self,true)
   refreshTargetAlpha(self)
  elseif unit=='target' and (event=='UNIT_FACTION' or event=='SPELLS_CHANGED' or event=='PLAYER_TALENT_UPDATE'
   or event=='TRAIT_CONFIG_UPDATED' or event=='ACTIVE_TALENT_GROUP_CHANGED') then
   refreshTargetAuras(self)
  end
  if event=='SPELLS_CHANGED' or event=='PLAYER_TALENT_UPDATE' or event=='TRAIT_CONFIG_UPDATED' or event=='ACTIVE_TALENT_GROUP_CHANGED' then
   addon.InvalidateExecuteRule()
   if addon.InvalidateTargetRangeSpells then addon.InvalidateTargetRangeSpells() end
  elseif event=='UPDATE_SHAPESHIFT_FORM' and addon.InvalidateTargetRangeSpells then
   addon.InvalidateTargetRangeSpells()
   return
  end
  -- All remaining unit events are already scoped by RegisterUnitEvent.
  -- Their delivered token can be an alias or opaque during combat.
  update(self)
 end)
 f:RegisterUnitEvent('UNIT_HEAL_PREDICTION',unit)
 if not small then f:RegisterUnitEvent('UNIT_ABSORB_AMOUNT_CHANGED',unit,unit=='player' and 'target' or 'player') end
 for _,ev in ipairs({'UNIT_HEALTH','UNIT_MAXHEALTH','UNIT_POWER_UPDATE','UNIT_MAXPOWER','UNIT_DISPLAYPOWER','UNIT_NAME_UPDATE','UNIT_FACTION','UNIT_TARGET'}) do
  f:RegisterUnitEvent(ev,unit,unit=='targettarget' and 'target' or unit)
 end
 f:RegisterEvent('PLAYER_TARGET_CHANGED')
 f:RegisterEvent('PLAYER_ENTERING_WORLD')
 if unit=='player' then
  f:RegisterEvent('PARTY_LEADER_CHANGED')
  f:RegisterEvent('GROUP_ROSTER_UPDATE')
 end
 if not small then
  f:RegisterUnitEvent('UNIT_LEVEL',unit)
  if unit=='player' then f:RegisterEvent('PLAYER_LEVEL_UP') end
  f:HookScript('OnShow',updateLevel)
  updateLevel(f)
 end
 f:HookScript('OnShow',update)
 if unit=='targettarget' then
  local elapsed=0
  f:SetScript('OnUpdate',function(self,dt)
   elapsed=elapsed+dt
   if elapsed>=.15 then elapsed=0;update(self) end
  end)
 elseif unit=='target' then
  f:RegisterEvent('INCOMING_RESURRECT_CHANGED')
  if addon.TargetDispelMode then
   f:RegisterUnitEvent('UNIT_PET','player')
   if C_Timer and C_Timer.After then f:RegisterEvent('ADDON_RESTRICTION_STATE_CHANGED') end
  end
  for _,event in ipairs({'SPELLS_CHANGED','PLAYER_TALENT_UPDATE','TRAIT_CONFIG_UPDATED','ACTIVE_TALENT_GROUP_CHANGED','UPDATE_SHAPESHIFT_FORM'}) do
   f:RegisterEvent(event)
  end
  local elapsed=0
  f:SetScript('OnUpdate',function(self,dt)
   elapsed=elapsed+dt
   if elapsed>=.2 then elapsed=0;refreshTargetAlpha(self) end
  end)
 end
 local m=CreateFrame('Frame',nil,UIParent,'BackdropTemplate')
 movers[unit]=m;m:SetAllPoints(f);m:SetFrameStrata('DIALOG');m:EnableMouse(true)
 m:SetBackdrop({bgFile='Interface\\Buttons\\WHITE8X8'});m:SetBackdropColor(.1,.35,.6,.65)
 local t=label(m,12);t:SetPoint('CENTER');t:SetText(frameLabels[unit])
 f:SetClampedToScreen(true)
 addDrag(m,f,'move')
 if addon.BindLayoutClicks then
  local spec={
   region=f,name=frameLabels[unit],page='Unit Frames',layerKey='unit_'..unit,
   setPosition=function(x,y)
    DakUnitFramesDB.positions[unit]={x,y}
    position(unit)
   end,
   setSize=function(w,h)
    local powerHeight=f.power and f.power:GetHeight()
    saveSize(f,{w,h-(powerHeight and powerHeight+3 or 0),powerHeight})
   end,
   reset=function()
    DakUnitFramesDB.positions[unit]=nil
    DakUnitFramesDB.sizes[unit]=nil
    applySize(f)
    position(unit)
   end,
  }
  addon.BindLayoutClicks(m,spec)
  addon.TrackLayoutComponent(m,spec)
  if addon.BindLayoutLayer then addon.BindLayoutLayer(spec.layerKey,f) end
 end
 resizeGrip(m,f,f.health,'BOTTOMRIGHT','health','Drag to resize health bar and frame width')
 if f.power then
  resizeGrip(m,f,f.power,'BOTTOMLEFT','power','Drag up or down to change power bar height')
  addSizeMatch(m,f)
 end
 m:Hide();update(f)
 return f
end
local function initializeAuraIcon(button,group)
 local size=auraSize()
 button:SetSize(size,size)
 local border=button:CreateTexture(nil,'BACKGROUND')
 border:SetAllPoints()
 if group.priority then border:SetColorTexture(.43,.82,1,1)
 else border:SetColorTexture(.04,.045,.055,1) end
 if group.purge then addon.BindTargetDispelEdge(button,border) end
 local icon=button:CreateTexture(nil,'ARTWORK')
 icon:SetPoint('TOPLEFT',1,-1)
 icon:SetPoint('BOTTOMRIGHT',-1,1)
 icon:SetTexCoord(.08,.92,.08,.92)
 button:SetIcon(icon)
 local labels=button
 if addon.StyleAuraCooldown and addon.StyleAuraCooldown(button,icon,not addon.OptionEnabled('hideTargetAuraSwipe')) then
  targetAuraButtons[button]=true
  labels=CreateFrame('Frame',nil,button)
  labels:SetAllPoints(button)
  labels:SetFrameLevel(button:GetFrameLevel()+3)
 end
 local time=label(labels,10)
 time:SetPoint('BOTTOM',0,1)
 button:SetDurationText(time,{textFormatter=addon.GetCompactAuraFormatter and addon.GetCompactAuraFormatter()})
 local count=label(labels,10)
 count:SetPoint('TOPRIGHT',-1,-1)
 button:SetApplicationCount(count,{})
end
local function addAuraRow(container,group,order)
 container:AddAuraGroup(group.key,group.filter,{
  maxFrameCount=group.priority and 3 or 10,
  candidateFilters=group.candidates,
  -- Short enemy buffs stay near the front even if spell IDs are restricted.
  sortMethod=group.byExpiration and AuraContainerSortMethod and AuraContainerSortMethod.ExpirationOnly,
  layout={
   elementWidth=auraSize(),elementHeight=auraSize(),elementSpacing=4,
   groupSpacing=4,lineSpacing=4,groupLineSpacing=4,forceNewLine=group.newLine==true,layoutIndex=order,
  },
  initializeFrame=function(button) initializeAuraIcon(button,group) end,
 })
end
local function createTargetAuras(parent)
 local container=CreateFrame('AuraContainer',nil,parent,'CustomAuraContainerTemplate')
 container:SetPoint('BOTTOMLEFT',parent.health,'TOPLEFT',0,3)
 parent.auraGap=3
 container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
 container:SetFlowLayoutAnchorPoint('BOTTOMLEFT')
 container:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Right,AnchorUtil.FlowDirection.Up)
 container:SetFlowLayoutPadding(0,0,0,0)
 container:SetFlowLayoutMaximumLineSize(nil)
 container:SetEditModePreviewEnabled(false)
 for order,group in ipairs(targetAuraGroups) do
  addAuraRow(container,group,order)
  if group.purge or group.key=='otherDispel' then container:SetAuraGroupEnabled(group.key,false) end
 end
 container:SetUnit('target')
 return container
end
local function closeLayoutComponents()
 if addon.SetLayoutInspectorEditing then addon.SetLayoutInspectorEditing(false) end
 if includes('plates') and addon.HideNameplateLayout then addon.HideNameplateLayout() end
 if includes('units') and addon.SetStandalonePlayerCastPreview then addon.SetStandalonePlayerCastPreview(false) end
 if not includes('all') then return end
 if addon.HideNativeLayout then addon.HideNativeLayout() end
 if addon.HideTooltipLayout then addon.HideTooltipLayout() end
 if addon.HideGoldTrackerLayout then addon.HideGoldTrackerLayout() end
 if addon.HideDungeonGoalsLayout then addon.HideDungeonGoalsLayout() end
 if addon.SetContextViewsEditing then addon.SetContextViewsEditing(false) end
end

local function lock()
 closeLayoutComponents()
 if addon.HideLayoutTools then addon.HideLayoutTools(false) end
 stopDrag()
 unlocked=false
 if frames.targettarget and addon.OptionEnabled('alignSmallTarget') then position('targettarget') end
 if frames.target then refreshTargetAlpha(frames.target) end
 addon.HideAlignmentGrid()
 if toggleButton then toggleButton.rim:SetVertexColor(1,1,1) end
 for unit,m in pairs(movers) do
  local frame=frames[unit]
  m:Hide()
  frame.cast:SetPreview(false)
  RegisterUnitWatch(frame)
 end
end
function addon.FinishLayout(returnToOptions)
 if InCombatLockdown() then return end
 lock()
 if returnToOptions then addon.OpenOptions() end
end

-- Report only technical state, never player names, profile names or balances.
local function showStatus()
 local version=C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName,'Version')
 local build,revision
 if GetBuildInfo then build,revision=GetBuildInfo() end
 local scope=addon.GetInstallScopeLabel and addon.GetInstallScopeLabel(addon.GetInstallScope()) or 'Everything'
 if addon.UsesBlizzardLayout and addon.UsesBlizzardLayout() then scope='Blizzard layout' end
 print(('Dak UI %s  |  WoW %s.%s  |  %s  |  %s'):format(version or '?',build or '?',revision or '?',GetLocale and GetLocale() or '?',scope))
 if addon.CatalogBuild then
  local current=build and revision and build..'.'..revision
  print('Dak UI data  |  '..addon.CatalogBuild..(current and current~=addon.CatalogBuild and '  |  Different client build' or ''))
 end
 if addon.GetPriceStatus then print('Dak UI prices  |  '..addon.GetPriceStatus()) end
 if addon.GetMapStatus then print('Dak UI map  |  '..addon.GetMapStatus()) end
end

local function command(msg)
 msg=(msg or ''):lower():match('^%s*(.-)%s*$')
 if msg=='status' then showStatus();return end
 if ((msg=='loot' or msg=='goals') and not includes('all')) or (msg=='blizzard' and not includes('units')) then
  print('Dak UI: This module is disabled in your profile. Open /dakui install to change modules.')
  return
 end
 if msg=='loot' then
  if addon.OpenLootHistory then addon.OpenLootHistory() end
  return
 end
 if InCombatLockdown() then print('DakUF: change layout after combat.');return end
 if msg=='install' then
  if addon.ShowInstaller then addon.ShowInstaller() end
  return
 end
 if addon.UsesBlizzardLayout and addon.UsesBlizzardLayout() and msg~='options' and msg~='settings' and msg~='profiles' then
  if addon.ShowInstaller then addon.ShowInstaller() end
  return
 end
 if msg=='' or msg=='move' then
  msg=unlocked and 'lock' or 'unlock'
 end
 if msg=='unlock' or msg=='test' then
  if unlocked then return end
  unlocked=true
  if frames.targettarget and addon.OptionEnabled('alignSmallTarget') then position('targettarget') end
  if includes('all') and addon.SetContextViewsEditing then addon.SetContextViewsEditing(true) end
  if frames.target then refreshTargetAlpha(frames.target) end
  if addon.HideProfiles then addon.HideProfiles() end
  if addon.SetLayoutInspectorEditing then addon.SetLayoutInspectorEditing(true) end
  if addon.ShowLayoutTools then addon.ShowLayoutTools() end
  addon.ShowAlignmentGrid()
  if toggleButton then toggleButton.rim:SetVertexColor(1,.81,.26) end
  for unit,m in pairs(movers) do
   local frame=frames[unit]
   UnregisterUnitWatch(frame)
   frame:Show()
   frame.cast:SetPreview(true)
   m:Show()
  end
  if includes('all') and addon.ShowNativeLayout then addon.ShowNativeLayout() end
  if addon.ShowNameplateLayout and nameplateController and nameplateController:IsActive() and addon.OptionEnabled('nameplates') then addon.ShowNameplateLayout() end
  if includes('units') and addon.SetStandalonePlayerCastPreview then addon.SetStandalonePlayerCastPreview(true) end
  if includes('all') and addon.ShowGoldTrackerLayout then addon.ShowGoldTrackerLayout() end
  if includes('all') and addon.ShowDungeonGoalsLayout then addon.ShowDungeonGoalsLayout() end
 elseif msg=='goals' and addon.OpenDungeonGoals then addon.OpenDungeonGoals()
 elseif msg=='layers' then addon.OpenOptions(includes('units') and 'Readability' or 'Nameplates')
 elseif msg=='lock' then lock()
 elseif msg=='reset' then
  lock()
  if addon.ClearInstallerLayout then addon.ClearInstallerLayout() end
  if addon.ResetLayoutLayers then addon.ResetLayoutLayers() end
  if includes('units') then
   DakUnitFramesDB.positions={}
   DakUnitFramesDB.sizes={}
   DakUnitFramesDB.groupPositions={}
   for _,key in ipairs({'partyCellWidth','partyCellHeight','raidCellWidth','raidCellHeight',
    'raid10CellWidth','raid10CellHeight','raid20CellWidth','raid20CellHeight','raid40CellWidth','raid40CellHeight'}) do
    if addon.SetOptionValue then addon.SetOptionValue(key,nil) end
   end
   if addon.ApplyGroupLayout then addon.ApplyGroupLayout() end
   if addon.ResetCastBarLayout then addon.ResetCastBarLayout() end
  end
  if includes('plates') and addon.ResetNameplateLayout then addon.ResetNameplateLayout() end
  if includes('all') then
   if DakUnitFramesDB.options then DakUnitFramesDB.options.minimapWidth,DakUnitFramesDB.options.minimapHeight=nil,nil end
   if addon.SetOptionValue then addon.SetOptionValue('minimapSize',nil) end
   if addon.ResetMinimapPosition then addon.ResetMinimapPosition()
   elseif addon.RefreshMinimap then addon.RefreshMinimap() end
   if addon.ResetNativeLayout then addon.ResetNativeLayout() end
   if addon.ResetLootRollLayout then addon.ResetLootRollLayout() end
   if addon.ResetTooltipLayout then addon.ResetTooltipLayout() end
   if addon.ResetGoldTrackerLayout then addon.ResetGoldTrackerLayout() end
   if addon.ResetDungeonGoalsLayout then addon.ResetDungeonGoalsLayout() end
  end
  for unit,frame in pairs(frames) do
   applySize(frame)
   position(unit)
  end
 elseif msg=='options' or msg=='settings' then
  addon.OpenOptions()
 elseif msg=='profiles' then
  if addon.OpenProfiles then addon.OpenProfiles() end
 elseif msg=='blizzard' then
  DakUnitFramesDB.showBlizzard=not DakUnitFramesDB.showBlizzard
  print('Dak UI: Blizzard unit frame visibility changed. /reload to apply.')
 else print('Dak UI: /dakui options, install, loot, unlock, lock, reset.') end
end
function addon.StartLayoutFromOptions()
 if InCombatLockdown() or (addon.UsesBlizzardLayout and addon.UsesBlizzardLayout()) then return false end
 command('unlock')
 return true
end

local function placeMoveButton(button)
 local angle = DakUnitFramesDB.minimapAngle or math.rad(145)
 local radiusX = Minimap:GetWidth() / 2 - 3
 local radiusY = Minimap:GetHeight() / 2 - 3
 button:ClearAllPoints()
 button:SetPoint('CENTER', Minimap, 'CENTER', math.cos(angle) * radiusX, math.sin(angle) * radiusY)
end

local function dragMoveButton(button)
 local centerX, centerY = Minimap:GetCenter()
 if not centerX then return end
 local x, y = GetCursorPosition()
 local scale = Minimap:GetEffectiveScale()
 local dx, dy = x / scale - centerX, y / scale - centerY
 if dx == 0 and dy == 0 then return end
 DakUnitFramesDB.minimapAngle = math.atan2(dy, dx)
 placeMoveButton(button)
end

local function addMoveButton()
 if not Minimap then return end
 toggleButton = CreateFrame('Button', 'DakUFMoveButton', Minimap)
 toggleButton:SetSize(32, 32)
 toggleButton:SetFrameLevel(Minimap:GetFrameLevel() + 6)
 toggleButton:RegisterForClicks('LeftButtonUp')
 toggleButton:RegisterForDrag('LeftButton')

 local icon = toggleButton:CreateTexture(nil, 'ARTWORK')
 icon:SetSize(19, 19)
 icon:SetPoint('CENTER')
 icon:SetTexture('Interface\\Icons\\INV_Misc_Gear_01')
 icon:SetTexCoord(.08, .92, .08, .92)

 local rim = toggleButton:CreateTexture(nil, 'OVERLAY')
 rim:SetSize(53, 53)
 rim:SetPoint('TOPLEFT')
 rim:SetTexture('Interface\\Minimap\\MiniMap-TrackingBorder')
 toggleButton.rim = rim
 toggleButton:SetHighlightTexture('Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight', 'ADD')
 placeMoveButton(toggleButton)
 Minimap:HookScript('OnSizeChanged', function() placeMoveButton(toggleButton) end)

 toggleButton:SetScript('OnMouseDown', function(self)
  self.suppressClick = false
 end)
 toggleButton:SetScript('OnDragStart', function(self)
  self.suppressClick = true
  GameTooltip:Hide()
  self:SetScript('OnUpdate', dragMoveButton)
 end)
 toggleButton:SetScript('OnDragStop', function(self)
  self:SetScript('OnUpdate', nil)
 end)
 toggleButton:SetScript('OnClick', function(self)
  if not self.suppressClick then command('move') end
 end)
 toggleButton:SetScript('OnEnter', function(self)
  GameTooltip:SetOwner(self, 'ANCHOR_LEFT')
  GameTooltip:SetText('Dak UI')
  GameTooltip:AddLine('Click to move or lock frames', 1, 1, 1)
  GameTooltip:AddLine('Drag to move this icon', 1, 1, 1)
  GameTooltip:AddLine('/dakui options opens settings', .75, .85, 1)
  GameTooltip:AddLine('Hold Shift to move or resize without snapping', .75, .85, 1)
  GameTooltip:Show()
 end)
 toggleButton:SetScript('OnLeave', function() GameTooltip:Hide() end)
 toggleButton:SetScript('OnHide', function(self) self:SetScript('OnUpdate', nil) end)
end

function addon.ApplyFrameDimensions(unit)
 local frame=frames[unit]
 if frame and not InCombatLockdown() then applySize(frame,DakUnitFramesDB.sizes[unit]) end
end

local function refreshFrameBorder(frame)
 if addon.SetRoundedBarOutline then
  local color=addon.OptionEnabled('unitFrameGoldBorder') and addon.RoundedBarGoldStroke or addon.RoundedBarStroke
  addon.SetRoundedBarOutline(frame.health,color)
 end
end

local function refreshCoreAppearance()
 local opacity=addon.OptionValue and addon.OptionValue('unitFrameOpacity') or 100
 for unit,frame in pairs(frames) do
  if unit=='target' then refreshTargetAlpha(frame)
  else frame:SetAlpha(opacity/100) end
  if addon.SetUIFont then
   local large=addon.OptionEnabled('largerUnitHealth')
   if frame.power then addon.SetUIFont(frame.hp,large and 12 or 11,true) end
   addon.SetUIFont(frame.percent,large and 12 or 11,true)
  end
  refreshPriest(frame)
  refreshFrameBorder(frame)
  refreshTargetAuras(frame)
  update(frame)
 end
end

local function refreshPlateArrangement(active,conflict)
 if conflict or InCombatLockdown() or not (C_CVar and C_CVar.GetCVar and C_CVar.SetCVar) then return end
 local values={stacked='1',overlap='0'}
 local requested=active and values[addon.OptionValue('nameplateArrangement')]
 local current=C_CVar.GetCVar('nameplateMotion')
 if current~='0' and current~='1' and current~='2' then return end
 local saved=DakUnitFramesDB.nameplateMotion
 if requested then
  if requested==current then return end
  local ok,changed=pcall(C_CVar.SetCVar,'nameplateMotion',requested)
  if ok and changed then
   local original=type(saved)=='table' and saved.applied==current and saved.original or current
   DakUnitFramesDB.nameplateMotion={original=original,applied=requested}
  end
 elseif type(saved)=='table' then
  local original=saved.original
  if current==saved.applied and (original=='0' or original=='1' or original=='2') then
   local ok,changed=pcall(C_CVar.SetCVar,'nameplateMotion',original)
   if not ok or not changed then return end
  end
  DakUnitFramesDB.nameplateMotion=nil
 end
end

local function refreshNameplates(reportConflict,arrangementChanged)
 if not includes('plates') then return end
 local enabled=addon.OptionEnabled('nameplates')
 if (enabled or addon.OptionEnabled('nameplateFriendly') or DakUnitFramesDB.nameplateMotion) and not nameplateController then
  nameplateController=addon.CreateNameplateController(function()
   return {
    enabled=addon.OptionEnabled('nameplates'),
    friendly=addon.OptionEnabled('nameplateFriendly'),
    auras=not addon.OptionEnabled('hideNameplateAuras'),
    execute=not addon.OptionEnabled('hideNameplateExecute'),
    goldBorder=addon.OptionEnabled('nameplateGoldBorder'),
    opacity=(addon.OptionValue('nameplateOpacity') or 100)/100,
   }
  end)
 end
 if not nameplateController then return end
 nameplateController:Apply()
 local active,conflict=nameplateController:IsActive()
 if reportConflict or arrangementChanged then refreshPlateArrangement(active and enabled,conflict) end
 if reportConflict and conflict then print('Dak UI: nameplates paused while '..conflict..' is active.') end
end

function addon.ApplyNameplateLayout()
 if nameplateController and nameplateController.ApplyLayout then nameplateController:ApplyLayout() end
end

local updates={
 bagBar='RefreshBagBar',bagWindow='RefreshBagWindow',bankWindow='RefreshBankWindow',buttonBar='RefreshButtonBar',
 context='RefreshContextViews',dungeonGoals='RefreshDungeonGoals',
 questAutoTurnIn='RefreshQuestTurnIn',itemAdvice='InitializeItemAdvice',
 goldTracker='RefreshGoldTracker',gameMenu='RefreshGameMenu',
 lfgWindow='RefreshLFGWindow',lfgMemberLookup='RefreshLFGMemberLookup',
 lootWindows='RefreshLootWindows',
 character='RefreshCharacterWindows',honor='RefreshCharacterWindows',talents='RefreshTalents',
 spellbook='RefreshTalents',trainer='RefreshTrainer',collections='RefreshCollections',socialWindows='RefreshSocialWindows',
 interactionWindows='RefreshUtilityWindows',inspectWindow='RefreshUtilityWindows',
 legacyWindow='RefreshUtilityWindows',macroWindow='RefreshUtilityWindows',
 damageMeter='RefreshDamageMeter',chat='RefreshChat',
 floatingCombatTextFont='RefreshFloatingCombatText',
 worldMap='RefreshWorldMap',crafting='RefreshCrafting',tooltip='RefreshTooltips',auction='RefreshAuction',mailbox='RefreshMailbox',playerBuff='RefreshPlayerAuras',playerDebuff='RefreshPlayerAuras',
}
function addon.ApplyOption(key)
 if addon.IsInstallOption and not addon.IsInstallOption(key) then return end
 if key=='showUnitLevels' then
  for _,frame in pairs(frames) do
   if frame.levelText then
    positionUnitName(frame,frame.health:GetWidth(),frame.health:GetHeight()<34)
    updateLevel(frame)
   end
  end
 elseif key=='itemAdviceCut' or key=='itemAdviceDuration' or key=='itemAdviceLosses' or key=='itemAdviceCrafted' then
  if addon.RepriceGoldTracker then addon.RepriceGoldTracker() end
 elseif key=='alignSmallTarget' then
  if frames.targettarget and not InCombatLockdown() then position('targettarget') end
 elseif key:match('^priest') then
  for _,frame in pairs(frames) do refreshPriest(frame) end
  if addon.RefreshGroupRaid then addon.RefreshGroupRaid() end
 elseif key=='hideTargetAuraSwipe' then
  local show=not addon.OptionEnabled(key)
  for button in pairs(targetAuraButtons) do addon.StyleAuraCooldown(button,nil,show) end
 elseif key=='hideUnitHealPrediction' or key=='hideUnitAbsorbPrediction' or key=='hideIncomingResurrection' then
  refreshCoreAppearance()
  if addon.RefreshGroupRaid then addon.RefreshGroupRaid() end
 elseif key=='groupBlizzardControls' then
  if addon.RefreshGroupControls then addon.RefreshGroupControls() end
 elseif key=='groupHealthBrightness' then
  if addon.RefreshGroupRaid then addon.RefreshGroupRaid() end
  if addon.RefreshGroupLayoutPreview then addon.RefreshGroupLayoutPreview() end
 elseif key=='highlightSelf' or key=='showGroupRoles' or key=='showGroupReadyCheck' then
  if addon.RefreshGroupRaid then addon.RefreshGroupRaid() end
 elseif key=='groupFrameOpacity' or key=='groupGoldBorder' or key:match('^hideGroup') or key=='hideDispelTint' or key=='groupLargeDispelIcon'
  or key:match('^partyCell') or key:match('^raid%d*Cell') then
  if addon.ApplyGroupLayout then addon.ApplyGroupLayout() end
  if addon.RefreshGroupLayoutPreview then addon.RefreshGroupLayoutPreview() end
 elseif key=='hideCastBars' or key:match('^castBar') or key:match('CastWidth$') or key:match('CastHeight$') then
  if addon.RefreshCastBars then addon.RefreshCastBars() end
 elseif key:match('^[Mm]inimap') then
  if addon.RefreshMinimap then addon.RefreshMinimap() end
 elseif key:match('^objectives') then
  if addon.RefreshObjectives then addon.RefreshObjectives() end
  if addon.RefreshQuestTimers then addon.RefreshQuestTimers() end
 elseif key=='showPlayerSurnames' then
  for _,unit in ipairs({'player','target'}) do
   local frame=frames[unit]
   if frame and UnitExists(unit) then updateFrameName(frame) end
  end
  if nameplateController then nameplateController:RefreshNames() end
 elseif key=='nameplates' or key:match('Nameplate') or key:match('^nameplate') then
  refreshNameplates(key=='nameplates',key=='nameplateArrangement')
 elseif key=='bagWindowSnapToBar' then
  if addon.RefreshBagWindow then addon.RefreshBagWindow() end
  if addon.ApplyNativeLayout then addon.ApplyNativeLayout() end
 elseif key=='buttonBarBorderOpacity' or key=='buttonBarGoldBorder' then
  if addon.RefreshButtonBar then addon.RefreshButtonBar() end
  if addon.RefreshBagBar then addon.RefreshBagBar() end
 else
  -- Prefer the longer prefix for bag window versus bag bar, and otherwise
  -- keep updates confined to their owning module.
  for prefix,method in pairs(updates) do
   if key:sub(1,#prefix)==prefix then
    if addon[method] then addon[method]() end
    return
   end
  end
  refreshCoreAppearance()
 end
end

local function refreshDefaultLayout()
 if InCombatLockdown() or activeDrag then
  layoutPending=true
  return
 end
 layoutPending=false
 for unit,frame in pairs(frames) do
  applySize(frame,DakUnitFramesDB.sizes[unit])
  if not DakUnitFramesDB.positions[unit] then position(unit) end
 end
 if addon.RefreshCastBars then addon.RefreshCastBars() end
end

local function startModule(name,initialize,...)
 if not initialize then return end
 local ok,active=pcall(initialize,...)
 if ok then return active end
 print('Dak UI: could not start '..name..'.')
 geterrorhandler()(active)
end

-- Hide originals without unregistering their events or changing secure scripts.
local hidden=CreateFrame('Frame');hidden:Hide()
local boot=CreateFrame('Frame');boot:RegisterEvent('PLAYER_LOGIN');boot:RegisterEvent('PLAYER_REGEN_DISABLED');boot:RegisterEvent('PLAYER_REGEN_ENABLED')
boot:SetScript('OnEvent',function(_,event)
 if event=='PLAYER_REGEN_ENABLED' or event=='PLAYER_REGEN_DISABLED' then
  for _,frame in pairs(frames) do refreshPriest(frame) end
 end
 if event=='PLAYER_REGEN_ENABLED' then
  if not includes('plates') and DakUnitFramesDB and DakUnitFramesDB.nameplateMotion then refreshPlateArrangement(false) end
  if addon.UsesBlizzardLayout and addon.UsesBlizzardLayout() then
   if DakUnitFramesDB.nameplateMotion then refreshPlateArrangement(false) end
   return
  end
  if unlocked then lock() end
  if layoutPending then refreshDefaultLayout() end
  if addon.RefreshLayoutLayering then addon.RefreshLayoutLayering() end
  return
 end
 if event=='PLAYER_REGEN_DISABLED' then
  -- Only mover overlays are hidden here; no protected layout/state mutations.
  stopDrag()
  closeLayoutComponents()
  if addon.HideLayoutTools then addon.HideLayoutTools(true) end
  addon.HideAlignmentGrid()
  if addon.OptionEnabled('combatHideTooltips') then
   for _,frame in pairs(frames) do
    if GameTooltip:IsOwned(frame) then GameTooltip:Hide();break end
   end
  end
  for unit,m in pairs(movers) do
   m:Hide()
   if unlocked then frames[unit].cast:SetPreview(false) end
  end
  return
 end
 if type(DakUnitFramesDB)~='table' then DakUnitFramesDB={} end
 -- Leave Blizzard in charge on a clean install until the user picks a profile.
 if addon.InitializeInstaller and not next(DakUnitFramesDB) then DakUnitFramesDB.installerPending=true end
 DakUnitFramesDB.positions=DakUnitFramesDB.positions or {}
 DakUnitFramesDB.sizes=DakUnitFramesDB.sizes or {}
 startModule('profiles',addon.InitializeProfiles)
 startModule('installer',addon.InitializeInstaller)
 startModule('settings',addon.InitializeOptions)
 SLASH_DAKUNITFRAMES1='/dakui';SLASH_DAKUNITFRAMES2='/dakuf';SlashCmdList.DAKUNITFRAMES=command
 if includes('all') then startModule('floating combat text',addon.InitializeFloatingCombatText) end
 if addon.UsesBlizzardLayout and addon.UsesBlizzardLayout() then
  if DakUnitFramesDB.nameplateMotion then refreshPlateArrangement(false) end
  boot:UnregisterEvent('PLAYER_LOGIN')
  return
 end
 if includes('all') then startModule('system menu',addon.InitializeGameMenu) end
 if includes('units') and (not addon.OptionValue or addon.OptionEnabled('unitFrames')) then
  create('player')
  local target=create('target')
  create('targettarget')
  target.auras=createTargetAuras(target)
  applySize(target,DakUnitFramesDB.sizes.target)
  refreshCoreAppearance()
  if not DakUnitFramesDB.showBlizzard then
   for _,name in ipairs({'PlayerFrame','TargetFrame'}) do
    local original=_G[name]
    if original then original:SetParent(hidden) end
   end
  end
 end
 if includes('units') then
  startModule('standalone player cast bar',addon.InitializeStandalonePlayerCastBar,makeBar,label,frames.player)
  startModule('party and raid frames',addon.InitializeGroupRaid)
  UIParent:HookScript('OnSizeChanged',refreshDefaultLayout)
 end
 if includes('plates') then
  if addon.CreateNameplateController and (addon.OptionEnabled('nameplates') or addon.OptionEnabled('nameplateFriendly') or DakUnitFramesDB.nameplateMotion) then
   startModule('nameplates',refreshNameplates,true)
  end
 elseif DakUnitFramesDB.nameplateMotion then
  refreshPlateArrangement(false)
 end
 boot:UnregisterEvent('PLAYER_LOGIN')
 print('Dak UI: /dakui to edit your layout or /dakui options for settings.')
 if not includes('all') then return end
 startModule('gold tracker',addon.InitializeGoldTracker)
 local minimapActive=addon.OptionEnabled('minimap') and startModule(
  'minimap',addon.InitializeMinimap,DakUnitFramesDB,function() command('move') end,addon.OpenOptions)
 if minimapActive then startModule('installer minimap layout',addon.ApplyInstalledMinimapLayout)
 else addMoveButton() end
 for _,module in ipairs({
  {'bagBar','InitializeBagBar'},{'bagWindow','InitializeBagWindow'},{'buttonBar','InitializeButtonBar'},
  {'damageMeter','InitializeDamageMeter'},{'chat','InitializeChat'},{'objectives','InitializeObjectives'},
  {'worldMap','InitializeWorldMap'},{'crafting','InitializeCrafting'},{'tooltips','InitializeTooltips'},{'auction','InitializeAuction'},{'mailbox','InitializeMailbox'},{'playerAuras','InitializePlayerAuras'},
 }) do
  if addon.OptionEnabled(module[1]) then startModule(module[1],addon[module[2]]) end
 end
 startModule('bank window',addon.InitializeBankWindow)
 startModule('quest timers',addon.InitializeQuestTimers)
 startModule('quest turn-ins',addon.InitializeQuestTurnIn)
 startModule('item advice',addon.InitializeItemAdvice)
 startModule('character and honor windows',addon.InitializeCharacterWindows)
 startModule('talent window and spellbook',addon.InitializeTalents)
 startModule('trainer window',addon.InitializeTrainer)
 startModule('collections window',addon.InitializeCollections)
 startModule('utility windows',addon.InitializeUtilityWindows)
 startModule('social windows',addon.InitializeSocialWindows)
 startModule('looking for group window',addon.InitializeLFGWindow)
 startModule('group member lookup',addon.InitializeLFGMemberLookup)
 startModule('loot rolls and history',addon.InitializeLootWindows)
 startModule('native layout',addon.InitializeNativeLayout)
 startModule('dungeon goals',addon.InitializeDungeonGoals)
 startModule('activity views',addon.InitializeContextViews)
end)
