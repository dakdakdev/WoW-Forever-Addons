local _, addon = ...

-- The native container matches and clears these slots, including restricted
-- auras. Never inspect a button's visibility, icon, spell ID or dispel type.
local definitions={
 magic={filter='HARMFUL|RAID',match={includeDispelTypes={Magic=true}}},
 disease={filter='HARMFUL|RAID',match={includeDispelTypes={Disease=true}}},
 soul={filter='HARMFUL',match={includeSpellIDs={[6788]=true}}},
 -- A helpful Magic effect is a candidate. Immunity, range and success are unknown.
 purge={filter='HELPFUL',match={includeDispelTypes={Magic=true}}},
}
local groupOrder={'magic','disease','soul'}
local unitOrder={'soul','purge'}

local function priest()
 return UnitClass and select(2,UnitClass('player'))=='PRIEST'
end

local function patch(button,w,h,layer,r,g,b)
 local t=button:CreateTexture(nil,layer)
 t:SetPoint('CENTER')
 t:SetSize(w,h)
 t:SetColorTexture(r,g,b,1)
end

local function decorate(button,key,size,anchor)
 -- A newly allocated slot has no match yet. The native owner shows it on assignment.
 button:Hide()
 button:SetSize(size,size)
 button:SetPoint('CENTER',anchor)
 button:EnableMouse(false)
 button:EnableMouseMotion(false)
 if key=='magic' then
  -- Nested strips form a diamond even on clients where texture rotation
  -- rotates only the sampling coordinates of a solid fill.
  for width=1,size,2 do
   local height=size+1-width
   patch(button,width,height,'BACKGROUND',0,0,0)
   if width>2 and height>2 then patch(button,width-2,height-2,'ARTWORK',1,.48,.83) end
  end
 elseif key=='disease' then
  patch(button,size,5,'BACKGROUND',0,0,0)
  patch(button,5,size,'BACKGROUND',0,0,0)
  patch(button,size-2,3,'ARTWORK',.25,1,.4)
  patch(button,3,size-2,'ARTWORK',.25,1,.4)
 else
  if key=='purge' then patch(button,size,size,'BACKGROUND',1,.76,.18)
  else patch(button,size,size,'BACKGROUND',.76,.58,1) end
  local icon=button:CreateTexture(nil,'ARTWORK')
  icon:SetPoint('TOPLEFT',1,-1)
  icon:SetPoint('BOTTOMRIGHT',-1,1)
  icon:SetTexCoord(.08,.92,.08,.92)
  button:SetIcon(icon)
 end
end

local function addSlot(state,key,size)
 local container=state.container
 -- Position a separate anchor so layout never needs to touch a live aura button.
 local anchor=CreateFrame('Frame',nil,container)
 anchor:SetSize(size,size)
 state[key]=anchor
 local def=definitions[key]
 container:AddAuraSlot(key,def.filter,{
  sortMethod=AuraContainerSortMethod.Default,candidateFilters=def.match,
  initializeFrame=function(button) decorate(button,key,size,anchor) end,
 })
 return anchor
end

local function disable(frame)
 local state=frame.priestCues
 if state and state.unit then
  state.container:SetEnabled(false)
  state.container:Hide()
  state.unit=nil
 end
end

local function ensure(frame,parent)
 if frame.priestCues then return frame.priestCues end
 local c=CreateFrame('AuraContainer',nil,parent,'CustomAuraContainerTemplate')
 c:SetEnabled(false)
 c:SetEditModePreviewEnabled(false)
 c:SetAllPoints(frame.health)
 c:SetFrameLevel(parent:GetFrameLevel()+8)
 c:EnableMouse(false)
 frame.priestCues={container=c}
 return frame.priestCues
end

local function bind(state,unit,order,enabled)
 local c=state.container
 if state.unit~=unit then
  c:SetEnabled(false)
  c:SetUnit(unit)
 end
 for _,key in ipairs(order) do
  local show=enabled[key]==true
  if state[key] and c:IsAuraSlotEnabled(key)~=show then c:SetAuraSlotEnabled(key,show) end
 end
 if state.unit~=unit then
  state.unit=unit
  c:Show()
  c:SetEnabled(true)
 else
  -- A target/roster transition can reuse the same unit token.
  c:UpdateAllAuras()
 end
end

function addon.ClearPriestCues(frame)
 disable(frame)
end

-- Called only on roster, settings or identity refresh. Reserve fixed space
-- next to the role so names never jump as a debuff appears or expires.
function addon.GroupPriestCues(cell,unit,right)
 local shapes=addon.OptionEnabled('priestDispelShapes')
 local soul=addon.OptionEnabled('priestWeakenedSoul')
 if not (unit and (shapes or soul) and priest()) then disable(cell); return right end
 local size=cell.roleSize
 local mark=size-2
 local room=(cell.priestCellWidth or 60)+right-size-24
 shapes=shapes and room>=2*(mark+1)
 soul=soul and room>=(shapes and 2*(mark+1) or 0)+size+1
 if not (shapes or soul) then disable(cell); return right end
 local state=ensure(cell,cell.visual)
 local enabled={magic=shapes,disease=shapes,soul=soul}
 for _,key in ipairs(groupOrder) do
  if enabled[key] then
   local width=key=='soul' and size or mark
   local anchor=state[key] or addSlot(state,key,width)
   anchor:SetPoint('TOPRIGHT',cell.visual,'TOPRIGHT',right,-3-(size-width)/2)
   right=right-width-1
  end
 end
 bind(state,unit,groupOrder,enabled)
 return right
end

local function confirmed(value)
 return not (issecretvalue and issecretvalue(value)) and value==true
end

function addon.RefreshPriestCues(frame,unit)
 if not frame then return end
 local soul=addon.OptionEnabled('priestWeakenedSoul')
 local purge=addon.OptionEnabled('priestPurgeCue')
 if not ((soul or purge) and priest() and (unit=='player' or unit=='target')) then disable(frame); return end
 local key
 if soul and (unit=='player' or confirmed(UnitCanAssist('player',unit))) then key='soul'
 elseif purge and unit=='target' and confirmed(UnitCanAttack('player',unit)) then key='purge' end
 if not key then disable(frame); return end
 local state=ensure(frame,frame.health)
 local anchor=state[key] or addSlot(state,key,18)
 anchor:SetPoint('TOPRIGHT',frame.health,'TOPLEFT',-4,0)
 bind(state,unit,unitOrder,{[key]=true})
end
