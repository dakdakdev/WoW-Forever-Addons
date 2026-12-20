local _, addon = ...

local driver, skin
local watched=setmetatable({}, {__mode='k'})

local function available(region)
 local kind=type(region)
 return (kind=='table' or kind=='userdata') and not (region.IsForbidden and region:IsForbidden())
end

local function enabled(key)
 if not addon.OptionEnabled(key) then return false end
 local engine=type(ElvUI)=='table' and ElvUI[1]
 local skins=engine and engine.private and engine.private.skins
 local blizzard=skins and skins.blizzard
 if blizzard and blizzard.enable then
  if blizzard.playerspells then return false end
  if key=='talents' and (blizzard.talent or blizzard.talents) then return false end
  if key=='spellbook' and (blizzard.spellbook or blizzard.spellBook) then return false end
 end
 local loaded=C_AddOns and C_AddOns.IsAddOnLoaded
 return not (loaded and (loaded('Aurora') or loaded('Skinner')))
end

local function publicNumber(value)
 return not (issecretvalue and issecretvalue(value)) and type(value)=='number'
end

local function dim(state,region,multiplier)
 if not (available(region) and region.GetAlpha and region.SetAlpha) then return end
 local alpha=region:GetAlpha()
 if not publicNumber(alpha) then return end
 local saved=state.original[region]
 if not saved or math.abs(alpha-saved.dimmed)>.001 then
  saved={alpha=alpha,dimmed=alpha*multiplier}
  state.original[region]=saved
  region:SetAlpha(saved.dimmed)
 end
end

local function styleFont(state,region)
 if not (available(region) and region.GetFont and region.SetFont) then return end
 addon.ApplyNativeUIFont(region,true,nil,true)
 state.fonts[region]=true
end

local function styleButton(state,button)
 if available(button) and button.GetFontString then styleFont(state,button:GetFontString()) end
end

local function styleTabs(state,owner)
 if not (owner.GetTabSet and owner.GetTabButton) then return end
 for _,id in ipairs(owner:GetTabSet() or {}) do styleButton(state,owner:GetTabButton(id)) end
end

local function restore(state)
 if not (state and state.active) then return end
 for region,saved in pairs(state.original) do
  if available(region) then
   local alpha=region:GetAlpha()
   if publicNumber(alpha) and math.abs(alpha-saved.dimmed)<=.001 then region:SetAlpha(saved.alpha) end
  end
 end
 for region in pairs(state.fonts) do addon.ApplyNativeUIFont(region,false,nil,true) end
 state.original,state.fonts={},{}
 state.background:Hide()
 for _,edge in ipairs(state.edges) do edge:Hide() end
 state.active=nil
end

local function styleTalents(state,pane)
 dim(state,pane.Background,.35)
 dim(state,pane.ClassBackground,.58)
 dim(state,pane.BackgroundBorder,.25)

 styleFont(state,pane.SearchBox)
 styleButton(state,pane.ApplyButton)
 local currency=pane.ClassCurrencyDisplay
 if currency then
  styleFont(state,currency.UnspentLabel)
  styleFont(state,currency.CurrentAmountContainer and currency.CurrentAmountContainer.CurrencyAmount)
 end
 local spec=pane.ActiveSpec
 if spec then
  styleFont(state,spec.ActiveLabel)
  styleButton(state,spec.ActivateButton)
 end
 for _,header in ipairs(pane.treeHeaders or {}) do
  styleFont(state,header.Name)
  styleFont(state,header.Text)
 end
 styleTabs(state,pane)
end

local function styleSpellbook(state,pane)
 dim(state,pane.TopBar,.34)
 -- Keep the page's light surface for the native dark spell text.
 for _,field in ipairs({'BookBGHalved','BookBGLeft','BookBGRight'}) do dim(state,pane[field],.94) end
 styleFont(state,pane.SearchBox)
 styleFont(state,pane.SearchBox and pane.SearchBox.Instructions)
 styleTabs(state,pane)
 local pages=pane.PagedSpellsFrame
 if not available(pages) then return end
 local controls=pages.PagingControls
 if available(controls) then styleFont(state,controls.PageText) end
 if pages.EnumerateFrames then
  for _,frame in pages:EnumerateFrames() do
   if available(frame) then
    styleFont(state,frame.Name)
    styleFont(state,frame.SubName)
    styleFont(state,frame.RequiredLevel)
    styleFont(state,frame.Text)
   end
  end
 end
end

local function apply(state,host,pane,key)
 state.active=key
 for _,field in ipairs({'Bg','NineSlice','TopTileStreaks','TitleBg'}) do dim(state,host[field],0) end
 styleFont(state,host.TitleContainer and host.TitleContainer.TitleText)
 styleTabs(state,host)
 if key=='talents' then styleTalents(state,pane)
 else styleSpellbook(state,pane) end
 state.background:SetColorTexture(.066667,.094118,.133333,.98)
 state.background:Show()
 for _,edge in ipairs(state.edges) do
  edge:SetColorTexture(.38,.47,.57,.9)
  edge:Show()
 end
end

local function watchPane(pane)
 if not available(pane) or watched[pane] then return end
 watched[pane]=true
 pane:HookScript('OnShow',addon.RefreshTalents)
 pane:HookScript('OnHide',addon.RefreshTalents)
 if hooksecurefunc then
  if type(pane.RefreshTreeHeaders)=='function' then hooksecurefunc(pane,'RefreshTreeHeaders',addon.RefreshTalents) end
  if type(pane.SetTab)=='function' then hooksecurefunc(pane,'SetTab',addon.RefreshTalents) end
 end
end

function addon.RefreshTalents()
 if InCombatLockdown() then
  if driver then driver:RegisterEvent('PLAYER_REGEN_ENABLED') end
  return
 end
 if driver then driver:UnregisterEvent('PLAYER_REGEN_ENABLED') end
 local host=PlayerSpellsFrame
 if not available(host) then restore(skin);return end
 local talents,spellbook=host.TalentsFrame,host.SpellBookFrame
 watchPane(talents)
 watchPane(spellbook)
 if hooksecurefunc and not watched[host] and type(host.SetTab)=='function' then
  watched[host]=true
  hooksecurefunc(host,'SetTab',addon.RefreshTalents)
 end
 if skin and skin.host~=host then restore(skin);skin=nil end
 local pane,key
 if available(talents) and talents:IsVisible() and enabled('talents') then
  pane,key=talents,'talents'
 elseif available(spellbook) and spellbook:IsVisible() and enabled('spellbook') then
  pane,key=spellbook,'spellbook'
 end
 if not pane then restore(skin);return end
 if not skin then
  skin=addon.CreateNativeWindowChrome(host)
  skin.host=host
 end
 if skin.active~=key then restore(skin) end
 apply(skin,host,pane,key)
end

function addon.InitializeTalents()
 if not driver then
  driver=CreateFrame('Frame')
  driver:RegisterEvent('ADDON_LOADED')
  driver:SetScript('OnEvent',function(_,event,name)
   if event=='PLAYER_REGEN_ENABLED' or name=='Blizzard_PlayerSpells' or name=='ElvUI'
    or name=='Aurora' or name=='Skinner' then addon.RefreshTalents() end
  end)
  if EventRegistry and EventRegistry.RegisterCallback then
   EventRegistry:RegisterCallback('PlayerSpellsFrame.SpellBookFrame.DisplayedSpellsChanged',addon.RefreshTalents,driver)
  end
 end
 addon.RefreshTalents()
end
