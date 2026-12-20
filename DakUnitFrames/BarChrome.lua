local addonName,addon = ...
local unpack=unpack or table.unpack
local media='Interface\\AddOns\\'..addonName..'\\Media\\'
local roundMask=media..'RoundMask.tga'
local inverseMask=media..'RoundMaskInverse.tga'
local healthGradient=media..'HealthGradient.tga'
local plainFill='Interface\\Buttons\\WHITE8X8'
local edgeWidth=1

addon.RoundedBarStroke={.37,.42,.50,.64}
addon.RoundedBarGoldStroke={.86,.68,.35,1}

local function inset(mask,bar)
 mask:SetPoint('TOPLEFT',bar,'TOPLEFT',edgeWidth,-edgeWidth)
 mask:SetPoint('BOTTOMRIGHT',bar,'BOTTOMRIGHT',-edgeWidth,edgeWidth)
end

function addon.CreateRoundedBarOutline(parent,bar)
 local outline=parent:CreateTexture(nil,'BACKGROUND',nil,-1)
 outline:SetAllPoints(bar)

 local outer=parent:CreateMaskTexture(nil,'ARTWORK')
 outer:SetAllPoints(bar)
 outer:SetTexture(roundMask,'CLAMPTOBLACKADDITIVE','CLAMPTOBLACKADDITIVE')
 outline:AddMaskTexture(outer)

 -- Cutting out the inset interior keeps the border independent of fill alpha.
 local cutout=parent:CreateMaskTexture(nil,'ARTWORK')
 inset(cutout,bar)
 cutout:SetTexture(inverseMask,'CLAMPTOWHITE','CLAMPTOWHITE')
 outline:AddMaskTexture(cutout)
 return outline
end

function addon.SetRoundedBarOutline(bar,color)
 local fillMask=bar.mask
 if not fillMask then return end

 local outline=bar.roundedOutline
 if color and not outline then
  outline=addon.CreateRoundedBarOutline(bar,bar)
  bar.roundedOutline=outline
 end

 if outline then
  local visible=color~=nil
  if bar.roundedOutlineShown~=visible then
   fillMask:ClearAllPoints()
   if visible then inset(fillMask,bar) else fillMask:SetAllPoints(bar) end
   outline:SetShown(visible)
   bar.roundedOutlineShown=visible
  end
  if color then outline:SetColorTexture(unpack(color)) end
 end
end

function addon.SetUnitFrameHealthStyle(bar,style)
 local green=style=='green'
 if green~=(bar.greenHealthStyle==true) then
  local fill=bar:GetStatusBarTexture()
  if fill and fill:SetTexture(green and healthGradient or plainFill)~=false then
   bar.greenHealthStyle=green
  end
 end
 return bar.greenHealthStyle==true
end
