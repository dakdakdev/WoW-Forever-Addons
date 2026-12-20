local _, addon = ...

local palettes = {
 navy={.066667,.094118,.133333,.98},
 dark={.026,.033,.047,.98},
}
local accents = {
 gold={.82,.63,.29,.9},
 muted={.43,.53,.67,.9},
}
local watcher, host, border, skin, saved, pending
local questPools={
 'titleFramePool','objectiveFramePool','headerFramePool','campaignHeaderFramePool',
 'campaignHeaderMinimalFramePool','covenantCallingsHeaderFramePool',
}

local function available(widget)
 return widget and not (widget.IsForbidden and widget:IsForbidden())
end

local function newRule(parent,edge)
 local rule=parent:CreateTexture(nil,'BORDER',nil,6)
 if edge=='TOP' or edge=='BOTTOM' then
  rule:SetPoint(edge..'LEFT',parent,edge..'LEFT')
  rule:SetPoint(edge..'RIGHT',parent,edge..'RIGHT')
  rule:SetHeight(1)
 else
  rule:SetPoint('TOP'..edge,parent,'TOP'..edge)
  rule:SetPoint('BOTTOM'..edge,parent,'BOTTOM'..edge)
  rule:SetWidth(1)
 end
 return rule
end

local function mask(widget)
 if not available(widget) or not widget.GetAlpha or not widget.SetAlpha then return end
 local alpha=widget:GetAlpha()
 if type(alpha)~='number' or (issecretvalue and issecretvalue(alpha)) then return end
 if saved[widget]==nil then saved[widget]=alpha end
 if alpha~=0 then widget:SetAlpha(0) end
end

local function restore()
 if not saved then return end
 for widget,alpha in pairs(saved) do
  if available(widget) then
   local current=widget:GetAlpha()
   if (not issecretvalue or not issecretvalue(current)) and current==0 then
    widget:SetAlpha(alpha)
   end
  end
 end
 saved=nil
end

local function styleFont(region,fonts)
 local applyFont=addon.ApplyNativeUIFont
 if not (applyFont and available(region) and region.GetFont and region.SetFont) then return end
 local first=not fonts[region]
 applyFont(region,true)
 fonts[region]=true
 return first
end

local function styleTextTree(frame,fonts)
 if not available(frame) then return end
 local changed=styleFont(frame,fonts)
 if frame.GetRegions then
  for _,region in ipairs({frame:GetRegions()}) do
   if styleFont(region,fonts) then changed=true end
  end
 end
 if frame.GetChildren then
  for _,child in ipairs({frame:GetChildren()}) do
   if styleTextTree(child,fonts) then changed=true end
  end
 end
 return changed
end

local function belongsTo(widget,owner)
 while available(widget) do
  if widget==owner then return true end
  widget=widget.GetParent and widget:GetParent()
 end
end

local function questPane()
 local log=host and host.QuestLog
 if log==QuestMapFrame and available(log) and belongsTo(log,host) then return log.QuestsFrame,log end
end

local function restoreFonts(fonts)
 if not addon.ApplyNativeUIFont then return end
 for region in pairs(fonts) do
  addon.ApplyNativeUIFont(region,false)
  fonts[region]=nil
 end
end

local function queueQuestReflow()
 if skin.questReflowQueued or not (C_Timer and C_Timer.After and type(QuestLogQuests_Update)=='function') then return end
 skin.questReflowQueued=true
 C_Timer.After(0,function()
  skin.questReflowQueued=false
  local pane,log=questPane()
  if pane and (not log.IsVisible or log:IsVisible()) and not InCombatLockdown() then QuestLogQuests_Update() end
 end)
end

local function styleQuestList(pane)
 local scroll=pane and pane.ScrollFrame
 if not available(scroll) then return end
 styleTextTree(scroll.SearchBox,skin.fonts)
 styleFont(scroll.NoSearchResultsText,skin.fonts)
 styleFont(scroll.EmptyText,skin.fonts)
 styleTextTree(scroll.Contents and scroll.Contents.StoryHeader,skin.fonts)
 if belongsTo(QuestLogQuestCount,scroll) then styleFont(QuestLogQuestCount,skin.fonts) end
 for _,key in ipairs(questPools) do
  local pool=scroll[key]
  if pool and pool.EnumerateActive then
   for row in pool:EnumerateActive() do
    if styleTextTree(row,skin.fonts) then queueQuestReflow() end
   end
  end
 end
end

local function styleQuestDetailControls(pane)
 local details=pane and pane.DetailsFrame
 if not available(details) then return end
 -- The parchment and rewards use Blizzard's quest fonts and material contrast.
 styleTextTree(details.BackFrame,skin.fonts)
 styleTextTree(details.AbandonButton,skin.fonts)
 styleTextTree(details.ShareButton,skin.fonts)
 styleTextTree(details.TrackButton,skin.fonts)
end

local function questFontsEnabled()
 if not skin or not addon.OptionEnabled('worldMap') then return false end
 if InCombatLockdown() then pending=true;return false end
 return true
