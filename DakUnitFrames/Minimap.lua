local addonName, addon = ...
local media='Interface\\AddOns\\'..addonName..'\\Media\\'
local mask = 'Interface\\ChatFrame\\ChatFrameBackground'
local pixel = 'Interface\\Buttons\\WHITE8X8'
local shortcutStrata = 'FULLSCREEN_DIALOG'
local shellBackdrop = {
 edgeFile=pixel,edgeSize=1,
}
local panelBackdrop = {
 bgFile=pixel,edgeFile=pixel,edgeSize=1,
}
local conflicts = {
 'Chinchilla', 'SexyMap', 'BasicMinimap', 'Mappy', 'MappyContinued',
 'SquareMinimap', 'SquareMap', 'ForeverSquareMinimap',
}
local collectorConflicts = {'MinimapButtonBag','MinimapButtonBag-Reborn','MBB','HidingBar','MinimapButtonForever'}

local function hasLoadedAddon(names)
 if not C_AddOns or not C_AddOns.IsAddOnLoaded then return false end
 for _,name in ipairs(names) do
  if C_AddOns.IsAddOnLoaded(name) then return true end
 end
 return false
end

local function otherMinimapOwnsLayout(map)
 if MinimapCluster and MinimapCluster.MinimapContainer
   and map:GetParent()~=MinimapCluster.MinimapContainer then return true end
 if hasLoadedAddon(conflicts) then return true end

 local engine=ElvUI and ElvUI[1]
 local general=engine and engine.private and engine.private.general
 return general and general.minimap and general.minimap.enable==true
end

local function goldBorderEnabled()
 return addon.OptionEnabled and addon.OptionEnabled('minimapGoldBorder')
end

local function colorBorder(frame,alpha,hovered)
 if goldBorderEnabled() then
  if hovered then frame:SetBackdropBorderColor(1,.81,.26,alpha)
  else frame:SetBackdropBorderColor(.82,.63,.29,alpha) end
 elseif hovered then
  frame:SetBackdropBorderColor(.62,.73,.83,alpha)
 else
  frame:SetBackdropBorderColor(.38,.47,.57,alpha)
 end
end

local function colorPanel(frame)
 frame:SetBackdrop(panelBackdrop)
 frame:SetBackdropColor(.066667,.094118,.133333,.97)
 colorBorder(frame,.76)
end

local function styleZoneChrome(header,zone)
 if not zone then return end
 local plate=CreateFrame('Frame',nil,header,'BackdropTemplate')
 plate:SetPoint('TOPLEFT',zone,'TOPLEFT',0,-2)
 plate:SetPoint('BOTTOMRIGHT',zone,'BOTTOMRIGHT',0,2)
 plate:SetFrameLevel(header:GetFrameLevel()+1)
 colorPanel(plate)
 plate:SetBackdropColor(.043,.063,.09,.97)

 local function hideArt(texture)
  local kind=type(texture)
  if (kind=='table' or kind=='userdata') and texture.SetAlpha
    and not (texture.IsForbidden and texture:IsForbidden()) then texture:SetAlpha(0) end
 end
 local function update()
  -- Forever uses the same beveled atlas for its normal and hover artwork.
  hideArt(zone.StateTexture)
  hideArt(zone.AddTexture)
  colorBorder(plate,.76,zone.IsMouseOver and zone:IsMouseOver())
 end
 if hooksecurefunc and type(zone.OnButtonStateChanged)=='function' then
  hooksecurefunc(zone,'OnButtonStateChanged',update)
 end
 update()
 return plate
end

local function text(parent,size)
 local label=addon.NewUIFontString(parent,'OVERLAY',nil,size)
 label:SetTextColor(.93,.90,.84)
 return label
end

local function coordinatesEnabled()
 return addon.OptionEnabled and addon.OptionEnabled('minimapCoordinates')
end

local function hasSecret(value)
 return issecretvalue and issecretvalue(value)
end

-- Keep Blizzard's title and click handling. A separate, non-interactive suffix
-- can change in combat without rewriting the native zone string or its color.
local biomeNames={
 Forest='Forest and Grassland', Marsh='Marsh and Swamp', Snow='Snowy',
 Mountain='Mountainous', Underground='Cavernous or Underground', City='Stronghold or City',
}
local shortBiome={Underground='Cave',Wasteland='Wastes',Mountain='Mtn',Haunted='Haunt'}
local function zoneInset(width)
 return width<130 and addon.OptionEnabled('minimapBiomes') and 4 or 8
