local _, addon = ...

local headers, cells, cellsByUnit = {}, {}, {}
local hiddenDefaults
local needsLayout, needsDefaultSuppression, needsRoster, layoutPreview
local groupToolsButton, groupTools, groupToolsSkin, groupToolsPanel, groupToolsParking, observedManager
local needsGroupTools
local pendingHeaders={}
local lastTeamSize, pendingCheck
local instanceCategory=LE_PARTY_CATEGORY_INSTANCE or (Enum and Enum.PartyCategory and Enum.PartyCategory.Instance)
local white = 'Interface\\Buttons\\WHITE8X8'
local round = 'Interface\\AddOns\\DakUnitFrames\\Media\\RoundMask.tga'
local targetHalo = 'Interface\\AddOns\\DakUnitFrames\\Media\\NameplateHalo.tga'
local groupPowerHeight=4
local groupHealthBottom=groupPowerHeight+1
local raidBuffLimit,partyBuffLimit=3,6
local defaultHealthColor={r=.27,g=.34,b=.45}
local defaultPowerColor={r=.13,g=.53,b=1}
local outOfRangeGray=.60
local outOfRangeAlpha=.55
local otherDispelTint={.82,.51,.64,.52}
local otherDispelBorder={.93,.67,.78,.85}
local magicDispelTint={1,.72,.88,.68}
local diseaseDispelTint={.14,.86,.26,.70}
addon.GroupDispelTint=magicDispelTint
local dispelTintOptions,dispelBorderOptions
local roleAtlases = {
 TANK='groupfinder-icon-role-micro-tank',
 HEALER='groupfinder-icon-role-micro-heal',
 DAMAGER='groupfinder-icon-role-micro-dps',
}
local roleDisplayOptions={displayRoleIcon=true,textureMap=roleAtlases}
local unitEvents = {
 UNIT_HEALTH='health', UNIT_MAXHEALTH='health',
 UNIT_HEAL_PREDICTION='prediction', UNIT_ABSORB_AMOUNT_CHANGED='absorb',
 UNIT_POWER_UPDATE='power', UNIT_MAXPOWER='power', UNIT_DISPLAYPOWER='power',
 UNIT_NAME_UPDATE='identity', UNIT_CONNECTION='identity', UNIT_IN_RANGE_UPDATE='range',
 UNIT_AURA='auraAvailability', UNIT_PHASE='auraAvailability',
}
local layoutEvents = {
 PLAYER_ENTERING_WORLD=true, DISPLAY_SIZE_CHANGED=true, UI_SCALE_CHANGED=true,
 UPDATE_BATTLEFIELD_STATUS=true, LOADING_SCREEN_DISABLED=true, ZONE_CHANGED_NEW_AREA=true,
}
-- GetInstanceInfo uses instance map IDs. Size each Forever battleground for
-- its own team, even before the raid fills or an instance limit is available.
local battlegroundCapacity = {[30]=40, [489]=10, [529]=15, [2997]=15}
-- UI map IDs are a separate namespace. They may be ready before the instance ID.
local battlegroundUIMaps = {[1459]=40, [1460]=10, [1461]=15, [2524]=15}
-- Blizzard's RAID filter means harmful auras the current player can dispel.
local cleanseFilter = 'HARMFUL|RAID'
local personalBuffFilter = 'HELPFUL|PLAYER'

local function option(key)
 return addon.OptionEnabled and addon.OptionEnabled(key)
end

local function plain(value)
 return not (issecretvalue and issecretvalue(value))
end

local function font(parent,size)
 local label=addon.NewUIFontString(parent,'OVERLAY',nil,size,true)
 label:SetWordWrap(false)
 return label
end

local function makeBar(parent)
 local bar=CreateFrame('StatusBar',nil,parent)
 bar:SetStatusBarTexture(white)
 bar:SetMinMaxValues(0,1)
 local background=bar:CreateTexture(nil,'BACKGROUND')
 background:SetAllPoints()
 background:SetColorTexture(.066667,.094118,.133333,.95)
 local mask=bar:CreateMaskTexture(nil,'ARTWORK')
 mask:SetAllPoints()
 mask:SetTexture(round,'CLAMPTOBLACKADDITIVE','CLAMPTOBLACKADDITIVE')
 background:AddMaskTexture(mask)
 bar:GetStatusBarTexture():AddMaskTexture(mask)
 bar.mask=mask
 return bar
end

function addon.CreateGroupBars(parent)
 local health=makeBar(parent)
 health:SetPoint('TOPLEFT')
 health:SetPoint('BOTTOMRIGHT',parent,'BOTTOMRIGHT',0,groupHealthBottom)
 addon.SetRoundedBarOutline(health,addon.RoundedBarStroke)

 local power=makeBar(parent)
 power:SetPoint('BOTTOMLEFT')
 power:SetPoint('BOTTOMRIGHT')
 power:SetHeight(groupPowerHeight)
 addon.SetRoundedBarOutline(power,addon.RoundedBarStroke)
 return health,power
end

local function makeBorder(parent,r,g,b,a)
 local lines={}
 for _,edge in ipairs({'TOP','BOTTOM','LEFT','RIGHT'}) do
  local line=parent:CreateTexture(nil,'OVERLAY')
  line:SetColorTexture(r,g,b,a)
  if edge=='TOP' or edge=='BOTTOM' then
   line:SetPoint(edge..'LEFT')
   line:SetPoint(edge..'RIGHT')
   line:SetHeight(1)
  else
   line:SetPoint('TOP'..edge)
   line:SetPoint('BOTTOM'..edge)
   line:SetWidth(1)
  end
  lines[#lines+1]=line
 end
 return lines
end

local function tintBorder(lines,r,g,b,a)
 for _,line in ipairs(lines) do line:SetColorTexture(r,g,b,a) end
end

local function createAuraRow(visual)
 local anchor=CreateFrame('Frame',nil,visual)
 anchor:SetSize(1,1)
 anchor:SetPoint('BOTTOMLEFT',visual,'BOTTOMLEFT',4,groupHealthBottom)
 local container=CreateFrame('AuraContainer',nil,anchor,'CustomAuraContainerTemplate')
 container:SetPoint('BOTTOMLEFT',anchor,'BOTTOMLEFT')
 container:SetFrameLevel(visual:GetFrameLevel()+4)
 container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
 container:SetFlowLayoutAnchorPoint('BOTTOMLEFT')
 container:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Right,AnchorUtil.FlowDirection.Up)
 container:SetFlowLayoutPadding(0,0,0,0)
 container:SetFlowLayoutMaximumLineSize(nil)
 container:SetEditModePreviewEnabled(false)
 return container,anchor
end

local function createAuraIcons(cell,visual,small)
 local size=small and 11 or 14
 local buffLimit=small and raidBuffLimit or partyBuffLimit
 local buffs,buffClip=createAuraRow(visual)
 buffClip:SetFrameLevel(buffs:GetFrameLevel())
 buffClip:SetClipsChildren(true)
 local debuffs,debuffAnchor=createAuraRow(visual)
 local function initializeIcon(button)
  button:SetSize(size,size)
  local icon=button:CreateTexture(nil,'ARTWORK')
  icon:SetAllPoints()
  icon:SetTexCoord(.08,.92,.08,.92)
  button:SetIcon(icon)
  local foreground=button
  if addon.StyleAuraCooldown and addon.StyleAuraCooldown(button,icon,true) then
   foreground=CreateFrame('Frame',nil,button)
   foreground:SetAllPoints()
   foreground:SetFrameLevel(button:GetFrameLevel()+3)
  end
  local count=font(foreground,9)
  count:SetPoint('BOTTOMRIGHT',0,0)
  button:SetApplicationCount(count,{})
 end

 -- Expiration, unlike ExpirationOnly, keeps player casts ahead of earlier
 -- expirations even when remote members use one merged helpful list.
 buffs:AddAuraGroup('own',personalBuffFilter,{
  maxFrameCount=buffLimit,
  sortMethod=AuraContainerSortMethod.Expiration or AuraContainerSortMethod.Default,
  layout={elementWidth=size,elementHeight=size,elementSpacing=2,layoutIndex=1},
  initializeFrame=initializeIcon,
 })
 -- Add the client-flagged HoTs and other combat buffs cast by allies.
 -- PLAYER and !PLAYER keep the two helpful groups disjoint.
 buffs:AddAuraGroup('healer','HELPFUL|!PLAYER|RAID_IN_COMBAT',{
  maxFrameCount=buffLimit,
  sortMethod=AuraContainerSortMethod.ExpirationOnly,
  layout={elementWidth=size,elementHeight=size,elementSpacing=2,layoutIndex=2},
  initializeFrame=initializeIcon,
 })
 -- Party debuffs do not all carry Blizzard's raid-in-combat display flag.
 debuffs:AddAuraGroup('effects','HARMFUL',{
  maxFrameCount=2,
  sortMethod=AuraContainerSortMethod.UnitFrameDebuff,
  layout={elementWidth=size,elementHeight=size,elementSpacing=2,layoutIndex=1},
  initializeFrame=initializeIcon,
 })
 cell.buffs,cell.buffClip=buffs,buffClip
 cell.buffFilter=personalBuffFilter
 cell.debuffs,cell.debuffAnchor=debuffs,debuffAnchor
