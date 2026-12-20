local _, addon = ...

-- The native windows still own their input and contents. This module edits
-- only top-level geometry. The mail reader shares the inbox scale by default.
local entries, order = {}, {}
local active, windowPreviews, pending, applying
local watchFrame, heldMap
local requestUpdate

local function plain(value)
 return not (issecretvalue and issecretvalue(value))
end

local function number(value)
 return plain(value) and type(value)=='number' and value==value
end

local function usable(frame)
 return frame and not (frame.IsForbidden and frame:IsForbidden())
  and frame.GetEffectiveScale and frame.GetWidth and frame.GetHeight
end

local function loaded(names)
 if not (names and C_AddOns and C_AddOns.IsAddOnLoaded) then return false end
 for _,name in ipairs(names) do
  if C_AddOns.IsAddOnLoaded(name) then return true end
 end
 return false
end

local replacements={
 objectives={'!KalielsTracker','KalielsTracker','SylingTracker','EskaQuestTracker'},
 action={'Bartender4','Dominos','Neuron'},
 bags={'Bagnon','Baganator','ArkInventory','AdiBags','BetterBags','Sorted'},
 crafting={'AdvancedTradeSkillWindow','Skillet','TradeSkillMaster','ScalopeTradeSkillFrame','TOGProfessionMaster','UltimateProfessionMaster'},
}
local windowOptions={
 bagWindow=true,bankWindow=true,chat=true,worldMap=true,crafting=true,auction=true,mailbox=true,
}
local nativeHomeWindows={auction=true,crafting=true,mailbox=true,mailMessage=true,bank=true}

local function ownsSurface(entry)
 if not addon.OptionEnabled(entry.option) or loaded(entry.conflicts) then return false end
 if entry.extra and not addon.OptionEnabled(entry.extra) then return false end
 if entry.option=='playerAuras' and addon.OwnsPlayerAuraLayout and not addon.OwnsPlayerAuraLayout() then return false end
 if entry.option=='bankWindow' and addon.OwnsNativeBankWindow and not addon.OwnsNativeBankWindow() then return false end
 local engine=type(ElvUI)=='table' and ElvUI[1]
 local private=engine and engine.private
 if private then
  if entry.option=='chat' and private.chat and private.chat.enable then return false end
  if entry.option=='buttonBar' and private.actionbar and private.actionbar.enable then return false end
  if entry.option=='bagWindow' and private.bags and private.bags.enable then return false end
  local skins=private.skins and private.skins.blizzard
  if entry.option=='mailbox' and skins and skins.enable and skins.mail then return false end
 end
 if entry.option=='bagBar' then
  local bags=engine and engine.db and engine.db.bags
  if bags and bags.bagBar and bags.bagBar.enable then return false end
 end
 return true
end

local function bagWindow()
 local manager=ContainerFrameSettingsManager
 local bags=manager and manager.GetBagsShown and manager:GetBagsShown()
 if bags and usable(bags[1]) and bags[1]:IsShown() then return bags[1] end
 if usable(ContainerFrameCombinedBags) and ContainerFrameCombinedBags:IsShown() then
  return ContainerFrameCombinedBags
 end
 for index=1,NUM_CONTAINER_FRAMES or 7 do
  local frame=_G['ContainerFrame'..index]
  if usable(frame) and frame:IsShown() then return frame end
 end
end

