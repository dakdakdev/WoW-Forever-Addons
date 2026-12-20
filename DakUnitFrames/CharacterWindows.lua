local _, addon = ...

local watched = setmetatable({}, {__mode='k'})
local boxes = setmetatable({}, {__mode='k'})
local driver, skin
local refresh
local slate = {.38,.47,.57}
local gold = {.86,.68,.35}
local panes = {
 PaperDollFrame=true, ReputationFrame=true, SkillsFrame=true,
 PVPRankFrame=true, TokenFrame=true, StatisticsFrame=true,
}
local neutralArt = {
 ['UI-Character-Info-General-BG']=true,
 ['UI-Character-Info-Stat-BG']=true,
 ['UI-Character-Info-Stat-StoneBG3']=true,
}
local ignoredModels = {Model=true, PlayerModel=true, DressUpModel=true, ModelScene=true}
local nativeModules = {Blizzard_UIPanels_Game=true, Blizzard_TokenUI=true, Blizzard_Statistics=true, ElvUI=true, Aurora=true, Skinner=true}

local function available(region)
 local kind=type(region)
 return (kind=='table' or kind=='userdata') and not (region.IsForbidden and region:IsForbidden())
end

local function owns(key)
 local engine=type(ElvUI)=='table' and ElvUI[1]
 local skins=engine and engine.private and engine.private.skins
 local blizzard=skins and skins.blizzard
 if blizzard and blizzard.enable and (blizzard.character or key=='honor' and (blizzard.honor or blizzard.pvp)) then return false end
 if C_AddOns and C_AddOns.IsAddOnLoaded and (C_AddOns.IsAddOnLoaded('Aurora') or C_AddOns.IsAddOnLoaded('Skinner')) then return false end
 return addon.OptionEnabled(key)
end

local function fill(frame, inset)
 local texture=frame:CreateTexture(nil,'BACKGROUND',nil,-2)
 texture:SetPoint('TOPLEFT',frame,'TOPLEFT',inset,-inset)
 texture:SetPoint('BOTTOMRIGHT',frame,'BOTTOMRIGHT',-inset,inset)
 return texture
end

local function rule(frame,side)
 local texture=frame:CreateTexture(nil,'OVERLAY',nil,-1)
 if side=='TOP' or side=='BOTTOM' then
  texture:SetPoint(side..'LEFT',frame,side..'LEFT',1,0)
  texture:SetPoint(side..'RIGHT',frame,side..'RIGHT',-1,0)
  texture:SetHeight(1)
 else
  texture:SetPoint('TOP'..side,frame,'TOP'..side,0,-1)
  texture:SetPoint('BOTTOM'..side,frame,'BOTTOM'..side,0,1)
  texture:SetWidth(1)
 end
 return texture
end