end
local function createBiomeLabel(header,zone,title)
 if not (zone and title and addon.CurrentBiomes) then return end
 local label=text(zone,10)
 header.biomes=label
 label:SetTextColor(.74,.87,.98)
 label:SetWordWrap(false)
 label:Hide()
 local tags,detail,hovered
 local function hideDetails()
  if detail then detail:Hide() end
 end
 local function showDetails()
  if not hovered or not tags or (InCombatLockdown() and addon.OptionEnabled('combatHideTooltips')) then
   hideDetails()
   return
  end
  -- Keep the card outside the minimap hierarchy and leave Blizzard's
  -- zone tooltip and world map button alone.
  if not detail then
   detail=CreateFrame('Frame',nil,UIParent,'BackdropTemplate')
   detail:SetFrameStrata('TOOLTIP')
   detail:SetClampedToScreen(true)
   detail:SetPoint('TOP',zone,'BOTTOM',0,-4)
   detail:EnableMouse(false)
   colorPanel(detail)
   detail.heading=text(detail,12)
   detail.heading:SetPoint('TOPLEFT',10,-8)
   detail.heading:SetTextColor(1,.82,0)
   detail.heading:SetWordWrap(false)
   detail.count=text(detail,11)
   detail.count:SetPoint('TOPRIGHT',-10,-9)
   detail.count:SetTextColor(.74,.87,.98)
   detail.count:SetWordWrap(false)
   detail.rows={}
   header.biomeDetail=detail
  end
  local name=title:GetText()
  detail.heading:SetText(not hasSecret(name) and type(name)=='string' and name~='' and name or 'Biomes')
  -- A non-wrapping FontString can clip everything after the first line.
  -- Use the complete tags, never the shortened text of the +N label.
  local count,widest=0,0
  local top,step=28,17
  for tag in tags:gmatch('[^, ]+') do
   count=count+1
   local row=detail.rows[count]
   if not row then
    row=text(detail,12)
    row:SetPoint('TOPLEFT',detail,'TOPLEFT',10,-top-(count-1)*step)
    row:SetJustifyH('LEFT')
    row:SetWordWrap(false)
    detail.rows[count]=row
   end
   row:SetText(biomeNames[tag] or tag)
   row:Show()
   widest=math.max(widest,row:GetUnboundedStringWidth())
  end
  for i=count+1,#detail.rows do detail.rows[i]:Hide() end
  if count==0 then hideDetails();return end
  detail.count:SetText(count==1 and '1 biome' or count..' biomes')
  widest=math.max(widest,detail.heading:GetUnboundedStringWidth()+16+detail.count:GetUnboundedStringWidth())
  detail:SetSize(math.ceil(widest)+22,top+count*step+6)
  detail:Show()
 end
 local function leave() hovered=false;hideDetails() end
 zone:HookScript('OnEnter',function() hovered=true;showDetails() end)
 zone:HookScript('OnLeave',leave)
 zone:HookScript('OnHide',leave)
 header:HookScript('OnHide',leave)

 local function layout()
  label:Hide()
  local frameWidth,current=zone:GetWidth(),title:GetWidth()
  if hasSecret(frameWidth) or hasSecret(current) or type(frameWidth)~='number' or type(current)~='number' then return end
  local inset=zoneInset(frameWidth)
  local room=math.max(1,frameWidth-inset*2)
  local locked=InCombatLockdown()
  if not locked and current~=room then title:SetWidth(room);current=room end
  if not tags then return end
  local width=title:GetUnboundedStringWidth()
  if hasSecret(width) or type(width)~='number' or width<=0 then return end
  local function fit(value,compact)
   label:SetText(value)
   local available=room-math.ceil(label:GetUnboundedStringWidth())-5
   local used=math.ceil(math.min(width,current))
   if used>available then
    if not compact or locked or available<math.max(40,math.floor(room*.43)) then return end
    used=available
    title:SetWidth(used)
   end
   label:ClearAllPoints()
   label:SetPoint('LEFT',zone,'LEFT',inset+used+4,0)
   label:Show()
   return true
  end
  -- Try the complete list before collapsing extra biomes into a count.
  local list,extra=tags,0
  while true do
   local more=extra>0 and ' +'..extra or ''
   if fit('· '..list..more) then return end
   local shorter=list:match('^(.*), [^,]+$')
   if not shorter then break end
   local compact=list:gsub('%a+',shortBiome)
   if compact~=list and fit('· '..compact..more) then return end
   list,extra=shorter,extra+1
  end
  fit((shortBiome[list] or list)..(extra>0 and '+'..extra or ''),true)
 end

 local events=CreateFrame('Frame')
 local watching,timer
 local function refresh()
  tags=watching and addon.CurrentBiomes() or nil
  layout()
  showDetails()
 end
 local function cancel()
  if timer then timer:Cancel(); timer=nil end
 end
 events:SetScript('OnEvent',function(_,event)
  if event=='PLAYER_LEAVING_WORLD' then
   cancel()
   tags=nil
   label:Hide()
   leave()
  elseif event=='PLAYER_REGEN_DISABLED' or event=='PLAYER_REGEN_ENABLED' then
   refresh()
  else
   refresh()
   -- The map and native title may finish updating just after the zone event.
   cancel()
   if C_Timer and C_Timer.NewTimer then
    timer=C_Timer.NewTimer(.2,function() timer=nil;refresh() end)
   end
  end
 end)
 return function()
  local enabled=addon.OptionEnabled('minimapBiomes')
  if enabled~=watching then
   watching=enabled
   if watching then
    for _,event in ipairs({'PLAYER_ENTERING_WORLD','PLAYER_LEAVING_WORLD','LOADING_SCREEN_DISABLED',
     'ZONE_CHANGED','ZONE_CHANGED_INDOORS','ZONE_CHANGED_NEW_AREA','PLAYER_REGEN_DISABLED','PLAYER_REGEN_ENABLED'}) do
     events:RegisterEvent(event)
    end
   else
    cancel()
    events:UnregisterAllEvents()
   end
   refresh()
  else
   layout()
  end
 end
end

local function playerCoordinates()
 local mapID=C_Map.GetBestMapForUnit('player')
 if hasSecret(mapID) or not mapID then return end
 local position=C_Map.GetPlayerMapPosition(mapID,'player')
 if hasSecret(position) or not position then return end
 return position:GetXY()
end

local function updateCoordinates(label)
 if not coordinatesEnabled() or not C_Map or not C_Map.GetBestMapForUnit or not C_Map.GetPlayerMapPosition then
  label:SetText('')
  return
 end
 -- Hide an unavailable position without interrupting the clock or taxi timer.
 local ok,x,y=pcall(playerCoordinates)
 if not ok or hasSecret(x) or hasSecret(y) or type(x)~='number' or type(y)~='number' then label:SetText('');return end
 label:SetFormattedText('%.1f, %.1f',x*100,y*100)
 return true
end

