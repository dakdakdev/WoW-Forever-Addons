local _, addon = ...

local panels = {}
local driver
local refresh
local navy = {.066667, .094118, .133333, .98}
local raised = {.101, .141, .190, .98}
local buttonColor = {.12, .17, .235, 1}
local hoverColor = {.18, .25, .34, 1}
local pressedColor = {.08, .12, .17, 1}
local disabledColor = {.08, .11, .15, .85}
local slate = {.38, .49, .62, .95}
local gold = {.80, .64, .34, .95}
local sliceKeys = {'TopLeftCorner','TopRightCorner','BottomLeftCorner','BottomRightCorner',
 'TopEdge','BottomEdge','LeftEdge','RightEdge','Center','Bg'}
local buttonSlices = {'Left','Right','Center','Middle','LeftDisabled','RightDisabled','MiddleDisabled'}
local buttonFonts = {{'GetNormalFontObject','SetNormalFontObject'},
 {'GetHighlightFontObject','SetHighlightFontObject'},{'GetDisabledFontObject','SetDisabledFontObject'}}

local function available(region)
 local kind = type(region)
 return (kind=='table' or kind=='userdata') and not (region.IsForbidden and region:IsForbidden())
end

local function rivalSkin()
 local engine = type(ElvUI)=='table' and ElvUI[1]
 local skins = engine and engine.private and engine.private.skins
 local blizzard = skins and skins.blizzard
 if blizzard and blizzard.enable then
  if blizzard.misc or blizzard.gameMenu or blizzard.escapeMenu or blizzard.interface or blizzard.settings then return true end
 end
 return C_AddOns and C_AddOns.IsAddOnLoaded and (C_AddOns.IsAddOnLoaded('Aurora') or C_AddOns.IsAddOnLoaded('Skinner'))
end

local function mute(state, region)
 if not (available(region) and region.GetAlpha and region.SetAlpha) then return end
 if state.muted[region]==nil then
  local alpha = region:GetAlpha()
  if type(alpha)~='number' or (issecretvalue and issecretvalue(alpha)) then return end
  state.muted[region] = alpha
 end
 region:SetAlpha(0)
end

local function muteChrome(state, frame)
 if not available(frame) then return end
 for _,key in ipairs(sliceKeys) do mute(state,frame[key]) end
 if frame.GetRegions then
  for _,region in ipairs({frame:GetRegions()}) do
   if region.IsObjectType and region:IsObjectType('Texture') then mute(state,region) end
  end
 end
end

local function restoreArt(state)
 for region,alpha in pairs(state.muted) do
  if available(region) and region:GetAlpha()==0 then region:SetAlpha(alpha) end
 end
 wipe(state.muted)
end

local function rectangle(owner, target, inset)
 local fill = owner:CreateTexture(nil,'BACKGROUND',nil,-2)
 fill:SetPoint('TOPLEFT',target,'TOPLEFT',inset,-inset)
 fill:SetPoint('BOTTOMRIGHT',target,'BOTTOMRIGHT',-inset,inset)
 return fill
end

