local _, addon = ...

local WHITE = [[Interface\Buttons\WHITE8X8]]
local PANEL_STYLE = {bgFile=WHITE,edgeFile=WHITE,edgeSize=1}
local COMPETING_TRACKERS = {'!KalielsTracker','KalielsTracker','SylingTracker','EskaQuestTracker'}
local GOLD = {1,.81,.26}
local tracker, panel, events
local headerStyles = {}
local styledFonts = setmetatable({},{__mode='k'})
local observedModules = setmetatable({},{__mode='k'})
local observedBlocks = setmetatable({},{__mode='k'})
local lineSize, headerSize, titleSize
local savedStockOpacity
local skinActive = false
local pending = false
local warnedConflict = false
local compactionTimer, compactBackground
local hiddenModules = {}
local hiddenHeader
local masked = setmetatable({},{__mode='k'})

local function inCombat()
 return InCombatLockdown and InCombatLockdown()
end

local function public(value)
 return not (issecretvalue and issecretvalue(value))
end

local function setting(key,fallback)
 local value=addon.OptionValue and addon.OptionValue(key)
 if type(value)==type(fallback) then return value end
 return fallback
end

local function enabled()
 return addon.OptionEnabled and addon.OptionEnabled('objectives')
end

local function conflictingTracker()
 if not (C_AddOns and C_AddOns.IsAddOnLoaded) then return end
 for _,name in ipairs(COMPETING_TRACKERS) do
  if C_AddOns.IsAddOnLoaded(name) then return name end
 end
end

local function createPanel(parent)
 local frame=CreateFrame('Frame',nil,parent,'BackdropTemplate')
 frame:SetFrameLevel(parent:GetFrameLevel())
 frame:EnableMouse(false)
 frame:SetBackdrop(PANEL_STYLE)
 return frame
end

local function snapshotHeader(header)
 local style={
  panel=createPanel(header),
  color=header.Text and {header.Text:GetTextColor()},
  tint=header.Background and {header.Background:GetVertexColor()},
 }
 style.panel:SetPoint('TOPLEFT',header,'TOPLEFT',0,-2)
 style.panel:SetPoint('BOTTOMRIGHT',header,'BOTTOMRIGHT',0,2)
 style.panel:SetBackdropColor(.08,.115,.165,.92)
 headerStyles[header]=style
 return style
end

local function styleHeader(header,useDak)
 if not header or (header.IsForbidden and header:IsForbidden()) then return end
 local style=headerStyles[header]
 if not style then
  if not useDak then return end
  style=snapshotHeader(header)
 end
 if useDak then
  local goldBorder=addon.OptionEnabled('objectivesGoldBorder')==true
  if style.goldBorder~=goldBorder then
   style.goldBorder=goldBorder
   local r,g,b=.37,.49,.63
   if goldBorder then r,g,b=.86,.68,.33 end
   style.panel:SetBackdropBorderColor(r,g,b,.58)
  end
 end
 if style.active==useDak then return end
 style.active=useDak
 style.panel:SetShown(useDak)
 if style.tint and header.Background then
  if useDak then
   -- Keep the native background region for its show and fade animations.
   header.Background:SetVertexColor(0,0,0,0)
  else
   header.Background:SetVertexColor(unpack(style.tint))
  end
 end
 if style.color and header.Text then
  header.Text:SetTextColor(unpack(useDak and GOLD or style.color))
 end
end

local function styleHeaders(useDak)
 if useDak then
  styleHeader(tracker.Header,true)
  for _,module in ipairs(tracker.modules or {}) do
   styleHeader(module.Header,true)
  end
 else
  for header in pairs(headerStyles) do styleHeader(header,false) end
 end
end

local function restoreFonts()
 if not addon.ApplyNativeUIFont then return end
 for font in pairs(styledFonts) do
  pcall(addon.ApplyNativeUIFont,font,false)
  styledFonts[font]=nil
 end
end

local function styleFont(font,size)
 if not public(font) or not (font and font.GetFont and font.SetFont)
  or (font.IsForbidden and font:IsForbidden())
  or (font.IsProtected and font:IsProtected()) then return end
 styledFonts[font]=true
 pcall(addon.ApplyNativeUIFont,font,true,size)
end

