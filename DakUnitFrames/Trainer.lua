local _, addon = ...

local driver, skin, hooked
local watched=setmetatable({}, {__mode='k'})

local function available(region)
 local kind=type(region)
 return (kind=='table' or kind=='userdata') and not (region.IsForbidden and region:IsForbidden())
end

local function enabled()
 if not addon.OptionEnabled('trainer') then return false end
 local engine=type(ElvUI)=='table' and ElvUI[1]
 local skins=engine and engine.private and engine.private.skins
 local stock=skins and skins.blizzard
 if stock and stock.enable and (stock.trainer or stock.classTrainer) then return false end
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
 local original=state.original[region]
 if not original or math.abs(alpha-original.dimmed)>.001 then
  state.original[region]={alpha=alpha,dimmed=alpha*multiplier}
  region:SetAlpha(alpha*multiplier)
 end
end

local function styleFont(state,region)
 if not (available(region) and region.GetFont and region.SetFont) then return end
 addon.ApplyNativeUIFont(region,true,nil,true)
 state.fonts[region]=true
end

local function buttonFont(state,button)
 if not available(button) then return end
 local label=button.GetFontString and button:GetFontString() or button.Text
 styleFont(state,label)
end

local function styleRow(state,row)
 if not (available(row) and row.CreateTexture) then return end
 local category=row.buttonContext=='ButtonContext_TrainerUICategory'
 if not category and row.buttonContext~='ButtonContext_TrainerUISkill' then return end
 local background=state.rows[row]
 if not background then
  background=row:CreateTexture(nil,'BACKGROUND',nil,-7)
  background:SetPoint('TOPLEFT',row,'TOPLEFT',1,-1)
  background:SetPoint('BOTTOMRIGHT',row,'BOTTOMRIGHT',-1,2)
  if category then background:SetColorTexture(.13,.18,.24,.97)
  else background:SetColorTexture(.09,.125,.17,.88) end
  state.rows[row]=background
 end
 background:Show()
 if category then
  dim(state,row.LeftPiece,.22)
  dim(state,row.CenterPiece,.22)
  dim(state,row.RightPiece,.22)
  styleFont(state,row.Label)
 else
  if row.GetNormalTexture then dim(state,row:GetNormalTexture(),.20) end
  styleFont(state,row.name)
  styleFont(state,row.nameSubText)
  styleFont(state,row.subText)
  styleFont(state,row.alternateCost)
  -- Camelot measures the name against the available width beside the price.
  if row.UpdateNameWidth then row:UpdateNameWidth() end
 end
end

local function restore(state)
 if not (state and state.active) then return end
 for region,original in pairs(state.original) do
  if available(region) then
   local current=region:GetAlpha()
   if publicNumber(current) and math.abs(current-original.dimmed)<=.001 then region:SetAlpha(original.alpha) end
  end
 end
 for region in pairs(state.fonts) do addon.ApplyNativeUIFont(region,false,nil,true) end
 for row,background in pairs(state.rows) do
  if available(row) and row.UpdateNameWidth then row:UpdateNameWidth() end
  background:Hide()
 end
 state.original,state.fonts={},{}
 state.background:Hide()
 for _,edge in ipairs(state.edges) do edge:Hide() end
 state.active=nil
end

local function apply(state,host)
 state.active=true
 for _,field in ipairs({'Bg','NineSlice','TopTileStreaks','TitleBg'}) do dim(state,host[field],0) end
 dim(state,host.BG,.10)
 dim(state,ClassTrainerFrameMoneyBg,.25)
 for _,inset in pairs({host.Inset,host.bottomInset}) do
  dim(state,inset.Bg,.18)
  dim(state,inset.NineSlice,.22)
 end
 styleFont(state,host.TitleContainer and host.TitleContainer.TitleText)
 styleFont(state,ClassTrainerStatusBar and ClassTrainerStatusBar.rankText)
 styleFont(state,host.trainingPoints and host.trainingPoints.text)
 buttonFont(state,host.TrainButton)
 buttonFont(state,host.FilterDropdown)
 styleRow(state,host.skillStepButton)
 local box=host.ScrollBox
 if box and box.ForEachFrame and (not box.GetView or box:GetView()) then
  box:ForEachFrame(function(row) styleRow(state,row) end)
 end

 state.background:SetColorTexture(.066667,.094118,.133333,.98)
 state.background:Show()
 for _,edge in ipairs(state.edges) do
  edge:SetColorTexture(.38,.47,.57,.9)
  edge:Show()
 end
end

local function canUpdate()
 if not (skin and skin.active and skin.host==ClassTrainerFrame and skin.host:IsShown()) then return false end
 if InCombatLockdown() then
  if driver then driver:RegisterEvent('PLAYER_REGEN_ENABLED') end
  return false
 end
 return enabled()
end

local function rowInitialized(row)
 if not canUpdate() or not available(row) then return end
 local parent=row:GetParent()
 while parent and parent~=skin.host do parent=parent:GetParent() end
 if parent then styleRow(skin,row) end
end

function addon.RefreshTrainer()
 if InCombatLockdown() then
  if driver then driver:RegisterEvent('PLAYER_REGEN_ENABLED') end
  return
 end
 if driver then driver:UnregisterEvent('PLAYER_REGEN_ENABLED') end
 local host=ClassTrainerFrame
 if not (available(host) and enabled()) then restore(skin);return end
 if skin and skin.host~=host then restore(skin);skin=nil end
 if not hooked and hooksecurefunc then
  if type(ClassTrainerFrame_InitServiceButton)=='function' then
   hooksecurefunc('ClassTrainerFrame_InitServiceButton',rowInitialized)
  end
  if type(ClassTrainerFrame_InitCategoryButton)=='function' then
   hooksecurefunc('ClassTrainerFrame_InitCategoryButton',rowInitialized)
  end
  if type(ClassTrainerFrame_SetTrainButtonEnabled)=='function' then
   hooksecurefunc('ClassTrainerFrame_SetTrainButtonEnabled',function()
    if canUpdate() then buttonFont(skin,skin.host.TrainButton) end
   end)
  end
  hooked=true
 end
 if not watched[host] then
  watched[host]=true
  host:HookScript('OnShow',addon.RefreshTrainer)
 end
 if not host:IsShown() then return end
 if not skin then
  skin=addon.CreateNativeWindowChrome(host)
  skin.host,skin.rows=host,{}
 end
 apply(skin,host)
end

function addon.InitializeTrainer()
 if not driver then
  driver=CreateFrame('Frame')
  driver:RegisterEvent('ADDON_LOADED')
  driver:SetScript('OnEvent',function(_,event,name)
   if event=='PLAYER_REGEN_ENABLED' or name=='Blizzard_TrainerUI' or name=='ElvUI'
    or name=='Aurora' or name=='Skinner' then addon.RefreshTrainer() end
  end)
 end
 addon.RefreshTrainer()
end
