local addonName,addon=...
-- Keep Blizzard's locale-specific world and scrolling damage faces intact.
if addon.UseClientFont then
 function addon.RefreshFloatingCombatText() end
 addon.InitializeFloatingCombatText=addon.RefreshFloatingCombatText
 return
end
local damageFace='Interface\\AddOns\\'..addonName..'\\Media\\LiberationSans-Bold.ttf'
local function faceKey(path)
 if type(path)=='string' then return path:lower():gsub('/','\\') end
end
local dakFaceKey=faceKey(damageFace)
local nativeDamageFaces={
 ['fonts\\frizqt__.ttf']=true,
 ['fonts\\frizqt___cyr.ttf']=true,
 ['fonts\\k_damage.ttf']=true,
 ['fonts\\arkai_c.ttf']=true,
 ['fonts\\bkai00m.ttf']=true,
}
local originalDamageFace
local startupChoice
local initialized
local warmDigits
local warmedFace

local function hasDakFace(font)
 local ok,path=pcall(font.GetFont,font)
 return ok and faceKey(path)==dakFaceKey
end

-- Request the bundled font before the world renderer starts. The brief
-- preloader does not change the global or the user's selected profile.
if UIParent and UIParent.CreateFontString then
 local digits=UIParent:CreateFontString(nil,'OVERLAY')
 if pcall(digits.SetFont,digits,damageFace,24,'') and hasDakFace(digits) then
  warmedFace=true
  digits:SetPoint('CENTER',UIParent,'CENTER')
  digits:SetAlpha(.001)
  digits:SetText('0123456789')
  digits:Show()
  warmDigits=digits
 else
  digits:Hide()
 end
end

local function updateScrollingFont(font,active)
 if not (font and addon.ApplyNativeUIFont) then return end
 local ok=pcall(addon.ApplyNativeUIFont,font,active,nil,true)
 return ok and active and hasDakFace(font)
end

local function applyFont(active)
 local worldFace=DAMAGE_TEXT_FONT
 local key=faceKey(worldFace)
 local canStyle=active and (key==dakFaceKey or nativeDamageFaces[key])
 -- Blizzard's scrolling messages acquire a separate font object on each use.
 local scrolling=updateScrollingFont(CombatTextFont,canStyle)
 local outlined=updateScrollingFont(CombatTextFontOutline,canStyle)
 -- Forever's engine caches this asset at character login. Leave a
 -- different addon's assignment alone and only restore our own.
 -- Confirm the asset on a native font object if the early sample could not load it.
 if canStyle and key~=dakFaceKey and (warmedFace or scrolling or outlined) then
  originalDamageFace=worldFace
  DAMAGE_TEXT_FONT=damageFace
 elseif not canStyle and originalDamageFace then
  if key==dakFaceKey then DAMAGE_TEXT_FONT=originalDamageFace end
  originalDamageFace=nil
 end
end

function addon.RefreshFloatingCombatText()
 applyFont(addon.OptionEnabled('floatingCombatTextFont'))
end

function addon.InitializeFloatingCombatText()
 initialized=true
 addon.RefreshFloatingCombatText()
end

local function applyStartupChoice()
 if not addon.GetStartupProfileOption then return end
 local choice,ready=addon.GetStartupProfileOption('floatingCombatTextFont',true)
 if ready then
  startupChoice=choice
  applyFont(choice)
 end
end

local function releasePreloader()
 if not warmDigits then return end
 warmDigits:Hide()
 warmDigits:SetText('')
 warmDigits=nil
end

-- This file follows Profiles.lua and the TOC loads saved variables before Lua.
-- Resolve the saved font as early as possible so the world renderer can cache it.
applyStartupChoice()

local events=CreateFrame('Frame')
events:RegisterEvent('ADDON_LOADED')
events:RegisterEvent('VARIABLES_LOADED')
events:RegisterEvent('PLAYER_ENTERING_WORLD')
events:SetScript('OnEvent',function(self,event,name)
 if event=='VARIABLES_LOADED' then
  self:UnregisterEvent(event)
  if not initialized then applyStartupChoice() end
 elseif event=='PLAYER_ENTERING_WORLD' then
  if initialized then addon.RefreshFloatingCombatText() end
  if warmDigits then
   if C_Timer and C_Timer.After then C_Timer.After(0,releasePreloader)
   else releasePreloader() end
  end
 elseif name==addonName then
  applyStartupChoice()
 elseif name=='Blizzard_Fonts_Shared' or name=='Blizzard_CombatText' then
  if initialized then
   addon.RefreshFloatingCombatText()
  elseif startupChoice~=nil then
   applyFont(startupChoice)
  end
 end
end)
