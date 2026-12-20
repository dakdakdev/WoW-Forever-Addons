local _, addon = ...

-- World and item hovers share GameTooltip. Blizzard can rebuild it across combat,
-- and uses the normal shopping cards' dimensions to position it. Skin only item links.
local sources={'ItemRefTooltip','ItemRefShoppingTooltip1','ItemRefShoppingTooltip2'}
local competitors={'TipTac','TipTacReborn','TinyTooltip','TinyTooltip-Remake','Prat-3.0_Tooltip','Tukui'}
local borderGold={.82,.65,.36,.95}
local borderMuted={.42,.51,.65,.95}
local white='Interface\\Buttons\\WHITE8X8'
local width,height=230,87
local tracked={}
local initialized, conflict
local sample, handles

local function plain(value)
 return not (issecretvalue and issecretvalue(value))
end
local function safeNumber(value)
 return plain(value) and type(value)=='number' and value==value
     and value~=math.huge and value~=-math.huge
end
local function option(key)
 if addon.OptionValue then return addon.OptionValue(key) end
end
local function clamp(value, minimum, maximum, fallback)
 if not safeNumber(value) then return fallback end
 return math.max(minimum,math.min(maximum,value))
end
local function opacity()
 return clamp(option('tooltipOpacity'),0,100,93)/100
end
local function scale()
 return clamp(option('tooltipScale'),75,150,100)/100
end
local function accent()
 return option('tooltipAccent')=='gold' and borderGold or borderMuted
end

local function isUsable(frame)
 return frame and not (frame.IsForbidden and frame:IsForbidden())
     and not (frame.IsProtected and frame:IsProtected())
end
local function hasConflict()
 if C_AddOns and C_AddOns.IsAddOnLoaded then
  for _,name in ipairs(competitors) do
   if C_AddOns.IsAddOnLoaded(name) then return true end
  end
 end
 local engine=ElvUI and ElvUI[1]
 return engine and engine.db and engine.db.tooltip and engine.db.tooltip.enable==true
end
local function enabled()
 return addon.OptionEnabled and addon.OptionEnabled('tooltips') and not conflict
end
local function color(getter, frame)
 local r,g,b,a=getter(frame)
 if safeNumber(r) and safeNumber(g) and safeNumber(b) and plain(a) and (a==nil or safeNumber(a)) then
  return {r,g,b,a or 1}
 end
end
local function equalColor(first,second)
 return first and second and first[1]==second[1] and first[2]==second[2]
     and first[3]==second[3] and first[4]==second[4]
end

local function paintColor(state, slice, key, getter, setter, wanted)
 if not (getter and setter) then return end
 local current=color(getter,slice)
 if not current then return end
 local applied=state[key..'Applied']
 if not equalColor(current,applied) then state[key]=current end
 if not equalColor(current,wanted) then
  setter(slice,unpack(wanted))
  -- Save what the engine stored, including any rounding, for later restoration.
  current=color(getter,slice)
 end
 state[key..'Applied']=current
end
local function restoreColor(state, slice, key, getter, setter)
 if getter and setter and state[key] and equalColor(color(getter,slice),state[key..'Applied']) then
  setter(slice,unpack(state[key]))
 end
 state[key],state[key..'Applied']=nil,nil
end
local function paintScale(tooltip,state,multiplier)
 if not (tooltip.GetScale and tooltip.SetScale) then return end
 local current=tooltip:GetScale()
 if not safeNumber(current) or current<=0 then return end
 if current~=state.appliedScale then state.originalScale=current end
 local wanted=(state.originalScale or current)*multiplier
 if wanted~=current then
  tooltip:SetScale(wanted)
  current=tooltip:GetScale()
 end
 -- The engine can round a scale to a nearby representable value.
 if safeNumber(current) then state.appliedScale=current end
end

local function styleFont(state,region)
 if not region then return end
 addon.ApplyNativeUIFont(region,true)
 state.fonts=state.fonts or {}
 state.fonts[region]=true
end
local function styleLine(state,index)
 local name=state.name
 styleFont(state,_G[name..'TextLeft'..index])
 styleFont(state,_G[name..'TextRight'..index])
end
local function styleLines(tooltip,state,active)
 local applyFont=addon.ApplyNativeUIFont
 if not applyFont then return end
 if not active then
  for region in pairs(state.fonts or {}) do applyFont(region,false) end
  state.fonts=nil
  return
 end
 local header=tooltip.CompareHeader
 if header then styleFont(state,header.Label) end
 local count=tooltip.NumLines and tooltip:NumLines()
 if safeNumber(count) then
  for i=1,count do styleLine(state,i) end
 end
end
local function apply(tooltip,state,active)
 -- Never touch protected tooltips; their owner and contents remain native.
 if InCombatLockdown() or not isUsable(tooltip) then return end
 styleLines(tooltip,state,active)
 local slice=tooltip.NineSlice
 if active then
  if isUsable(slice) then
   paintColor(state,slice,'center',slice.GetCenterColor,slice.SetCenterColor,{.066667,.094118,.133333,opacity()})
   paintColor(state,slice,'border',slice.GetBorderColor,slice.SetBorderColor,accent())
  end
  paintScale(tooltip,state,scale())
  state.applied=true
 elseif state.applied then
  if isUsable(slice) then
   restoreColor(state,slice,'center',slice.GetCenterColor,slice.SetCenterColor)
   restoreColor(state,slice,'border',slice.GetBorderColor,slice.SetBorderColor)
  end
  if state.originalScale and tooltip.GetScale and tooltip.SetScale then
   local current=tooltip:GetScale()
   if safeNumber(current) and current==state.appliedScale then tooltip:SetScale(state.originalScale) end
  end
  state.originalScale,state.appliedScale=nil,nil
  state.applied=false
 end
