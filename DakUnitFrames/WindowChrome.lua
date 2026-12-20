local _, addon = ...

local function canStyle(region)
 local kind=type(region)
 return (kind=='table' or kind=='userdata') and region.GetAlpha and region.SetAlpha
  and not (region.IsForbidden and region:IsForbidden())
end

local function competingSkin(key)
 local engine=type(ElvUI)=='table' and ElvUI[1]
 local skins=engine and engine.private and engine.private.skins
 local blizzard=skins and skins.blizzard
 return blizzard and blizzard.enable and blizzard[key]
end

function addon.CreateNativeWindowChrome(host)
 local skin={original={},edges={},fonts={}}
 local background=host:CreateTexture(nil,'BACKGROUND',nil,-7)
 background:SetPoint('TOPLEFT',host,'TOPLEFT',2,-2)
 background:SetPoint('BOTTOMRIGHT',host,'BOTTOMRIGHT',-2,2)
 skin.background=background
 for _,side in ipairs({'TOP','BOTTOM','LEFT','RIGHT'}) do
  local edge=host:CreateTexture(nil,'OVERLAY',nil,-1)
  if side=='TOP' or side=='BOTTOM' then
   edge:SetPoint(side..'LEFT',host,side..'LEFT',1,0)
   edge:SetPoint(side..'RIGHT',host,side..'RIGHT',-1,0)
   edge:SetHeight(1)
  else
   edge:SetPoint('TOP'..side,host,'TOP'..side,0,-1)
   edge:SetPoint('BOTTOM'..side,host,'BOTTOM'..side,0,1)
   edge:SetWidth(1)
  end
  skin.edges[#skin.edges+1]=edge
 end
 return skin
end

local function restore(skin)
 if not (skin and skin.active) then return end
 for region,alpha in pairs(skin.original) do
  if canStyle(region) then region:SetAlpha(alpha) end
 end
 if addon.ApplyNativeUIFont then
  for region in pairs(skin.fonts) do addon.ApplyNativeUIFont(region,false) end
 end
 skin.fonts={}
 skin.original={}
 skin.background:Hide()
 for _,edge in ipairs(skin.edges) do edge:Hide() end
 skin.active=false
end

local function styleFont(host,skin)
 local apply=addon.ApplyNativeUIFont
 if not apply then return end
 local function style(region)
  if not region then return end
  apply(region,true)
  skin.fonts[region]=true
 end
 local function button(control)
  if control and control.GetFontString then style(control:GetFontString()) end
 end
 style(host.TitleContainer and host.TitleContainer.TitleText)
 if host==AuctionHouseFrame then
  button(host.BuyTab)
  button(host.SellTab)
  button(host.AuctionsTab)
  local search=host.SearchBar
  if search then
   style(search.SearchBox)
   style(search.SearchBox and search.SearchBox.Instructions)
   button(search.SearchButton)
  end
 elseif host==MailFrame then
  button(MailFrameTab1)
  button(MailFrameTab2)
  style(InboxCurrentPage)
  style(SendMailErrorText)
  style(SendMailNameEditBox)
  style(SendMailSubjectEditBox)
  style(SendMailBodyEditBox)
  button(SendMailCancelButton)
  button(SendMailMailButton)
 elseif host==OpenMailFrame then
  style(OpenMailSubject)
  style(OpenMailSender and OpenMailSender.Name)
  style(OpenMailSenderLabel)
  style(OpenMailSubjectLabel)
  style(OpenMailAttachmentText)
  button(host.CancelButton)
  button(host.ReplyButton)
  button(host.DeleteButton)
 end
end

function addon.CreateNativeWindowTitleDrag(host,key)
 local title=host.TitleContainer
 if not title or (title.IsForbidden and title:IsForbidden()) then return end
 local handle=CreateFrame('Frame',nil,title)
 handle:SetAllPoints(title)
 handle:EnableMouse(true)
 handle:Hide()

 local enabled,original,lastX,lastY,move,commit
 local function stop()
  move,commit=nil,nil
  handle:SetScript('OnUpdate',nil)
 end
 local function stillAtDragPoint()
  if not original or host:GetNumPoints()~=1 then return false end
  local point,relative,relativePoint,x,y=host:GetPoint(1)
  return point=='TOPLEFT' and relative==UIParent and relativePoint=='CENTER' and type(x)=='number'
   and type(y)=='number' and math.abs(x-lastX)<.01 and math.abs(y-lastY)<.01
 end
 local function restore()
  if not original or InCombatLockdown() then return end
  -- If the Blizzard panel manager has already moved the window, keep its anchor.
  local ownPoint,points=stillAtDragPoint(),original
  original=nil
  if not ownPoint then return end
  host:ClearAllPoints()
  for _,anchor in ipairs(points) do host:SetPoint(unpack(anchor,1,5)) end
 end
 local function refresh()
  local visible=enabled and host:IsShown()
  if not visible then restore() end
  if visible then
   handle:RegisterEvent('MODIFIER_STATE_CHANGED')
   handle:RegisterEvent('PLAYER_REGEN_DISABLED')
  else
   handle:UnregisterEvent('MODIFIER_STATE_CHANGED')
   handle:UnregisterEvent('PLAYER_REGEN_DISABLED')
  end
  if visible or original then handle:RegisterEvent('PLAYER_REGEN_ENABLED')
  else handle:UnregisterEvent('PLAYER_REGEN_ENABLED') end
  handle:SetShown(visible and not InCombatLockdown() and IsShiftKeyDown())
 end

 handle:SetScript('OnEvent',refresh)
 handle:SetScript('OnHide',stop)
 host:HookScript('OnShow',refresh)
 host:HookScript('OnHide',refresh)
 handle:SetScript('OnMouseDown',function(_,button)
  if button~='LeftButton' or not IsShiftKeyDown() or InCombatLockdown() then return end
  local left,top=host:GetLeft(),host:GetTop()
  local centerX,centerY=UIParent:GetCenter()
  if not (left and top and centerX and centerY) then return end
  local scale=UIParent:GetEffectiveScale()
  local ratio=host:GetEffectiveScale()/scale
  local startX,startY=GetCursorPosition()
  local startLeft,startTop=left*ratio-centerX,top*ratio-centerY
  local width,height=UIParent:GetSize()
  local minLeft,maxLeft=6-width/2,width/2-host:GetWidth()*ratio-6
  local maxTop=height/2-6
  local minTop=math.min(maxTop,6-height/2+host:GetHeight()*ratio)
  local moving=false
  move=function()
   if InCombatLockdown() or not IsShiftKeyDown() then stop();return end
   local cursorX,cursorY=GetCursorPosition()
   local dx,dy=(cursorX-startX)/scale,(cursorY-startY)/scale
   if not moving and dx*dx+dy*dy<16 then return end
   local ownPoint=stillAtDragPoint()
   if moving and not ownPoint then stop();return end
   local x=math.max(minLeft,math.min(maxLeft,startLeft+dx))
   local y=math.max(minTop,math.min(maxTop,startTop+dy))
   if moving and x/ratio==lastX and y/ratio==lastY then return end
   if not moving and x==startLeft and y==startTop then return end
   if not ownPoint then
    original={}
    for i=1,host:GetNumPoints() do original[i]={host:GetPoint(i)} end
   end
   lastX,lastY=x/ratio,y/ratio
   host:ClearAllPoints()
   host:SetPoint('TOPLEFT',UIParent,'CENTER',lastX,lastY)
   moving=true
  end
  commit=function()
   if moving and stillAtDragPoint() and not InCombatLockdown() and IsShiftKeyDown()
    and addon.SaveNativeWindowDragPosition then
    addon.SaveNativeWindowDragPosition(key,host,lastX*ratio,lastY*ratio,original)
   end
  end
  handle:SetScript('OnUpdate',function()
   if IsMouseButtonDown('LeftButton') then
    move()
   else
    if commit then commit() end
    stop()
   end
  end)
 end)
 handle:SetScript('OnMouseUp',function(_,button)
  if button~='LeftButton' then return end
  if move then move() end
  if commit then commit() end
  stop()
 end)
 return function(active)
  enabled=active
  refresh()
 end
end

local function windowSkin(config)
 local hosts={}
 local driver
 local refresh
 local function apply(host,entry)
  local skin=entry.skin
  if not (skin or host:IsShown()) then return end
  if host==OpenMailFrame and addon.SyncMailReaderScale then addon.SyncMailReaderScale() end
  if not skin then
   skin=addon.CreateNativeWindowChrome(host)
   entry.skin=skin
  end
  if not skin.active then
   -- Third-party frames drawn within the host keep their own renderer.
   for _,key in ipairs({'Bg','NineSlice','TopTileStreaks'}) do
    local region=host[key]
    if canStyle(region) then
     local alpha=region:GetAlpha()
     if not (issecretvalue and issecretvalue(alpha)) and type(alpha)=='number' then
      skin.original[region]=alpha
     end
    end
   end
   skin.active=true
  end
  styleFont(host,skin)
  local opacity=(addon.OptionValue(config.key..'Opacity') or 92)/100
  local gold=addon.OptionEnabled(config.key..'GoldBorder')
  for region,alpha in pairs(skin.original) do
   if canStyle(region) then region:SetAlpha(alpha*(1-opacity)) end
  end
  skin.background:SetColorTexture(.066667,.094118,.133333,opacity)
  skin.background:Show()
  for _,edge in ipairs(skin.edges) do
   if gold then edge:SetColorTexture(.86,.68,.35,opacity)
   else edge:SetColorTexture(.38,.47,.57,opacity) end
   edge:Show()
  end
 end

 refresh=function()
  if not driver and not addon.OptionEnabled(config.key) then return end
  if not driver then
   driver=CreateFrame('Frame')
   driver:RegisterEvent('ADDON_LOADED')
   driver:SetScript('OnEvent',function(_,event,name)
    if event=='PLAYER_REGEN_ENABLED' or name==config.nativeAddon or name=='ElvUI'
     or name==config.relatedAddon then refresh() end
   end)
  end
  if InCombatLockdown() then
   driver:RegisterEvent('PLAYER_REGEN_ENABLED')
   return
  end
  driver:UnregisterEvent('PLAYER_REGEN_ENABLED')
  local enabled=addon.OptionEnabled(config.key) and not competingSkin(config.elvUIKey)
  for _,name in ipairs(config.frames) do
   local host=_G[name]
   local entry=hosts[name]
   if entry and entry.host~=host then
    restore(entry.skin)
    if entry.drag then entry.drag(false) end
    hosts[name]=nil
    entry=nil
   end
   if enabled and host and not (host.IsForbidden and host:IsForbidden()) then
    if not entry then
     entry={host=host}
     hosts[name]=entry
     host:HookScript('OnShow',refresh)
    end
    apply(host,entry)
    if config.drag and host:IsShown() then
     entry.drag=entry.drag or config.drag(host)
     if entry.drag then entry.drag(true) end
    end
   elseif entry then
    restore(entry.skin)
    if entry.drag then entry.drag(false) end
   end
  end
 end

 return refresh
end

addon.RefreshAuction=windowSkin({
 key='auction',elvUIKey='auctionhouse',frames={'AuctionHouseFrame'},
 nativeAddon='Blizzard_AuctionHouseUI',relatedAddon='Auctionator',
 drag=function(host) return addon.CreateNativeWindowTitleDrag(host,'auction') end,
})
addon.RefreshMailbox=windowSkin({
 key='mailbox',elvUIKey='mail',frames={'MailFrame','OpenMailFrame'},
 nativeAddon='Blizzard_MailFrame',
 drag=function(host)
  if host==MailFrame then return addon.CreateNativeWindowTitleDrag(host,'mailbox') end
 end,
})
addon.InitializeAuction=addon.RefreshAuction
addon.InitializeMailbox=addon.RefreshMailbox
