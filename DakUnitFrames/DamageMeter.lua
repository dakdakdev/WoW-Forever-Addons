local _, addon = ...

-- The meter's native events handle secret combat values. Keep the skin on
-- separate frames and follow the native windows through read-only layout.
local navy = {.066667,.094118,.133333}
local headerNavy = {.095,.132,.186}
local gold = {.9,.71,.33}
local muted = {.37,.49,.63}
local panels = {}
local watcher, ticker
local alpha, outlined, goldBorder = .92, false, false

local function plain(value)
 return not (issecretvalue and issecretvalue(value))
end

local function accessible(region)
 if not plain(region) then return false end
 local kind=type(region)
 return (kind=='table' or kind=='userdata') and not (region.IsForbidden and region:IsForbidden())
end

local function visible(region)
 if not (accessible(region) and region.IsVisible) then return false end
 local shown=region:IsVisible()
 return plain(shown) and shown==true
end

local function publicAnchor(region)
 if not accessible(region) then return false end
 if not region.IsAnchoringSecret then return true end
 local secret=region:IsAnchoringSecret()
 return plain(secret) and not secret
end

local function paint(panel)
 local base=panel.header and headerNavy or navy
 panel.base:SetColorTexture(base[1],base[2],base[3],alpha)
 local color=goldBorder and gold or muted
 for _,edge in ipairs(panel.edges) do
  edge:SetColorTexture(color[1],color[2],color[3],.9)
  edge:SetShown(panel.header or outlined or goldBorder)
 end
end

local function newPanel(header)
 local frame=CreateFrame('Frame',nil,UIParent)
 frame:EnableMouse(false)
 frame:Hide()
 local panel={frame=frame,header=header,base=frame:CreateTexture(nil,'BACKGROUND'),edges={}}
 panel.base:SetAllPoints(frame)
 local edges=header and {'BOTTOM'} or {'TOP','BOTTOM','LEFT','RIGHT'}
 for _,edge in ipairs(edges) do
  local texture=frame:CreateTexture(nil,'BORDER')
  local start,finish
  if edge=='TOP' or edge=='BOTTOM' then
   start,finish=edge..'LEFT',edge..'RIGHT'
   local offset=edge=='TOP' and 1 or -1
   texture:SetPoint(start,frame,start,0,offset)
   texture:SetPoint(finish,frame,finish,0,offset)
   texture:SetHeight(1)
  else
   start,finish='TOP'..edge,'BOTTOM'..edge
   local offset=edge=='RIGHT' and 1 or -1
   texture:SetPoint(start,frame,start,offset,0)
   texture:SetPoint(finish,frame,finish,offset,0)
   texture:SetWidth(1)
  end
  panel.edges[#panel.edges+1]=texture
 end
 paint(panel)
 return panel
end

local function bind(panel,region,owner)
 panel.anchor=nil
 if not (publicAnchor(region) and accessible(owner) and owner.GetFrameStrata and owner.GetFrameLevel) then return end
 local strata,level=owner:GetFrameStrata(),owner:GetFrameLevel()
 if not (plain(strata) and type(strata)=='string' and plain(level)
     and type(level)=='number' and level>0) then return end
 local frame=panel.frame
 if panel.strata~=strata then
  frame:SetFrameStrata(strata)
  panel.strata=strata
 end
 local behind=level-1
 if panel.level~=behind then
  frame:SetFrameLevel(behind)
  panel.level=behind
 end
 if panel.point~=region then
  frame:ClearAllPoints()
  panel.point=nil
  if not pcall(frame.SetAllPoints,frame,region) then return end
  panel.point=region
 end
 panel.anchor=region
end

local function show(panel,shown,owner)
 if not panel then return end
 if shown and owner.GetEffectiveAlpha then
  local opacity=owner:GetEffectiveAlpha()
  shown=plain(opacity) and type(opacity)=='number' and opacity>0
  if shown then panel.frame:SetAlpha(opacity) end
 end
 if panel.shown~=shown then
  panel.frame:SetShown(shown)
  panel.shown=shown
 end
end

local function scan()
 local combat=InCombatLockdown()
 for index=1,3 do
  local window=_G['DamageMeterSessionWindow'..index]
  local set=panels[index]
  local windowVisible=visible(window)
  if windowVisible then
   local header=window.Header
   local minimize=window.MinimizeContainer
   local detail=accessible(minimize) and minimize.SourceWindow
   if not combat then
    if not set then
     set={header=newPanel(true),body=newPanel(),detail=newPanel()}
     panels[index]=set
    end
    bind(set.header,header,window)
    bind(set.body,minimize,window)
    bind(set.detail,detail,detail)
   end
   if set then
    show(set.header,publicAnchor(header) and set.header.anchor==header,window)
    show(set.body,combat and visible(minimize) and publicAnchor(minimize) and set.body.anchor==minimize or false,window)
    show(set.detail,visible(detail) and publicAnchor(detail) and set.detail.anchor==detail,detail)
   end
  elseif set then
   show(set.header,false)
   show(set.body,false)
   show(set.detail,false)
  end
 end
end

function addon.RefreshDamageMeter()
 local enabled=addon.OptionEnabled and addon.OptionEnabled('damageMeter')==true
 if not enabled then
  if ticker then ticker:Cancel();ticker=nil end
  for _,set in pairs(panels) do
   show(set.header,false)
   show(set.body,false)
   show(set.detail,false)
  end
  return
 end
 if not watcher then
  watcher=CreateFrame('Frame')
  watcher:RegisterEvent('ADDON_LOADED')
  watcher:RegisterEvent('PLAYER_REGEN_DISABLED')
  watcher:RegisterEvent('PLAYER_REGEN_ENABLED')
  watcher:SetScript('OnEvent',function(_,event,name)
   if event~='ADDON_LOADED' or name=='Blizzard_DamageMeter' then addon.RefreshDamageMeter() end
  end)
 end
 outlined=addon.OptionEnabled('damageMeterOutline')==true
 goldBorder=addon.OptionEnabled('damageMeterGoldBorder')==true
 local customAlpha=addon.OptionValue and addon.OptionValue('damageMeterOpacity')
 alpha=plain(customAlpha) and type(customAlpha)=='number' and customAlpha==customAlpha
  and math.min(1,math.max(.2,customAlpha/100)) or .92
 for _,set in pairs(panels) do
  paint(set.header)
  paint(set.body)
  paint(set.detail)
 end
 scan()
 if not ticker and _G.DamageMeter and C_Timer and C_Timer.NewTicker then
  ticker=C_Timer.NewTicker(.5,scan)
 end
end

function addon.InitializeDamageMeter()
 addon.RefreshDamageMeter()
end
