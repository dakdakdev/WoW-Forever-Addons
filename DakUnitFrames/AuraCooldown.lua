local _, addon = ...

local cooldowns = setmetatable({}, {__mode='k'})
local swipeTexture = 'Interface\\HUD\\UI-HUD-CoolDownManager-Icon-Swipe'
local compactFormatter

function addon.GetCompactAuraFormatter()
 if compactFormatter then return compactFormatter end
 local interval=Enum and Enum.SecondsFormatterInterval
 local whitespace=Enum and Enum.SecondsFormatterIntervalWhitespace
 if not (interval and whitespace and Enum.SecondsFormatterAbbreviation and Enum.SecondsFormatterRounding
  and Enum.LuaCurveType and C_StringUtil and C_StringUtil.CreateSecondsFormatter
  and C_CurveUtil and C_CurveUtil.CreateCurve) then return end

 local formatter=C_StringUtil.CreateSecondsFormatter()
 if not formatter.SetStripIntervalWhitespace then return end
 -- Match the native aura timer bands and rounding. Only remove the space
 -- between the number and its localized unit inside the duration binding.
 local bands=C_CurveUtil.CreateCurve()
 bands:SetType(Enum.LuaCurveType.Step)
 bands:AddPoint(0,interval.Seconds)
 bands:AddPoint(91,interval.Minutes)
 bands:AddPoint(5401,interval.Hours)
 bands:AddPoint(129601,interval.Days)
 formatter:SetDefaultAbbreviation(Enum.SecondsFormatterAbbreviation.OneLetter)
 formatter:SetDesiredUnitCount(1)
 formatter:SetRounding(Enum.SecondsFormatterRounding.Truncate)
 formatter:SetCanRoundUpLastUnit(true)
 formatter:SetMinInterval(interval.Seconds)
 formatter:SetMaxIntervalCurve(bands)
 formatter:SetStripIntervalWhitespace(whitespace.StripIgnoreLocale)
 compactFormatter=formatter
 return compactFormatter
end

local function setSwipe(cooldown, show)
 cooldown:SetDrawSwipe(show)
 cooldown:SetDrawEdge(show)
end

local function createCooldown(button, icon)
 local cooldown=CreateFrame('Cooldown',nil,button,'CooldownFrameTemplate')
 cooldown:ClearAllPoints()
 cooldown:SetAllPoints(icon)
 cooldown:SetFrameLevel(button:GetFrameLevel()+1)
 cooldown:SetReverse(true)
 cooldown:SetUseAuraDisplayTime(true)
 cooldown:SetSwipeTexture(swipeTexture,0,0,0,.5)
 cooldown:SetHideCountdownNumbers(true)
 cooldown:SetDrawBling(false)
 setSwipe(cooldown,false)
 -- Blizzard updates the duration object and clears the cooldown on reuse.
 button:SetDurationCooldown(cooldown)
 return cooldown
end

function addon.StyleAuraCooldown(button, icon, show)
 local entry=cooldowns[button]
 if entry==false then return end
 if not entry then
  if not icon or not button.SetDurationCooldown then return end
  local ok,cooldown=pcall(createCooldown,button,icon)
  if not ok then
   cooldowns[button]=false
   return
  end
  entry={cooldown=cooldown,shown=false}
  cooldowns[button]=entry
 end
 show=show==true
 if entry.shown~=show and pcall(setSwipe,entry.cooldown,show) then entry.shown=show end
 return entry.cooldown
end
