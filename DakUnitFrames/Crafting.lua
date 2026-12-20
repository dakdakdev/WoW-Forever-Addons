local _, addon = ...

local competingAddons = {
 AdvancedTradeSkillWindow=true,
 Skillet=true,
 TradeSkillMaster=true,
 ScalopeTradeSkillFrame=true,
 TOGProfessionMaster=true,
 UltimateProfessionMaster=true,
}
local events, skin

local function blocked()
 local api=C_AddOns
 if api and api.IsAddOnLoaded then
  for name in pairs(competingAddons) do
   if api.IsAddOnLoaded(name) then return true end
  end
 end
 local engine=ElvUI and ElvUI[1]
 local stock=engine and engine.private and engine.private.skins and engine.private.skins.blizzard
 return stock and stock.enable and stock.tradeskill
end

local function canStyle(region)
 return region and region.GetAlpha and region.SetAlpha
  and not (region.IsForbidden and region:IsForbidden())
end

local function addNativeArt(state,region,shade)
 if not canStyle(region) then return end
 local alpha=region:GetAlpha()
 if issecretvalue and issecretvalue(alpha) then return end
 if type(alpha)=='number' then
  state.nativeArt[#state.nativeArt+1]={region=region,alpha=alpha,shade=shade}
 end
end

local function createSkin(frame)
 local state={frame=frame,nativeArt={},edges={},fonts=setmetatable({},{__mode='k'})}
 -- The Forever ProfessionsFrame wraps both BookPage and CraftingPage.
 -- These are draw-only textures on that host, with no mouse hitbox or layout effect.
 state.background=frame:CreateTexture(nil,'BACKGROUND',nil,-7)
 state.background:SetPoint('TOPLEFT',frame,'TOPLEFT',2,-2)
 state.background:SetPoint('BOTTOMRIGHT',frame,'BOTTOMRIGHT',-2,2)
 for _,side in ipairs({'TOP','BOTTOM','LEFT','RIGHT'}) do
  local line=frame:CreateTexture(nil,'OVERLAY',nil,-1)
  if side=='TOP' or side=='BOTTOM' then
   line:SetPoint(side..'LEFT',frame,side..'LEFT',1,0)
   line:SetPoint(side..'RIGHT',frame,side..'RIGHT',-1,0)
   line:SetHeight(1)
  else
   line:SetPoint('TOP'..side,frame,'TOP'..side,0,-1)
   line:SetPoint('BOTTOM'..side,frame,'BOTTOM'..side,0,1)
   line:SetWidth(1)
  end
  state.edges[#state.edges+1]=line
 end
 return state
end

local function styleFonts(state)
 local apply=addon.ApplyNativeUIFont
 if not apply then return end
 local function style(region)
  if not region then return end
  apply(region,true)
  state.fonts[region]=true
 end
 local frame=state.frame
 style(frame.TitleContainer and frame.TitleContainer.TitleText)
 local page=frame.CraftingPage
 if not page then return end
 style(page.MinimizedSearchBox)
 style(page.MinimizedSearchBox and page.MinimizedSearchBox.Instructions)
 style(page.CreateMultipleInputBox)
 local list=page.RecipeList
 if not list then return end
 style(list.SearchBox)
 style(list.SearchBox and list.SearchBox.Instructions)
 local box=list.ScrollBox
 if not box then return end
 if not state.styleRow then
  state.styleRow=function(row)
   style(row.Label)
   style(row.Count)
   style(row.SkillUps and row.SkillUps.Text)
  end
 end
 if state.recipeBox~=box and ScrollUtil and ScrollUtil.AddAcquiredFrameCallback then
  state.recipeBox=box
  ScrollUtil.AddAcquiredFrameCallback(box,function(_,row)
   if skin==state and state.active and not InCombatLockdown() then state.styleRow(row) end
  end)
 end
 if box.ForEachFrame and (not box.GetView or box:GetView()) then box:ForEachFrame(state.styleRow) end
end

local function snapshot(state)
 local frame=state.frame
 addNativeArt(state,frame.Bg,.87)
 addNativeArt(state,frame.NineSlice,1)
 addNativeArt(state,frame.TopTileStreaks,.72)
 -- The Camelot XML uses an anonymous background texture on CraftingPage.
 -- Match only that exact atlas; the schematic background and reagent cards stay intact.
 local page=frame.CraftingPage
 if page and page.GetRegions then
  local regions={page:GetRegions()}
  for _,region in ipairs(regions) do
   if region.GetAtlas and region:GetAtlas()=='Profession-Background-Template2' then
    addNativeArt(state,region,.65)
   end
  end
 end
end

local function restore()
 if not skin or not skin.active then return end
 if skin.drag then skin.drag(false) end
 if addon.ApplyNativeUIFont then
  for region in pairs(skin.fonts) do
   addon.ApplyNativeUIFont(region,false)
   skin.fonts[region]=nil
  end
 end
 for _,art in ipairs(skin.nativeArt) do
  if canStyle(art.region) then
   local current=art.region:GetAlpha()
   if not (issecretvalue and issecretvalue(current)) and current==art.applied then
    art.region:SetAlpha(art.alpha)
   end
  end
 end
 skin.nativeArt={}
 skin.background:Hide()
 for _,line in ipairs(skin.edges) do line:Hide() end
 skin.active=false
end

local function checkLoaded()
 if not events then return end
 local frame=_G.ProfessionsFrame
 local enabled=addon.OptionEnabled('crafting')
 if not enabled or blocked() or not frame or (frame.IsForbidden and frame:IsForbidden()) then
  restore()
  return
 end
 if skin and skin.frame~=frame then restore();skin=nil end
 if not skin then skin=createSkin(frame) end
 if not skin.active then
  snapshot(skin)
  skin.active=true
  if addon.CreateNativeWindowTitleDrag then
   skin.drag=skin.drag or addon.CreateNativeWindowTitleDrag(frame,'crafting')
   if skin.drag then skin.drag(true) end
  end
 end
 styleFonts(skin)

 local value=addon.OptionValue('craftingOpacity')
 local opacity=type(value)=='number' and value==value and math.max(0,math.min(100,value))/100 or .92
 for _,art in ipairs(skin.nativeArt) do
  if canStyle(art.region) then
   local current=art.region:GetAlpha()
   if not (issecretvalue and issecretvalue(current)) and (not art.applied or current==art.applied) then
    art.region:SetAlpha(art.alpha*(1-art.shade*opacity))
    local assigned=art.region:GetAlpha()
    if not (issecretvalue and issecretvalue(assigned)) then art.applied=assigned end
   end
  end
 end
 skin.background:SetColorTexture(.066667,.094118,.133333,opacity)
 skin.background:Show()
 local r,g,b=.37,.49,.63
 if addon.OptionEnabled('craftingGoldBorder') then r,g,b=.82,.63,.29 end
 for _,line in ipairs(skin.edges) do
  line:SetColorTexture(r,g,b,opacity)
  line:Show()
 end
end

function addon.RefreshCrafting()
 if not events then
  if addon.OptionEnabled('crafting') then addon.InitializeCrafting() end
  return
 end
 if InCombatLockdown() then
  events:RegisterEvent('PLAYER_REGEN_ENABLED')
  return
 end
 events:UnregisterEvent('PLAYER_REGEN_ENABLED')
 if addon.OptionEnabled('crafting') then events:RegisterEvent('ADDON_LOADED')
 else events:UnregisterEvent('ADDON_LOADED') end
 checkLoaded()
end

function addon.InitializeCrafting()
 if not addon.OptionEnabled('crafting') then return end
 if not events then
  events=CreateFrame('Frame')
  events:SetScript('OnEvent',function(_,event,name)
   if event=='PLAYER_REGEN_ENABLED' or name=='Blizzard_Professions' or name=='ElvUI' or competingAddons[name] then
    addon.RefreshCrafting()
   end
  end)
 end
 -- The native Blizzard loader owns the profession window's first open.
 addon.RefreshCrafting()
end