local function register(id,name,page,option,source,mode,fallback,conflicts,extra,primary)
 local entry={
  id=id,name=name,page=page,option=option,source=source,mode=mode,fallback=fallback,
  conflicts=conflicts,extra=extra,primary=primary,
  oncePerOpen=nativeHomeWindows[id],
  snapshots=setmetatable({},{__mode='k'}),
 }
 entries[id]=entry
 order[#order+1]=entry
end

-- Fallback rectangles are movable previews. They never load the actual UI.
register('playerBuffs','Player buffs','Buffs & Debuffs','playerAuras','BuffFrame','aura',{.61,.95,235,64},nil,nil,true)
register('playerDebuffs','Player debuffs','Buffs & Debuffs','playerAuras','DebuffFrame','aura',{.61,.85,180,44},nil,nil,true)
register('objectives','Objective tracker','Objectives','objectives','ObjectiveTrackerFrame','objective',{.77,.76,250,410},replacements.objectives,nil,true)
register('bags','Bag bar','Bags','bagBar','BagsBar','scale',{.8,.13,146,32},replacements.action,nil,true)
register('bagWindow','Bag window','Bags','bagWindow',bagWindow,'scale',{.73,.49,270,230},replacements.bags,nil,true)
register('bank','Bank','Bags','bankWindow',function()
 return addon.GetNativeBankWindow and addon.GetNativeBankWindow()
end,'scale',{.04,.91,425,435},nil,nil,true)
register('chat','Chat window','Chat','chat',function() return GENERAL_CHAT_DOCK and GENERAL_CHAT_DOCK.primary or DEFAULT_CHAT_FRAME or ChatFrame1 end,'size',{.05,.37,370,165},nil,nil,true)
register('map','World map window','World Map','worldMap','WorldMapFrame','map',{.12,.80,640,430},nil,nil,true)
register('crafting','Crafting window','Crafting','crafting','ProfessionsFrame','scale',{.25,.71,620,410},replacements.crafting,nil,true)
register('auction','Auction House','Auction House','auction','AuctionHouseFrame','scale',{.27,.73,650,390},nil,nil,true)
register('mailbox','Mailbox','Mailbox','mailbox','MailFrame','scale',{.04,.91,338,424},nil,nil,true)
register('mailMessage','Open mail message','Mailbox','mailbox','OpenMailFrame','scale',{.40,.68,338,424},nil,nil,true)
-- Secure gameplay bars belong to Blizzard Edit Mode.
register('MicroMenu','Menu buttons','Action Bars','buttonBar','MicroMenuContainer','scale',{.82,.07,154,27},replacements.action,'buttonBarMenuButtons',true)

for index=2,10 do
 local key='ChatFrame'..index
 register(key,'Undocked chat '..index,'Chat','chat',function()
  local frame=_G[key]
  return frame and not frame.isDocked and frame or nil
 end,'size',{.04,.34,340,145})
end

local function resolve(entry)
 if not ownsSurface(entry) then return end
 local frame
 if type(entry.source)=='string' then frame=_G[entry.source]
 else frame=entry.source() end
 if not usable(frame) then return end
 if entry.mode=='map' and frame.IsMaximized then
  local maximized=frame:IsMaximized()
  if not plain(maximized) or maximized then return end
 end
 return frame
end

local function save(key,value)
 local db=DakUnitFramesDB
 if not db then return end
 db.nativeLayout=db.nativeLayout or {}
 db.nativeLayout[key]=value
end

local function saved(key)
 local layouts=DakUnitFramesDB and DakUnitFramesDB.nativeLayout
 return layouts and layouts[key]
end

local function layered(key)
 if not addon.GetLayoutLayer then return false end
 local order,pinned=addon.GetLayoutLayer(key)
 return order~=0 or pinned
end

local function applyLayer(entry,frame)
 if not addon.BindLayoutLayer then return end
 if entry.layerFrame and entry.layerFrame~=frame then addon.UnbindLayoutLayer(entry.layerFrame) end
 entry.layerFrame=frame
 if frame then addon.BindLayoutLayer(entry.id,frame) end
end

local function bagSnapped(entry)
 return entry.id=='bagWindow' and addon.IsBagWindowSnapped and addon.IsBagWindowSnapped()
end

local function metrics(frame)
 if not usable(frame) then return end
 local scale=frame:GetEffectiveScale()
 local parentScale=UIParent:GetEffectiveScale()
 local width,height=frame:GetSize()
 local left,top=frame:GetLeft(),frame:GetTop()
 local cx,cy=UIParent:GetCenter()
 if not (number(scale) and number(parentScale) and parentScale>0 and number(width)
  and number(height) and width>0 and height>0 and number(left) and number(top)
  and number(cx) and number(cy)) then return end
 local ratio=scale/parentScale
 return left*ratio-cx,top*ratio-cy,width*ratio,height*ratio,ratio
end

local function constrain(x,y,w,h)
 local sw,sh=UIParent:GetSize()
 w,h=math.min(w,sw-12),math.min(h,sh-12)
 x=math.max(6-sw/2,math.min(sw/2-w-6,x))
 y=math.max(6-sh/2+h,math.min(sh/2-6,y))
 return x,y,w,h
end

local function objectivePosition(x,y,width)
 -- The tracker frame reserves the entire height budget even when it shows
 -- one quest. Let the header move independently of that invisible space.
 x,y=constrain(x,y,width,36)
 return x,y,UIParent:GetHeight()/2+y-6
end

local function blizzardEditing()
 local editor=EditModeManagerFrame
 return editor and editor.IsEditModeActive and editor:IsEditModeActive()
end

local function capture(entry,frame)
 local snapshot=entry.snapshots[frame]
 if snapshot then return snapshot end
 local scale=frame:GetScale()
 local width,height=frame:GetSize()
 if not (number(scale) and number(width) and number(height)) then return end
 local points={}
 local count=frame:GetNumPoints()
 if number(count) then
  for i=1,count do points[#points+1]={frame:GetPoint(i)} end
 end
 snapshot={points=points,scale=scale,width=width,height=height}
 if entry.mode=='objective' then
  snapshot.parent=frame.GetParent and frame:GetParent()
  snapshot.objectiveHeight=frame.editModeHeight
  snapshot.ignoreManager=frame.ignoreFramePositionManager
 end
 entry.snapshots[frame]=snapshot
 return snapshot
end

local function scaleBy(frame,factor)
 local scale=frame:GetScale()
 if not number(scale) or scale<=0 then return end
 local nextScale=math.max(.45,math.min(2,scale*factor))
 if math.abs(nextScale-scale)>.002 then frame:SetScale(nextScale) end
end

-- MailFrame and OpenMailFrame are siblings. Their anchor links position
-- only. Older presets could give the reader 42% of the entire screen.
local function readerScale(data,w,h,inboxScale)
 if not data then return inboxScale end
 -- An explicit resize in Move / Resize now saves a UI-relative scale.
 if number(data.scale) and data.scale>0 then
  local sw,sh=UIParent:GetSize()
  return math.min(data.scale,(sw-12)/w,(sh-12)/h)
 end
 if number(data.width) and number(data.height) and data.width>0 and data.height>0 then
  -- Keep smaller legacy sizes and the original x/y in the saved profile.
  return math.min(inboxScale,data.width/w,data.height/h)
 end
 return inboxScale
end

function addon.SyncMailReaderScale(manual)
 if InCombatLockdown() then return end
 local reader=resolve(entries.mailMessage)
 if not reader or (not manual and not reader:IsShown()) then return end
 local inbox=resolve(entries.mailbox)
 if not inbox then return end
 local base,current,mail=UIParent:GetEffectiveScale(),reader:GetEffectiveScale(),inbox:GetEffectiveScale()
 local w,h=reader:GetSize()
 if not (number(base) and base>0 and number(current) and current>0 and number(mail) and mail>0
  and number(w) and w>0 and number(h) and h>0) then return end
 local target=readerScale(saved('mailMessage'),w,h,mail/base)
 scaleBy(reader,target*base/current)
end

local function dimensions(entry,frame,w,h)
 local _,_,vw,vh,ratio=metrics(frame)
 if not vw then return end
 if entry.mode=='size' then
  local targetWidth,targetHeight=math.max(125,w),math.max(60,h)
  if math.abs(vw-targetWidth)>1 or math.abs(vh-targetHeight)>1 then
   frame:SetSize(targetWidth/ratio,targetHeight/ratio)
  end
 else
  scaleBy(frame,math.min(w/vw,h/vh))
 end
end

local function applyObjective(entry,frame,data,snapshot,width,ratio)
 local anchor=entry.anchor
 if frame.BreakFromFrameManager and frame.SetParent and frame.GetParent then
  if not anchor then
   anchor=CreateFrame('Frame',nil,UIParent)
   anchor:SetSize(1,1)
   entry.anchor=anchor
  end
  if frame:GetParent()~=anchor or not frame.ignoreFramePositionManager then
   -- Use Blizzard's own detachment path. A direct SetPoint leaves the
   -- tracker in RightManagedFrameContainer, which can reparent and move it.
   frame:BreakFromFrameManager()
   frame:SetParent(anchor)
   ratio=frame:GetEffectiveScale()/UIParent:GetEffectiveScale()
   width=frame:GetWidth()*ratio
  end
 end
 if number(data.width) and data.width>0 then
  local sw=UIParent:GetWidth()
  scaleBy(frame,math.min(sw-12,math.max(125,data.width))/width)
  ratio=frame:GetEffectiveScale()/UIParent:GetEffectiveScale()
  width=frame:GetWidth()*ratio
 end

 local x,y,available=objectivePosition(data.x,data.y,width)
 local wanted=number(data.height) and math.max(100,data.height)/ratio or snapshot.height
 local height=math.min(wanted,available/ratio)
 if anchor then
  if entry.anchorX~=x or entry.anchorY~=y then
   anchor:ClearAllPoints()
   anchor:SetPoint('TOPLEFT',UIParent,'CENTER',x,y)
   entry.anchorX,entry.anchorY=x,y
  end
  -- At its native default position flag, UpdateHeight reads its parent's
  -- logical height. This private parent supplies our budget consistently.
  if math.abs(anchor:GetHeight()-height)>.5 then anchor:SetHeight(height) end
  local point,relative,relativePoint,offsetX,offsetY=frame:GetPoint(1)
  if point~='TOPLEFT' or relative~=anchor or relativePoint~='TOPLEFT' or offsetX~=0 or offsetY~=0 then
   frame:ClearAllPoints()
   frame:SetPoint('TOPLEFT',anchor,'TOPLEFT',0,0)
  end
 else
  local left,top=metrics(frame)
  if not left or math.abs(left-x)>.75 or math.abs(top-y)>.75 then
   frame:ClearAllPoints()
   frame:SetPoint('TOPLEFT',UIParent,'CENTER',x/ratio,y/ratio)
  end
 end
 frame.editModeHeight=height
 if math.abs(frame:GetHeight()-height)>.5 then frame:SetHeight(height) end
end

-- OpenMap API 1, version 6 added cooperative placement. A missing addon
-- leaves the native window to Dak. A loaded but incompatible one keeps it.
local openMap={'OpenMap'}
local mapOwner='Dak UI layout'
local function releaseMap()
 local previous=heldMap
 heldMap=nil
 if previous then pcall(previous.hold,mapOwner,false) end
end

local function ownsMapWindow(api)
 if not api then return not loaded(openMap) end
 return heldMap and heldMap.api==api and heldMap.hold==rawget(api,'HoldWindow')
  and heldMap.busy==rawget(api,'IsWindowHeld') and rawget(api,'major')==1
end

function addon.GetMapStatus()
 local api=OpenMapAPI
 if not api and not loaded(openMap) then return 'Blizzard map' end
 if type(api)~='table' or rawget(api,'major')~=1 or type(rawget(api,'IsWindowHeld'))~='function'
  or type(rawget(api,'HoldWindow'))~='function' then return 'OpenMap detected, placement unavailable' end
 return ownsMapWindow(api) and 'OpenMap, positioned by Dak' or 'OpenMap, external placement'
end

local function claimMap()
 local api=OpenMapAPI
 if heldMap then
  if api and ownsMapWindow(api) then return true end
  releaseMap()
 end
 if not api then return ownsMapWindow(api) end
 if type(api)~='table' or rawget(api,'major')~=1 then return false end
 local hold,busy=rawget(api,'HoldWindow'),rawget(api,'IsWindowHeld')
 if type(hold)~='function' or type(busy)~='function' then return false end
 local ok,taken=pcall(busy)
 if not ok or not plain(taken) or taken then return false end
 local success,result=pcall(hold,mapOwner,true)
 if not success or not plain(result) or result==false then
  -- A failed callback may have already registered our owner.
  pcall(hold,mapOwner,false)
  return false
 end
 heldMap={api=api,hold=hold,busy=busy}
 return true
end

local function apply(entry,frame,manual)
 local data=saved(entry.id)
 if not data or InCombatLockdown() or not frame then return end
 if not (number(data.x) and number(data.y)) then return end
 if entry.oncePerOpen and not manual and (not frame:IsShown() or entry.appliedOpenFrame==frame) then return end
 if entry.id=='mailMessage' then addon.SyncMailReaderScale(manual) end
 local left,top,width,height,ratio=metrics(frame)
 if not ratio then return end
 if entry.mode=='objective' and blizzardEditing() then return end
 if entry.mode=='map' and not claimMap() then
  -- Reset must never replay a snapshot over another addon's placement.
  entry.snapshots[frame]=nil
  return false
 end
 local snapshot=capture(entry,frame)
 if not snapshot then
  if entry.mode=='map' then releaseMap() end
  return
 end
 if entry.mode=='objective' then
  applyObjective(entry,frame,data,snapshot,width,ratio)
  return
 end
 if entry.mode=='aura' then
  -- Native aura bounds change with each row gained or lost. Keep icon scale
  -- independent of that changing rectangle.
  if number(data.scale) then
   local scale=frame:GetScale()
   if number(scale) and scale>0 then scaleBy(frame,data.scale/scale) end
   left,top,width,height,ratio=metrics(frame)
   if not ratio then return end
  end
 elseif entry.id~='mailMessage' and number(data.width) and number(data.height) and data.width>0 and data.height>0 then
  local _,_,w,h=constrain(data.x,data.y,data.width,data.height)
  dimensions(entry,frame,w,h)
  if entry.id=='mailbox' then addon.SyncMailReaderScale(manual) end
  left,top,width,height,ratio=metrics(frame)
  if not ratio then return end
 end
 if bagSnapped(entry) then return end
 local x,y=constrain(data.x,data.y,width,height)
 if math.abs(left-x)>.75 or math.abs(top-y)>.75 then
  frame:ClearAllPoints()
  frame:SetPoint('TOPLEFT',UIParent,'CENTER',x/ratio,y/ratio)
 end
 if entry.oncePerOpen then entry.appliedOpenFrame=frame end
end

local function tryApply(entry,frame,manual)
 local ok,result=pcall(apply,entry,frame,manual)
 if not ok and entry.mode=='map' then releaseMap() end
 if not ok and not entry.reportedError then
  entry.reportedError=true
  if geterrorhandler then geterrorhandler()(result) end
 end
 return entry.mode~='map' or (ok and result~=false)
end

local function leaveMapMaximized(entry)
 if entry.mode~='map' or not saved(entry.id) then return end
 local frame=WorldMapFrame
 if not (usable(frame) and frame.IsMaximized) then return end
 local maximized=frame:IsMaximized()
 if not plain(maximized) or not maximized then return end
 local previous=entry.snapshots[frame]
 if previous and frame:GetScale()~=previous.scale then
  -- The native maximize action owns the new anchor and size.
  frame:SetScale(previous.scale)
 end
end

local hookOwners=setmetatable({},{__mode='k'})
local function watch(entry,frame)
 if hookOwners[frame] then return end
 hookOwners[frame]=entry
 if not frame.HookScript then return end
 local function request()
  if not applying and (active or saved(entry.id) or layered(entry.id)) then requestUpdate() end
 end
 frame:HookScript('OnShow',request)
 frame:HookScript('OnHide',function()
  if entry.appliedOpenFrame==frame then entry.appliedOpenFrame=nil end
  request()
 end)
 frame:HookScript('OnSizeChanged',request)
 if hooksecurefunc and addon.GetLayoutLayer and frame.SetFrameStrata then
  hooksecurefunc(frame,'SetFrameStrata',function()
   if not applying and layered(entry.id) then requestUpdate() end
  end)
 end
 if hooksecurefunc and (entry.mode=='aura' or entry.mode=='objective' or entry.option=='mailbox' or entry.id=='MicroMenu') then
  hooksecurefunc(frame,'SetPoint',function()
   if not applying and saved(entry.id) then requestUpdate() end
  end)
 end
 if hooksecurefunc and entry.mode=='objective' then
  if frame.UpdateHeight then hooksecurefunc(frame,'UpdateHeight',request) end
  if frame.ApplySystemAnchor then hooksecurefunc(frame,'ApplySystemAnchor',request) end
 end
 if hooksecurefunc and entry.mode=='map' then
  for _,method in ipairs({'UpdateMaximizedSize','SynchronizeDisplayState'}) do
   if frame[method] then hooksecurefunc(frame,method,request) end
  end
 end
end

local function fallback(entry)
 local sw,sh=UIParent:GetSize()
 local f=entry.fallback
 return constrain((f[1]-.5)*sw,(f[2]-.5)*sh,math.min(f[3],sw*.8),math.min(f[4],sh*.8))
end

local function geometry(entry,frame)
 local x,y,w,h=metrics(frame)
 if x then return x,y,w,h end
 x,y,w,h=fallback(entry)
 local data=saved(entry.id)
 if entry.id=='mailMessage' then
  local mailbox=saved('mailbox')
  local baseW,baseH=entry.fallback[3],entry.fallback[4]
  local scale=1
  if mailbox and number(mailbox.width) and mailbox.width>0 and number(mailbox.height) and mailbox.height>0 then
   scale=math.min(mailbox.width/baseW,mailbox.height/baseH)
  end
  scale=readerScale(data,baseW,baseH,scale)
  if data and number(data.x) and number(data.y) then x,y=data.x,data.y end
  return constrain(x,y,baseW*scale,baseH*scale)
 end
 if bagSnapped(entry) and addon.GetSnappedBagWindowGeometry then
  x,y,w,h=constrain(x,y,data and number(data.width) and data.width or w,data and number(data.height) and data.height or h)
  local snappedX,snappedY=addon.GetSnappedBagWindowGeometry(w,h)
  if number(snappedX) and number(snappedY) then return snappedX,snappedY,w,h end
 end
 if data and number(data.x) and number(data.y) then
  if entry.mode=='objective' then
   w=number(data.width) and data.width or w
   local left,top,available=objectivePosition(data.x,data.y,w)
   return left,top,w,math.min(number(data.height) and data.height or h,available)
  end
  return constrain(data.x,data.y,number(data.width) and data.width or w,number(data.height) and data.height or h)
 end
 return x,y,w,h
end

local function hide(entry)
 if entry.handles then entry.handles:Hide() end
 if entry.proxy then
  if addon.ClearLayoutSelection then addon.ClearLayoutSelection(entry.proxy) end
  entry.proxy:Hide()
 end
end

local function rebuildProxy(entry,frame)
 if not entry.proxy then return end
 local x,y,w,h=geometry(entry,frame)
 entry.proxy:ClearAllPoints()
 entry.proxy:SetPoint('TOPLEFT',UIParent,'CENTER',x,y)
 entry.proxy:SetSize(w,h)
end

local function applySingle(entry)
 if InCombatLockdown() then return end
 applying=true
 local frame=resolve(entry)
 if frame and not tryApply(entry,frame,true) then frame=nil end
 if (entry.id=='bagWindow' or entry.id=='bags') and addon.ApplyBagWindowAnchor then addon.ApplyBagWindowAnchor() end
 rebuildProxy(entry,frame)
 if entry.id=='mailbox' then rebuildProxy(entries.mailMessage,resolve(entries.mailMessage)) end
 if entry.id=='bags' and bagSnapped(entries.bagWindow) then rebuildProxy(entries.bagWindow,resolve(entries.bagWindow)) end
 applying=false
end

local function savePosition(entry,x,y)
 local layout={}
 for key,value in pairs(saved(entry.id) or {}) do layout[key]=value end
 layout.x,layout.y=x,y
 save(entry.id,layout)
end

function addon.SaveNativeWindowDragPosition(key,frame,x,y,originalPoints)
 local entry=entries[key]
 if not (entry and entry.oncePerOpen) or InCombatLockdown() or not DakUnitFramesDB or resolve(entry)~=frame
  or not (number(x) and number(y)) then return false end
 if not entry.snapshots[frame] then
  local snapshot=capture(entry,frame)
  if not snapshot then return false end
  snapshot.points=originalPoints
 end
 savePosition(entry,x,y)
 -- Let Blizzard manage reflows during this opening. Apply the saved home on
 -- the next open or through an explicit Move / Resize change.
 entry.appliedOpenFrame=frame
 watch(entry,frame)
 return true
end

local function restoreObjective(frame,snapshot)
 if snapshot.parent and frame.SetParent then frame:SetParent(snapshot.parent) end
 frame.ignoreFramePositionManager=snapshot.ignoreManager
 frame.editModeHeight=snapshot.objectiveHeight
 frame:SetScale(snapshot.scale)
 frame:SetSize(snapshot.width,snapshot.height)
 frame:ClearAllPoints()
 for _,point in ipairs(snapshot.points) do frame:SetPoint(point[1],point[2],point[3],point[4],point[5]) end
 if frame.ApplySystemAnchor then frame:ApplySystemAnchor() end
 if frame.UpdateHeight then frame:UpdateHeight() end
end

local function reset(entry)
 if InCombatLockdown() then return end
 applying=true
 save(entry.id,nil)
 for frame,snapshot in pairs(entry.snapshots) do
  if usable(frame) and (entry.mode~='map' or ownsMapWindow(OpenMapAPI)) then
   if entry.mode=='objective' then
    restoreObjective(frame,snapshot)
   elseif entry.mode~='map' or not frame.IsMaximized or not frame:IsMaximized() then
    frame:SetScale(snapshot.scale)
    if entry.mode=='size' then frame:SetSize(snapshot.width,snapshot.height) end
    frame:ClearAllPoints()
    for _,point in ipairs(snapshot.points) do frame:SetPoint(point[1],point[2],point[3],point[4],point[5]) end
   elseif entry.mode=='map' then
    frame:SetScale(snapshot.scale)
   end
  end
  entry.snapshots[frame]=nil
 end
 if entry.mode=='map' then releaseMap() end
 if entry.option=='mailbox' then addon.SyncMailReaderScale(true) end
 if (entry.id=='bagWindow' or entry.id=='bags') and addon.ApplyBagWindowAnchor then addon.ApplyBagWindowAnchor() end
 rebuildProxy(entry,resolve(entry))
 if entry.id=='mailbox' then rebuildProxy(entries.mailMessage,resolve(entries.mailMessage)) end
 if entry.id=='bags' and bagSnapped(entries.bagWindow) then rebuildProxy(entries.bagWindow,resolve(entries.bagWindow)) end
 applying=false
end

local function specFor(entry)
 if entry.spec then return entry.spec end
 local proxy=CreateFrame('Frame',nil,UIParent)
 local spec={region=proxy,name=entry.name,page=entry.page,layerKey=entry.id}
 entry.spec=spec
 entry.proxy=proxy

 function entry.setPosition(x,y)
  if InCombatLockdown() or not (number(x) and number(y)) then return end
  local frame=resolve(entry)
  local _,_,w,h=geometry(entry,frame)
  if entry.mode=='objective' then x,y=objectivePosition(x,y,w)
  else x,y=constrain(x,y,w,h) end
  savePosition(entry,x,y)
  applySingle(entry)
 end
 spec.setPosition=entry.setPosition

 function spec.setSize(w,h)
  if InCombatLockdown() or not (number(w) and number(h)) then return end
  local frame=resolve(entry)
  local x,y,currentW,currentH=geometry(entry,frame)
  if entry.mode=='aura' then w,h=math.max(1,w),math.max(1,h)
  else w,h=math.max(50,w),math.max(27,h) end
  local scale
  if entry.mode=='aura' or frame and (entry.mode=='scale' or entry.mode=='map') then
   -- Both sliders resize the whole native control set proportionally.
   local factor=math.abs(w-currentW)/currentW >= math.abs(h-currentH)/currentH
    and w/currentW or h/currentH
   if entry.mode=='aura' then
    local prior=saved(entry.id)
    local currentScale=frame and metrics(frame) and frame:GetScale() or prior and prior.scale or 1
    scale=math.max(.45,math.min(2,currentScale*factor))
    factor=scale/currentScale
   end
   w,h=currentW*factor,currentH*factor
  end
  if entry.mode=='objective' then
   local sw,sh=UIParent:GetSize()
   w,h=math.min(w,sw-12),math.min(h,sh-12)
   x,y=objectivePosition(x,y,w)
  else
   x,y,w,h=constrain(x,y,w,h)
  end
  local prior=saved(entry.id)
  if prior and bagSnapped(entry) then x,y=prior.x,prior.y end
  if entry.id=='mailMessage' then
   local baseW,baseH=entry.fallback[3],entry.fallback[4]
   if frame then
    local fw,fh=frame:GetSize()
    if number(fw) and fw>0 and number(fh) and fh>0 then baseW,baseH=fw,fh end
   end
   scale=math.min(w/baseW,h/baseH)
  end
  save(entry.id,{x=x,y=y,width=w,height=h,scale=scale})
  applySingle(entry)
 end

 spec.reset=function() reset(entry) end
 proxy:Hide()
 return spec
end

local function display(entry,frame)
 local spec=specFor(entry)
 if bagSnapped(entry) then
  spec.setPosition=nil
  spec.note='Snapped to the bag bar. Unsnap it in Bags options.'
 else
  spec.setPosition=entry.setPosition
  spec.note=nil
 end
 rebuildProxy(entry,frame)
 spec.region:Show()
 if not entry.handles then entry.handles=addon.AttachLayoutHandles(spec) end
 if entry.handles then entry.handles:Show() end
end

function addon.ApplyNativeLayout()
 if InCombatLockdown() then pending=true;return end
 pending=false
 applying=true
 for _,entry in ipairs(order) do
  local data=saved(entry.id)
  local editing=active and (windowPreviews or not windowOptions[entry.option])
  if entry.mode=='map' and heldMap and (not data or not number(data.x) or not number(data.y)) then releaseMap() end
  if data or editing or layered(entry.id) then
   local frame=resolve(entry)
   if frame then
    watch(entry,frame)
    if data and not tryApply(entry,frame) then frame=nil end
   elseif entry.mode=='map' then
    if data and ownsSurface(entry) and usable(WorldMapFrame) then
     -- Login can start maximized. Watch for the first minimize too.
     watch(entry,WorldMapFrame)
     leaveMapMaximized(entry)
    end
    releaseMap()
   end
   applyLayer(entry,frame)
   if entry.id=='bagWindow' and addon.ApplyBagWindowAnchor then addon.ApplyBagWindowAnchor() end
   local visible=frame and frame:IsShown()
   if editing and ownsSurface(entry) and (entry.primary or visible) then
    display(entry,frame)
   else
    hide(entry)
   end
  else
   applyLayer(entry,nil)
   hide(entry)
  end
 end
 applying=false
end

function addon.ResetNativeLayout()
 if InCombatLockdown() then return end
 for _,entry in ipairs(order) do if saved(entry.id) then reset(entry) end end
 addon.ApplyNativeLayout()
end

local queued=false
requestUpdate=function()
 if queued then return end
 if InCombatLockdown() then pending=true;return end
 if C_Timer and C_Timer.After then
  queued=true
  C_Timer.After(0,function()
   queued=false
   addon.ApplyNativeLayout()
  end)
 else
  addon.ApplyNativeLayout()
 end
end

function addon.ShowNativeLayout()
 if InCombatLockdown() or not addon.AttachLayoutHandles then return end
 active=true
 windowPreviews=false
 addon.ApplyNativeLayout()
end

function addon.SetNativeWindowPreviews(shown)
 if not active or InCombatLockdown() then return end
 windowPreviews=shown
 addon.ApplyNativeLayout()
end

function addon.HideNativeLayout()
 active=false
 windowPreviews=false
 for _,entry in ipairs(order) do hide(entry) end
end

function addon.InitializeNativeLayout()
 if not watchFrame then
  watchFrame=CreateFrame('Frame')
  for _,event in ipairs({'ADDON_LOADED','PLAYER_ENTERING_WORLD','UI_SCALE_CHANGED','DISPLAY_SIZE_CHANGED','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED'}) do
   watchFrame:RegisterEvent(event)
  end
  watchFrame:SetScript('OnEvent',function(_,event)
   if event=='PLAYER_REGEN_DISABLED' then
    addon.HideNativeLayout()
   elseif event~='PLAYER_REGEN_ENABLED' or pending then
    local db=DakUnitFramesDB
    if active or db and (db.nativeLayout and next(db.nativeLayout) or db.layoutLayers and next(db.layoutLayers)) then requestUpdate() end
   end
  end)
  if EventRegistry and EventRegistry.RegisterCallback then
   local entry=entries.objectives
   EventRegistry:RegisterCallback('EditMode.Enter',function()
    if InCombatLockdown() then return end
    local frame=resolve(entry)
    local snapshot=frame and entry.snapshots[frame]
    if not snapshot then return end
    applying=true
    restoreObjective(frame,snapshot)
    entry.snapshots[frame]=nil
    applying=false
   end,watchFrame)
   EventRegistry:RegisterCallback('EditMode.Exit',function()
    if saved(entry.id) then requestUpdate() end
   end,watchFrame)
  end
  if hooksecurefunc then
   for _,method in ipairs({'UpdateContainerFrameAnchors','UIParent_ManageFramePositions','FCFDock_UpdateTabs'}) do
    if type(_G[method])=='function' then
     hooksecurefunc(method,function()
      if not applying and (active or saved('bagWindow') or saved('objectives') or saved('chat')) then requestUpdate() end
     end)
    end
   end
  end
 end
 addon.ApplyNativeLayout()
end