end

local function applyTracked(tooltip)
 if not plain(tooltip) then return end
 local state=tracked[tooltip]
 if state then apply(tooltip,state,enabled()) end
end
local function styleAppendedLine(tooltip)
 if not plain(tooltip) then return end
 local state=tracked[tooltip]
 if not (state and addon.ApplyNativeUIFont and enabled() and not InCombatLockdown() and isUsable(tooltip)) then return end
 local index=tooltip.NumLines and tooltip:NumLines()
 if safeNumber(index) and index>=1 then styleLine(state,index) end
end
local function discover()
 for _,name in ipairs(sources) do
  local tooltip=_G[name]
  if isUsable(tooltip) and not tracked[tooltip] then
   tracked[tooltip]={name=name}
   tooltip:HookScript('OnShow',applyTracked)
   if hooksecurefunc then
    -- A visible item link can rebuild without another OnShow.
    if type(tooltip.ProcessInfo)=='function' then
     pcall(hooksecurefunc,tooltip,'ProcessInfo',applyTracked)
    end
    for _,method in ipairs({'AddLine','AddDoubleLine','SetText'}) do
     if type(tooltip[method])=='function' then pcall(hooksecurefunc,tooltip,method,styleAppendedLine) end
    end
   end
  end
 end
end

local function updateSample()
 if not sample then return end
 local parentWidth,parentHeight=UIParent:GetSize()
 sample:SetScale(scale())
 local ratio=sample:GetEffectiveScale()/UIParent:GetEffectiveScale()
 sample:SetPoint('TOPLEFT',UIParent,'CENTER',parentWidth*.21/ratio,-parentHeight*.19/ratio)
 sample:SetBackdropColor(.066667,.094118,.133333,opacity())
 sample:SetBackdropBorderColor(unpack(accent()))
end
function addon.RefreshTooltips()
 if InCombatLockdown() then return end
 if not initialized then
  if addon.OptionEnabled and addon.OptionEnabled('tooltips') then addon.InitializeTooltips() end
  return
 end
 conflict=hasConflict()
 local active=enabled()
 if active then discover() end
 for tooltip,state in pairs(tracked) do
  apply(tooltip,state,active)
  if active and addon.BindLayoutLayer then addon.BindLayoutLayer('tooltips',tooltip)
  elseif not active and addon.UnbindLayoutLayer then addon.UnbindLayoutLayer(tooltip) end
 end
 updateSample()
end
function addon.InitializeTooltips()
 if initialized then
  addon.RefreshTooltips()
  return
 end
 initialized=true
 local events=CreateFrame('Frame')
 events:RegisterEvent('ADDON_LOADED')
 events:RegisterEvent('PLAYER_REGEN_ENABLED')
 events:SetScript('OnEvent',addon.RefreshTooltips)
 addon.RefreshTooltips()
end

local function sampleText(parent,font,value,y)
 local label=parent:CreateFontString(nil,'ARTWORK',font)
 if addon.SetUIFont then addon.SetUIFont(label) end
 label:SetPoint('TOPLEFT',11,y)
 label:SetText(value)
 return label
end
function addon.ResetTooltipLayout()
 if InCombatLockdown() or not DakUnitFramesDB then return end
 DakUnitFramesDB.tooltipLayout=nil
 if addon.SetOptionValue then addon.SetOptionValue('tooltipScale',nil) end
 addon.RefreshTooltips()
 if not initialized then updateSample() end
end
function addon.ShowTooltipLayout()
 if InCombatLockdown() or not addon.AttachLayoutHandles then return end
 if not sample then
  sample=CreateFrame('Frame','DakUITooltipPreview',UIParent,'BackdropTemplate')
  sample:SetFrameStrata('HIGH')
  sample:SetSize(width,height)
  sample:SetClampedToScreen(true)
  sample:SetBackdrop({bgFile=white,edgeFile=white,edgeSize=1})
  sampleText(sample,'GameFontNormal','Item link preview',-14)
  sampleText(sample,'GameFontHighlightSmall','Requires Level 60',-35)
  sampleText(sample,'GameFontDisableSmall','Item Level 63',-56)
 end
 updateSample()
 sample:Show()
 if handles then
  handles:Show()
 else
  handles=addon.AttachLayoutHandles({
   region=sample,name='Tooltips',page='Tooltips',layerKey='tooltips',
   note='Size adjusts the scale of item link tooltips.',
   getSize=function() return width*scale(),height*scale() end,
   setSize=function(w,h)
    if InCombatLockdown() then return end
    local old=scale()
    local sw,sh=w/width,h/height
    local chosen=math.abs(sw-old)>=math.abs(sh-old) and sw or sh
    if addon.SetOptionValue then
     addon.SetOptionValue('tooltipScale',math.floor(clamp(chosen,.75,1.5,old)*100+.5))
    end
    addon.RefreshTooltips()
    if not initialized then updateSample() end
   end,
   reset=addon.ResetTooltipLayout,
  })
 end
end
function addon.HideTooltipLayout()
 if handles then handles:Hide() end
 if sample then
  if addon.ClearLayoutSelection then addon.ClearLayoutSelection(sample) end
  sample:Hide()
 end
end
