local _, addon = ...

local driver, skin
local watched = setmetatable({}, {__mode='k'})
local watchedBoxes = setmetatable({}, {__mode='k'})
local loadingEvents = {Blizzard_Collections=true, ElvUI=true, Aurora=true, Skinner=true}
local ambientArt = {
 ['collections-background-tile']=.24,
 ['collections-background-shadow-large']=.34,
 ['collections-background-shadow-small']=.34,
 ['collections-background-corner']=.24,
}

local function available(region)
 local kind=type(region)
 return (kind=='table' or kind=='userdata') and not (region.IsForbidden and region:IsForbidden())
end

local function enabled()
 if not addon.OptionEnabled('collections') then return false end
 local engine=type(ElvUI)=='table' and ElvUI[1]
 local skins=engine and engine.private and engine.private.skins
 local blizzard=skins and skins.blizzard
 if blizzard and blizzard.enable and blizzard.collections then return false end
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
  state.original[region]={alpha=alpha,dimmed=alpha*multiplier}
  region:SetAlpha(alpha*multiplier)
 end
end

local function styleFont(state, region, styled)
 if not (available(region) and region.GetFont and region.SetFont) then return end
 if styled or state.fonts[region] then
  addon.ApplyNativeUIFont(region,styled,nil,true)
  state.fonts[region]=styled or nil
 end
end

local function styleFields(state,owner,fields,styled)
 if not available(owner) then return end
 for _,name in ipairs(fields) do styleFont(state,owner[name],styled) end
end

local function styleControl(state,control)
 if not available(control) then return end
 styleFont(state,control,true)
 if control.GetFontString then styleFont(state,control:GetFontString(),true) end
 styleFields(state,control,{'Text','Instructions'},true)
end

local function restore(state)
 if not (state and state.active) then return end
 for region,saved in pairs(state.original) do
  if available(region) then
   local alpha=region:GetAlpha()
   if publicNumber(alpha) and math.abs(alpha-saved.dimmed)<=.001 then region:SetAlpha(saved.alpha) end
  end
 end
 for region in pairs(state.fonts) do styleFont(state,region,false) end
 state.original,state.fonts={},{}
 state.background:Hide()
 state.header:Hide()
 for _,edge in ipairs(state.edges) do edge:Hide() end
 state.active=nil
end

local function styleInset(state,panel)
 if not available(panel) then return end
 dim(state,panel.Bg,.28)
 dim(state,panel.NineSlice,.4)
 if not panel.GetRegions then return end
 for _,region in ipairs({panel:GetRegions()}) do
  if available(region) and region.GetAtlas then
   local atlas=region:GetAtlas()
   local alpha=not (issecretvalue and issecretvalue(atlas)) and ambientArt[atlas]
   if alpha then dim(state,region,alpha) end
  end
 end
end

local rowLabels={'name','subName','new','SteadyFlightLabel','Name','Label'}
local function styleRows(state,box)
 if not (available(box) and box.ForEachFrame) then return end
 if not watchedBoxes[box] and ScrollUtil and ScrollUtil.AddInitializedFrameCallback and box.RegisterCallback then
  watchedBoxes[box]=true
  ScrollUtil.AddInitializedFrameCallback(box,function(_,row)
   if skin and skin.active and skin.host:IsShown() and not InCombatLockdown() then
    styleFields(skin,row,rowLabels,true)
   end
  end,addon)
  if ScrollUtil.AddReleasedFrameCallback then
   ScrollUtil.AddReleasedFrameCallback(box,function(_,row)
    if skin and not InCombatLockdown() then styleFields(skin,row,rowLabels,false) end
   end,addon)
  end
 end
 if not box.GetView or box:GetView() then
  box:ForEachFrame(function(row) styleFields(state,row,rowLabels,true) end)
 end
end

local function stylePage(state,pane)
 styleControl(state,pane.searchBox or pane.SearchBox)
 styleControl(state,pane.FilterDropdown or pane.FilterButton)
 styleControl(state,pane.ClassDropdown)
 styleFields(state,pane.PagingFrame,{'PageText'},true)
 styleInset(state,pane.LeftInset)
 styleInset(state,pane.RightInset)
 styleInset(state,pane.iconsFrame)
end