local function styleLine(line)
 if public(line) and line then
  styleFont(line.Text,lineSize)
  styleFont(line.Dash,lineSize)
 end
end

local function styleBlockTitle(block)
 styleFont(block.HeaderText,titleSize)
 local popup=block.Contents
 if public(popup) and popup then
  styleFont(popup.QuestName)
  styleFont(popup.TopText)
  styleFont(popup.BottomText)
 end
end

local function styleBlock(block)
 if not public(block) or not block or (block.IsForbidden and block:IsForbidden()) then return end
 styleBlockTitle(block)
 if block.GetLine and hooksecurefunc and not observedBlocks[block] then
  -- GetLine has acquired the row but Blizzard has yet to measure wrapped text.
  hooksecurefunc(block,'GetLine',function(self,key)
   local module=self.parentModule
   if skinActive and module and module.parentContainer==tracker and public(key) then
    styleLine(self.usedLines[key])
   end
  end)
  observedBlocks[block]=true
 end
 for _,line in pairs(block.usedLines or {}) do styleLine(line) end
 for region in pairs(block.addedRegions or {}) do
  if public(region) and not (region.IsForbidden and region:IsForbidden()) then
   styleFont(region.Label)
   styleFont(region.HotKey)
   styleFont(region.Count)
   local bar=region.Bar
   if public(bar) and bar then styleFont(bar.Label) end
  end
 end
end

local function styleFonts()
 if not addon.ApplyNativeUIFont then return end
 styleFont(tracker.Header and tracker.Header.Text,headerSize)
 for _,module in ipairs(tracker.modules or {}) do
  if not (module.IsForbidden and module:IsForbidden()) then
   styleFont(module.Header and module.Header.Text,headerSize)
   if module.GetBlock and hooksecurefunc and not observedModules[module] then
    hooksecurefunc(module,'GetBlock',function(self,id,template)
     if not (skinActive and self.parentContainer==tracker and public(id) and public(template)) then return end
     local blocks=self.usedBlocks[template or self.blockTemplate]
     if blocks then styleBlock(blocks[id]) end
    end)
    observedModules[module]=true
   end
   if module.EnumerateActiveBlocks then module:EnumerateActiveBlocks(styleBlock) end
  end
 end
end

local function updatePanel()
 if not skinActive then return end
 local native=tracker.NineSlice
 local showPanel=setting('objectivesPanel',true)
 local render=showPanel and not compactBackground and tracker:IsShown()
  and (not tracker.IsCollapsed or not tracker:IsCollapsed())
  and native:IsShown()
 if render then
  local opacity=math.max(0,math.min(100,setting('objectivesOpacity',60)))/100
  if setting('objectivesReadable',false) then opacity=opacity+.8*opacity*(1-opacity) end
  panel:SetBackdropColor(.066667,.094118,.133333,opacity)
  local r,g,b=.37,.49,.63
  if addon.OptionEnabled('objectivesGoldBorder') then r,g,b=.79,.63,.33 end
  panel:SetBackdropBorderColor(r,g,b,math.min(1,opacity*1.3))
 end
 panel:SetShown(render)
end

local function updateBackgroundAlpha()
 if compactBackground or setting('objectivesPanel',true) then
  tracker.NineSlice:SetAlpha(0)
 else
  tracker.NineSlice:SetAlpha(savedStockOpacity)
 end
end

local function publicNumber(value)
 return type(value)=='number' and not (issecretvalue and issecretvalue(value))
end

local function screenRect(frame)
 if not frame or not frame.GetRect or not frame.GetEffectiveScale
  or (frame.IsForbidden and frame:IsForbidden()) then return end
 local left,bottom,width,height=frame:GetRect()
 local scale=frame:GetEffectiveScale()
 if not (publicNumber(left) and publicNumber(bottom) and publicNumber(width)
  and publicNumber(height) and publicNumber(scale) and width>0 and height>0 and scale>0) then return end
 return left*scale,bottom*scale,(left+width)*scale,(bottom+height)*scale
end

local function bagsOverlapTracker()
 local left,bottom,right,top=screenRect(tracker.NineSlice)
 if not left then return false end
 local function overlaps(bag)
  if not (bag and bag.IsVisible) or (bag.IsForbidden and bag:IsForbidden()) or not bag:IsVisible() then return false end
  local x,y,r,t=screenRect(bag)
  return x and left<r and right>x and bottom<t and top>y
 end
 if overlaps(ContainerFrameCombinedBags) then return true end
 for index=1,math.max(7,NUM_CONTAINER_FRAMES or 0) do
  if overlaps(_G['ContainerFrame'..index]) then return true end
 end
 return false