end

local function watchQuestFonts(log)
 if skin.questLog==log then return end
 skin.questLog=log
 if log.HookScript then
  log:HookScript('OnShow',function()
   if questFontsEnabled() then styleQuestList(questPane()) end
  end)
 end
 if not hooksecurefunc then return end
 if type(log.SetFrameLayoutIndex)=='function' then
  hooksecurefunc(log,'SetFrameLayoutIndex',function(_,row)
   local pane=questPane()
   if questFontsEnabled() and pane and belongsTo(row,pane.ScrollFrame) then styleTextTree(row,skin.fonts) end
  end)
 end
 if type(QuestLogQuests_Update)=='function' then
  hooksecurefunc('QuestLogQuests_Update',function()
   if questFontsEnabled() then styleQuestList(questPane()) end
  end)
 end
 if type(QuestMapFrame_UpdateQuestDetailsButtons)=='function' then
  hooksecurefunc('QuestMapFrame_UpdateQuestDetailsButtons',function()
   if questFontsEnabled() then styleQuestDetailControls(questPane()) end
  end)
 end
end

local function styleFonts()
 styleFont(skin.title,skin.fonts)
 local pane,log=questPane()
 if pane then
  watchQuestFonts(log)
  styleQuestList(pane)
 end
 styleQuestDetailControls(pane)
 local nav=host.NavBar
 if not (nav and NavBar_GetNumButtons and NavBar_GetButton) then return end
 for i=1,NavBar_GetNumButtons(nav) do
  local button=NavBar_GetButton(nav,i)
  if button and button.GetFontString then styleFont(button:GetFontString(),skin.fonts) end
 end
end

local function apply()
 saved=saved or {}
 mask(border.NineSlice)
 mask(border.TopTileStreaks)
 mask(border.InsetBorderTop)
 styleFonts()
 local panel=palettes[addon.OptionValue('worldMapStyle')] or palettes.navy
 local accent=accents[addon.OptionValue('worldMapAccent')] or accents.gold
 skin.header:SetColorTexture(panel[1],panel[2],panel[3],panel[4])
 skin.header:Show()
 for _,rule in ipairs(skin.rules) do
  rule:SetColorTexture(accent[1],accent[2],accent[3],accent[4])
  rule:Show()
 end
end

local function attach()
 local map=WorldMapFrame
 if not available(map) then return false end
 local frame=map.BorderFrame
 if not (available(frame) and available(frame.NineSlice)) then return false end

 -- Keep the native window and quest UI in place, without touching OpenMap's
 -- map canvas, layers, or controls.
 host,border=map,frame
 local header=border:CreateTexture(nil,'BACKGROUND',nil,4)
 header:SetPoint('TOPLEFT',border,'TOPLEFT',1,-1)
 header:SetPoint('TOPRIGHT',border,'TOPRIGHT',-1,-1)
 header:SetHeight(24)
 local rules={}
 for _,edge in ipairs({'TOP','BOTTOM','LEFT','RIGHT'}) do
  rules[#rules+1]=newRule(border,edge)
 end
 local container=border.TitleContainer
 skin={header=header,rules=rules,title=container and container.TitleText or border.TitleText,
  fonts=setmetatable({},{__mode='k'})}
 watcher:UnregisterEvent('ADDON_LOADED')
 if host.HookScript then host:HookScript('OnShow',addon.RefreshWorldMap) end
 if hooksecurefunc and type(border.SetBorder)=='function' then
  hooksecurefunc(border,'SetBorder',addon.RefreshWorldMap)
 end
 if hooksecurefunc and type(NavBar_AddButton)=='function' then
  hooksecurefunc('NavBar_AddButton',function(nav)
   if nav==host.NavBar and addon.OptionEnabled('worldMap') and not InCombatLockdown() then styleFonts() end
  end)
 end
 return true
end

function addon.RefreshWorldMap()
 local enabled=addon.OptionEnabled('worldMap')
 if not enabled and not watcher then return end
 if not watcher then
  watcher=CreateFrame('Frame')
  watcher:RegisterEvent('PLAYER_REGEN_ENABLED')
  watcher:RegisterEvent('ADDON_LOADED')
  watcher:SetScript('OnEvent',function(_,event,name)
   if (event=='PLAYER_REGEN_ENABLED' and pending)
       or (event=='ADDON_LOADED' and (name=='Blizzard_WorldMap' or name=='OpenMap')) then
    addon.RefreshWorldMap()
   end
  end)
 end
 if InCombatLockdown() then pending=true;return end
 pending=false
 if not enabled then
  restore()
  if skin then
   if next(skin.fonts) then queueQuestReflow() end
   restoreFonts(skin.fonts)
   skin.header:Hide()
   for _,rule in ipairs(skin.rules) do rule:Hide() end
  end
  return
 end
 if not skin and not attach() then return end
 apply()
end

function addon.InitializeWorldMap()
 if addon.OptionEnabled('worldMap') then addon.RefreshWorldMap() end
end
