local _, addon = ...

-- Gameplay bars and their native regions use Blizzard's shared action button
-- dispatcher. This module only styles the separate menu buttons.
local savedActionBarKeys = {
 MainActionBar=true,MultiBarBottomLeft=true,MultiBarBottomRight=true,
 MultiBarLeft=true,MultiBarRight=true,MultiBar5=true,MultiBar6=true,MultiBar7=true,
 PetActionBar=true,StanceBar=true,
}
local replacements = {'Bartender4','Dominos','Neuron'}
local skins = {}
local menuBorder = {originalAlpha={}}
local driver, pending, reportedConflict

function addon.IsSavedActionBarLayoutKey(name)
 return savedActionBarKeys[name]==true
end

local function enabled(key)
 return addon.OptionEnabled and addon.OptionEnabled(key)
end

local function usable(object)
 return object and not (object.IsForbidden and object:IsForbidden())
end

local function getConflict()
 if C_AddOns and C_AddOns.IsAddOnLoaded then
  for _,name in ipairs(replacements) do
   if C_AddOns.IsAddOnLoaded(name) then return name end
  end
 end
 local engine=type(ElvUI)=='table' and ElvUI[1]
 local action=engine and engine.private and engine.private.actionbar
 if action and action.enable then return 'ElvUI ActionBars' end
end

function addon.CreateSquareButtonChrome(button)
 local art={}
 local background=button:CreateTexture(nil,'BACKGROUND',nil,-8)
 background:SetPoint('TOPLEFT',2,-2)
 background:SetPoint('BOTTOMRIGHT',-2,2)
 background:SetColorTexture(.066667,.094118,.133333,.96)
 art[1]=background

 for _,side in ipairs({'TOP','BOTTOM','LEFT','RIGHT'}) do
  local line=button:CreateTexture(nil,'ARTWORK',nil,-2)
  if side=='TOP' or side=='BOTTOM' then
   line:SetPoint(side..'LEFT',1,side=='TOP' and -1 or 1)
   line:SetPoint(side..'RIGHT',-1,side=='TOP' and -1 or 1)
   line:SetHeight(1)
  else
   line:SetPoint('TOP'..side,side=='LEFT' and 1 or -1,-1)
   line:SetPoint('BOTTOM'..side,side=='LEFT' and 1 or -1,1)
   line:SetWidth(1)
  end
  art[#art+1]=line
 end
 return art
end

function addon.ApplySquareButtonChrome(art,opacity,gold)
 local r,g,b=.37,.49,.63
 if gold then r,g,b=.76,.58,.29 end
 for index,texture in ipairs(art) do
  if opacity then
   if index>1 then texture:SetColorTexture(r,g,b,opacity) end
   texture:Show()
  else
   texture:Hide()
  end
 end
end

local function suppress(state,region,suppressed)
 local kind=type(region)
 if (kind~='table' and kind~='userdata') or not usable(region) or not (region.GetAlpha and region.SetAlpha) then return end
 local before=state.originalAlpha[region]
 if suppressed then
  if before==nil then
   before=region:GetAlpha()
   if (issecretvalue and issecretvalue(before)) or type(before)~='number' then return end
   state.originalAlpha[region]=before
  end
  region:SetAlpha(0)
 elseif before~=nil then
  region:SetAlpha(before)
  state.originalAlpha[region]=nil
 end
end

local function applyMenu(settings,seen)
 if not (usable(MicroMenu) and MicroMenu.GetChildren) then return end
 for _,button in ipairs({MicroMenu:GetChildren()}) do
  -- Forever's micro menu inserts its native buttons with a layout index.
  -- The portraits, alerts and pressed artwork belong to Blizzard.
  if usable(button) and button.layoutIndex and button.Background and button.CreateTexture then
   local state=skins[button]
   if not state then
    state={art=addon.CreateSquareButtonChrome(button),originalAlpha={}}
    skins[button]=state
   end
   addon.ApplySquareButtonChrome(state.art,settings.opacity,settings.goldBorder)
   suppress(state,button.Background,not settings.keepArtwork)
   seen[button]=true
  end
 end
end

local function updateMenuBorder(menuSkin)
 -- Forever draws the gold perimeter on the menu itself. Its separate
 -- background still frames the buttons after the perimeter is hidden.
 local border=menuSkin and usable(MicroMenu) and MicroMenu.BorderArt
 for region in pairs(menuBorder.originalAlpha) do
  if region~=border then suppress(menuBorder,region,false) end
 end
 if border then suppress(menuBorder,border,true) end
end

function addon.RefreshButtonBar()
 local requested=enabled('buttonBar') and enabled('buttonBarMenuButtons')
 if not driver then
  if not requested then return end
  driver=CreateFrame('Frame')
  driver:SetScript('OnEvent',function(_,event,name)
   if event=='PLAYER_REGEN_ENABLED' then
    if pending then addon.RefreshButtonBar() end
   elseif event=='PLAYER_ENTERING_WORLD' or name=='Blizzard_MicroMenu' or name=='ElvUI' or name=='Bartender4'
    or name=='Dominos' or name=='Neuron' then
    addon.RefreshButtonBar()
   end
  end)
 end
 if InCombatLockdown() then
  pending=true
  driver:RegisterEvent('PLAYER_REGEN_ENABLED')
  return
 end
 pending=false
 driver:UnregisterEvent('PLAYER_REGEN_ENABLED')

 local conflict=requested and getConflict()
 local menuSkin=requested and not conflict
 updateMenuBorder(menuSkin)
 local seen={}
 if menuSkin then
  local opacity=addon.OptionValue and tonumber(addon.OptionValue('buttonBarBorderOpacity'))
  applyMenu({
   opacity=opacity and math.min(1,math.max(0,opacity)) or .82,
   goldBorder=enabled('buttonBarGoldBorder'),
   keepArtwork=enabled('buttonBarKeepArtwork'),
  },seen)
 elseif conflict and conflict~=reportedConflict then
  print('Dak UI: Menu buttons are styled by '..conflict..'.')
 end
 reportedConflict=conflict
 for button,state in pairs(skins) do
  if not seen[button] then
   addon.ApplySquareButtonChrome(state.art)
   for region in pairs(state.originalAlpha) do suppress(state,region,false) end
  end
 end
 if requested then
  driver:RegisterEvent('ADDON_LOADED')
  driver:RegisterEvent('PLAYER_ENTERING_WORLD')
 else
  driver:UnregisterEvent('ADDON_LOADED')
  driver:UnregisterEvent('PLAYER_ENTERING_WORLD')
 end
end

function addon.InitializeButtonBar()
 addon.RefreshButtonBar()
end