local function apply(state,host)
 state.active=true
 for _,name in ipairs({'Bg','NineSlice','TopTileStreaks','TitleBg'}) do dim(state,host[name],0) end
 state.background:SetColorTexture(.066667,.094118,.133333,.98)
 state.background:Show()
 state.header:SetColorTexture(.101,.141,.190,.98)
 state.header:Show()
 for _,edge in ipairs(state.edges) do edge:SetColorTexture(.38,.47,.57,.9);edge:Show() end
 styleFields(state,host.TitleContainer,{'TitleText'},true)

 local mounts=MountJournal
 if available(mounts) and mounts:GetParent()==host and mounts:IsShown() then
  stylePage(state,mounts)
  styleInset(state,mounts.BottomLeftInset)
  styleFields(state,mounts.MountCount,{'Count','Label'},true)
  styleControl(state,mounts.MountButton)
  styleRows(state,mounts.ScrollBox)
  local display=mounts.MountDisplay
  if available(display) then
   dim(state,display.YesMountsTex,.53)
   dim(state,display.NoMountsTex,.72)
   styleFields(state,display,{'NoMounts'},true)
   styleFields(state,display.InfoButton,{'Name','Source','Lore'},true)
  end
 end

 local pets=PetJournal
 if available(pets) and pets:GetParent()==host and pets:IsShown() then
  stylePage(state,pets)
  styleFields(state,pets.PetCount,{'Count','Label'},true)
  styleControl(state,pets.SummonButton)
  styleRows(state,pets.ScrollBox)
  local card=pets.PetCard
  if available(card) then
   dim(state,card.PetBackground,.53)
   styleFields(state,card.PetInfo,{'name','subName','new'},true)
  end
 end

 local toys=ToyBox
 if available(toys) and toys:GetParent()==host and toys:IsShown() then
  stylePage(state,toys)
  styleFields(state,toys.ProgressTracker,{'Count','Label','text'},true)
  local grid=toys.iconsFrame
  if available(grid) and grid.GetChildren then
   for _,entry in ipairs({grid:GetChildren()}) do styleFields(state,entry,{'name','new'},true) end
  end
 end

 local heirlooms=HeirloomsJournal
 if available(heirlooms) and heirlooms:GetParent()==host and heirlooms:IsShown() then
  stylePage(state,heirlooms)
  for _,entry in ipairs(heirlooms.heirloomEntryFrames or {}) do
   styleFields(state,entry,{'name','level','special','new'},true)
  end
  for _,header in ipairs(heirlooms.heirloomHeaderFrames or {}) do styleFields(state,header,{'text'},true) end
 end

 local wardrobe=WardrobeCollectionFrame
 if available(wardrobe) and wardrobe:GetParent()==host and wardrobe:IsShown() then
  stylePage(state,wardrobe)
  styleControl(state,wardrobe.ItemsTab)
  styleControl(state,wardrobe.SetsTab)
  local items,sets=wardrobe.ItemsCollectionFrame,wardrobe.SetsCollectionFrame
  if available(items) then
   styleInset(state,items)
   styleControl(state,items.WeaponDropdown)
   styleFields(state,items.PagingFrame,{'PageText'},true)
  end
  if available(sets) then
   styleInset(state,sets.LeftInset)
   styleInset(state,sets.RightInset)
   styleFields(state,sets.DetailsFrame,{'Name','LongName','Label'},true)
   styleRows(state,sets.ListContainer and sets.ListContainer.ScrollBox)
  end
 end
end

local function watch(host)
 if watched[host] then return end
 watched[host]=true
 host:HookScript('OnShow',addon.RefreshCollections)
 if not hooksecurefunc then return end
 if type(CollectionsJournal_UpdateSelectedTab)=='function' then
  hooksecurefunc('CollectionsJournal_UpdateSelectedTab',addon.RefreshCollections)
 end
 local heirlooms,wardrobe=HeirloomsJournal,WardrobeCollectionFrame
 if available(heirlooms) and type(heirlooms.LayoutCurrentPage)=='function' then
  hooksecurefunc(heirlooms,'LayoutCurrentPage',addon.RefreshCollections)
 end
 if available(wardrobe) and type(wardrobe.SetTab)=='function' then
  hooksecurefunc(wardrobe,'SetTab',addon.RefreshCollections)
 end
end

function addon.RefreshCollections()
 if InCombatLockdown() then
  if driver then driver:RegisterEvent('PLAYER_REGEN_ENABLED') end
  return
 end
 if driver then driver:UnregisterEvent('PLAYER_REGEN_ENABLED') end
 local host=CollectionsJournal
 if skin and skin.host~=host then restore(skin);skin=nil end
 if not available(host) then return end
 watch(host)
 if not enabled() then restore(skin);return end
 if not host:IsShown() then return end
 if not skin then
  skin=addon.CreateNativeWindowChrome(host)
  skin.host=host
  skin.header=host:CreateTexture(nil,'BACKGROUND',nil,-6)
  skin.header:SetPoint('TOPLEFT',host,'TOPLEFT',2,-2)
  skin.header:SetPoint('TOPRIGHT',host,'TOPRIGHT',-2,-2)
  skin.header:SetHeight(20)
 end
 apply(skin,host)
end

function addon.InitializeCollections()
 if not driver then
  driver=CreateFrame('Frame')
  driver:RegisterEvent('ADDON_LOADED')
  driver:SetScript('OnEvent',function(_,event,name)
   if event=='PLAYER_REGEN_ENABLED' or loadingEvents[name] then addon.RefreshCollections() end
  end)
 end
 addon.RefreshCollections()
end
