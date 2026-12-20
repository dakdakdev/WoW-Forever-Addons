local _, addon = ...
local styles={}
local durationHooks=setmetatable({}, {__mode='k'})
local ownTimers=false
local entries={
 {frame='BuffFrame',opacity='playerBuffOpacity',gold='playerBuffGoldBorder'},
 {frame='DebuffFrame',opacity='playerDebuffOpacity',gold='playerDebuffGoldBorder'},
}

function addon.OwnsPlayerAuraLayout()
 if not addon.OptionEnabled('playerAuras') then return false end
 local engine=type(ElvUI)=='table' and ElvUI[1]
 local settings=engine and engine.private and engine.private.auras
 return not (settings and settings.enable)
end

local function compactDuration(button)
 if not ownTimers or button.isExample then return end
 local duration=button.Duration
 if not duration or (duration.IsForbidden and duration:IsForbidden()) or not duration:IsShown() then return end
 local text=duration:GetText()
 if (issecretvalue and issecretvalue(text)) or type(text)~='string' then return end
 local cache=durationHooks[button]
 if text~=cache.native then
  cache.native=text
  cache.compact=text:gsub('(%d)%s+([^%d%s])','%1%2')
   :gsub('(%d)\194\160([^%d])','%1%2')
   :gsub('(%d)\226\128\175([^%d])','%1%2')
 end
 if cache.compact~=text then duration:SetText(cache.compact) end
end

local function hookDurations(frame)
 if not hooksecurefunc or type(frame.auraFrames)~='table' then return end
 -- Native HUD buttons update their own text. Compact the rendered label in
 -- place without substituting the timer script or reading aura durations.
 for _,button in ipairs(frame.auraFrames) do
  if not durationHooks[button] and button.UpdateDuration and button.Duration
   and not (button.IsForbidden and button:IsForbidden()) then
   if pcall(hooksecurefunc,button,'UpdateDuration',compactDuration) then durationHooks[button]={} end
  end
 end
end

local function style(entry,enabled)
 local frame=_G[entry.frame]
 if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
 if enabled then hookDurations(frame) end
 local opacity=enabled and (addon.OptionValue(entry.opacity) or 100)/100 or 1
 local gold=enabled and addon.OptionEnabled(entry.gold)
 local current=styles[frame]
 -- Leave the stock icon textures, counts and native aura containers alone.
 if not current and opacity==1 and not gold then return end
 if not current then current={};styles[frame]=current end
 if opacity<1 then
  if current.alpha==nil then current.alpha=frame:GetAlpha() end
  frame:SetAlpha(current.alpha*opacity)
 elseif current.alpha~=nil then
  frame:SetAlpha(current.alpha)
  current.alpha=nil
 end
 if gold and not current.border then
  local border=CreateFrame('Frame',nil,frame,'BackdropTemplate')
  border:EnableMouse(false)
  border:SetPoint('TOPLEFT',frame,'TOPLEFT',-1,1)
  border:SetPoint('BOTTOMRIGHT',frame,'BOTTOMRIGHT',1,-1)
  border:SetBackdrop({edgeFile='Interface\\Buttons\\WHITE8X8',edgeSize=1})
  border:SetBackdropBorderColor(.86,.68,.35,1)
  current.border=border
 end
 if current.border then current.border:SetShown(gold==true) end
end

function addon.RefreshPlayerAuras()
 if InCombatLockdown() then return end
 local enabled=addon.OwnsPlayerAuraLayout()
 ownTimers=enabled
 for _,entry in ipairs(entries) do style(entry,enabled) end
end

function addon.InitializePlayerAuras()
 addon.RefreshPlayerAuras()
end