local function layoutFooterReadouts(footer,context,compact,hasCoordinates,compactFirst)
 local size=footer.mapSize
 local inset,gap,rightPadding=8,6,32
 local available=math.max(0,size-inset-rightPadding)
 local left=context and math.ceil(footer.context:GetStringWidth()) or 0
 local coordinates=hasCoordinates and math.ceil(footer.coordinates:GetStringWidth()) or 0
 local wantClock=size>=120 and not addon.OptionEnabled('minimapHideClock')
 local wantDay=size>=120 and not addon.OptionEnabled('minimapHideDayNight')
 local clockWidth=wantClock and math.ceil(footer.clock:GetStringWidth())+gap or 0
 local dayWidth=wantDay and 17 or 0
 local function mainWidth()
  return left+coordinates+(left>0 and coordinates>0 and gap or 0)
 end
 local function shortenContext()
  footer.context:SetText(compact)
  left=math.ceil(footer.context:GetStringWidth())
 end
 if compactFirst and compact and mainWidth()+clockWidth+dayWidth>available then shortenContext() end
 if not compactFirst and compact and mainWidth()>available then shortenContext() end
 -- Fit optional readouts after choosing timer text and coordinates. Dropping
 -- either can free enough room to keep the clock on a narrow map.
 if mainWidth()>available then coordinates=0 end
 local remaining=available-mainWidth()
 local clock=wantClock and clockWidth<=remaining
 local clockSpace=clock and clockWidth or 0
 local dayNight=wantDay and dayWidth+clockSpace<=remaining
 local dayNightSpace=dayNight and dayWidth or 0
 footer.context:SetShown(left>0 and left<=available)
 footer.coordinates:SetShown(coordinates>0)
 footer.clock:SetShown(clock)
 footer.dayNight:SetShown(dayNight)
 if coordinates>0 then
  local minimum=inset+(left>0 and left+gap or 0)
  local maximum=size-rightPadding-clockSpace-dayNightSpace-coordinates
  local x=math.min(maximum,math.max(minimum,math.floor((size-coordinates)/2)))
  if x~=footer.coordinateX then
   footer.coordinateX=x
   footer.coordinates:ClearAllPoints()
   footer.coordinates:SetPoint('LEFT',footer,'LEFT',x,0)
  end
 end
 if clock~=footer.dayNightNextToClock then
  footer.dayNightNextToClock=clock
  footer.dayNight:ClearAllPoints()
  if clock then footer.dayNight:SetPoint('RIGHT',footer.clock,'LEFT',-4,0)
  else footer.dayNight:SetPoint('RIGHT',footer,'RIGHT',-30,0) end
 end
end

