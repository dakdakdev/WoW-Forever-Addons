local _, addon = ...

local panels, rows = {}, {}
local observed, scrollBoxes = {}, {}
local events, stack, hookedStack, compactContainer, restorePending
local rollDock, rollDockGeometry
local rollPreview, rollHandles, rollSpec, editingRolls, showRollPreview
local activeRows = {}
local stackPad, rowGap, headerHeight = 4, 2, 23
local previewWidth, previewHeight = 277+2*stackPad, 67+headerHeight+2*stackPad
local panelKinds = {
 GroupLootFrame1='roll', GroupLootFrame2='roll',
 GroupLootFrame3='roll', GroupLootFrame4='roll',
 GamepadGroupLootRollFrame='gamepad', GroupLootHistoryFrame='history',
 LootFrame='pickup',
}

local function available(region)
 return region and not (region.IsForbidden and region:IsForbidden())
end

local function enabled(kind)
 if not addon.OptionEnabled('lootWindows') then return false end
 local engine=type(ElvUI)=='table' and ElvUI[1]
 local private=engine and engine.private
 local general=private and private.general
 local skins=private and private.skins
 local blizzard=skins and skins.blizzard
 if kind=='roll' or kind=='gamepad' then return not (general and general.lootRoll) end
 if kind=='pickup' and general and general.loot then return false end
 return not (blizzard and blizzard.enable and blizzard.loot)
end

local function plainAlpha(region)
 if not available(region) or not region.GetAlpha or not region.SetAlpha then return end
 local alpha=region:GetAlpha()
 if not (issecretvalue and issecretvalue(alpha)) and type(alpha)=='number' then return alpha end
end

local function mask(skin,region)
 local alpha=plainAlpha(region)
 if alpha==nil then return end
 if skin.alpha[region]==nil then skin.alpha[region]=alpha end
 if alpha~=0 then region:SetAlpha(0) end
end

local function font(skin,region)
 if not available(region) or not region.GetFont or not region.SetFont then return end
 addon.ApplyNativeUIFont(region,true)
 skin.fonts[region]=true
end