end

local function dispelColorOptions(other,magic,disease)
 local style=Enum and Enum.CustomAuraButtonDispelTypeTextureStyle
 local curveType=Enum and Enum.LuaCurveType
 if not (style and style.PreserveAsset and curveType and curveType.Step
  and C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return end
 local curve=C_CurveUtil.CreateColorCurve()
 curve:SetType(curveType.Step)
 -- The native dispel IDs are 1 for Magic and 3 for Disease.
 local fallback=CreateColor(unpack(other))
 curve:AddPoint(0,fallback)
 curve:AddPoint(1,CreateColor(unpack(magic)))
 curve:AddPoint(2,fallback)
 curve:AddPoint(3,CreateColor(unpack(disease)))
 curve:AddPoint(4,fallback)
 return {style=style.PreserveAsset,showAlways=true,customDispelColorCurve=curve}
end

-- Share the native slot with the tint. Even with several dispellable effects,
-- the texture and the color therefore describe exactly the same debuff.
local function refreshCleanseIcon(cell)
 if not cell.cleanseIcon then return end
 local show=(cell.cleanseSize or 0)>0
 if show and cell.cleanseNearCenter and cell.incomingStatus then
  local busy=cell.incomingStatus:IsShown()
  show=plain(busy) and not busy
 end
 if cell.cleanseIconShown~=show then
  cell.cleanseIconShown=show
  cell.cleanseIcon:SetAlpha(show and 1 or 0)
  cell.cleanseEdge:SetAlpha(show and 1 or 0)
 end
end

local function placeCleanseIcon(cell)
 if not cell.cleanseEdge then return end
 if (cell.cleanseSize or 0)>0 then
  cell.cleanseEdge:SetSize(cell.cleanseSize,cell.cleanseSize)
  cell.cleanseEdge:SetPoint('BOTTOMRIGHT',cell.visual,'BOTTOMRIGHT',cell.cleanseRight,groupHealthBottom)
 end
 refreshCleanseIcon(cell)
end

local function createCleanseTint(cell,visual)
 local container=CreateFrame('AuraContainer',nil,visual,'CustomAuraContainerTemplate')
 container:SetAllPoints(cell.health)
 container:SetFrameLevel(visual:GetFrameLevel()+3)
 container:SetEditModePreviewEnabled(false)
 container:AddAuraSlot('cleanse',cleanseFilter,{
  sortMethod=AuraContainerSortMethod.Default,
  initializeFrame=function(button)
   button:Hide() -- Native slot assignment shows the tint only for a matching aura.
   button:SetAllPoints(container)
   button:EnableMouse(false)
   button:EnableMouseMotion(false)
   local tint=button:CreateTexture(nil,'ARTWORK')
   tint:SetAllPoints()
   tint:SetColorTexture(unpack(otherDispelTint))
   tint:AddMaskTexture(cell.health.mask)
   local border=addon.CreateRoundedBarOutline(button,cell.health)
   border:SetColorTexture(unpack(otherDispelBorder))
   local edge=button:CreateTexture(nil,'OVERLAY',nil,1)
   edge:SetColorTexture(.025,.035,.05,1)
   local icon=button:CreateTexture(nil,'OVERLAY',nil,2)
   icon:SetPoint('TOPLEFT',edge,'TOPLEFT',1,-1)
   icon:SetPoint('BOTTOMRIGHT',edge,'BOTTOMRIGHT',-1,1)
   icon:SetTexCoord(.08,.92,.08,.92)
   button:SetIcon(icon)
   cell.cleanseEdge,cell.cleanseIcon,cell.cleanseIconShown=edge,icon,nil
   placeCleanseIcon(cell)
   if button.AddDispelTypeTexture then
    if not dispelTintOptions then
     dispelTintOptions=dispelColorOptions(otherDispelTint,magicDispelTint,diseaseDispelTint)
     dispelBorderOptions=dispelColorOptions(otherDispelBorder,{1,.80,.92,.96},{.25,.96,.40,.90})
    end
    if dispelTintOptions then
     tint:SetColorTexture(1,1,1,1)
     border:SetColorTexture(1,1,1,1)
     button:AddDispelTypeTexture(tint,dispelTintOptions)
     button:AddDispelTypeTexture(border,dispelBorderOptions)
    end
   end
  end,
 })
 cell.cleanse=container
end

local function applyAuraVisibility(cell,bound)
 local buffs=bound and cell.buffSlots~=0 and not option('hideGroupBuffs')
 local healer=bound and cell.buffSlots~=0 and not option('hideGroupHealerAuras')
 local debuffs=bound and cell.debuffAuraSlots~=0 and not option('hideGroupDebuffs')
 local tint=bound and not option('hideDispelTint')
 -- Cached buffs can appear under both ownership filters. One native group
 -- keeps a single assignment per aura while the member is remote.
 local singleGroup=buffs and healer and cell.useSingleBuffGroup and cell.buffs.SetAuraGroupFilterString~=nil
 local filter=singleGroup and 'HELPFUL' or personalBuffFilter
 if cell.buffFilter~=filter then
  if cell.buffs:IsAuraGroupEnabled('healer') then cell.buffs:SetAuraGroupEnabled('healer',false) end
  cell.buffs:SetAuraGroupFilterString('own',filter)
  cell.buffFilter=filter
 end
 if singleGroup then healer=false end
 if cell.buffs:IsAuraGroupEnabled('own')~=buffs then cell.buffs:SetAuraGroupEnabled('own',buffs) end
 if cell.buffs:IsAuraGroupEnabled('healer')~=healer then cell.buffs:SetAuraGroupEnabled('healer',healer) end
 if cell.debuffs:IsAuraGroupEnabled('effects')~=debuffs then cell.debuffs:SetAuraGroupEnabled('effects',debuffs) end
 if cell.cleanse:IsAuraSlotEnabled('cleanse')~=tint then cell.cleanse:SetAuraSlotEnabled('cleanse',tint) end
end

local function singleBuffGroupForUnit(unit)
 if not unit or unit=='player' then return false end
 local inRange,checked=UnitInRange(unit)
 local rangeKnown=plain(inRange) and plain(checked) and checked==true
 if rangeKnown and inRange==true then return false end
 local visible=UnitIsVisible and UnitIsVisible(unit)
 if plain(visible) and visible==false then return true end
 local getMap=C_Map and C_Map.GetBestMapForUnit
 if getMap then
  local memberMap,playerMap=getMap(unit),getMap('player')
  if plain(memberMap) and plain(playerMap) and type(memberMap)=='number' and type(playerMap)=='number' then
   return memberMap~=playerMap
  end
 end
 if rangeKnown then return inRange==false end
end

local function refreshAuraAvailability(cell)
 if not cell.auraUnit then return end
 local singleGroup=singleBuffGroupForUnit(cell.auraUnit)
 -- Keep the previous mode while proximity information is unavailable.
 if singleGroup~=nil and singleGroup~=cell.useSingleBuffGroup then
  cell.useSingleBuffGroup=singleGroup
  applyAuraVisibility(cell,true)
 end
end

local function refreshCellAuras(cell)
 for _,container in ipairs(cell.auraContainers) do container:UpdateAllAuras() end
end

local function bindAuraUnit(cell,unit,forceRefresh)
 if unit and not UnitExists(unit) then unit=nil end
 local guid=unit and UnitGUID and UnitGUID(unit)
 if not plain(guid) then guid=nil end
 if not forceRefresh and cell.auraUnit==unit and cell.auraGUID==guid then
  refreshAuraAvailability(cell)
  -- A restricted GUID can't tell us whether a roster token still represents
  -- the same player. Let Blizzard rerender it on its next visible update.
  if unit and not guid then refreshCellAuras(cell) end
  return
 end

 -- Native SetUnit doesn't rebuild the same token. Unsubscribe from the old
 -- scope and release its assignments before rebinding after a zone change.
 for _,container in ipairs(cell.auraContainers) do container:SetEnabled(false) end
 applyAuraVisibility(cell,false)
 local singleGroup=singleBuffGroupForUnit(unit)
 if unit~=cell.auraUnit or guid~=cell.auraGUID or singleGroup~=nil then
  cell.useSingleBuffGroup=singleGroup==true
 end
 if addon.ClearPriestCues then addon.ClearPriestCues(cell) end
 cell.auraUnit,cell.auraGUID=unit,guid
 if not unit then return end
 for _,container in ipairs(cell.auraContainers) do container:SetUnit(unit) end
 applyAuraVisibility(cell,true)
 for _,container in ipairs(cell.auraContainers) do container:SetEnabled(true) end
end

local function refreshRosterAuras(forceRefresh)
 for _,cell in ipairs(cells) do
  if cell:IsVisible() then bindAuraUnit(cell,cell.boundUnit,forceRefresh) end
 end
end

-- Keep a snapshot for clients that clear responses before READY_CHECK_FINISHED.
-- A new check owns a different table, so the last check's timer cannot clear it.
local readyCheck
local function refreshCenterStatus(cell,unit,useCache)
 if not addon.RefreshGroupIncomingStatus then return end
 local answer
 if readyCheck and unit and option('showGroupReadyCheck') then
  if not readyCheck.finished and not useCache then
   local status=GetReadyCheckStatus(unit)
   if plain(status) then answer=status end
   readyCheck[cell]=answer
  else
   answer=readyCheck[cell]
   if readyCheck.finished and answer=='waiting' then answer='notready' end
  end
 elseif readyCheck then
  readyCheck[cell]=nil
 end
 addon.RefreshGroupIncomingStatus(cell,unit,answer)
 if cell.cleanseNearCenter then refreshCleanseIcon(cell) end
end

local function connectedUnit(unit)
 if not unit then return end
 local exists=UnitExists(unit)
 if not plain(exists) or not exists then return end
 local connected=UnitIsConnected(unit)
 if plain(connected) and connected then return unit end
end

local function refreshCenterStatuses(useCache)
 for _,cell in ipairs(cells) do
  local unit=cell.boundUnit
  if cell:IsVisible() then
   refreshCenterStatus(cell,connectedUnit(unit),useCache)
  end
 end
end

local function finishReadyCheck()
 local check=readyCheck
 if not check or check.finished then return end
 check.finished=true
 refreshCenterStatuses()
 C_Timer.After(5,function()
  if readyCheck~=check then return end
  readyCheck=nil
  refreshCenterStatuses()
 end)
end

local function refreshHealth(cell,unit,useCache)
 local connected=UnitIsConnected(unit)
 if connected and not UnitIsDeadOrGhost(unit) then
  -- The client handles these quantities even when they are protected.
  local maxHealth=UnitHealthMax(unit)
  cell.health:SetMinMaxValues(0,maxHealth)
  cell.health:SetValue(UnitHealth(unit))
  if addon.RefreshIncomingHealPrediction then addon.RefreshIncomingHealPrediction(cell.health,unit,maxHealth) end
  if addon.RefreshAbsorbPrediction then addon.RefreshAbsorbPrediction(cell.health,unit,maxHealth) end
  cell.state:SetFormattedText('%.0f%%',UnitHealthPercent(unit,true,CurveConstants.ScaleTo100))
 else
  cell.health:SetMinMaxValues(0,1)
  cell.health:SetValue(0)
  if addon.RefreshIncomingHealPrediction then addon.RefreshIncomingHealPrediction(cell.health,nil) end
  if addon.RefreshAbsorbPrediction then addon.RefreshAbsorbPrediction(cell.health,nil) end
  cell.state:SetText(connected and 'Dead' or 'Offline')
 end
 refreshCenterStatus(cell,connected and unit or nil,useCache)
end

local function rangeValue(cell,normal,distant)
 local inRange,checked=cell.inRange,cell.rangeChecked
 local knownRange,knownCheck=plain(inRange),plain(checked)
 if (knownCheck and checked~=true) or (knownRange and inRange~=false) then return normal end
 if knownRange and knownCheck then return distant end

 -- Both results can be secret. Keep the checked AND out-of-range decision
 -- in the client, and pass the selected values directly to the visual APIs.
 local selectValue=C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean
 if not selectValue then return normal end
 if not knownRange then distant=selectValue(inRange,normal,distant) end
 if not knownCheck then return selectValue(checked,distant,normal) end
 return distant
end

local function setRangeBarColor(cell,bar,color)
 bar:SetStatusBarColor(rangeValue(cell,color.r,outOfRangeGray),
  rangeValue(cell,color.g,outOfRangeGray),rangeValue(cell,color.b,outOfRangeGray))
end

local function updateRangeAppearance(cell)
 cell.visual:SetAlpha(rangeValue(cell,1,outOfRangeAlpha))
 setRangeBarColor(cell,cell.health,cell.healthColor)
 setRangeBarColor(cell,cell.power,cell.powerColor)
 cell.cleanse:SetAlpha(rangeValue(cell,1,0))
end

local function refreshPower(cell,unit)
 cell.power:SetMinMaxValues(0,UnitPowerMax(unit))
 cell.power:SetValue(UnitPower(unit))
 local _,powerType=UnitPowerType(unit)
 local color=plain(powerType) and PowerBarColor[powerType]
 if color and color~=cell.powerColor then
  cell.powerColor=color
  setRangeBarColor(cell,cell.power,color)
 end
end

local function refreshRoleIcon(cell,unit)
 local enabled=option('showGroupRoles') and UnitGroupRolesAssigned~=nil
 -- A pooled cell may have been hidden when this setting changed.
 local right=enabled and -cell.roleSize-6 or -5
 if addon.GroupPriestCues then right=addon.GroupPriestCues(cell,unit,right) end
 if cell.roleNameRight~=right then
  cell.roleNameRight=right
  cell.nameText:SetPoint('TOPRIGHT',right,-3)
 end
 if not enabled then
  cell.role:Hide()
  return
 end
 local role=UnitGroupRolesAssigned(unit)
 if not plain(role) then
  local displayRole=UnitFrameUtil and UnitFrameUtil.UpdateUnitFrameRoleIcon
  local editor=EditModeManagerFrame
  if displayRole and not (editor and editor.IsEditModeActive and editor:IsEditModeActive()) then
   -- The native renderer consumes an opaque role without exposing it to Lua.
   local display=cell.roleDisplay
   display.unit=unit
   displayRole(display)
   cell.roleAtlas=nil
  else
   cell.role:Hide()
  end
  return
 end
 local atlas=roleAtlases[role]
 if atlas and atlas~=cell.roleAtlas then
  cell.role:SetWidth(cell.roleSize)
  cell.role:SetAtlas(atlas,false)
  cell.roleAtlas=atlas
 end
 cell.role:SetShown(atlas~=nil)
end

local function refreshLeaderIcon(cell,unit)
 if not cell.leaderIcon then return end
 local left=addon.RefreshGroupLeaderIcon(cell.leaderIcon,unit) and cell.roleSize+8 or 5
 if cell.leaderNameLeft~=left then
  cell.leaderNameLeft=left
  cell.nameText:SetPoint('TOPLEFT',left,-3)
 end
end

local function refreshTargetGlow(cell,unit)
 local glow=cell.targetGlow
 if unit and cell:IsVisible() then
  local checked,selected=pcall(UnitIsUnit,unit,'target')
  if checked then
   if plain(selected) then
    glow:SetAlpha(selected==true and 1 or 0)
    return
   elseif glow.SetAlphaFromBoolean then
    -- A combat identity match can be opaque to Lua.
    glow:SetAlphaFromBoolean(selected,1,0)
    return
   end
  end
 end
 glow:SetAlpha(0)
end

local function refreshIdentity(cell,unit)
 cell.nameText:SetText(UnitName(unit))
 cell.healthColor=addon.GetUnitClassColor(unit) or defaultHealthColor
 cell.health:GetStatusBarTexture():SetAlpha((addon.OptionValue('groupHealthBrightness') or 72)/100)
 refreshRoleIcon(cell,unit)
 refreshLeaderIcon(cell,unit)
 refreshTargetGlow(cell,unit)

 if option('highlightSelf') then
  local isSelf=UnitIsUnit(unit,'player')
  if plain(isSelf) then cell.selfOutline:SetAlpha(isSelf and 1 or 0)
  else cell.selfOutline:SetAlphaFromBoolean(isSelf,1,0) end
 else
  cell.selfOutline:SetAlpha(0)
 end
end

local function refreshRange(cell,unit)
 cell.inRange,cell.rangeChecked=UnitInRange(unit)
 updateRangeAppearance(cell)
 refreshAuraAvailability(cell)
end

local function clearCellIndicators(cell)
 if addon.ClearPriestCues then addon.ClearPriestCues(cell) end
 cell.inRange,cell.rangeChecked=nil,nil
 cell.healthColor,cell.powerColor=defaultHealthColor,defaultPowerColor
 updateRangeAppearance(cell)
 cell.role:Hide()
 refreshLeaderIcon(cell,nil)
 refreshTargetGlow(cell,nil)
 if addon.RefreshIncomingHealPrediction then addon.RefreshIncomingHealPrediction(cell.health,nil) end
 if addon.RefreshAbsorbPrediction then addon.RefreshAbsorbPrediction(cell.health,nil) end
 refreshCenterStatus(cell,nil)
end

local function refreshCell(cell,kind)
 local unit=cell.boundUnit
 if not unit or not UnitExists(unit) then
  clearCellIndicators(cell)
  return
 end
 if kind=='auraAvailability' then
  refreshAuraAvailability(cell)
  return
 end
 if not kind or kind=='identity' then refreshIdentity(cell,unit) end
 if not kind or kind=='health' or kind=='identity' then refreshHealth(cell,unit,kind=='health') end
 if kind=='prediction' and addon.RefreshIncomingHealPrediction then
  addon.RefreshIncomingHealPrediction(cell.health,UnitIsConnected(unit) and unit or nil)
 end
 if kind=='absorb' and addon.RefreshAbsorbPrediction then
  addon.RefreshAbsorbPrediction(cell.health,UnitIsConnected(unit) and unit or nil)
 end
 if not kind or kind=='power' then refreshPower(cell,unit) end
 if not kind or kind=='range' or kind=='identity' then refreshRange(cell,unit) end
end

local function bindCell(cell,unit)
 local previous=cell.boundUnit
 if previous and cellsByUnit[previous]==cell then cellsByUnit[previous]=nil end
 if not plain(unit) or type(unit)~='string' then
  cell.boundUnit=nil
  bindAuraUnit(cell,nil)
  clearCellIndicators(cell)
  return
 end
 if previous~=unit then
  cell.powerColor=defaultPowerColor
  if readyCheck then readyCheck[cell]=nil end
 end
 cell.boundUnit=unit
 cellsByUnit[unit]=cell
 bindAuraUnit(cell,unit)
 refreshCell(cell)
end

local function decorateCell(cell,small)
 cell:SetSize(60,30)
 cell:SetAttribute('*type1','target')
 cell:SetAttribute('*type2','togglemenu')
 cell:RegisterForClicks('AnyUp')
 cell:Hide()

 local visual=CreateFrame('Frame',nil,cell)
 visual:SetAllPoints()
 cell.visual=visual

 cell.health,cell.power=addon.CreateGroupBars(visual)
 cell.healthColor,cell.powerColor=defaultHealthColor,defaultPowerColor
 setRangeBarColor(cell,cell.health,cell.healthColor)
 if addon.InitializeIncomingHealPrediction then addon.InitializeIncomingHealPrediction(cell.health) end
 if addon.InitializeAbsorbPrediction then addon.InitializeAbsorbPrediction(cell.health) end
 if addon.InitializeGroupIncomingStatus then addon.InitializeGroupIncomingStatus(cell,small and 18 or 22) end
 setRangeBarColor(cell,cell.power,cell.powerColor)

 local text=CreateFrame('Frame',nil,visual)
 text:SetAllPoints()
 text:SetFrameLevel(visual:GetFrameLevel()+6)
 cell.nameText=font(text,small and 10 or 12)
 cell.nameText:SetPoint('TOPLEFT',5,-3)
 local roleSize=small and 11 or 13
 cell.roleSize=roleSize
 if addon.CreateGroupLeaderIcon then cell.leaderIcon=addon.CreateGroupLeaderIcon(text,roleSize,5,-3) end
 cell.nameText:SetJustifyH('LEFT')
 cell.role=text:CreateTexture(nil,'OVERLAY')
 cell.role:SetSize(roleSize,roleSize)
 cell.role:SetPoint('TOPRIGHT',-4,-3)
 cell.role:Hide()
 cell.roleDisplay={roleIcon=cell.role,optionTable=roleDisplayOptions}
 cell.state=font(text,small and 9 or 10)
 cell.state:SetPoint('BOTTOMRIGHT',-4,groupHealthBottom+2)

 cell.selfOutline=CreateFrame('Frame',nil,visual)
 cell.selfOutline:SetAllPoints()
 cell.selfOutline:SetFrameLevel(text:GetFrameLevel()+1)
 cell.selfBorder={
  addon.CreateRoundedBarOutline(cell.selfOutline,cell.health),
  addon.CreateRoundedBarOutline(cell.selfOutline,cell.power),
 }
 cell.selfOutline:SetAlpha(0)

 local glow=text:CreateTexture(nil,'BACKGROUND')
 glow:SetTexture(targetHalo)
 glow:SetVertexColor(1,.76,.28,.85)
 glow:SetPoint('TOPLEFT',visual,'TOPLEFT',-2,3)
 glow:SetPoint('BOTTOMRIGHT',visual,'BOTTOMRIGHT',2,-3)
 glow:SetAlpha(0)
 cell.targetGlow=glow

 createCleanseTint(cell,visual)
 createAuraIcons(cell,visual,small)
 cell.auraContainers={cell.buffs,cell.debuffs,cell.cleanse}
 cell:HookScript('OnAttributeChanged',function(self,key,value)
  if key=='unit' then bindCell(self,value) end
 end)
 cell:HookScript('OnShow',function(self)
  local unit=self:GetAttribute('unit')
  if plain(unit) and unit~=self.boundUnit then bindCell(self,unit);return end
  bindAuraUnit(self,self.boundUnit)
  refreshCell(self)
 end)
 cell:HookScript('OnHide',function(self)
  refreshTargetGlow(self,nil)
  refreshCenterStatus(self,nil)
  bindAuraUnit(self,nil)
 end)
 cell:HookScript('OnEnter',function(self)
  if self.boundUnit and not (InCombatLockdown() and option('combatHideTooltips')) then
   GameTooltip:SetOwner(self,'ANCHOR_RIGHT')
   GameTooltip:SetUnit(self.boundUnit)
  end
 end)
 cell:HookScript('OnLeave',function(self)
  if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
 end)

 cells[#cells+1]=cell
end

local function createHeader(kind)
 local raid=kind=='raid'
 local name=raid and 'DakUF_RaidHeader' or 'DakUF_PartyHeader'
 -- A header shown while UIParent is still hidden can miss its first OnShow.
 -- Keep the same named frame for the next attempt and decorate only a full pool.
 local header=pendingHeaders[kind] or CreateFrame('Frame',name,UIParent,'SecureGroupHeaderTemplate')
 pendingHeaders[kind]=header
 header:SetPoint('TOPLEFT',UIParent,'TOPLEFT',50,-260)
 header:SetAttribute('_ignore',true)
 header:SetAttribute('template','SecureUnitButtonTemplate')
 header:SetAttribute('showRaid',raid)
 header:SetAttribute('showParty',not raid)
 header:SetAttribute('showPlayer',not raid)
 header:SetAttribute('point','TOP')
 header:SetAttribute('yOffset',-3)
 header:SetAttribute('columnAnchorPoint','LEFT')
 header:SetAttribute('columnSpacing',4)
 header:SetAttribute('sortMethod','INDEX')
 header:SetAttribute('unitsPerColumn',5)
 header:SetAttribute('maxColumns',raid and 8 or 1)
 if raid then
  header:SetAttribute('groupBy','GROUP')
  header:SetAttribute('groupingOrder','1,2,3,4,5,6,7,8')
 end

 -- Ask the native header for its entire capacity before the first roster
 -- change. Negative sorted indices seed empty slots as well as real units.
 local count=raid and 40 or 5
 header:SetAttribute('startingIndex',1-count)
 header:SetAttribute('_ignore',nil)
 header:Show()
 header:Hide()
 header:SetAttribute('startingIndex',1)
 local buttons={}
 for index=1,count do
  buttons[index]=header:GetAttribute('child'..index)
  if not buttons[index] then return end
 end
 for _,cell in ipairs(buttons) do
  cell:Hide()
  cell:ClearAllPoints()
  cell:SetAttribute('unit',nil)
  if not cell.dakDecorated then
   decorateCell(cell,raid)
   cell.dakDecorated=true
  end
 end
 header.dakButtons=buttons
 pendingHeaders[kind]=nil
 headers[kind]=header
 if addon.BindLayoutLayer then addon.BindLayoutLayer(kind,header) end
end

local function clamp(value,low,high)
 return math.max(low,math.min(high,math.floor(value+.5)))
end

local function finite(value)
 return plain(value) and type(value)=='number' and value==value and math.abs(value)<math.huge
end

local function inBattleground()
 local active=C_PvP and C_PvP.IsBattleground and C_PvP.IsBattleground()
 if plain(active) and active then return true end
 local getZone=IsInInstance or GetInstanceInfo
 if getZone then
  local _,kind=getZone()
  return plain(kind) and kind=='pvp'
 end
 return false
end

-- A queued home party can still exist when the instance raid arrives.
function addon.InGroupRaid()
 if instanceCategory and IsInRaid(instanceCategory) or IsInRaid() then return true end
 if inBattleground() then
  local exists=UnitExists('raid1')
  return plain(exists) and exists
 end
 return false
end

local function currentGroup()
 if addon.InGroupRaid() then return 'raid' end
 if IsInGroup() then return 'party' end
end

local function raidCount()
 local count
 if instanceCategory and IsInRaid(instanceCategory) then count=GetNumGroupMembers(instanceCategory)
 elseif addon.InGroupRaid() then count=GetNumGroupMembers() end
 return finite(count) and clamp(count,0,40) or 0
end

local function raidCapacity(count)
 local kind,limit,mapID
 if GetInstanceInfo then
  local _,instanceType,_,_,maximum,_,_,id=GetInstanceInfo()
  kind,limit,mapID=instanceType,maximum,id
 end
 if not plain(kind) then kind=nil end
 if kind=='pvp' or inBattleground() then
  local team=finite(mapID) and battlegroundCapacity[mapID]
  if not team and C_Map and C_Map.GetBestMapForUnit then
   local uiMap=C_Map.GetBestMapForUnit('player')
   if finite(uiMap) then team=battlegroundUIMaps[uiMap] end
  end
  -- While zoning, a roster update can temporarily omit both identifiers.
  lastTeamSize=team or lastTeamSize
  if lastTeamSize then count=lastTeamSize
  elseif finite(limit) and limit>0 then count=limit end
 elseif kind=='raid' and finite(limit) and limit>0 then
  count=limit
 end
 if count<=10 then return 10 end
 if count<=20 then return 20 end
 return 40
end

function addon.GetRaidLayoutCapacity()
 return raidCapacity(raidCount())
end

local function raidDimension(key,dimension,automatic,compact)
 local options=DakUnitFramesDB and DakUnitFramesDB.options
 local configured=options and options[key..'Cell'..dimension]
 if finite(configured) and configured>=0 then return configured end
 local legacyKey='raidCell'..dimension
 local legacy=options and options[legacyKey]
 if not finite(legacy) then legacy=addon.OptionValue(legacyKey) end
 if not finite(legacy) or legacy<=0 then return 0 end
 -- A legacy small-raid size must not expand an unconfigured 40-player grid.
 return compact and math.min(legacy,automatic) or legacy
end

function addon.GetGroupLayout(kind,preview)
 local width,height=UIParent:GetWidth(),UIParent:GetHeight()
 local raid=kind=='raid'
 local key=kind
 local columns,rows,count=1,5,5
 local layoutColumns,layoutRows=1,5
 local w,h,widthValue,heightValue
 if raid then
  count=raidCount()
  local capacity
  if preview==10 or preview==20 or preview==40 then
   capacity=preview
  else
   capacity=preview and count==0 and 20 or raidCapacity(count)
  end
  key='raid'..capacity
  count=preview and capacity or math.max(1,count)
  columns,rows=math.ceil(count/5),math.min(count,5)
  -- Clamp against the full selected grid so the anchor does not move as
  -- members join, while reporting the footprint actually visible.
  layoutColumns=math.max(capacity/5,columns)
  local extra=8-layoutColumns
  w=clamp(width*(.057+.005*extra),56,103+7*extra)
  h=clamp(height*(.041+.002*extra),30,43+1.6*extra)
  widthValue=raidDimension(key,'Width',w,capacity==40)
  heightValue=raidDimension(key,'Height',h,capacity==40)
 else
  w=clamp(width*.10,122,196)
  h=clamp(height*.051,34,52)
  widthValue=addon.OptionValue('partyCellWidth') or 0
  heightValue=addon.OptionValue('partyCellHeight') or 0
 end
 if widthValue>0 then w=clamp(widthValue,raid and 48 or 100,raid and 160 or 300) end
 if heightValue>0 then h=clamp(heightValue,raid and 24 or 28,raid and 80 or 100) end
 w=math.min(w,math.max(24,math.floor((width-24-(layoutColumns-1)*4)/layoutColumns)))
 h=math.min(h,math.max(20,math.floor((height-24-(layoutRows-1)*3)/layoutRows)))
 local left=clamp(width*.065,30,155)
 local top=clamp(height*(raid and .34 or .28),100,405)
 local columnHeight=layoutRows*h+(layoutRows-1)*3
 top=math.max(12,math.min(top,math.floor(height*.59-columnHeight)))
 local positions=DakUnitFramesDB and DakUnitFramesDB.groupPositions
 local saved=positions and (positions[key] or raid and positions.raid)
 if saved and finite(saved[1]) and finite(saved[2]) then left,top=saved[1],saved[2] end
 local gridWidth=layoutColumns*w+(layoutColumns-1)*4
 left=clamp(left,8,math.max(8,width-gridWidth-8))
 top=clamp(top,8,math.max(8,height-columnHeight-8))
 return w,h,left,top,columns,rows,count
end

local function leaveButtonsShown()
 local leaveParty=CompactRaidFrameManagerLeavePartyButton
 local leaveInstance=CompactRaidFrameManagerLeaveInstanceGroupButton
 return (leaveParty and leaveParty:IsShown()) or (leaveInstance and leaveInstance:IsShown()) or false
end

local function showGroupToolsPanel(shown)
 groupTools.open=shown
 if shown then
  groupTools.manager.displayFrame:Show()
  if groupTools.bottom then groupTools.manager.BottomButtons:SetShown(leaveButtonsShown()) end
 end
 groupToolsPanel:SetShown(shown)
 groupToolsButton:SetBackdropColor(.066667,.094118,.133333,shown and 1 or .92)
 tintBorder(groupToolsButton.edges,.38,.47,.57,shown and 1 or .8)
end

local function createGroupToolsButton()
 local button=CreateFrame('Button','DakUIGroupToolsButton',UIParent,'BackdropTemplate')
 button:SetFrameStrata('MEDIUM')
 button:SetSize(54,22)
 button:SetBackdrop({bgFile=white})
 button.edges=makeBorder(button,.38,.47,.57,.8)
 local label=addon.NewUIFontString(button,'OVERLAY',nil,12)
 label:SetPoint('CENTER')
 label:SetText('Group')
 label:SetTextColor(.91,.94,.99)
 button:SetScript('OnClick',function()
  if groupTools and not InCombatLockdown() then showGroupToolsPanel(not groupTools.open) end
 end)
 button:SetScript('OnEnter',function(self)
  GameTooltip:SetOwner(self,'ANCHOR_RIGHT')
  GameTooltip:SetText('Group tools')
  if InCombatLockdown() then
   GameTooltip:AddLine('Open or close after combat.',.75,.80,.88,true)
  end
  GameTooltip:Show()
 end)
 button:SetScript('OnLeave',function(self)
  if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
 end)
 return button
end

local function createGroupToolsSkin(display)
 local bg=display:CreateTexture(nil,'BACKGROUND',nil,-7)
 bg:SetAllPoints()
 bg:SetColorTexture(.066667,.094118,.133333,.97)
 local edges=makeBorder(display,.38,.47,.57,1)
 local note=addon.NewUIFontString(display,'OVERLAY',nil,10)
 note:SetPoint('BOTTOMLEFT',10,8)
 note:SetText('Frame settings apply to Blizzard.')
 note:SetTextColor(.70,.77,.85)
 local close=CreateFrame('Button',nil,display)
 close:SetSize(20,20)
 close:SetPoint('BOTTOMRIGHT',-6,4)
 local label=font(close,13)
 label:SetPoint('CENTER')
 label:SetText('×')
 label:SetTextColor(.91,.94,.99)
 close:SetScript('OnClick',function()
  if groupTools and not InCombatLockdown() then showGroupToolsPanel(false) end
 end)
 return {display=display,bg=bg,edges=edges,note=note,close=close}
end

local function activateGroupTools(manager)
 local display=manager.displayFrame
 local saved={manager=manager,parent=display:GetParent(),displayShown=display:IsShown(),strata=display:GetFrameStrata(),
  clamped=display:IsClampedToScreen(),mouse=display:IsMouseEnabled(),
  managerMouse=manager:IsMouseEnabled(),width=display:GetWidth(),height=display:GetHeight(),points={},
  artwork=manager:IsDrawLayerEnabled('ARTWORK'),parked={}}
 for index=1,display:GetNumPoints() do saved.points[index]={display:GetPoint(index)} end
 if not groupToolsParking then
  groupToolsParking=CreateFrame('Frame',nil,UIParent)
  groupToolsParking:Hide()
 end
 if not groupToolsPanel or groupToolsPanel:GetParent()~=manager then
  groupToolsPanel=CreateFrame('Frame',nil,manager)
  groupToolsPanel:SetFrameStrata('DIALOG')
  groupToolsPanel:SetClampedToScreen(true)
  groupToolsPanel:Hide()
 end
 -- Native expand and gamepad paths can Show these again, including in combat.
 -- Their hidden ancestor keeps the edge clear without fighting those calls.
 for _,key in ipairs({'toggleButton','toggleButtonForward','toggleButtonBack','GamepadInputIcon',
    'FrameGlow','LeftJumpHint','RightJumpHint','FocusJumpHint'}) do
  local frame=manager[key]
  if (type(frame)=='table' or type(frame)=='userdata') and frame.SetParent then
   saved.parked[frame]=frame:GetParent()
   frame:SetParent(groupToolsParking)
  end
 end
 groupTools=saved
 -- Manager artwork includes its background and the Mainline divider pools.
 -- Keep its unit-frame container and original visibility completely native.
 manager:DisableDrawLayer('ARTWORK')
 manager:EnableMouse(false)
 display:SetParent(groupToolsPanel)
 display:ClearAllPoints()
 display:SetAllPoints(groupToolsPanel)
 display:SetFrameStrata('DIALOG')
 display:SetClampedToScreen(false)
 display:EnableMouse(true)
 local bottom=manager.BottomButtons
 if (type(bottom)=='table' or type(bottom)=='userdata') and bottom.SetParent then
  saved.bottom={parent=bottom:GetParent(),strata=bottom:GetFrameStrata(),shown=bottom:IsShown()}
  bottom:SetParent(groupToolsPanel)
  bottom:SetFrameStrata('DIALOG')
 end
 if not groupToolsSkin or groupToolsSkin.display~=display then groupToolsSkin=createGroupToolsSkin(display) end
 for _,edge in ipairs(groupToolsSkin.edges) do edge:Show() end
 groupToolsSkin.bg:Show()
 groupToolsSkin.note:Show()
 groupToolsSkin.close:Show()
 showGroupToolsPanel(false)
end

local function restoreGroupTools()
 if not groupTools then return end
 local saved=groupTools
 groupTools=nil
 local manager=saved.manager
 local display=manager.displayFrame
 groupToolsPanel:Hide()
 for frame,parent in pairs(saved.parked) do frame:SetParent(parent) end
 if saved.artwork then manager:EnableDrawLayer('ARTWORK') end
 display:SetParent(saved.parent)
 display:ClearAllPoints()
 display:SetSize(saved.width,saved.height)
 for _,point in ipairs(saved.points) do display:SetPoint(unpack(point)) end
 if #saved.points==0 then display:SetAllPoints(manager) end
 display:SetFrameStrata(saved.strata)
 display:SetClampedToScreen(saved.clamped)
 display:EnableMouse(saved.mouse)
 local displayShown=saved.displayShown
 if type(manager.collapsed)=='boolean' then displayShown=not manager.collapsed end
 display:SetShown(displayShown)
 manager:EnableMouse(saved.managerMouse)
 if saved.bottom then
  local bottom=manager.BottomButtons
  bottom:SetParent(saved.bottom.parent)
  bottom:SetFrameStrata(saved.bottom.strata)
  local bottomShown=saved.bottom.shown
  if type(manager.collapsed)=='boolean' then bottomShown=displayShown and leaveButtonsShown() end
  bottom:SetShown(bottomShown)
 end
 for _,edge in ipairs(groupToolsSkin.edges) do edge:Hide() end
 groupToolsSkin.bg:Hide()
 groupToolsSkin.note:Hide()
 groupToolsSkin.close:Hide()
end

-- The driver can be registered before the secure header has received units.
-- Inspect actual buttons rather than assuming a visible header has a roster.
local function hasRaidUnit(header)
 if not (header and header.dakDriver and header:IsVisible()) then return false end
 for _,cell in ipairs(header.dakButtons) do
  if cell.boundUnit and cell:IsVisible() then
   local exists=UnitExists(cell.boundUnit)
   if plain(exists) and exists then return true end
  end
 end
 return false
end

function addon.RefreshGroupControls()
 if InCombatLockdown() then needsGroupTools=true; return end
 needsGroupTools=false
 local manager=CompactRaidFrameManager
 local kind=currentGroup()
 local ready=kind and headers[kind] and headers[kind].dakDriver
 if kind=='raid' then ready=hasRaidUnit(headers.raid) end
 local gamepad=InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
 if gamepad or option('groupBlizzardControls') or not (ready and manager and manager.displayFrame
    and (manager.toggleButton or (manager.toggleButtonForward and manager.toggleButtonBack)))
  or (manager.IsForbidden and manager:IsForbidden()) then
  restoreGroupTools()
  if groupToolsButton then groupToolsButton:Hide() end
  return
 end

 if not groupToolsButton then groupToolsButton=createGroupToolsButton() end
 if groupTools and groupTools.manager~=manager then restoreGroupTools() end
 if not groupTools then activateGroupTools(manager) end
 if observedManager~=manager then
  observedManager=manager
  local function refresh(self)
   if observedManager==self and groupTools then addon.RefreshGroupControls() end
  end
  manager:HookScript('OnShow',refresh)
  manager:HookScript('OnHide',refresh)
  manager:HookScript('OnSizeChanged',refresh)
  manager.displayFrame:HookScript('OnHide',function(display)
   if groupTools and groupTools.manager==manager and groupTools.open and not display:IsShown() then
    if InCombatLockdown() then needsGroupTools=true
    else showGroupToolsPanel(false) end
   end
  end)
 end

 local w,h,left,top,columns,rows=addon.GetGroupLayout(kind)
 local screenWidth,screenHeight=UIParent:GetSize()
 local right=left+columns*w+(columns-1)*4
 local buttonX,buttonY=left,top-26
 if buttonY<4 then
  if right+62<=screenWidth then buttonX,buttonY=right+4,top
  elseif left>=62 then buttonX,buttonY=left-58,top
  else buttonY=math.min(top+rows*h+(rows-1)*3+4,screenHeight-26) end
 end
 groupToolsButton:ClearAllPoints()
 groupToolsButton:SetPoint('TOPLEFT',UIParent,'TOPLEFT',buttonX,-buttonY)

 local popupWidth,popupHeight=manager:GetWidth(),manager:GetHeight()+24
 local popupX=right+8
 if popupX+popupWidth+4>screenWidth then popupX=math.max(4,left-popupWidth-8) end
 local popupY=math.max(4,math.min(top,screenHeight-popupHeight-4))
 local placement=groupTools.placement
 if not placement or placement[1]~=popupX or placement[2]~=popupY
  or placement[3]~=popupWidth or placement[4]~=popupHeight then
  groupTools.placement={popupX,popupY,popupWidth,popupHeight}
  groupToolsPanel:ClearAllPoints()
  groupToolsPanel:SetPoint('TOPLEFT',UIParent,'TOPLEFT',popupX,-popupY)
  groupToolsPanel:SetSize(popupWidth,popupHeight)
 end
 local visible=manager:IsShown() and not layoutPreview
 if groupTools.open and (not visible or not manager.displayFrame:IsShown()
    or (groupTools.kind and groupTools.kind~=kind)) then showGroupToolsPanel(false) end
 groupTools.kind=kind
 groupToolsButton:SetShown(visible)
end

local function updateDisplay(cell,goldBorder)
 addon.SetRoundedBarOutline(cell.health,goldBorder and addon.RoundedBarGoldStroke or addon.RoundedBarStroke)
 if goldBorder then
  tintBorder(cell.selfBorder,1,.81,.26,1)
 else
  tintBorder(cell.selfBorder,.65,.83,1,1)
 end
 cell:SetAlpha((addon.OptionValue('groupFrameOpacity') or 100)/100)
 applyAuraVisibility(cell,cell.auraUnit~=nil)
end

local function applyLayout(geometryOnly)
 if InCombatLockdown() then needsLayout=true; return end
 needsLayout=false
 local goldBorder=option('groupGoldBorder')
 for kind,header in pairs(headers) do
  local raid=kind=='raid'
  local w,h,left,top=addon.GetGroupLayout(kind)
  local previous=header.dakGeometry
  if not geometryOnly or not previous or previous[1]~=w or previous[2]~=h or previous[3]~=left or previous[4]~=top then
   header:ClearAllPoints()
   header:SetPoint('TOPLEFT',UIParent,'TOPLEFT',left,-top)
   -- Both rows fit between the power strip and the names. Scale the parent
   -- containers so pooled Blizzard aura buttons keep their native layout.
   local baseIconSize=raid and 11 or 14
   local nameSpace=raid and 13 or 15
   local readout=raid and 28 or 34
   local iconRoom=w-readout-8
   local iconSize=math.max(1,math.min(baseIconSize,math.floor((h-nameSpace-groupHealthBottom-1)/2)))
   -- The dispel callout spans both aura rows just left of the health
   -- readout. Reserve the space once, so a combat change never moves a row.
   local cleanseSize=0
   if option('groupLargeDispelIcon') and not option('hideDispelTint') and iconRoom>=12 and iconSize>=2 then
    iconSize=math.min(iconSize,math.floor((iconRoom-3)/3))
    cleanseSize=iconSize*2+1
    iconRoom=iconRoom-cleanseSize-2
   end
   local auraScale=iconSize/baseIconSize
   local iconSpacing=2*auraScale
   local icons=math.max(0,math.floor((iconRoom+iconSpacing)/(iconSize+iconSpacing)))
   local buffSlots=math.min(icons,raid and raidBuffLimit or partyBuffLimit)
   local buffWidth=math.max(1,buffSlots*(iconSize+iconSpacing)-iconSpacing)
   local effects=option('hideGroupDebuffs') and 0 or math.min(2,icons)
   for _,cell in ipairs(header.dakButtons) do
    cell:SetSize(w,h)
    cell.cleanseSize,cell.cleanseRight=cleanseSize,-4-readout
    cell.cleanseNearCenter=cleanseSize>0 and w/2-readout-4-cleanseSize<(raid and 10 or 12)
    placeCleanseIcon(cell)
    cell.priestCellWidth=w
    if cell.boundUnit and addon.GroupPriestCues then refreshRoleIcon(cell,cell.boundUnit) end
    -- Both buff groups share a one-row viewport. Native layout puts personal
    -- buffs first, and the fixed edge clips whole overflow icons.
    cell.buffClip:SetSize(buffWidth,iconSize)
    if cell.auraScale~=auraScale then
     cell.auraScale=auraScale
     cell.buffs:SetScale(auraScale)
     cell.debuffs:SetScale(auraScale)
     cell.debuffAnchor:ClearAllPoints()
     cell.debuffAnchor:SetPoint('BOTTOMLEFT',cell.visual,'BOTTOMLEFT',4,groupHealthBottom+1+iconSize)
    end
    cell.buffSlots,cell.debuffAuraSlots=buffSlots,effects
    updateDisplay(cell,goldBorder)
    cell.debuffs:SetAuraGroupMaxFrameCount('effects',effects)
    cell.buffs:SetAuraGroupMaxFrameCount('healer',buffSlots)
    cell.buffs:SetAuraGroupMaxFrameCount('own',buffSlots)
   end
   header:SetAttribute('_dakLayoutRevision',(header:GetAttribute('_dakLayoutRevision') or 0)+1)
   header.dakGeometry={w,h,left,top}
  end
 end
 if not geometryOnly then addon.RefreshGroupControls() end
end

local reconcileGroup
local function queueRosterCheck()
 if InCombatLockdown() then needsRoster=true;return end
 if pendingCheck or not (C_Timer and C_Timer.NewTimer) then return end
 pendingCheck=C_Timer.NewTimer(.35,function()
  pendingCheck=nil
  reconcileGroup()
 end)
end

local raidParents=setmetatable({}, {__mode='k'})
local function setRaidSuppression(frame,hide)
 if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
 local parent=frame:GetParent()
 if hide and parent~=hiddenDefaults then
  -- Edit Mode can restore a container after the roster events have finished.
  -- Schedule a check outside the native OnShow stack and only hook once.
  if not raidParents[frame] then frame:HookScript('OnShow',queueRosterCheck) end
  raidParents[frame]=parent or UIParent
  frame:SetParent(hiddenDefaults)
 elseif not hide and parent==hiddenDefaults and raidParents[frame] then
  frame:SetParent(raidParents[frame])
 end
end

local function suppressDefaults()
 if InCombatLockdown() then needsDefaultSuppression=true; return end
 needsDefaultSuppression=false
 if headers.party and headers.party.dakDriver and PartyFrame and PartyFrame:GetParent()~=hiddenDefaults then
  PartyFrame:SetParent(hiddenDefaults)
 end
 if headers.raid then
  local hide=option('raidFrames') and addon.InGroupRaid() and hasRaidUnit(headers.raid)
  local container=CompactRaidFrameManager and CompactRaidFrameManager.container
  setRaidSuppression(CompactRaidFrameContainer,hide)
  if container~=CompactRaidFrameContainer then setRaidSuppression(container,hide) end
 end
end

function addon.SetGroupLayoutPreview(active)
 layoutPreview=active
 for _,header in pairs(headers) do header:SetAlpha(active and 0 or 1) end
 addon.RefreshGroupControls()
end

function addon.ApplyGroupLayout()
 applyLayout()
end

function addon.RefreshGroupRaid()
 for _,cell in ipairs(cells) do
  if cell:IsVisible() then refreshCell(cell) end
 end
end

reconcileGroup=function()
 if InCombatLockdown() then needsRoster=true;return end
 needsRoster=false
 local kind=currentGroup()
 if kind and not option(kind..'Frames') then kind=nil end

 -- Reuse the secure pools. A zone change can leave the old driver visible
 -- until Blizzard's next state tick, or interrupt setup before registration.
 for key,header in pairs(headers) do
  if key~=kind and header:IsVisible() then
   header:Hide()
   for _,cell in ipairs(header.dakButtons) do
    if cell.boundUnit then refreshLeaderIcon(cell,nil) end
   end
  end
 end
 if kind and not headers[kind] then createHeader(kind) end
 local header=headers[kind]
 if header then
  applyLayout(not needsLayout)
  if not header.dakDriver then
   header:SetAlpha(layoutPreview and 0 or 1)
   local visibility=kind=='raid' and '[@raid1,exists][group:raid] show; hide'
    or '[@raid1,exists][group:raid] hide; [group:party] show; hide'
   RegisterStateDriver(header,'visibility',visibility)
   header.dakDriver=true
  end
  if kind=='raid' and not hasRaidUnit(header) then
   local exists=UnitExists('raid1')
   if plain(exists) and exists then
    -- OnShow asks the native secure header to bind the roster. Never
    -- manufacture raid tokens or assign protected buttons from addon code.
    if header:IsVisible() then header:Hide() end
    header:Show()
   end
  elseif kind=='party' and not header:IsVisible() then
   header:Show()
  end
 end
 suppressDefaults()
 addon.RefreshGroupControls()
end

local function initializeCurrentGroup(afterLoad)
 -- Recheck after native roster and layout callbacks, once per burst.
 if afterLoad or inBattleground() then queueRosterCheck() end
 reconcileGroup()
end

function addon.InitializeGroupRaid()
 if hiddenDefaults or not (option('partyFrames') or option('raidFrames')) then return end
 hiddenDefaults=CreateFrame('Frame',nil,UIParent)
 hiddenDefaults:Hide()
 local events=CreateFrame('Frame')
 if GetReadyCheckStatus then
  events:RegisterEvent('READY_CHECK')
  events:RegisterEvent('READY_CHECK_CONFIRM')
  events:RegisterEvent('READY_CHECK_FINISHED')
 end
 for event in pairs(unitEvents) do events:RegisterEvent(event) end
 for event in pairs(layoutEvents) do events:RegisterEvent(event) end
 for _,event in ipairs({
  'GROUP_ROSTER_UPDATE','PARTY_LEADER_CHANGED','PLAYER_ROLES_ASSIGNED','PLAYER_TARGET_CHANGED',
  'SPELLS_CHANGED','PLAYER_LEAVING_WORLD',
  'INCOMING_RESURRECT_CHANGED','INCOMING_SUMMON_CHANGED',
  'PLAYER_TALENT_UPDATE','ADDON_LOADED','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED','GAME_PAD_ACTIVE_CHANGED',
 }) do events:RegisterEvent(event) end
 events:SetScript('OnEvent',function(_,event,unit)
  if event=='PLAYER_REGEN_DISABLED' or event=='PLAYER_REGEN_ENABLED'
    or event=='SPELLS_CHANGED' or event=='PLAYER_TALENT_UPDATE' then
   -- Restricted spell matching and dispel eligibility may change without UNIT_AURA.
   for _,cell in ipairs(cells) do
    local state=cell.priestCues
    if state and state.unit and cell:IsVisible() then state.container:UpdateAllAuras() end
   end
  end
  local updateKind=unitEvents[event]
  if updateKind then
   if updateKind=='range' and not plain(unit) then
    for _,candidate in pairs(cellsByUnit) do
     if candidate:IsVisible() then refreshCell(candidate,'range') end
    end
    return
   end
   local cell=plain(unit) and cellsByUnit[unit]
   if (not cell or not cell:IsVisible()) and updateKind=='absorb' and plain(unit) and (unit=='player' or unit=='target') then
    for boundUnit,candidate in pairs(cellsByUnit) do
     if candidate:IsVisible() then
      local same=UnitIsUnit(unit,boundUnit)
      if plain(same) and same then cell=candidate;break end
     end
    end
   end
   if cell and cell:IsVisible() then refreshCell(cell,updateKind) end
  elseif event=='READY_CHECK' then
   readyCheck={}
   refreshCenterStatuses()
  elseif event=='READY_CHECK_CONFIRM' then
   if readyCheck and not readyCheck.finished then
    local cell=plain(unit) and cellsByUnit[unit]
    if cell and cell:IsVisible() then
     refreshCenterStatus(cell,connectedUnit(unit))
    else
     -- A raid confirmation can arrive as a party or player alias.
     refreshCenterStatuses()
    end
   end
  elseif event=='READY_CHECK_FINISHED' then
   finishReadyCheck()
  elseif event=='INCOMING_RESURRECT_CHANGED' or event=='INCOMING_SUMMON_CHANGED' then
   refreshCenterStatuses(true)
  elseif event=='PARTY_LEADER_CHANGED' then
   for _,cell in pairs(cellsByUnit) do
    if cell:IsVisible() then refreshLeaderIcon(cell,cell.boundUnit) end
   end
  elseif event=='PLAYER_TARGET_CHANGED' then
   for _,cell in ipairs(cells) do
    if cell:IsVisible() then refreshTargetGlow(cell,cell.boundUnit) end
   end
  elseif event=='ADDON_LOADED' then
   suppressDefaults()
   addon.RefreshGroupControls()
  elseif event=='GAME_PAD_ACTIVE_CHANGED' then
   addon.RefreshGroupControls()
  elseif event=='PLAYER_LEAVING_WORLD' then
   if pendingCheck then pendingCheck:Cancel(); pendingCheck=nil end
   lastTeamSize=nil
   readyCheck=nil
   refreshCenterStatuses()
   for _,cell in ipairs(cells) do
    refreshTargetGlow(cell,nil)
    bindAuraUnit(cell,nil)
   end
  elseif event=='PLAYER_REGEN_DISABLED' then
   if option('combatHideTooltips') then
    for _,cell in ipairs(cells) do
     if GameTooltip:IsOwned(cell) then
      GameTooltip:Hide()
      break
     end
    end
   end
  elseif event=='PLAYER_REGEN_ENABLED' then
   if needsRoster then initializeCurrentGroup() end
   if needsLayout then applyLayout() end
   if needsDefaultSuppression then suppressDefaults() end
   if needsGroupTools then addon.RefreshGroupControls() end
  elseif layoutEvents[event] then
   if event=='PLAYER_ENTERING_WORLD' then
    local remaining=GetReadyCheckStatus and GetReadyCheckTimeLeft and GetReadyCheckTimeLeft()
    readyCheck=plain(remaining) and type(remaining)=='number' and remaining>0 and {} or nil
    initializeCurrentGroup(true)
    refreshRosterAuras(true)
   elseif event=='DISPLAY_SIZE_CHANGED' or event=='UI_SCALE_CHANGED' then
    applyLayout()
   else
    initializeCurrentGroup(event~='UPDATE_BATTLEFIELD_STATUS')
   end
   addon.RefreshGroupRaid()
   if addon.RefreshGroupLayoutPreview then addon.RefreshGroupLayoutPreview() end
  elseif event=='SPELLS_CHANGED' or event=='PLAYER_TALENT_UPDATE' then
   for _,cell in ipairs(cells) do
    if cell.boundUnit and cell:IsVisible() then
     refreshCellAuras(cell)
    end
   end
  else
   if event=='GROUP_ROSTER_UPDATE' then
    -- The occupant of a raid token can change without a unit attribute change.
    if readyCheck and (readyCheck.finished or not IsInGroup()) then readyCheck=nil end
    initializeCurrentGroup()
    refreshRosterAuras(false)
    if addon.RefreshGroupLayoutPreview then addon.RefreshGroupLayoutPreview() end
   end
   addon.RefreshGroupRaid()
  end
 end)
 initializeCurrentGroup()
end