end

local function hidingQuests()
 return addon.ContextHidesQuests and addon.ContextHidesQuests() or false
end

local function questModule(module)
 return module==QuestObjectiveTracker or module==CampaignQuestObjectiveTracker or module==WorldQuestObjectiveTracker
  or (public(module.tag) and module.tag=='quest')
end

-- Quest item buttons can protect their ancestors during lockdown. A native
-- update can make the module visible again then. Change only opacity until
-- Show/Hide is safe and keep the native ownership of clicks and animations.
local function mask(frame,hide)
 if not frame or (not hide and not masked[frame]) or (frame.IsForbidden and frame:IsForbidden()) then return end
 local alpha=frame:GetAlpha()
 if not publicNumber(alpha) then return end
 if hide then
  if alpha~=0 then
   masked[frame]=alpha
   frame:SetAlpha(0)
  end
 else
  if alpha==0 then frame:SetAlpha(masked[frame]) end
  masked[frame]=nil
 end
end

local function updateEmptyHeader(empty,locked)
 local header=tracker.Header
 if not header or (header.IsForbidden and header:IsForbidden()) then return end
 if not locked then
  if empty and header:IsShown() then
   hiddenHeader=header
   header:Hide()
  elseif not empty and hiddenHeader==header then
   hiddenHeader=nil
   header:Show()
  end
 end
 mask(header,empty and locked)
 mask(panel,empty and locked)
 mask(tracker.NineSlice,empty and (locked or not skinActive))
end

-- Bag overlap and activity views can hide the same module. Restore it once,
-- only after both have released it and Blizzard still has content for it.
local function restoreModules(keepQuestsHidden)
 if not next(hiddenModules) then return end
 local collapsed=tracker.IsCollapsed and tracker:IsCollapsed()
 for module in pairs(hiddenModules) do
  if not (keepQuestsHidden and questModule(module)) then
   if not collapsed and not (module.IsForbidden and module:IsForbidden()) and module:GetParent()==tracker
    and (not module.IsDisplayable or module:IsDisplayable()) then
    module:Show()
   end
   hiddenModules[module]=nil
  end
 end
end

local function updateCompaction()
 local locked=inCombat()
 if locked and not hidingQuests() and not next(masked) then return end
 local editor=EditModeManagerFrame
 local editing=editor and editor.IsEditModeActive and editor:IsEditModeActive()
 local active=not editing and tracker:IsShown()
 local expanded=active and (not tracker.IsCollapsed or not tracker:IsCollapsed())
 local bags=not locked and skinActive and expanded and setting('objectivesCompactWithBags',true) and bagsOverlapTracker()
 local quests=active and hidingQuests()
 if not locked and not bags then restoreModules(quests and expanded) end
 local compact=bags or false
 local empty=quests
 if bags or quests or next(masked) then
  for _,module in ipairs(tracker.modules or {}) do
   if module.Hide and not (module.IsForbidden and module:IsForbidden()) then
    local quest=questModule(module)
    local shown=module:IsShown()
    -- Keep the header for scenario or other live objectives, including
    -- their expand button if the user manually collapsed the tracker.
    if not quest and (shown or hiddenModules[module]
     or (not locked and not expanded and module.IsDisplayable and module:IsDisplayable())) then
     empty=false
    end
    -- Native OnHide interrupts slides. Wait until the animation finishes.
    if not locked and expanded and (bags or (quests and quest)) and shown and not module.slideInfo then
     hiddenModules[module]=true
     module:Hide()
    end
    mask(module,quests and quest and shown and (locked or module.slideInfo))
    if hiddenModules[module] then compact=true end
   end
  end
 end
 updateEmptyHeader(empty,locked)
 if locked or not skinActive then return end
 compact=compact or empty
 if compact~=compactBackground then
  compactBackground=compact
  updateBackgroundAlpha()
  updatePanel()
 end
end