local function createSkin(host,behind)
 local surface=host
 if behind then
  -- Blizzard sets the rolling timer one level behind the roll card.
  surface=CreateFrame('Frame',nil,host)
  surface:SetAllPoints(host)
  surface:EnableMouse(false)
 end
 local background=surface:CreateTexture(nil,'BACKGROUND',nil,-7)
 background:SetAllPoints()
 local edges={}
 for _,side in ipairs({'TOP','BOTTOM','LEFT','RIGHT'}) do
  local edge=surface:CreateTexture(nil,'BORDER',nil,-1)
  if side=='TOP' or side=='BOTTOM' then
   edge:SetPoint(side..'LEFT')
   edge:SetPoint(side..'RIGHT')
   edge:SetHeight(1)
  else
   edge:SetPoint('TOP'..side)
   edge:SetPoint('BOTTOM'..side)
   edge:SetWidth(1)
  end
  edges[#edges+1]=edge
 end
 return {host=host,surface=surface,bg=background,edges=edges,alpha={},fonts={}}
end

local function paint(skin,item)
 if skin.host~=skin.surface then
  skin.surface:SetFrameLevel(math.max(0,skin.host:GetFrameLevel()-2))
 end
 local opacity=(addon.OptionValue('lootWindowsOpacity') or 92)/100
 local gold=addon.OptionEnabled('lootWindowsGoldBorder')
 if item then skin.bg:SetColorTexture(.10,.14,.20,opacity)
 else skin.bg:SetColorTexture(.066667,.094118,.133333,opacity) end
 skin.bg:Show()
 for _,edge in ipairs(skin.edges) do
  if gold then edge:SetColorTexture(.86,.68,.35,opacity)
  else edge:SetColorTexture(.32,.45,.60,opacity) end
  edge:Show()
 end
 skin.active=true
end

local function restore(skin)
 if not (skin and skin.active) then return end
 for region,alpha in pairs(skin.alpha) do
  if plainAlpha(region)==0 then region:SetAlpha(alpha) end
 end
 for region in pairs(skin.fonts) do addon.ApplyNativeUIFont(region,false) end
 if skin.historyButton then skin.historyButton:Hide() end
 skin.bg:Hide()
 for _,edge in ipairs(skin.edges) do edge:Hide() end
 wipe(skin.alpha)
 wipe(skin.fonts)
 skin.active=false
end

local function addHistoryButton(parent,inHeader)
 local button=CreateFrame('Button',nil,parent)
 button:SetSize(inHeader and 63 or 37,17)
 if inHeader then button:SetPoint('TOPRIGHT',parent,'TOPRIGHT',-5,-3)
 else button:SetPoint('BOTTOMRIGHT',parent,'BOTTOMRIGHT',-4,5) end
 local background=button:CreateTexture(nil,'BACKGROUND')
 background:SetAllPoints()
 background:SetColorTexture(.13,.19,.27,1)
 local highlight=button:CreateTexture(nil,'HIGHLIGHT')
 highlight:SetAllPoints()
 highlight:SetColorTexture(.28,.42,.59,.55)
 local caption=addon.NewUIFontString(button,'OVERLAY',nil,inHeader and 11 or 9)
 caption:SetPoint('CENTER')
 caption:SetText('History')
 caption:SetTextColor(.87,.92,1)
 button:SetScript('OnClick',function() addon.OpenLootHistory() end)
 button:SetScript('OnEnter',function(self)
  GameTooltip:SetOwner(self,'ANCHOR_TOP')
  GameTooltip:SetText('Open Loot History')
  GameTooltip:Show()
 end)
 button:SetScript('OnLeave',function(self)
  if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
 end)
 return button
end

local function createStack(container)
 local frame=CreateFrame('Frame',nil,container)
 frame:SetFrameStrata('DIALOG')
 frame:EnableMouse(false)
 local skin=createSkin(frame,false)
 local title=addon.NewUIFontString(frame,'OVERLAY',nil,13)
 title:SetPoint('TOPLEFT',8,-5)
 title:SetText(LOOT_ROLLS or 'Loot Rolls')
 local divider=frame:CreateTexture(nil,'BORDER')
 divider:SetPoint('TOPLEFT',4,-headerHeight)
 divider:SetPoint('TOPRIGHT',-4,-headerHeight)
 divider:SetHeight(1)
 divider:SetColorTexture(.32,.45,.60,.75)
 addHistoryButton(frame,true)
 return skin
end

local function setJoined(skin,joined)
 if not (skin and skin.active) then return end
 skin.bg:SetShown(not joined)
 for _,edge in ipairs(skin.edges) do edge:SetShown(not joined) end
 skin.historyButton:SetShown(not joined)
end

local function showSeparateCards()
 if stack then stack.host:Hide() end
 wipe(activeRows)
 for frame,skin in pairs(panels) do
  if skin.historyButton and frame:IsShown() then setJoined(skin,false) end
 end
end

local function plain(value)
 return not (issecretvalue and issecretvalue(value))
end

local function finite(value)
 return plain(value) and type(value)=='number' and value==value and math.abs(value)<=32768
end

local function gamepadActive()
 return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
end

local function savedRollPosition()
 local layouts=DakUnitFramesDB and DakUnitFramesDB.nativeLayout
 local position=layouts and layouts.lootRolls
 if type(position)=='table' and finite(position.x) and finite(position.y) then return position.x,position.y end
end

local function constrainPosition(x,y,width,height)
 local w,h=UIParent:GetSize()
 return math.max(6-w/2,math.min(w/2-width-6,x)), math.min(h/2-6,math.max(6-h/2+height,y))
end

local function positionDock(x,y,width,height)
 x,y=constrainPosition(x,y,width,height)
 local previous=rollDockGeometry
 if previous and x==previous[1] and y==previous[2] and width==previous[3] and height==previous[4] then return true end
 local ok=pcall(rollDock.SetSize,rollDock,width,height)
 if ok then ok=pcall(rollDock.SetPoint,rollDock,'TOPLEFT',UIParent,'CENTER',x,y) end
 if ok then
  local measured,point,parent,anchor,left,top=pcall(rollDock.GetPoint,rollDock,1)
  local sized,w,h=pcall(rollDock.GetSize,rollDock)
  ok=measured and point=='TOPLEFT' and parent==UIParent and anchor=='CENTER'
    and finite(left) and finite(top) and math.abs(left-x)<.01 and math.abs(top-y)<.01
    and sized and finite(w) and finite(h) and math.abs(w-width)<.01 and math.abs(h-height)<.01
 end
 if not ok then
  if previous then
   pcall(rollDock.SetSize,rollDock,previous[3],previous[4])
   pcall(rollDock.SetPoint,rollDock,'TOPLEFT',UIParent,'CENTER',previous[1],previous[2])
  end
  return false
 end
 rollDockGeometry={x,y,width,height}
 return true
end

local function rollAnchor(card,container)
 if card.GetNumPoints then
  local ok,count=pcall(card.GetNumPoints,card)
  if not ok or not plain(count) or count~=1 then return end
 end
 local ok,point,relative,anchor,x,y=pcall(card.GetPoint,card,1)
 if ok and plain(point) and plain(relative) and plain(anchor) and plain(x) and plain(y)
    and point=='CENTER' and (relative==container or rollDock and relative==rollDock)
    and anchor=='BOTTOM' and x==0 and finite(y) then
  return relative,y
 end
end

local function compactRows(container,inCombat)
 local x,y=savedRollPosition()
 local target=container
 if x then
  if not rollDock then
   rollDock=CreateFrame('Frame',nil,UIParent)
   rollDock:EnableMouse(false)
  end
  if inCombat and rollDock.IsProtected and rollDock:IsProtected() then return end
  target=rollDock
 end
 local placements={}
 local offset,width=stackPad,0
 for _,card in ipairs(activeRows) do
  local original,previous=rollAnchor(card,container)
  local ok,height=pcall(card.GetHeight,card)
  if not original or not ok or not finite(height) or height<=0 then return end
  if x then
   local measured,w=pcall(card.GetWidth,card)
   if not measured or not finite(w) or w<=0 then return end
   width=math.max(width,w)
  end
  local center=offset+height/2
  local changes=target~=original or math.abs(center-previous)>.01
  if inCombat and (changes or x) and card.IsProtected and card:IsProtected() then return end
  if changes then
   placements[#placements+1]={card=card,original=original,previous=previous,center=center}
  end
  offset=offset+height+rowGap
 end
 local height=offset-rowGap+headerHeight+stackPad
 if x and not rollDockGeometry and not positionDock(x,y,width+2*stackPad,height) then return end
 local function rollback(index)
  for changed=index,1,-1 do
   local old=placements[changed]
   local relative,actual=rollAnchor(old.card,container)
   if relative~=old.original or actual~=old.previous then
    pcall(old.card.SetPoint,old.card,'CENTER',old.original,'BOTTOM',0,old.previous)
   end
  end
 end
 for i,move in ipairs(placements) do
  -- Use Blizzard's existing anchor key so a rejected write leaves the card
  -- placed. If any card refuses the new position, restore the earlier ones.
  local card=move.card
  local ok=pcall(card.SetPoint,card,'CENTER',target,'BOTTOM',0,move.center)
  local relative,actual=rollAnchor(card,container)
  if not ok or relative~=target or not actual or math.abs(actual-move.center)>.01 then
   rollback(i)
   return
  end
 end
 if x and not positionDock(x,y,width+2*stackPad,height) then
  rollback(#placements)
  return
 end
 return height,x and target or nil
end

local function updateStack(container,fromNative)
 if container~=GroupLootContainer then return end
 showSeparateCards()
 if gamepadActive() then return end
 if fromNative and compactContainer==container then compactContainer=nil end
 if not (enabled('roll') and available(container) and container:IsShown() and type(container.rollFrames)=='table') then return end

 local count=0
 for i=1,container.maxIndex or 0 do
  local card=container.rollFrames[i]
  if card then
   -- Bonus rolls and native loot won alerts share this container. Leave the
   -- native geometry in place whenever one of those is present.
   if not available(card) or panelKinds[card:GetName()]~='roll' then
    wipe(activeRows)
    return
   end
   count=count+1
   activeRows[count]=card
  end
 end
 if count==0 then return end

 local inCombat=InCombatLockdown()
 local height,docked=compactRows(container,inCombat)
 if not height then
  wipe(activeRows)
  return
 end
 compactContainer=container
 -- The managed alert layout also owns unrelated neighbors. Keep its native
 -- footprint while locked down even when the individual rows can be packed.
 if not inCombat then
  -- The custom group is detached visually. Leave only a minimal slot in the
  -- alert stack so it does not add a large empty gap between other alerts.
  container:SetHeight(docked and 1 or height)
  if container.layoutParent then container.layoutParent:Layout() end
 end

 local first,last=activeRows[1],activeRows[count]
 if not (stack and stack.host:GetParent()==container) then stack=createStack(container) end
 local panel=stack.host
 panel:SetFrameLevel(math.max(0,first:GetFrameLevel()-3))
 panel:ClearAllPoints()
 if docked then panel:SetAllPoints(docked)
 else
  panel:SetPoint('BOTTOMLEFT',first,'BOTTOMLEFT',-stackPad,-stackPad)
  panel:SetPoint('TOPRIGHT',last,'TOPRIGHT',stackPad,headerHeight+stackPad)
 end
 paint(stack)
 panel:Show()
 for _,card in ipairs(activeRows) do setJoined(panels[card],true) end
end

local function restoreStackLayout()
 if not compactContainer then restorePending=nil;return end
 if InCombatLockdown() then restorePending=true;return end
 local container=compactContainer
 compactContainer,restorePending=nil,nil
 GroupLootContainer_Update(container)
end

local refreshRollLayout
local function updateRollPreview()
 local live=stack and stack.host:IsShown() and stack.host
 if not (editingRolls and (live or showRollPreview) and not InCombatLockdown()
          and enabled('roll') and not gamepadActive() and addon.AttachLayoutHandles) then
  if rollHandles then rollHandles:Hide() end
  if rollPreview then
   rollPreview:Hide()
   if addon.ClearLayoutSelection then addon.ClearLayoutSelection(rollPreview) end
  end
  return
 end
 if not rollPreview then
  rollPreview=CreateFrame('Frame',nil,UIParent)
  rollPreview:EnableMouse(false)
  rollSpec={region=rollPreview,name='Loot rolls',page='Loot'}
  rollSpec.setPosition=function(x,y)
   if not editingRolls or InCombatLockdown() or not DakUnitFramesDB or not (finite(x) and finite(y)) then return end
   DakUnitFramesDB.nativeLayout=DakUnitFramesDB.nativeLayout or {}
   DakUnitFramesDB.nativeLayout.lootRolls={x=x,y=y}
   refreshRollLayout(GroupLootContainer,false)
  end
  rollSpec.reset=function() addon.ResetLootRollLayout() end
 end
 rollPreview:ClearAllPoints()
 if live then
  rollPreview:SetAllPoints(live)
 else
  local x,y=savedRollPosition()
  if not x then x,y=-previewWidth/2,-UIParent:GetHeight()*.12 end
  x,y=constrainPosition(x,y,previewWidth,previewHeight)
  rollPreview:SetSize(previewWidth,previewHeight)
  rollPreview:SetPoint('TOPLEFT',UIParent,'CENTER',x,y)
 end
 rollPreview:Show()
 if not rollHandles then
  rollHandles=addon.AttachLayoutHandles(rollSpec)
  if rollHandles then rollHandles:SetFrameStrata('FULLSCREEN_DIALOG') end
 elseif rollHandles then
  rollHandles:Show()
 end
end

refreshRollLayout=function(container,fromNative)
 if container then updateStack(container,fromNative) end
 updateRollPreview()
end

function addon.SetLootRollLayoutEditing(active)
 editingRolls=active
 if not active then showRollPreview=false end
 updateRollPreview()
end

function addon.SetLootRollLayoutPreview(shown)
 showRollPreview=editingRolls and shown
 updateRollPreview()
end

function addon.ResetLootRollLayout()
 if InCombatLockdown() then return end
 local layouts=DakUnitFramesDB and DakUnitFramesDB.nativeLayout
 if layouts then layouts.lootRolls=nil end
 if compactContainer and rollDockGeometry then restoreStackLayout() end
 refreshRollLayout(GroupLootContainer,false)
end

local function styleRow(frame,kind)
 if not available(frame) then return end
 if not enabled(kind) then restore(rows[frame]);return end
 local history=kind=='history'
 local pickup=kind=='pickup'
 if not (history and frame.ItemName or pickup and frame.Item
     or kind=='gamepad' and frame.Name and frame.LootButtonContainer) then return end
 local skin=rows[frame]
 if not skin then
  skin=createSkin(frame,kind=='gamepad')
  skin.kind=kind
  rows[frame]=skin
 end
 if history then
  local art=frame.BackgroundArtFrame
  mask(skin,art and art.NameFrame)
  mask(skin,art and art.BorderFrame)
  font(skin,frame.ItemName)
  font(skin,frame.WinningRollInfo and frame.WinningRollInfo.WinningRoll)
  font(skin,frame.PendingRollInfo and frame.PendingRollInfo.CurrentWinnerText)
  font(skin,frame.AllPassedInfo and frame.AllPassedInfo.AllPassedText)
 elseif pickup then
  mask(skin,frame.NameFrame)
  mask(skin,frame.BorderFrame)
  font(skin,frame.Text)
  font(skin,frame.QualityText)
 else
  mask(skin,frame.Background)
  mask(skin,frame.Border)
  font(skin,frame.Name)
  font(skin,frame.IconFrame and frame.IconFrame.Count)
 end
 paint(skin,history or pickup)
end

local function stylePanel(frame,kind)
 if not enabled(kind) then restore(panels[frame]);return end
 local skin=panels[frame]
 if not skin then
  skin=createSkin(frame,kind=='roll')
  skin.kind=kind
  if kind=='roll' then skin.historyButton=addHistoryButton(frame) end
  panels[frame]=skin
 end
 if kind=='roll' then
  mask(skin,frame.Background)
  mask(skin,frame.Border)
  font(skin,frame.Name)
  font(skin,frame.IconFrame and frame.IconFrame.Count)
 else
  mask(skin,frame.Bg)
  mask(skin,frame.NineSlice)
  font(skin,frame.TitleContainer and frame.TitleContainer.TitleText)
  font(skin,frame.NoInfoString)
  local box=frame.ScrollBox
  if box and box.ForEachFrame and (not box.GetView or box:GetView()) then
   box:ForEachFrame(function(row) styleRow(row,kind) end)
  end
 end
 paint(skin)
 if kind=='roll' then
  setJoined(skin,stack and stack.host:IsShown() and tContains(activeRows,frame))
 end
end

function addon.RefreshLootWindows()
 if not enabled('roll') then
  showSeparateCards()
  restoreStackLayout()
 end
 for _,skin in pairs(panels) do
  if not enabled(skin.kind) then restore(skin) end
 end
 for _,skin in pairs(rows) do
  if not enabled(skin.kind) then restore(skin) end
 end
 if not addon.OptionEnabled('lootWindows') then
  updateRollPreview()
  return
 end
 if not hookedStack and hooksecurefunc and type(GroupLootContainer_Update)=='function' then
  hooksecurefunc('GroupLootContainer_Update',function(container) refreshRollLayout(container,true) end)
  hookedStack=true
 end
 for name,kind in pairs(panelKinds) do
  local frame=_G[name]
  if available(frame) then
   if not observed[frame] then
    observed[frame]=true
    frame:HookScript('OnShow',function(self) stylePanel(self,kind) end)
   end
   local scroll=frame.ScrollBox
   if kind~='roll' and scroll and not scrollBoxes[scroll] and ScrollUtil and ScrollUtil.AddAcquiredFrameCallback then
    scrollBoxes[scroll]=true
    ScrollUtil.AddAcquiredFrameCallback(scroll,function(_,row) styleRow(row,kind) end,events)
   end
   if frame:IsShown() then stylePanel(frame,kind) end
  end
 end
 if hookedStack then refreshRollLayout(GroupLootContainer,false)
 else updateRollPreview() end
end

function addon.InitializeLootWindows()
 if not events then
  events=CreateFrame('Frame')
  events:RegisterEvent('ADDON_LOADED')
  events:RegisterEvent('PLAYER_REGEN_ENABLED')
  events:RegisterEvent('UI_SCALE_CHANGED')
  events:RegisterEvent('DISPLAY_SIZE_CHANGED')
  events:SetScript('OnEvent',function(_,event,name)
   if event=='PLAYER_REGEN_ENABLED' then
    if restorePending then restoreStackLayout() end
    if hookedStack then refreshRollLayout(GroupLootContainer,false) end
   elseif event=='UI_SCALE_CHANGED' or event=='DISPLAY_SIZE_CHANGED' then
    if editingRolls or savedRollPosition() then refreshRollLayout(GroupLootContainer,false) end
   elseif name=='Blizzard_FrameXML' or name=='Blizzard_UIPanels_Game' or name=='ElvUI' then
    addon.RefreshLootWindows()
   end
  end)
 end
 addon.RefreshLootWindows()
end

function addon.OpenLootHistory()
 local history=GroupLootHistoryFrame
 if not available(history) then
  print('Dak UI: Blizzard’s Loot History window is unavailable.')
  return
 end
 history:Show()
 if history.Raise then history:Raise() end
end
