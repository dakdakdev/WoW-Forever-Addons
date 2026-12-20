local _, addon = ...
local white='Interface\\Buttons\\WHITE8X8'

local function secret(value)
 return issecretvalue and issecretvalue(value)
end

local function positiveOrSecret(value)
 return secret(value) or (type(value)=='number' and value>0 and value<math.huge)
end

function addon.InitializeIncomingHealPrediction(health)
 if not UnitGetIncomingHeals then return end
 local clip=CreateFrame('Frame',nil,health)
 clip:SetAllPoints(health)
 clip:SetFrameLevel(health:GetFrameLevel()+1)
 clip:SetClipsChildren(true)

 local bar=CreateFrame('StatusBar',nil,clip)
 bar:EnableMouse(false)
 bar:SetPoint('LEFT',health:GetStatusBarTexture(),'RIGHT')
 bar:SetStatusBarTexture(white)
 bar:SetStatusBarColor(.20,.84,.48,.75)
 if health.mask then bar:GetStatusBarTexture():AddMaskTexture(health.mask) end
 bar:SetSize(health:GetSize())
 bar:Hide()
 health.incomingHealBar=bar
 health:HookScript('OnSizeChanged',function(_,width,height) bar:SetSize(width,height) end)
end

local function createAbsorbBadge(health,textLayer,name)
 local badge=CreateFrame('Frame',nil,textLayer)
 badge:SetHeight(15)
 local background=badge:CreateTexture(nil,'BACKGROUND')
 background:SetAllPoints()
 background:SetColorTexture(.12,.07,.23,.95)
 local caption=addon.NewUIFontString(badge,'OVERLAY',nil,11)
 caption:SetPoint('CENTER')
 caption:SetTextColor(.90,.83,1)
 badge:Hide()
 health.absorbPredictionBadge=badge
 health.absorbPredictionText=caption

 local number,rawAmount
 local function fitName()
  local available=health:GetWidth()-12-(health.nameLeftInset or 0)-(health.levelInset or 0)
  local reserved=0
  if badge:IsShown() and number then
   caption:SetText('Shield '..number)
   if caption:GetStringWidth()+15>available-42 then caption:SetText(number) end
   if caption:GetStringWidth()+15>available-32 and rawAmount>=1000 then
    local divisor,suffix=1000,'k'
    if rawAmount>=1000000 then divisor,suffix=1000000,'M' end
    if rawAmount>=1000000000 then divisor,suffix=1000000000,'B' end
    caption:SetText(('%.1f%s'):format(rawAmount/divisor,suffix))
   end
   badge:SetWidth(math.ceil(caption:GetStringWidth())+10)
   reserved=badge:GetWidth()+5
  end
  name:SetWidth(math.max(1,available-reserved))
 end
 health.UpdateAbsorbPredictionText=function(value)
  -- The native ribbon can use secret quantities, even when the exact
  -- amount (or whether it is zero) cannot be read for a caption.
  if secret(value) or not positiveOrSecret(value) then
   if badge:IsShown() then
    badge:Hide()
    fitName()
   end
   return
  end
  local amount=BreakUpLargeNumbers and BreakUpLargeNumbers(value) or ('%d'):format(value)
  if badge:IsShown() and amount==number then return end
  number,rawAmount=amount,value
  badge:Show()
  fitName()
 end
 local function layout(compact)
  local x=-6-(health.levelInset or 0)
  badge:ClearAllPoints()
  if compact then badge:SetPoint('BOTTOMRIGHT',health,'TOPRIGHT',x,2)
  else badge:SetPoint('TOPRIGHT',health,'TOPRIGHT',x,-4) end
  fitName()
 end
 health.FitAbsorbPredictionName=function() layout(health:GetHeight()<34) end
 return layout
end

function addon.InitializeAbsorbPrediction(health,textLayer,name)
 if not UnitGetTotalAbsorbs then return end

 -- A separate ribbon leaves the health fill readable and shows shields even
 -- when there is no missing health to fill.
 local bar=CreateFrame('StatusBar',nil,health)
 bar:EnableMouse(false)
 bar:SetFrameLevel(health:GetFrameLevel()+2)
 bar:SetStatusBarTexture(white)
 local layoutBadge=textLayer and createAbsorbBadge(health,textLayer,name)
 if layoutBadge then bar:SetStatusBarColor(.79,.70,1,1)
 else bar:SetStatusBarColor(.72,.65,1,1) end
 bar:SetReverseFill(true)

 local fill=bar:GetStatusBarTexture()
 local outline=bar:CreateTexture(nil,'BACKGROUND')
 outline:SetPoint('TOPLEFT',fill,'TOPLEFT',0,1)
 outline:SetPoint('BOTTOMRIGHT',fill,'BOTTOMRIGHT',0,-1)
 outline:SetColorTexture(.15,.10,.28,.9)

 local function resize(_,width,height)
  local inset=math.max(2,width*.03)
  bar:ClearAllPoints()
  local innerWidth=math.max(1,width-2*inset)
  if layoutBadge then
   local compact=height<34
   local thickness=math.max(4,math.min(8,math.floor(height*.15+.5)))
   -- Short bars lack a clear middle lane between the name and health rows.
   if height<24 or (not compact and height<48) then
    bar:SetPoint('BOTTOMRIGHT',health,'BOTTOMRIGHT',-inset,0)
    thickness=2
   elseif compact then bar:SetPoint('TOPRIGHT',health,'TOPRIGHT',-inset,-3)
   else bar:SetPoint('RIGHT',health,'RIGHT',-inset,0) end
   bar:SetSize(innerWidth,thickness)
   layoutBadge(compact)
  else
   bar:SetPoint('BOTTOMRIGHT',health,'BOTTOMRIGHT',-inset,math.max(2,height*.04))
   bar:SetSize(innerWidth,math.max(2,math.min(4,math.floor(height*.07+.5))))
  end
 end
 resize(health,health:GetSize())
 health:HookScript('OnSizeChanged',resize)
 bar:Hide()
 health.absorbPredictionBar=bar
end

local function refreshPrediction(bar,unit,maxHealth,amount,hideOption)
 if not bar then return end
 if not unit or addon.OptionEnabled(hideOption) or not UnitExists(unit) or UnitIsDeadOrGhost(unit) then
  bar:Hide()
  return
 end

 local ok,value=pcall(amount,unit)
 if not ok or not positiveOrSecret(value) then
  bar:Hide()
  return
 end
 if not secret(maxHealth) and maxHealth==nil then
  maxHealth=UnitHealthMax(unit)
 end
 if not positiveOrSecret(maxHealth) then
  bar:Hide()
  return
 end
 -- In restricted encounters these quantities can be secret. The native
 -- StatusBar sizes the prediction without unpacking them in Lua.
 bar:SetMinMaxValues(0,maxHealth)
 bar:SetValue(value)
 bar:Show()
 return value
end

function addon.RefreshIncomingHealPrediction(health,unit,maxHealth)
 refreshPrediction(health.incomingHealBar,unit,maxHealth,UnitGetIncomingHeals,'hideUnitHealPrediction')
end

function addon.RefreshAbsorbPrediction(health,unit,maxHealth)
 local value=refreshPrediction(health.absorbPredictionBar,unit,maxHealth,UnitGetTotalAbsorbs,'hideUnitAbsorbPrediction')
 if health.UpdateAbsorbPredictionText then health.UpdateAbsorbPredictionText(value) end
end