local function restoreNative()
 if not skinActive then return end
 if compactionTimer then compactionTimer:Cancel();compactionTimer=nil end
 restoreModules()
 compactBackground=false
 skinActive=false
 panel:Hide()
 styleHeaders(false)
 restoreFonts()
 tracker.NineSlice:SetAlpha(savedStockOpacity)
 savedStockOpacity=nil
end

function addon.RefreshObjectiveVisibility()
 if not tracker then
  if hidingQuests() then addon.InitializeObjectives() end
  return
 end
 updateCompaction()
 if (skinActive and setting('objectivesCompactWithBags',true)) or hidingQuests() then
  if not compactionTimer and C_Timer and C_Timer.NewTicker then compactionTimer=C_Timer.NewTicker(.2,updateCompaction) end
 elseif compactionTimer then
  compactionTimer:Cancel()
  compactionTimer=nil
 end
end

function addon.RefreshObjectives()
 if inCombat() then
  if events then pending=true end
  if tracker then addon.RefreshObjectiveVisibility() end
  return
 end
 pending=false
 if not enabled() then
  restoreNative()
  if tracker then addon.RefreshObjectiveVisibility() end
  return
 end
 if not tracker then
  addon.InitializeObjectives()
  return
 end
 if not skinActive then
  if not panel then
   panel=createPanel(tracker)
   panel:SetPoint('BOTTOMRIGHT',tracker.NineSlice,'BOTTOMRIGHT',4,-2)
   panel:Hide()
  end
  mask(tracker.NineSlice,false)
  savedStockOpacity=tracker.NineSlice:GetAlpha()
  skinActive=true
 end
 addon.RefreshObjectiveVisibility()
 updateBackgroundAlpha()
 styleHeaders(setting('objectivesHeaders',true))
 local size=setting('objectivesFont',0)
 lineSize=size>=12 and math.min(20,math.floor(size+.5)) or nil
 headerSize=lineSize and lineSize+2
 titleSize=setting('objectivesCompactTitles',false) and 12 or lineSize
 -- Extend only our backing behind badges. Blizzard owns clickable rows and item gutters.
 local left=setting('objectivesReadable',false) and -19 or -5
 panel:SetPoint('TOPLEFT',tracker.Header or tracker,'TOPLEFT',left,3)
 styleFonts()
 updatePanel()
end

function addon.InitializeObjectives()
 if not enabled() and not hidingQuests() then return end
 if conflictingTracker() then
  if not warnedConflict then
   warnedConflict=true
   print('Dak UI: Objective Tracker skin is paused while another tracker is loaded.')
  end
  return
 end
 if not tracker then
  local native=ObjectiveTrackerFrame
  if not native or not native.NineSlice or (native.IsForbidden and native:IsForbidden()) then
   if not events then
    events=CreateFrame('Frame')
    events:RegisterEvent('ADDON_LOADED')
    events:SetScript('OnEvent',function(self,event,loaded)
     if event=='ADDON_LOADED' and loaded=='Blizzard_ObjectiveTracker' then
      self:UnregisterEvent('ADDON_LOADED')
      addon.InitializeObjectives()
     elseif event=='PLAYER_REGEN_ENABLED' and pending then
      addon.RefreshObjectives()
     end
    end)
   end
   return
  end
  tracker=native

  if not events then events=CreateFrame('Frame') end
  events:UnregisterEvent('ADDON_LOADED')
  events:RegisterEvent('PLAYER_REGEN_ENABLED')
  events:SetScript('OnEvent',function()
   if pending then addon.RefreshObjectives()
   else updateCompaction() end
  end)

  if hooksecurefunc then
   hooksecurefunc(tracker,'Update',function()
    if hidingQuests() then updateCompaction() end
    if not skinActive then return end
    -- Native updates continue adding and recycling labels while in combat.
    -- Keep geometry and panel changes deferred.
    styleFonts()
    if inCombat() then pending=true;return end
    styleHeaders(setting('objectivesHeaders',true))
    updatePanel()
   end)
   hooksecurefunc(tracker,'SetBackgroundAlpha',function(_,alpha)
    if not skinActive then return end
    savedStockOpacity=alpha
    if compactBackground or setting('objectivesPanel',true) then
     if inCombat() then pending=true else tracker.NineSlice:SetAlpha(0) end
    end
   end)
  end
 end
 addon.RefreshObjectives()
end