local function createSkin(host)
 local state={host=host, original={}, fonts={}, tabs={}, edges={}}
 state.body=fill(host,1)
 state.header=host:CreateTexture(nil,'BACKGROUND',nil,-1)
 state.header:SetPoint('TOPLEFT',host,'TOPLEFT',1,-1)
 state.header:SetPoint('TOPRIGHT',host,'TOPRIGHT',-1,-1)
 state.header:SetHeight(20)
 local right=host.RightPaneHost
 if available(right) and right.CreateTexture then state.details=fill(right,1) end
 for _,side in ipairs({'TOP','BOTTOM','LEFT','RIGHT'}) do
  state.edges[#state.edges+1]=rule(host,side)
 end
 return state
end

local function mute(state, region)
 if not (available(region) and region.SetAlpha and region.GetAlpha) then return end
 local alpha=region:GetAlpha()
 if (issecretvalue and issecretvalue(alpha)) or type(alpha)~='number' then return end
 if state.original[region]==nil or alpha~=0 then state.original[region]=alpha end
 if alpha~=0 then region:SetAlpha(0) end
end

local function styleFont(state,region,enabled)
 if not available(region) or not (region.GetFont and region.SetFont and addon.ApplyNativeUIFont) then return end
 if enabled or state.fonts[region] then
  addon.ApplyNativeUIFont(region,enabled)
  state.fonts[region]=enabled or nil
 end
end

local function restore(state)
 if not (state and state.active) then return end
 state.active=nil
 for region,alpha in pairs(state.original) do
  if available(region) then
   local current=region:GetAlpha()
   if not (issecretvalue and issecretvalue(current)) and current==0 then region:SetAlpha(alpha) end
  end
 end
 state.original={}
 for region in pairs(state.fonts) do styleFont(state,region,false) end
 state.fonts={}
 state.body:Hide()
 state.header:Hide()
 if state.details then state.details:Hide() end
 for _,texture in ipairs(state.edges) do texture:Hide() end
 for _,texture in pairs(state.tabs) do texture:Hide() end
end

local function isActive(state,tab)
 return not InCombatLockdown() and state==skin and state.active==tab and state.host:IsShown()
end

local styleText
local function visitBox(state,box)
 if not boxes[box] and ScrollUtil and ScrollUtil.AddInitializedFrameCallback and box.RegisterCallback then
  boxes[box]=true
  local tab=state.active
  ScrollUtil.AddInitializedFrameCallback(box,function(_,row)
   if isActive(state,tab) then styleText(state,row,5,true) end
  end,state)
  if ScrollUtil.AddReleasedFrameCallback then
   ScrollUtil.AddReleasedFrameCallback(box,function(_,row)
    if not InCombatLockdown() then styleText(state,row,5,false) end
   end,state)
  end
 end
 -- A native tab can own a ScrollBox before Blizzard attaches its view.
 if box.GetView and not box:GetView() then return end
 box:ForEachFrame(function(row) styleText(state,row,5,true) end)
end

styleText=function(state,node,remaining,enabled)
 if remaining<=0 or not available(node) then return end
 local kind=node.GetObjectType and node:GetObjectType()
 if ignoredModels[kind] then return end
 styleFont(state,node,enabled)
 if node.GetFontString then styleFont(state,node:GetFontString(),enabled) end
 if node.GetRegions then
  for _,region in ipairs({node:GetRegions()}) do styleFont(state,region,enabled) end
 end
 if enabled and node.ForEachFrame and node.GetDataProvider then
  visitBox(state,node)
 elseif node.GetChildren then
  for _,child in ipairs({node:GetChildren()}) do styleText(state,child,remaining-1,enabled) end
 end
end

local function watchDetail(state,pane)
 if not (pane and not watched[pane] and hooksecurefunc) then return end
 watched[pane]=true
 local tab=state.active
 local function update()
  if isActive(state,tab) then styleText(state,pane,8,true) end
 end
 if type(pane.Refresh)=='function' then hooksecurefunc(pane,'Refresh',update) end
end

local function stylePane(state)
 local frame=_G[state.active]
 styleText(state,frame,9,true)
 if not available(frame) then return end
 watchDetail(state,frame.DetailFrame or frame.SkillDetailFrame or frame.ReputationDetailFrame)
 if state.active=='PaperDollFrame' then
  styleText(state,CharacterStatsPane,6,true)
  styleText(state,CharacterStatsPaneScrollBox,6,true)
  styleText(state,CharacterStatsPanePetScrollBox,6,true)
  styleText(state,PaperDollSidebarTabs,3,true)
 elseif state.active=='TokenFrame' then
  styleText(state,CurrencyTransferLog,6,true)
 end
end

local function apply(state,key)
 local host=state.host
 local opacity=(addon.OptionValue(key..'Opacity') or 92)/100
 local accent=addon.OptionEnabled(key..'GoldBorder') and gold or slate
 for _,field in ipairs({'Bg','Background','NineSlice','TitleBg','TopTileStreaks'}) do mute(state,host[field]) end
 for _,pane in pairs({host.LeftPaneHost,host.RightPaneHost}) do
  if available(pane) and pane.GetRegions then
   for _,region in ipairs({pane:GetRegions()}) do
    if region.GetAtlas and neutralArt[region:GetAtlas()] then mute(state,region) end
   end
  end
 end
 if state.active=='PaperDollFrame' then
  for _,pane in pairs({CharacterStatsPaneScrollBox,CharacterStatsPanePetScrollBox}) do
   mute(state,pane.ClassBackground)
   mute(state,pane.Border)
  end
 end

 state.body:SetColorTexture(.066667,.094118,.133333,opacity)
 state.body:Show()
 state.header:SetColorTexture(.101,.141,.190,opacity)
 state.header:Show()
 if state.details then
  state.details:SetColorTexture(.080,.111,.152,opacity)
  state.details:Show()
 end
 for _,edge in ipairs(state.edges) do
  edge:SetColorTexture(accent[1],accent[2],accent[3],opacity)
  edge:Show()
 end
 local title=host.TitleContainer and host.TitleContainer.TitleText
 styleFont(state,title,true)
 local tabs=host.ModeTabs and host.ModeTabs.Tabs or {}
 for _,tab in ipairs(tabs) do
  if available(tab) and tab.CreateTexture then
   local texture=state.tabs[tab] or rule(tab,'BOTTOM')
   state.tabs[tab]=texture
   local selected=tab.frameName==state.active
   local color=selected and gold or slate
   texture:SetColorTexture(color[1],color[2],color[3],selected and .95 or .62)
   texture:Show()
  end
 end
 stylePane(state)
end

refresh=function()
 if InCombatLockdown() then
  if driver then driver:RegisterEvent('PLAYER_REGEN_ENABLED') end
  return
 end
 if driver then driver:UnregisterEvent('PLAYER_REGEN_ENABLED') end
 local host=CharacterFrame
 if skin and skin.host~=host then restore(skin); skin=nil end
 if not (available(host) and host.CreateTexture and host.HookScript) then return end
 if not watched[host] then
  watched[host]=true
  host:HookScript('OnShow',refresh)
  if hooksecurefunc and type(host.ShowSubFrame)=='function' then hooksecurefunc(host,'ShowSubFrame',refresh) end
 end
 local tab=host.activeSubframe or 'PaperDollFrame'
 if not panes[tab] then return end
 local key=tab=='PVPRankFrame' and 'honor' or 'character'
 if not owns(key) then restore(skin); return end
 if not host:IsShown() then return end
 if not skin then skin=createSkin(host) end
 if skin.active~=tab then restore(skin); skin.active=tab end
 apply(skin,key)
end

addon.RefreshCharacterWindows=refresh

function addon.InitializeCharacterWindows()
 if not driver then
  driver=CreateFrame('Frame')
  driver:RegisterEvent('ADDON_LOADED')
  driver:SetScript('OnEvent',function(_,event,name)
   if event=='PLAYER_REGEN_ENABLED' or nativeModules[name] then refresh() end
  end)
 end
 refresh()
end