local function panelArt(host)
 local shape = {fill=rectangle(host,host,1),edges={}}
 for _,side in ipairs({'TOP','BOTTOM','LEFT','RIGHT'}) do
  local line = host:CreateTexture(nil,'BORDER',nil,-1)
  if side=='TOP' or side=='BOTTOM' then
   line:SetPoint(side..'LEFT',host,side..'LEFT',1,0)
   line:SetPoint(side..'RIGHT',host,side..'RIGHT',-1,0)
   line:SetHeight(1)
  else
   line:SetPoint('TOP'..side,host,'TOP'..side,0,-1)
   line:SetPoint('BOTTOM'..side,host,'BOTTOM'..side,0,1)
   line:SetWidth(1)
  end
  shape.edges[#shape.edges+1] = line
 end
 return shape
end

local function label(state, region)
 if not (available(region) and region.GetFont and region.SetFont and addon.ApplyNativeUIFont) then return end
 addon.ApplyNativeUIFont(region,true)
 state.fonts[region] = true
end

local function buttonText(button)
 if available(button) then return button.Text or (button.GetFontString and button:GetFontString()) end
end

local function buttonLabel(state, button)
 label(state,buttonText(button))
end

local function drawButton(button, state, forced)
 if not state.active then return end
 local color = button.IsEnabled and not button:IsEnabled() and disabledColor
  or forced=='PUSHED' and pressedColor
  or forced~='NORMAL' and button.GetButtonState and button:GetButtonState()=='PUSHED' and pressedColor
  or button.IsMouseOver and button:IsMouseOver() and hoverColor or buttonColor
 state.fill:SetColorTexture(unpack(color))
end

local function skinButton(panel,button)
 if not available(button) then return end
 local state = panel.buttons[button]
 if not state then
  local fill = rectangle(button,button,1)
  state = {muted={},fill=fill}
  panel.buttons[button] = state
  -- Blizzard keeps its pressed offset, highlight, focus, and callbacks.
  for _,script in ipairs({'OnEnter','OnLeave','OnEnable','OnDisable'}) do
   button:HookScript(script,function() drawButton(button,state) end)
  end
  button:HookScript('OnMouseDown',function() drawButton(button,state,'PUSHED') end)
  button:HookScript('OnMouseUp',function() drawButton(button,state,'NORMAL') end)
 end
 if not state.active then
  for _,key in ipairs(buttonSlices) do mute(state,button[key]) end
  for _,getter in ipairs({'GetNormalTexture','GetPushedTexture','GetDisabledTexture'}) do
   if button[getter] then mute(state,button[getter](button)) end
  end
  if addon.StyleUIButton and CreateFont then
   state.fontObjects = {}
   for i,methods in ipairs(buttonFonts) do
    if button[methods[1]] and button[methods[2]] then state.fontObjects[i] = button[methods[1]](button) end
   end
   addon.StyleUIButton(button)
   state.appliedFonts = {}
   for i,methods in ipairs(buttonFonts) do
    if state.fontObjects[i] then state.appliedFonts[i] = button[methods[1]](button) end
   end
  end
 end
 state.active = true
 if not state.fontObjects then buttonLabel(panel,button) end
 drawButton(button,state)
 state.fill:Show()
end

local function stopButton(button,state)
 if not state.active then return end
 restoreArt(state)
 if state.fontObjects then
  for i,methods in ipairs(buttonFonts) do
   if state.fontObjects[i] and button[methods[1]](button)==state.appliedFonts[i] then
    button[methods[2]](button,state.fontObjects[i])
   end
  end
 end
 state.fontObjects,state.appliedFonts = nil,nil
 state.fill:Hide()
 state.active = false
end

local function styleRow(state, row)
 if not (state.active and available(row)) or InCombatLockdown() then return end
 label(state,row.Label)
 label(state,row.Text)
 label(state,row.Title)
 buttonLabel(state,row.Button)
 buttonLabel(state,row.Dropdown)
end

local function restoreRow(state, row)
 if not (available(row) and addon.ApplyNativeUIFont) then return end
 for _,region in pairs({row.Label,row.Text,row.Title,buttonText(row.Button),buttonText(row.Dropdown)}) do
  if state.fonts[region] then
   addon.ApplyNativeUIFont(region,false)
   state.fonts[region] = nil
  end
 end
end

local function styleScrollBox(state, box)
 if not (box and box.ForEachFrame) then return end
 if not state.scrollBoxes[box] and ScrollUtil and ScrollUtil.AddInitializedFrameCallback then
  ScrollUtil.AddInitializedFrameCallback(box,function(owner,row) styleRow(owner,row) end,state)
  if ScrollUtil.AddReleasedFrameCallback then
   ScrollUtil.AddReleasedFrameCallback(box,function(owner,row) restoreRow(owner,row) end,state)
  end
  state.scrollBoxes[box] = true
 end
 if not box.GetView or box:GetView() then box:ForEachFrame(function(row) styleRow(state,row) end) end
end

local function restore(state)
 if not state.active then return end
 state.active = false
 restoreArt(state)
 for button,buttonState in pairs(state.buttons) do stopButton(button,buttonState) end
 if addon.ApplyNativeUIFont then
  for region in pairs(state.fonts) do addon.ApplyNativeUIFont(region,false) end
 end
 wipe(state.fonts)
 state.chrome.fill:Hide()
 for _,edge in ipairs(state.chrome.edges) do edge:Hide() end
 if state.header then state.header:Hide() end
 if state.navigation then state.navigation:Hide() end
end

local function styleGameMenu(host,state)
 muteChrome(state,host.Border)
 if host.Header then
  mute(state,host.Header.LeftBG)
  mute(state,host.Header.RightBG)
  mute(state,host.Header.CenterBG)
  label(state,host.Header.Text)
  if not state.header then state.header = rectangle(host.Header,host.Header,4) end
  state.header:SetColorTexture(unpack(raised))
  state.header:Show()
 end
 for _,button in ipairs(host.buttons or {}) do skinButton(state,button) end
end

local function styleSettings(host,state)
 muteChrome(state,host.NineSlice)
 if host.GetRegions then
  for _,region in ipairs({host:GetRegions()}) do
   if region.GetAtlas and region:GetAtlas()=='Options_InnerFrame' then mute(state,region) end
  end
 end
 label(state,host.NineSlice and host.NineSlice.Text)
 label(state,host.OutputText)
 label(state,host.SearchBox)
 label(state,host.SearchBox and host.SearchBox.Instructions)
 buttonLabel(state,host.GameTab)
 buttonLabel(state,host.AddOnsTab)
 skinButton(state,host.ApplyButton)
 skinButton(state,host.CloseButton)
 local category = host.CategoryList
 if category then
  if not state.navigation then state.navigation = rectangle(host,category,0) end
  state.navigation:SetColorTexture(unpack(raised))
  state.navigation:Show()
  styleScrollBox(state,category.ScrollBox)
 end
 local settings = host.Container and host.Container.SettingsList
 if settings then
  if settings.Header then
   label(state,settings.Header.Title)
   skinButton(state,settings.Header.DefaultsButton)
  end
  styleScrollBox(state,settings.ScrollBox)
 end
end

local function relayerHUD()
 if addon.RefreshLayoutLayering then addon.RefreshLayoutLayering() end
end

local function onShow()
 if addon.CloseMinimapShortcuts then addon.CloseMinimapShortcuts() end
 relayerHUD()
 refresh()
end

local function watch(host, update, gameMenu)
 if not available(host) then return end
 local state = panels[host]
 if state then return state end
 state = {muted={},fonts={},buttons={},scrollBoxes={},update=update}
 panels[host] = state
 host:HookScript('OnShow',onShow)
 host:HookScript('OnHide',relayerHUD)
 -- The native menu can replace its button pool on a store or trial change.
 if gameMenu and hooksecurefunc and host.InitButtons then hooksecurefunc(host,'InitButtons',refresh) end
 if host:IsShown() then relayerHUD() end
 return state
end

refresh = function()
 if InCombatLockdown() then
  if driver then driver:RegisterEvent('PLAYER_REGEN_ENABLED') end
  return
 end
 if driver then driver:UnregisterEvent('PLAYER_REGEN_ENABLED') end
 watch(GameMenuFrame,styleGameMenu,true)
 watch(SettingsPanel,styleSettings)
 local enabled = addon.OptionEnabled('gameMenuSkin') and not rivalSkin()
 local accent = addon.OptionEnabled('gameMenuGoldBorder') and gold or slate
 for host,state in pairs(panels) do
  if enabled and host:IsShown() then
   if not state.chrome then state.chrome = panelArt(host) end
   state.active = true
   state.chrome.fill:SetColorTexture(unpack(navy))
   state.chrome.fill:Show()
   for _,edge in ipairs(state.chrome.edges) do edge:SetColorTexture(unpack(accent)); edge:Show() end
   state.update(host,state)
  elseif not enabled then
   restore(state)
  end
 end
end

function addon.InitializeGameMenu()
 if not driver then
  driver = CreateFrame('Frame')
  driver:RegisterEvent('ADDON_LOADED')
  driver:SetScript('OnEvent',function(_,event,name)
   if event=='PLAYER_REGEN_ENABLED' or name=='Blizzard_GameMenu' or name=='Blizzard_Settings'
    or name=='Blizzard_Settings_Shared' or name=='ElvUI' or name=='Aurora' or name=='Skinner' then refresh() end
  end)
 end
 refresh()
 relayerHUD()
end

addon.RefreshGameMenu = refresh