local function updateFooter(footer)
 local hour,minute=GetGameTime()
 if footer.dayNight then
  local time=hour*60+minute
  local day
  if C_DateAndTime and C_DateAndTime.IsDayTime then day=C_DateAndTime.IsDayTime()
  else day=time>=330 and time<1260 end
  if day~=footer.daylight then
   footer.daylight=day
   footer.dayNight:SetTexture(media..(day and 'Day.tga' or 'Night.tga'))
  end
 end
 footer.clock:SetFormattedText('%02d:%02d',hour,minute)
 local flight=footer.getFlightText and footer.getFlightText()
 local context,compact,ready
 if flight then
  context,compact=flight,flight:sub(#'Flight '+1)
 elseif footer.getMoonclothText then
  context,compact,ready=footer.getMoonclothText(addon.OptionEnabled('minimapMoonclothReminder'))
 end
 footer.context:SetText(context or '')
 local isReady=ready==true
 if isReady~=footer.moonclothReady then
  footer.moonclothReady=isReady
  if isReady then footer.context:SetTextColor(.59,.91,.69)
  else footer.context:SetTextColor(.78,.89,1) end
 end
 layoutFooterReadouts(footer,context,compact,updateCoordinates(footer.coordinates),not flight)
end

local function matchButton(frame)
 if (frame.IsForbidden and frame:IsForbidden()) or (frame.IsProtected and frame:IsProtected()) then
  return false
 end
 if not frame.GetName or not frame.IsObjectType or not frame:IsObjectType('Button') then
  return false
 end
 local name=frame:GetName()
 if not name or name:match('^DakUF') then return false end
 -- Stock utility widgets live on the cluster or are unnamed. Pick common plug-in
 -- button names directly below the native map and leave its other children alone.
 return name:match('^LibDBIcon10_') or name:match('^[%w_]+[Mm]inimap[Bb]utton[%w_]*$')
     or name=='QuestieConfigMinimapIcon' or name=='Leatrix_Plus'
end

local function collectMinimapButtons(map,drawer,grid,empty,toggle)
 local collected={}
 local scheduled=false
 local layingOut=false
 local layout

 local function queueLayout()
  if scheduled or layingOut then return end
  scheduled=true
  C_Timer.After(0,function()
   scheduled=false
   layout()
  end)
 end

 local function store(frame)
  if collected[frame] or not matchButton(frame) then return end
  collected[frame]=true
  frame:SetParent(grid)
  -- Some launchers keep a fixed level/strata at the minimap to avoid its art.
  if frame.SetFixedFrameStrata then frame:SetFixedFrameStrata(false) end
  if frame.SetFixedFrameLevel then frame:SetFixedFrameLevel(false) end
  frame:SetFrameStrata(shortcutStrata)
  frame:SetFrameLevel(grid:GetFrameLevel()+2)
  frame:RegisterForDrag()
  frame:HookScript('OnShow',queueLayout)
  frame:HookScript('OnHide',queueLayout)
  if hooksecurefunc then hooksecurefunc(frame,'SetPoint',queueLayout) end
 end

 layout=function()
  if InCombatLockdown() then return end
  layingOut=true
  for _,frame in ipairs({map:GetChildren()}) do store(frame) end

  local frames={}
  for frame in pairs(collected) do
   if frame:GetParent()==grid and frame:IsShown() then frames[#frames+1]=frame end
  end
  table.sort(frames,function(left,right) return left:GetName()<right:GetName() end)

  local columns=math.max(4,math.min(8,math.floor(drawer:GetWidth()/36)))
  for index,frame in ipairs(frames) do
   local col=(index-1)%columns
   local row=math.floor((index-1)/columns)
   frame:ClearAllPoints()
   frame:SetPoint('CENTER',grid,'TOPLEFT',19+col*36,-19-row*36)
   if frame.showOnMouseover then
    frame.showOnMouseover=false
    if frame.fadeOut then frame.fadeOut:Stop() end
   end
   if frame:GetAlpha()<=0 then frame:SetAlpha(1) end
  end
  local rows=math.max(1,math.ceil(#frames/columns))
  grid:SetHeight(rows*36+4)
  drawer:SetHeight(rows*36+64)
  empty:SetShown(#frames==0)
  toggle.collectedCount=#frames
  layingOut=false
 end
 return layout,queueLayout
end

local function action(parent,label,width,click)
 local button=CreateFrame('Button',nil,parent,'BackdropTemplate')
 button:SetSize(width,20)
 colorPanel(button)
 local title=text(button,11)
 title:SetPoint('CENTER')
 title:SetText(label)
 button:SetScript('OnEnter',function(self) colorBorder(self,1,true) end)
 button:SetScript('OnLeave',function(self) colorBorder(self,.76) end)
 button:SetScript('OnClick',click)
 return button
end

local function artBorder(map)
 local shell=CreateFrame('Frame',nil,map,'BackdropTemplate')
 shell:SetPoint('TOPLEFT',map,'TOPLEFT',-2,2)
 shell:SetPoint('BOTTOMRIGHT',map,'BOTTOMRIGHT',2,-2)
 shell:SetFrameLevel(map:GetFrameLevel()+1)
 shell:SetBackdrop(shellBackdrop)
 colorBorder(shell,.84)
 for _,art in ipairs({'MinimapCompassTexture','MinimapCompassTextureUnderlay'}) do
  local texture=_G[art]
  if texture then texture:SetAlpha(0) end
 end
 return shell
end

local function widthForScreen(map)
 local scale=map:GetEffectiveScale()/UIParent:GetEffectiveScale()
 local logicalWidth=UIParent:GetWidth()
 local logicalHeight=UIParent:GetHeight()
 local preferred=math.max(160,math.min(224,math.floor(logicalHeight*.245/scale)))
 return math.max(96,math.min(preferred,math.floor(logicalWidth*.23/scale)))
end

local function migrateMinimapSize(settings,map)
 local options=settings.options
 if not options or (options.minimapWidth==nil and options.minimapHeight==nil) then return end
 if options.minimapSize==nil then
  local width=type(options.minimapWidth)=='number' and options.minimapWidth>0 and options.minimapWidth
  local height=type(options.minimapHeight)=='number' and options.minimapHeight>0 and options.minimapHeight
  if width or height then
   width=width and math.max(100,math.min(395,width)) or widthForScreen(map)
   height=height and math.max(75,math.min(295,height)) or math.floor(width*.74+.5)
   options.minimapSize=math.min(width,height)
  else
   options.minimapSize=0
  end
 end
 options.minimapWidth,options.minimapHeight=nil,nil
end

local function redrawTerrain(map)
 if not (map.GetZoom and map.SetZoom and map.GetZoomLevels) then return end
 local zoom,levels=map:GetZoom(),map:GetZoomLevels()
 if hasSecret(zoom) or hasSecret(levels) or type(zoom)~='number' or type(levels)~='number' or levels<2 then return end
 map:SetZoom(zoom<levels-1 and zoom+1 or zoom-1)
 map:SetZoom(zoom)
end

local function placeNativeZoom(map)
 if map.ZoomHitArea then
  map.ZoomHitArea:ClearAllPoints()
  map.ZoomHitArea:SetPoint('BOTTOMRIGHT',map,'BOTTOMRIGHT',0,0)
 end
 if map.ZoomIn and map.ZoomOut then
  map.ZoomIn:ClearAllPoints()
  map.ZoomIn:SetPoint('BOTTOMRIGHT',map,'BOTTOMRIGHT',-4,19)
  map.ZoomOut:ClearAllPoints()
  map.ZoomOut:SetPoint('BOTTOMRIGHT',map,'BOTTOMRIGHT',-4,5)
 end
end

local function placeGroupFinderEye(map)
 local button=QueueStatusButton
 if not button or InCombatLockdown() or (button.IsForbidden and button:IsForbidden()) then return end
 if EditModeManagerFrame and EditModeManagerFrame.IsEditModeActive
  and EditModeManagerFrame:IsEditModeActive() then return end

 if button:GetNumPoints()==1 then
  local point,relative,edge,x,y=button:GetPoint(1)
  if point=='BOTTOMLEFT' and relative==map and edge=='BOTTOMLEFT' and x==4 and y==4 then return end
 end
 -- The Edit Mode wrappers update native snap state. Move only the button's
 -- live anchor, leaving its tooltip, menu and queue visibility native.
 local clear=button.ClearAllPointsBase or button.ClearAllPoints
 local setPoint=button.SetPointBase or button.SetPoint
 clear(button)
 setPoint(button,'BOTTOMLEFT',map,'BOTTOMLEFT',4,4)
end

function addon.InitializeMinimap(settings,toggleEdit,openOptions)
 local map=Minimap
 if not map or not map.SetMaskTexture or otherMinimapOwnsLayout(map) then return false end

 local nativeCluster=MinimapCluster
 local moveTarget=nativeCluster or map
 settings=settings or {}
 migrateMinimapSize(settings,map)
 local originalPoints={}
 for i=1,moveTarget:GetNumPoints() do
  originalPoints[i]={moveTarget:GetPoint(i)}
 end

 local function placeMinimap(position)
  local scale=moveTarget:GetEffectiveScale()/UIParent:GetEffectiveScale()
  moveTarget:ClearAllPoints()
  moveTarget:SetPoint('TOPLEFT',UIParent,'CENTER',position[1]/scale,position[2]/scale)
 end

 local restorePosition=settings.minimapPosition~=nil
 if restorePosition and not InCombatLockdown() then
  placeMinimap(settings.minimapPosition)
  restorePosition=false
 end
 local shell=artBorder(map)
 local header=CreateFrame('Frame','DakUIMinimapHeader',map,'BackdropTemplate')
 header:SetPoint('BOTTOMLEFT',map,'TOPLEFT',-2,2)
 header:SetPoint('BOTTOMRIGHT',map,'TOPRIGHT',2,2)
 header:SetHeight(24)
 header:SetFrameLevel(map:GetFrameLevel()+4)
 colorPanel(header)
 local zone=nativeCluster and nativeCluster.ZoneTextButton
 local zonePlate=styleZoneChrome(header,zone)
 local layoutBiomes=createBiomeLabel(header,zone,MinimapZoneText)
 local footer=CreateFrame('Frame','DakUFMinimapFooter',map,'BackdropTemplate')
 footer:SetPoint('TOPLEFT',map,'BOTTOMLEFT',-2,-2)
 footer:SetPoint('TOPRIGHT',map,'BOTTOMRIGHT',2,-2)
 footer:SetHeight(23)
 footer:SetFrameLevel(map:GetFrameLevel()+4)
 colorPanel(footer)
 footer.mapSize=map:GetWidth()
 footer.getFlightText=addon.CreateTaxiTimer and addon.CreateTaxiTimer(settings)
 footer.getMoonclothText=addon.CreateMoonclothReminder and addon.CreateMoonclothReminder(settings)

 footer.context=text(footer,10)
 footer.context:SetPoint('LEFT',8,0)
 footer.context:SetTextColor(.78,.89,1)
 footer.clock=text(footer,11)
 footer.clock:SetPoint('RIGHT',-32,0)
 footer.coordinates=text(footer,10)
 footer.dayNight=footer:CreateTexture(nil,'OVERLAY')
 footer.dayNight:SetSize(13,13)
 footer.dayNight:SetPoint('RIGHT',footer.clock,'LEFT',-4,0)

 local toggle=CreateFrame('Button','DakUFMinimapLauncher',footer,'BackdropTemplate')
 toggle:SetSize(24,17)
 toggle:SetPoint('RIGHT',-3,0)
 toggle:SetFrameLevel(footer:GetFrameLevel()+1)
 colorPanel(toggle)
 toggle:RegisterForClicks('LeftButtonUp','RightButtonUp')
 local launcherTiles={}
 for i=0,3 do
  local tile=toggle:CreateTexture(nil,'ARTWORK')
  tile:SetSize(4,4)
  tile:SetPoint('CENTER',(i%2)*6-3,math.floor(i/2)*6-3)
  launcherTiles[#launcherTiles+1]=tile
 end

 -- This is a screen popover anchored to the footer. Parenting it to the map
 -- would tie its render order to the minimap and the other HUD layers.
 local drawer=CreateFrame('Frame','DakUFMinimapDrawer',UIParent,'BackdropTemplate')
 drawer:SetPoint('TOPRIGHT',footer,'BOTTOMRIGHT',0,-5)
 drawer:SetSize(224,100)
 drawer:SetFrameStrata(shortcutStrata)
 drawer:EnableMouse(true)
 drawer:SetClampedToScreen(true)
 colorPanel(drawer)
 drawer:Hide()
 if UISpecialFrames then UISpecialFrames[#UISpecialFrames+1]='DakUFMinimapDrawer' end
 local heading=text(drawer,13)
 heading:SetPoint('TOPLEFT',10,-8)
 heading:SetText('Addon shortcuts')
 local grid=CreateFrame('Frame',nil,drawer)
 drawer:SetScript('OnHide',function()
  local owner=GameTooltip:GetOwner()
  if owner==toggle or owner and owner.GetParent and owner:GetParent()==grid then GameTooltip:Hide() end
 end)
 addon.CloseMinimapShortcuts=function() drawer:Hide() end
 map:HookScript('OnHide',addon.CloseMinimapShortcuts)
 grid:SetPoint('TOPLEFT',10,-25)
 grid:SetPoint('TOPRIGHT',-10,-25)
 local empty=text(grid,11)
 empty:SetPoint('TOPLEFT',3,-9)
 empty:SetText('No addon shortcuts found')
 local settingsButton=action(drawer,'Settings',84,function()
  drawer:Hide()
  if openOptions then openOptions() end
 end)
 settingsButton:SetPoint('BOTTOMLEFT',10,8)
 local editButton=action(drawer,'Edit frames',84,function()
  drawer:Hide()
  if toggleEdit then toggleEdit() end
 end)
 editButton:SetPoint('BOTTOMRIGHT',-10,8)

 local layout,queueLayout=collectMinimapButtons(map,drawer,grid,empty,toggle)
 local externalCollector=hasLoadedAddon(collectorConflicts)
 local collecting=not externalCollector and not addon.OptionEnabled('minimapKeepAddonButtons') and (not settings or settings.collectMinimapButtons~=false)
 if externalCollector then empty:SetText('Another addon manages shortcuts')
 elseif not collecting then empty:SetText('Shortcut collection disabled') end

 toggle:SetScript('OnClick',function(_,button)
  if GameTooltip:IsOwned(toggle) then GameTooltip:Hide() end
  if button=='RightButton' then
   drawer:Hide()
   if openOptions then openOptions() end
  elseif IsShiftKeyDown() then
   drawer:Hide()
   if toggleEdit then toggleEdit() end
  elseif drawer:IsShown() then
   drawer:Hide()
  else
   if collecting then layout() end
   drawer:Show()
   if not InCombatLockdown() then drawer:Raise() end
  end
 end)
 toggle:SetScript('OnEnter',function(self)
  if drawer:IsShown() then return end
  GameTooltip:SetOwner(self,'ANCHOR_LEFT')
  GameTooltip:SetText('Addon shortcuts')
  if self.collectedCount then GameTooltip:AddLine(self.collectedCount..' collected shortcut(s)') end
  GameTooltip:AddLine('Left click: Open shortcuts',.85,.88,.92)
  GameTooltip:AddLine('Shift + left click: Edit frames',.85,.88,.92)
  GameTooltip:AddLine('Right click: Open settings',.85,.88,.92)
  GameTooltip:Show()
 end)
 toggle:SetScript('OnLeave',function(self)
  if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
 end)

 local function place(frame,point,relative,x,y)
  if not frame then return end
  frame:ClearAllPoints()
  frame:SetPoint(point,header,relative,x,y)
  if frame.SetFrameLevel then frame:SetFrameLevel(header:GetFrameLevel()+3) end
 end

 local function preserveControl(frame,hidden)
  if not frame then return end
  frame:SetAlpha(hidden and 0 or 1)
  if frame.EnableMouse then frame:EnableMouse(not hidden) end
 end

 local hiddenClock
 local function hideNativeClock()
  local clock=TimeManagerClockButton
  if not clock or clock==hiddenClock then return end
  hiddenClock=clock
  clock:Hide()
  clock:HookScript('OnShow',function(self) self:Hide() end)
 end

 local customAnchored=false
 local grip,gripMark
 local growLeft=true
 local function applyShape(temporarySize)
  if InCombatLockdown() then return end
  local savedSize=addon.OptionValue('minimapSize') or 0
  local wanted=temporarySize or (savedSize>0 and savedSize or math.floor(widthForScreen(map)*.74+.5))
  local scale=map:GetEffectiveScale()/UIParent:GetEffectiveScale()
  local screenWidth,screenHeight=UIParent:GetSize()
  local limit=math.floor(math.min(395,(screenWidth-24)/scale,(screenHeight-78)/scale))
  local size=math.max(1,math.min(math.max(75,math.floor(wanted+.5)),limit))
  footer.mapSize=size
  -- The native player arrow, terrain and pins share a square projection.
  local oldWidth,oldHeight=map:GetSize()
  local changed=oldWidth~=size or oldHeight~=size
  if changed then map:SetSize(size,size) end
  if map.SetClampedToScreen then map:SetClampedToScreen(true) end
  map:SetMaskTexture(mask)
  if nativeCluster and nativeCluster.MinimapContainer then
   local container=nativeCluster.MinimapContainer
   -- The native PlayerCoords frame follows a separate Blizzard setting.
   -- Dak's own footer label handles the coordinate switch when this skin is active.
   local stockCoordinates=container.PlayerCoords
   local kind=type(stockCoordinates)
   if (kind=='table' or kind=='userdata') and stockCoordinates.Hide
     and not (stockCoordinates.IsForbidden and stockCoordinates:IsForbidden()) then
    stockCoordinates:Hide()
   end
   local x=container:GetCenter()
   local screenX=UIParent:GetCenter()
   local savedPosition=settings.minimapPosition
   if savedPosition and type(savedPosition.growLeft)=='boolean' then
    growLeft=savedPosition.growLeft
   else
    growLeft=not (x and screenX and x<screenX)
   end
   if temporarySize or savedSize>0 then
    local edge=growLeft and 'TOPRIGHT' or 'TOPLEFT'
    map:ClearAllPoints()
    map:SetPoint(edge,container,edge,edge=='TOPLEFT' and 0 or -2,-18)
    customAnchored=true
   elseif customAnchored then
    map:ClearAllPoints()
    map:SetPoint('CENTER',container,'CENTER',0,0)
    customAnchored=false
   end
  end
  if changed then redrawTerrain(map) end
  if grip then
   local corner=growLeft and 'BOTTOMLEFT' or 'BOTTOMRIGHT'
   grip:ClearAllPoints()
   grip:SetPoint(corner,map,corner,0,0)
   if growLeft then gripMark:SetTexCoord(1,0,0,1) else gripMark:SetTexCoord(0,1,0,1) end
  end
  placeNativeZoom(map)
  placeGroupFinderEye(map)
  if nativeCluster then
   local tracking=nativeCluster.Tracking
   local calendar=_G.GameTimeFrame
   local indicators=nativeCluster.IndicatorFrame
   local mail=indicators and indicators.MailFrame
   if mail and not (mail.IsForbidden and mail:IsForbidden()) then
    -- Mail updates call Layout on the native parent. Keep that parent and
    -- exclude the mail frame from its row so the map owns the corner anchor.
    mail.ignoreInLayout=true
    mail:ClearAllPoints()
    mail:SetPoint('TOPLEFT',map,'TOPLEFT',4,-4)
    mail:SetFrameLevel(map:GetFrameLevel()+2)
   end
   if nativeCluster.DielFrame then nativeCluster.DielFrame:SetAlpha(0) end
   place(tracking,'LEFT','LEFT',5,0)
   place(calendar,'RIGHT','RIGHT',-4,0)
   place(zone,'CENTER','CENTER',0,0)
   local zoneWidth=math.max(size-66,40)
   if zone then
    zone:SetSize(zoneWidth,header:GetHeight())
    if MinimapZoneText then
     local inset=zoneInset(zoneWidth)
     addon.ApplyNativeUIFont(MinimapZoneText,true,11)
     MinimapZoneText:ClearAllPoints()
     MinimapZoneText:SetPoint('LEFT',zone,'LEFT',inset,0)
     MinimapZoneText:SetWidth(math.max(1,zoneWidth-2*inset))
     MinimapZoneText:SetJustifyH('LEFT')
     MinimapZoneText:SetWordWrap(false)
     if layoutBiomes then layoutBiomes() end
    end
   end
   hideNativeClock()
   preserveControl(tracking,addon.OptionEnabled('minimapHideTracking'))
   if tracking and tracking.Button then preserveControl(tracking.Button,addon.OptionEnabled('minimapHideTracking')) end
   preserveControl(calendar,addon.OptionEnabled('minimapHideCalendar'))
  end
  return size
 end

 local function saveSize(width,height)
  if InCombatLockdown() then return end
  local current=map:GetWidth()
  local wanted=math.abs(width-current)>=math.abs(height-current) and width or height
  local final=applyShape(wanted)
  addon.SetOptionValue('minimapSize',final)
 end

 local function setPosition(x,y,temporary)
  if InCombatLockdown() or type(x)~='number' or type(y)~='number' then return end
  local centerX,centerY=UIParent:GetCenter()
  local mapLeft,mapTop=map:GetLeft(),map:GetTop()
  local clusterLeft,clusterTop=moveTarget:GetLeft(),moveTarget:GetTop()
  if not (centerX and centerY and mapLeft and mapTop and clusterLeft and clusterTop) then return end
  local uiScale=UIParent:GetEffectiveScale()
  local mapScale=map:GetEffectiveScale()/uiScale
  local clusterScale=moveTarget:GetEffectiveScale()/uiScale
  local screenWidth,screenHeight=UIParent:GetSize()
  local outerWidth=(map:GetWidth()+4)*mapScale
  local lowerHeight=(map:GetHeight()+25)*mapScale
  x=math.max(5-screenWidth/2,math.min(screenWidth/2-outerWidth-1,x))
  y=math.min(screenHeight/2-26*mapScale-3,math.max(lowerHeight+3-screenHeight/2,y))
  local position={
   x+clusterLeft*clusterScale-mapLeft*mapScale,
   y+clusterTop*clusterScale-mapTop*mapScale,
   growLeft=growLeft,
  }
  if not temporary then settings.minimapPosition=position end
  placeMinimap(position)
 end
 addon.PositionInstallerMinimap=function(x,y) setPosition(x,y,true) end
 local inspector={
  region=map,name='Minimap',page='Minimap',layerKey='minimap',setPosition=setPosition,setSize=saveSize,
 }

 local function registerLayoutClicks(control)
  control:RegisterForClicks('LeftButtonUp','RightButtonUp')
  control:SetScript('OnMouseDown',function(self) self.layoutDragged=false end)
  control:SetScript('OnClick',function(self,button)
   if self.layoutDragged or InCombatLockdown() then return end
   if button=='RightButton' then
    if addon.OpenModuleOptions then addon.OpenModuleOptions('Minimap') end
   elseif button=='LeftButton' and addon.SelectLayout then
    addon.SelectLayout(inspector)
   end
  end)
 end

 grip=CreateFrame('Button',nil,map)
 grip:SetSize(20,20)
 grip:SetPoint('BOTTOMRIGHT',map,'BOTTOMRIGHT',0,0)
 grip:SetFrameStrata('HIGH')
 grip:EnableMouse(true)
 grip:RegisterForDrag('LeftButton')
 registerLayoutClicks(grip)
 gripMark=grip:CreateTexture(nil,'OVERLAY')
 gripMark:SetTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up')
 gripMark:SetAllPoints()
 grip:Hide()
 local lastSize
 grip:SetScript('OnDragStart',function(self)
  if InCombatLockdown() then return end
  self.layoutDragged=true
  local startX,startY=GetCursorPosition()
  local scale=map:GetEffectiveScale()
  local size=map:GetWidth()
  local direction=growLeft and -1 or 1
  lastSize=nil
  self:SetScript('OnUpdate',function()
   if InCombatLockdown() then self:SetScript('OnUpdate',nil);return end
   local x,y=GetCursorPosition()
   local wanted=math.floor(size+(direction*(x-startX)-(y-startY))/(2*scale)+.5)
   if not IsShiftKeyDown() then
    wanted=math.floor(wanted/5+.5)*5
   end
   if wanted==lastSize then return end
   lastSize=wanted
   saveSize(wanted,wanted)
  end)
 end)
 local function stop(self) self:SetScript('OnUpdate',nil) end
 grip:SetScript('OnDragStop',stop)
 grip:SetScript('OnHide',stop)
 local move=CreateFrame('Button','DakUIMinimapMover',map,'BackdropTemplate')
 move:SetSize(118,22)
 move:SetPoint('TOP',map,'TOP',0,-6)
 move:SetFrameStrata('HIGH')
 move:EnableMouse(true)
 move:RegisterForDrag('LeftButton')
 registerLayoutClicks(move)
 colorPanel(move)
 local moveText=text(move,12)
 moveText:SetPoint('CENTER')
 moveText:SetText('Move minimap')
 move:Hide()
 local function startMove(self)
  if InCombatLockdown() then return end
  self.layoutDragged=true
  local startX,startY=GetCursorPosition()
  local uiScale=UIParent:GetEffectiveScale()
  local centerX,centerY=UIParent:GetCenter()
  local targetLeft,targetTop=moveTarget:GetLeft(),moveTarget:GetTop()
  local headerLeft,headerTop=header:GetLeft(),header:GetTop()
  local footerBottom=footer:GetBottom()
  if not (centerX and centerY and targetLeft and targetTop and headerLeft and headerTop and footerBottom) then return end

  -- Pixel coordinates from each frame are first normalized to the alignment grid's UI scale.
  local targetScale=moveTarget:GetEffectiveScale()/uiScale
  local headerScale=header:GetEffectiveScale()/uiScale
  local footerScale=footer:GetEffectiveScale()/uiScale
  local left=headerLeft*headerScale-centerX
  local top=headerTop*headerScale-centerY
  local targetOffsetX=targetLeft*targetScale-centerX-left
  local targetOffsetY=targetTop*targetScale-centerY-top
  local visualWidth=map:GetWidth()*headerScale+4*headerScale
  local visualHeight=headerTop*headerScale-footerBottom*footerScale
  local screenW,screenH=UIParent:GetSize()
  local shownLeft,shownTop=left,top
  local resizeFromLeft=growLeft

  self:SetScript('OnUpdate',function()
   if InCombatLockdown() then stop(self);return end
   local x,y=GetCursorPosition()
   local wantedX=left+(x-startX)/uiScale
   local wantedY=top+(y-startY)/uiScale
   if not IsShiftKeyDown() then wantedX,wantedY=addon.SnapToGrid(wantedX,wantedY) end
   wantedX=math.max(3-screenW/2,math.min(screenW/2-visualWidth-3,wantedX))
   wantedY=math.min(screenH/2-3,math.max(visualHeight+3-screenH/2,wantedY))
   if wantedX==shownLeft and wantedY==shownTop then return end
   shownLeft,shownTop=wantedX,wantedY

   local position={wantedX+targetOffsetX,wantedY+targetOffsetY,growLeft=resizeFromLeft}
   settings.minimapPosition=position
   placeMinimap(position)
  end)
 end
 move:SetScript('OnDragStart',startMove)
 move:SetScript('OnDragStop',stop)
 move:SetScript('OnHide',stop)

 -- Let the map body behave like the other layout widgets while editing.
 local editMap=CreateFrame('Button','DakUIMinimapEditSurface',map)
 editMap:SetAllPoints(map)
 editMap:SetFrameStrata('HIGH')
 editMap:SetFrameLevel(map:GetFrameLevel()+10)
 move:SetFrameLevel(editMap:GetFrameLevel()+1)
 grip:SetFrameLevel(editMap:GetFrameLevel()+1)
 editMap:EnableMouse(true)
 editMap:RegisterForDrag('LeftButton')
 registerLayoutClicks(editMap)
 editMap:SetScript('OnDragStart',startMove)
 editMap:SetScript('OnDragStop',stop)
 editMap:SetScript('OnHide',stop)
 if addon.TrackLayoutComponent then addon.TrackLayoutComponent(editMap,inspector) end
 if addon.BindLayoutLayer then
  addon.BindLayoutLayer('minimap',map)
  addon.BindLayoutLayer('minimap',move,true)
  addon.BindLayoutLayer('minimap',grip,true)
 end
 editMap:Hide()
 addon.SetMinimapEditing=function(editing)
  if editing then addon.CloseMinimapShortcuts() end
  editMap:SetShown(editing)
  grip:SetShown(editing)
  move:SetShown(editing)
 end
 addon.ResetMinimapPosition=function()
  if InCombatLockdown() then return end
  if settings.minimapPosition then
   settings.minimapPosition=nil
   restorePosition=false
   moveTarget:ClearAllPoints()
   for _,point in ipairs(originalPoints) do moveTarget:SetPoint(point[1],point[2],point[3],point[4],point[5]) end
  end
  applyShape()
 end

 local delay=0
 footer:SetScript('OnUpdate',function(self,elapsed)
  delay=delay+elapsed
  if delay<.5 then return end
  delay=0
  updateFooter(self)
 end)
 local panels={header,footer,toggle,drawer,settingsButton,editButton,move}
 if zonePlate then panels[#panels+1]=zonePlate end
 addon.RefreshMinimap=function()
  applyShape()
  updateFooter(footer)
  colorBorder(shell,.84)
  for _,panel in ipairs(panels) do colorBorder(panel,.76) end
  local gold=goldBorderEnabled()
  for _,tile in ipairs(launcherTiles) do
   if gold then tile:SetColorTexture(.9,.74,.4,1)
   else tile:SetColorTexture(.65,.75,.85,1) end
  end
 end

 local events=CreateFrame('Frame')
 for _,event in ipairs({'PLAYER_ENTERING_WORLD','PLAYER_REGEN_ENABLED','DISPLAY_SIZE_CHANGED','UI_SCALE_CHANGED',
   'ADDON_LOADED','ZONE_CHANGED_NEW_AREA'}) do
  events:RegisterEvent(event)
 end
 events:SetScript('OnEvent',function(_,event,name)
  if restorePosition and not InCombatLockdown() then
   placeMinimap(settings.minimapPosition)
   restorePosition=false
  end
  if event~='ADDON_LOADED' then
   applyShape()
   updateFooter(footer)
  elseif name=='Blizzard_TimeManager' then
   hideNativeClock()
  elseif name=='Blizzard_QueueStatusFrame' then
   placeGroupFinderEye(map)
  end
  if collecting then queueLayout() end
 end)
 if hooksecurefunc and MinimapCluster and MinimapCluster.UpdateMinimapConfig then
  hooksecurefunc(MinimapCluster,'UpdateMinimapConfig',function() applyShape() end)
 end
 if EventRegistry then
  local function placeEyeAfterNativeLayout()
   C_Timer.After(0,function() placeGroupFinderEye(map) end)
  end
  EventRegistry:RegisterCallback('Minimap.OnScaleUpdated',function()
   applyShape()
   -- Blizzard also reanchors the eye for this event. Apply our corner after
   -- all callbacks finish, independent of their registration order.
   placeEyeAfterNativeLayout()
  end,events)
  EventRegistry:RegisterCallback('EditMode.Exit',placeEyeAfterNativeLayout,events)
 end
 addon.RefreshMinimap()
 if collecting then queueLayout() end
 return true
end
