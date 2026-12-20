local _, addon = ...

local host, skin, driver
local pending
local watched=setmetatable({}, {__mode='k'})

local function canStyle(region)
 return region and not (region.IsForbidden and region:IsForbidden())
end

local function inCombat()
 return InCombatLockdown and InCombatLockdown()
end

local function publicNumber(value)
 return not (issecretvalue and issecretvalue(value)) and type(value)=='number'
end

local function mute(region)
 if not (canStyle(region) and region.GetAlpha and region.SetAlpha) then return end
 local alpha=region:GetAlpha()
 if not publicNumber(alpha) then return end
 if skin.original[region]==nil or alpha~=0 then skin.original[region]=alpha end
 if alpha~=0 then region:SetAlpha(0) end
end

local function styleFont(font)
 if not (addon.ApplyNativeUIFont and canStyle(font) and font.GetFont and font.SetFont) or skin.fonts[font] then return end
 addon.ApplyNativeUIFont(font,true)
 skin.fonts[font]=true
end

local function styleRows()
 for _,row in pairs(host.activeElements or {}) do styleFont(row.Name) end
end

local function restore()
 if not (skin and skin.active) then return end
 for region,alpha in pairs(skin.original) do
  if canStyle(region) then
   local current=region:GetAlpha()
   if publicNumber(current) and current==0 then region:SetAlpha(alpha) end
  end
 end
 for font in pairs(skin.fonts) do addon.ApplyNativeUIFont(font,false) end
 skin.original,skin.fonts={},{}
 skin.background:Hide()
 skin.heading:Hide()
 skin.rule:Hide()
 for _,edge in ipairs(skin.edges) do edge:Hide() end
 skin.active=nil
end

local function createSkin()
 local state=addon.CreateNativeWindowChrome(host)
 local heading=host:CreateTexture(nil,'BACKGROUND',nil,-6)
 heading:SetPoint('TOPLEFT',host,'TOPLEFT',1,-1)
 heading:SetPoint('TOPRIGHT',host,'TOPRIGHT',-1,-1)
 heading:SetHeight(22)
 heading:SetColorTexture(.08,.115,.165,.92)
 state.heading=heading
 local rule=host:CreateTexture(nil,'BORDER',nil,-1)
 rule:SetPoint('TOPLEFT',heading,'BOTTOMLEFT')
 rule:SetPoint('TOPRIGHT',heading,'BOTTOMRIGHT')
 rule:SetHeight(1)
 state.rule=rule
 return state
end

local function apply()
 mute(host.Border)
 local heading=host.Header
 mute(heading.LeftBG)
 mute(heading.CenterBG)
 mute(heading.RightBG)
 styleFont(heading.Text)
 styleRows()
 local opacity=addon.OptionValue and addon.OptionValue('objectivesOpacity') or 60
 opacity=publicNumber(opacity) and math.max(0,math.min(100,opacity))/100 or .60
 skin.background:SetColorTexture(.066667,.094118,.133333,opacity)
 skin.background:Show()
 skin.heading:Show()
 local r,g,b=.37,.49,.63
 if addon.OptionEnabled('objectivesGoldBorder') then r,g,b=.79,.63,.33 end
 skin.rule:SetColorTexture(r,g,b,.58)
 skin.rule:Show()
 for _,edge in ipairs(skin.edges) do
  edge:SetColorTexture(r,g,b,.75)
  edge:Show()
 end
end

function addon.RefreshQuestTimers()
 if inCombat() then pending=true;return end
 pending=false
 if host~=QuestTimerFrame then
  restore()
  host,skin=QuestTimerFrame,nil
 end
 if not (addon.OptionEnabled('objectives') and canStyle(host) and host.Header and host.Border) then
  restore()
  return
 end
 if not watched[host] then
  watched[host]=true
  host:HookScript('OnShow',addon.RefreshQuestTimers)
  if hooksecurefunc and type(host.UpdateQuestTimers)=='function' then
   hooksecurefunc(host,'UpdateQuestTimers',function(frame)
    -- Native updates run continuously. Only new pool entries need the font applied.
    if frame~=host or not (skin and skin.active) then return end
    if inCombat() then pending=true;return end
    styleRows()
   end)
  end
 end
 if not host:IsShown() then return end
 skin=skin or createSkin()
 skin.active=true
 apply()
end

function addon.InitializeQuestTimers()
 if not driver then
  driver=CreateFrame('Frame')
  driver:RegisterEvent('ADDON_LOADED')
  driver:RegisterEvent('PLAYER_REGEN_ENABLED')
  driver:SetScript('OnEvent',function(_,event,name)
   if (event=='ADDON_LOADED' and name=='Blizzard_QuestTimer') or (event=='PLAYER_REGEN_ENABLED' and pending) then
    addon.RefreshQuestTimers()
   end
  end)
 end
 addon.RefreshQuestTimers()
end
