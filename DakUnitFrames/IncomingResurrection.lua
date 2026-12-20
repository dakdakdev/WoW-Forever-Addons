local _, addon = ...

local resurrectionAtlas='RaidFrame-Icon-Rez'
local pendingSummonAtlas='RaidFrame-Icon-SummonPending'

local readyTextures={
 ready=READY_CHECK_READY_TEXTURE or 'Interface\\RaidFrame\\ReadyCheck-Ready',
 notready=READY_CHECK_NOT_READY_TEXTURE or 'Interface\\RaidFrame\\ReadyCheck-NotReady',
 waiting=READY_CHECK_WAITING_TEXTURE or 'Interface\\RaidFrame\\ReadyCheck-Waiting',
}

local function secret(value)
 return issecretvalue and issecretvalue(value)
end

local function createMarker(anchor,maxSize,parent)
 local marker=CreateFrame('Frame',nil,parent or anchor)
 marker:SetPoint('CENTER',anchor,'CENTER')
 marker:SetFrameLevel(anchor:GetFrameLevel()+4)
 marker:EnableMouse(false)
 local icon=marker:CreateTexture(nil,'OVERLAY')
 icon:SetAllPoints(marker)
 marker.icon=icon
 marker:Hide()

 local function resize(_,width,height)
  local size=math.max(8,math.min(maxSize or 24,width-8,height-4))
  marker:SetSize(size,size)
 end
 resize(anchor,anchor:GetWidth(),anchor:GetHeight())
 anchor:HookScript('OnSizeChanged',resize)
 return marker
end

local function showMarker(marker,atlas)
 if marker.atlas~=atlas then
  marker.icon:SetAtlas(atlas)
  marker.atlas=atlas
  marker.readyTexture=nil
 end
 marker:Show()
end

local function refreshResurrection(marker,unit)
 if not unit or not UnitHasIncomingResurrection
  or (addon.OptionEnabled and addon.OptionEnabled('hideIncomingResurrection')) then
  marker:Hide()
  return
 end

 local exists=UnitExists(unit)
 local dead=UnitIsDeadOrGhost(unit)
 if (not secret(exists) and not exists) or (not secret(dead) and not dead) then
  marker:Hide()
  return
 end

 local incoming=UnitHasIncomingResurrection(unit)
 if secret(incoming) then
  if marker.SetAlphaFromBoolean then
   marker:SetAlphaFromBoolean(incoming,1,0)
   showMarker(marker,resurrectionAtlas)
  else
   marker:Hide()
  end
 elseif incoming then
  marker:SetAlpha(1)
  showMarker(marker,resurrectionAtlas)
 else
  marker:Hide()
 end
end

function addon.InitializeIncomingResurrection(health,maxSize)
 if not UnitHasIncomingResurrection or health.incomingResurrection then return end
 health.incomingResurrection=createMarker(health,maxSize)
end

function addon.RefreshIncomingResurrection(health,unit)
 local marker=health.incomingResurrection
 if marker then refreshResurrection(marker,unit) end
end

function addon.InitializeGroupIncomingStatus(cell,maxSize)
 if cell.incomingStatus then return end
 -- Center on the full cell. Parenting to the button keeps the marker above
 -- the range fade while still applying the configured group-frame opacity.
 local marker=createMarker(cell.visual,maxSize,cell)
 marker:SetFrameLevel(cell.visual:GetFrameLevel()+10)
 cell.incomingStatus=marker
end

function addon.RefreshGroupIncomingStatus(cell,unit,readyStatus)
 local marker=cell.incomingStatus
 if not marker then return end
 -- Use one icon so a ready answer never draws on top of a summon or rez.
 local texture=readyTextures[readyStatus]
 if unit and texture then
  if marker.readyTexture~=texture then
   marker.icon:SetTexture(texture)
   marker.atlas=nil
   marker.readyTexture=texture
  end
  marker:SetAlpha(1)
  marker:Show()
  return
 end
 local summon=C_IncomingSummon and C_IncomingSummon.IncomingSummonStatus
 local pending=Enum and Enum.SummonStatus and Enum.SummonStatus.Pending
 if unit and summon and pending then
  local status=summon(unit)
  if not secret(status) and status==pending then
   marker:SetAlpha(1)
   showMarker(marker,pendingSummonAtlas)
   return
  end
 end
 refreshResurrection(marker,unit)
end
