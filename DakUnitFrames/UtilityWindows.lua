local _, addon = ...

local entries={}
local driver

local function available(region)
 local kind=type(region)
 return (kind=='table' or kind=='userdata') and not (region.IsForbidden and region:IsForbidden())
end

local function publicNumber(value)
 return not (issecretvalue and issecretvalue(value)) and type(value)=='number'
end

local function dim(state,region,factor)
 if not (available(region) and region.GetAlpha and region.SetAlpha) then return end
 local alpha=region:GetAlpha()
 if not publicNumber(alpha) then return end
 local original=state.original[region]
 if not original or math.abs(alpha-original.applied)>.001 then
  local applied=alpha*factor
  state.original[region]={alpha=alpha,applied=applied}
  if alpha~=applied then region:SetAlpha(applied) end
 end
end

local function font(state,region)
 if not (available(region) and region.GetFont and region.SetFont) then return end
 addon.ApplyNativeUIFont(region,true,nil,true)
 state.fonts[region]=true
end

local function button(state,control)
 if available(control) and control.GetFontString then font(state,control:GetFontString()) end
end

local panels={
 {name='MerchantFrame',option='interactionWindows',elv='merchant',
  labels={'MerchantPageText'},buttons={'MerchantFrameTab1','MerchantFrameTab2'},
  detail=function(state)
   dim(state,MerchantFrameBottomLeftBorder,.22)
   for index=1,12 do
    local item=_G['MerchantItem'..index]
    if item then font(state,item.Name) end
   end
  end},
 {name='TradeFrame',option='interactionWindows',elv='trade',
  labels={'TradeFramePlayerNameText','TradeFrameRecipientNameText','TradeFramePlayerEnchantText','TradeFrameRecipientEnchantText'},
  buttons={'TradeFrameTradeButton','TradeFrameCancelButton'}},
 {name='GossipFrame',option='interactionWindows',elv='gossip',detail=function(state,host)
   button(state,host.GreetingPanel and host.GreetingPanel.GoodbyeButton)
  end},
 {name='QuestFrame',option='interactionWindows',elv='quest',
  buttons={'QuestFrameAcceptButton','QuestFrameDeclineButton','QuestFrameCompleteButton',
   'QuestFrameCompleteQuestButton','QuestFrameGoodbyeButton','QuestFrameGreetingGoodbyeButton'}},
 {name='TaxiFrame',option='interactionWindows',elv='taxi',detail=function(state,host)
   for _,name in ipairs({'TopLeftCorner','TopRightCorner','BotLeftCorner','BotRightCorner',
    'TopBorder','BottomBorder','LeftBorder','RightBorder'}) do dim(state,host[name],0) end
  end},
 {name='PetStableFrame',option='interactionWindows',elv='stable',
  labels={'PetStableLevelText','PetStableLoyaltyText','PetStableSlotText','PetStableCostLabel'},
  detail=function(state,host) button(state,host.purchaseButton) end},
 {name='InspectFrame',option='inspectWindow',elv='inspect',
  buttons={'InspectFrameTab1','InspectFrameTab2','InspectFrameTab3'}},
 {name='DressUpFrame',option='inspectWindow',elv='dressingroom',
  buttons={'DressUpFrameCancelButton','DressUpFrameResetButton'}},
 {name='LegacySystemFrame',option='legacyWindow',elv='legacy',detail=function(state,host)
   for _,name in ipairs({'RewardTrackPage','ChallengesPage','TreePage'}) do
    local page=host[name]
    if page then dim(state,page.Background,.58) end
   end
   local tree=host.TreePage
   local traits=tree and tree.LegacyTreeTraitPanel
   local summary=tree and tree.LegacyTreePointSummary
   if traits then button(state,traits.ApplyButton) end
   if summary then font(state,summary.AvailablePointsLabel) end
  end},
 {name='MacroFrame',option='macroWindow',elv='macro',
  labels={'MacroFrameEnterMacroText','MacroFrameCharLimitText'},
  buttons={'MacroFrameTab1','MacroFrameTab2','MacroEditButton','MacroSaveButton','MacroCancelButton',
   'MacroDeleteButton','MacroNewButton','MacroExitButton'}},
}

local function restore(state)
 if not (state and state.active) then return end
 for region,saved in pairs(state.original) do
  if available(region) then
   local alpha=region:GetAlpha()
   if publicNumber(alpha) and math.abs(alpha-saved.applied)<=.001 then region:SetAlpha(saved.alpha) end
  end
 end
 for region in pairs(state.fonts) do addon.ApplyNativeUIFont(region,false,nil,true) end
 state.original,state.fonts={},{}
 state.background:Hide()
 for _,edge in ipairs(state.edges) do edge:Hide() end
 state.active=nil
end

local function apply(state,host,config)
 state.active=true
 -- Inset art includes maps, models and quest parchment. Only the outer shell is replaced.
 for _,field in ipairs({'Bg','NineSlice','TopTileStreaks','TitleBg'}) do dim(state,host[field],0) end
 font(state,host.TitleContainer and host.TitleContainer.TitleText or host.TitleText)
 if config.labels then
  for _,name in ipairs(config.labels) do font(state,_G[name]) end
 end
 if config.buttons then
  for _,name in ipairs(config.buttons) do button(state,_G[name]) end
 end
 if config.detail then config.detail(state,host) end

 state.background:SetColorTexture(.066667,.094118,.133333,.98)
 state.background:Show()
 for _,edge in ipairs(state.edges) do
  edge:SetColorTexture(.38,.47,.57,.9)
  edge:Show()
 end
end

function addon.RefreshUtilityWindows()
 if InCombatLockdown() then
  if driver then driver:RegisterEvent('PLAYER_REGEN_ENABLED') end
  return
 end
 if driver then driver:UnregisterEvent('PLAYER_REGEN_ENABLED') end
 local loaded=C_AddOns and C_AddOns.IsAddOnLoaded
 local competing=loaded and (loaded('Aurora') or loaded('Skinner'))
 local engine=type(ElvUI)=='table' and ElvUI[1]
 local skins=engine and engine.private and engine.private.skins
 local blizzard=skins and skins.blizzard
 for _,config in ipairs(panels) do
  local host=_G[config.name]
  local entry=entries[config.name]
  if entry and entry.host~=host then
   restore(entry.skin)
   entries[config.name],entry=nil,nil
  end
  local enabled=addon.OptionEnabled(config.option) and not competing
   and not (blizzard and blizzard.enable and blizzard[config.elv])
  if enabled and available(host) then
   if not entry then
    entry={host=host}
    entries[config.name]=entry
    host:HookScript('OnShow',addon.RefreshUtilityWindows)
   end
   if host:IsShown() then
    entry.skin=entry.skin or addon.CreateNativeWindowChrome(host)
    apply(entry.skin,host,config)
   end
  elseif entry then restore(entry.skin) end
 end
end

function addon.InitializeUtilityWindows()
 if not driver then
  driver=CreateFrame('Frame')
  driver:RegisterEvent('ADDON_LOADED')
  local watched={Blizzard_UIPanels_Game=true,Blizzard_InspectUI=true,Blizzard_StableUI=true,
   Blizzard_LegacySystem=true,Blizzard_MacroUI=true,ElvUI=true,Aurora=true,Skinner=true}
  driver:SetScript('OnEvent',function(_,event,name)
   if event=='PLAYER_REGEN_ENABLED' or watched[name] then addon.RefreshUtilityWindows() end
  end)
 end
 addon.RefreshUtilityWindows()
end
