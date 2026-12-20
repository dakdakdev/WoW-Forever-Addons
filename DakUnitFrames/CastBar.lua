local _, addon = ...
local unpack=unpack or table.unpack
local bars={}
local compoundBar
local standaloneID='standalonePlayer'
local standaloneReferenceWidth=280
local outsideGap=4
local standaloneFactory,standalonePreview,nativeDriver,nativeHolder,replaceNativeForUnitFrames
local nativeParents,nativeHooks={},{}
local watchedNative=setmetatable({},{__mode='k'})
local sampleInterval=.12
local countdownInterval=.08
local staleCheckInterval=.4
local castEvents = {
 'UNIT_SPELLCAST_START', 'UNIT_SPELLCAST_STOP', 'UNIT_SPELLCAST_SUCCEEDED',
 'UNIT_SPELLCAST_FAILED', 'UNIT_SPELLCAST_INTERRUPTED', 'UNIT_SPELLCAST_DELAYED',
 'UNIT_SPELLCAST_CHANNEL_START', 'UNIT_SPELLCAST_CHANNEL_UPDATE', 'UNIT_SPELLCAST_CHANNEL_STOP',
 'UNIT_SPELLCAST_EMPOWER_START', 'UNIT_SPELLCAST_EMPOWER_UPDATE', 'UNIT_SPELLCAST_EMPOWER_STOP',
 'UNIT_SPELLCAST_INTERRUPTIBLE', 'UNIT_SPELLCAST_NOT_INTERRUPTIBLE',
}

local themes = {
 gold={CreateColor(1,.65,.2,1),CreateColor(.3,.72,1,1),CreateColor(.56,.58,.62,1)},
 cool={CreateColor(.32,.68,.96,1),CreateColor(.27,.8,.70,1),CreateColor(.45,.53,.67,1)},
 highContrast={CreateColor(1,.8,.20,1),CreateColor(.30,.90,1,1),CreateColor(.66,.65,.70,1)},
}
local editTitles={
 player='Attached player cast bar',standalonePlayer='Standalone player cast bar',
 target='Target cast bar',targettarget='Target of target cast bar',
}
local borders={slate=addon.RoundedBarStroke,gold={.86,.68,.35,1}}
local tickColors={light={1,1,1,.88},dark={.02,.028,.044,.9},gold={1,.79,.33,.94}}
local timeFormats={[0]='%.0f',[1]='%.1f',[2]='%.2f'}
local previewTexture = 'Interface\\Icons\\Spell_Holy_HolyBolt'
local white='Interface\\Buttons\\WHITE8X8'

-- Forever 1.60.1 player channels with verified periodic effect counts, keyed
-- by spell ID so ranks, locale and unrelated spells with similar names work.
local channelTicks={}
local function registerTicks(ticks,spellIDs)
 for _,spellID in ipairs(spellIDs) do channelTicks[spellID]=ticks end
end
local mindFlay={}
for _,id in ipairs({15407,17311,17312,17313,17314,18807}) do
 mindFlay[id]=true
 channelTicks[id]=3
end
registerTicks(3,{5143}) -- Arcane Missiles Rank 1
registerTicks(4,{5144,5740,6219,11677,11678}) -- Arcane Missiles Rank 2, Rain of Fire
registerTicks(5,{474204}) -- Five-second Mind Flay variant
registerTicks(5,{5145,8416,8417,10211,10212,25345,474268,689,699,709,7651,11699,11700,
 1120,8288,8289,11675,5138,6226,11703,11704,740,8918,9862,9863}) -- missiles, drains, Tranquility
registerTicks(6,{413259}) -- Mind Sear
registerTicks(8,{10,6141,8427,10185,10186,10187}) -- Blizzard
registerTicks(10,{16914,17401,17402}) -- Hurricane
registerTicks(15,{1949,11683,11684}) -- Hellfire
-- Counts describe intervals between the bar edges. Penance also fires on
-- application, leaving just the second bolt inside the two-second channel.
registerTicks(2,{402174,1240720,1240721,1316995,402261,402277,1240732,1240733,1240734,1240736,1316992,1316994})
registerTicks(6,{10797,19296,19299,19302,19303,19304,19305}) -- Starshards
registerTicks(5,{136,3111,3661,3662,13542,13543,13544}) -- Mend Pet
registerTicks(6,{1510,14294,14295}) -- Volley
registerTicks(10,{755,3698,3699,3700,11693,11694,11695}) -- Health Funnel
registerTicks(5,{20577,20578}) -- Cannibalize
registerTicks(8,{18608,18610}) -- Runecloth bandages

local function option(key)
 if addon.OptionValue then return addon.OptionValue(key) end
end

local function enabled(key)
 return addon.OptionEnabled and addon.OptionEnabled(key)
end

local function number(value)
 return not (issecretvalue and issecretvalue(value)) and type(value)=='number' and value==value
end

local function limitDimension(value,min,max)
 if number(value) and value>0 then return math.max(min,math.min(max,value)) end
end

local function optionDimension(key,min,max)
 return limitDimension(option(key),min,max)
end

local function hasValue(value)
 -- A spell name or interrupt flag may be secret even though a cast is present.
 return (issecretvalue and issecretvalue(value)) or value~=nil
end

local function setIcon(bar,texture)
 bar.icon:SetTexture(texture)
 bar.hasIcon=hasValue(texture)
 bar.iconFrame:SetShown(bar.hasIcon and not bar.hideIcon)
end

local function readCast(unit)
 local name, _, icon, _, _, _, _, protected = UnitCastingInfo(unit)
 if hasValue(name) then
  return name,icon,protected,UnitCastingDuration(unit),false
 end

 local channel, _, channelIcon, startMS, endMS, _, channelProtected, spellID, empowered, _, castID = UnitChannelInfo(unit)
 if hasValue(channel) then
  if not (issecretvalue and issecretvalue(empowered)) and empowered and UnitEmpoweredChannelDuration then
   return channel,channelIcon,channelProtected,UnitEmpoweredChannelDuration(unit,true),false
  end
  return channel,channelIcon,channelProtected,UnitChannelDuration(unit),true,spellID,startMS,endMS,castID
 end
end

-- These are timing estimates. Only the normal cast bar consumes opaque
-- durations. Never infer a damage event or read a restricted fill position.
local function animateFlay(bar)
 local elapsed=bar.preview and 800 or GetTime()*1000-bar.channelStart
 local nextTick=true
 for _,marker in ipairs(bar.flayMarkers) do
  local remaining=marker.atMS and marker.atMS-elapsed
  if remaining and remaining>=0 and nextTick then
   marker:SetAlpha(.58+.42*(1-math.min(1,remaining/500)))
   nextTick=false
  elseif remaining and remaining<0 and remaining> -110 then
   marker:SetAlpha(1+remaining/110)
  else
   marker:SetAlpha(0)
  end
 end
end

local function layoutFlay(bar,width)
 local active=bar.unit=='player' and (bar.preview or mindFlay[bar.channelSpell])
 local length=bar.preview and 3000 or bar.channelLength
 local original=bar.preview and 3000 or bar.originalChannelLength
 local timed=active and length and original and number(width) and width>0
 bar.animateFlay=timed and bar.showFlayTick
 if bar.animateFlay then
  bar.flayMarkers=bar.flayMarkers or {}
  for i=1,3 do
   local at=i*original/3
   local marker=bar.flayMarkers[i]
   if not marker then
    marker=bar:CreateTexture(nil,'OVERLAY',nil,3)
    marker:SetColorTexture(1,.80,.15,1)
    marker:SetSize(5,3)
    bar.flayMarkers[i]=marker
   end
   marker.atMS=at<=length and at or nil
   if marker.atMS then
    marker:SetPoint('BOTTOM',bar,'TOPLEFT',width*(1-at/length),0)
   end
  end
  animateFlay(bar)
 elseif bar.flayMarkers then
  for _,marker in ipairs(bar.flayMarkers) do marker:SetAlpha(0) end
 end

 -- Keep the estimate below the end of the channel. Leave room to the
 -- left for the standalone icon when that layout is active.
 local latency
 if timed and bar.showFlayLatency and GetNetStats then
  latency=select(4,GetNetStats())
 end
 local band=bar.flayLatency
 if not number(latency) or latency<=0 then
  if band then band:Hide();band.caption:Hide() end
  return
 end
 if not band then
  band=bar:CreateTexture(nil,'OVERLAY')
  band:SetColorTexture(1,.39,.24,.95)
  band:SetPoint('TOPLEFT',bar,'BOTTOMLEFT',0,-1)
  band.caption=addon.NewUIFontString(bar,'OVERLAY',nil,10)
  band.caption:SetTextColor(1,.78,.61)
  bar.flayLatency=band
 end
 local edge=bar.outsideIcon and not bar.hideIcon and bar.iconFrame or bar
 if band.captionEdge~=edge then
  band.caption:ClearAllPoints()
  band.caption:SetPoint('RIGHT',edge,'LEFT',-4,0)
  band.captionEdge=edge
 end
 band:SetSize(math.max(1,width*math.min(1,latency/length)),3)
 band.caption:SetFormattedText('~%.0f ms',latency)
 band:Show()
 band.caption:Show()
end

local function updateTicks(bar)
 local count=bar.showTicks and (bar.preview and 3 or bar.tickCount)
 local used=0
 local width=bar:GetWidth()
 if bar.unit=='player' then layoutFlay(bar,width) end
 if count and number(width) and width>0 then
  local guide=bar.timeGuides and not bar.preview
  local height=math.max(3,bar:GetHeight()*(guide and .4 or .66))
  for i=1,count-1 do
   -- Channel bars count down right to left. On a known shortening of the
   -- same channel, retain its original pulse spacing and omit removed ticks.
   local progress=i/count
   if not bar.preview and bar.channelLength and bar.originalChannelLength then
    local elapsed=guide and bar.guideStep and i*bar.guideStep or progress*bar.originalChannelLength
    progress=elapsed/bar.channelLength
   end
   if progress<1 then
    used=used+1
    local tick=bar.ticks[used]
    if not tick then
     tick=bar:CreateTexture(nil,'OVERLAY',nil,2)
     bar.ticks[used]=tick
    end
    tick:ClearAllPoints()
    tick:SetPoint('CENTER',bar,'BOTTOMLEFT',width*(1-progress),bar:GetHeight()/2)
    tick:SetSize(math.min(bar.tickWidth,math.max(1,width/count*.6)),height)
    local color=bar.tickColor
    tick:SetColorTexture(color[1],color[2],color[3],color[4]*(guide and .58 or 1))
    tick:Show()
   end
  end
 end
 for i=used+1,#bar.ticks do bar.ticks[i]:Hide() end
end

-- UnitChannelInfo supplies the channel bounds but no periodic interval.
-- Unknown spells use subdued time guides. Keep them distinct from actual
-- tick predictions, and bound the texture pool even for very long channels.
local function timeDivisions(length)
 if not length then return 3 end
 if length<=1000 then return 2 end
 local step=math.ceil(length/20000)*1000
 return math.ceil(length/step),step
end

local function setChannelTicks(bar,spellID,startMS,endMS,castID,channeling)
 if not number(spellID) then spellID=nil end
 if issecretvalue and issecretvalue(castID) then castID=nil end
 local previous,priorGuides=bar.tickCount,bar.timeGuides
 local priorLength,priorOriginal=bar.channelLength,bar.originalChannelLength
 local count=channeling and channelTicks[spellID] or nil
 if channeling and number(startMS) and number(endMS) and endMS>startMS and endMS-startMS<math.huge then
  local length=endMS-startMS
  if startMS~=bar.channelStart or bar.channelID~=castID or bar.channelSpell~=spellID then
   bar.originalChannelLength=length
  end
  bar.channelID,bar.channelStart,bar.channelLength,bar.channelSpell=castID,startMS,length,spellID
 else
  bar.channelID,bar.channelStart,bar.channelLength,bar.channelSpell,bar.originalChannelLength=nil,nil,nil,nil,nil
 end
 bar.timeGuides=channeling and not count or false
 bar.guideStep=nil
 if bar.timeGuides then count,bar.guideStep=timeDivisions(bar.originalChannelLength) end
 bar.tickCount=count
 if priorLength~=bar.channelLength or priorOriginal~=bar.originalChannelLength or previous~=count
  or priorGuides~=bar.timeGuides or (count and bar.unit=='player' and (bar.showFlayTick or bar.showFlayLatency)) then
  updateTicks(bar)
 end
end

local function clearCast(bar)
 bar.duration=nil
 bar.locked=nil
 setChannelTicks(bar)
 bar:Hide()
end

local function tint(bar)
 local palette=bar.palette or themes.gold
 local color=bar.channeling and palette[2] or palette[1]
 if bar.preview then
  bar.fill:SetVertexColor((bar.showTicks and palette[2] or palette[1]):GetRGBA())
 elseif hasValue(bar.locked) then
  bar.fill:SetVertexColorFromBoolean(bar.locked,palette[3],color)
 else
  bar.fill:SetVertexColor(color:GetRGBA())
 end
end

local function updateTime(bar)
 bar.remaining:SetFormattedText(bar.timeFormat,bar.duration:GetRemainingDuration())
end

local function refresh(bar)
 if bar.preview then return end
 if bar.suppressed or not UnitExists(bar.unit) then
  clearCast(bar)
  return
 end

 -- PvP can withhold cast data for compound unit tokens.
 local allowed,name,icon,protected,duration,channeling,spellID,startMS,endMS,castID=pcall(readCast,bar.unit)
 if not allowed or not hasValue(name) or not hasValue(duration) then
  clearCast(bar)
  return
 end

 bar.duration=duration
 bar.countdownElapsed=0
 bar.staleElapsed=0
 bar.channeling=channeling
 bar.locked=protected
 setChannelTicks(bar,spellID,startMS,endMS,castID,channeling)
 tint(bar)
 bar.spell:SetText(name)
 setIcon(bar,icon)
 local directions=Enum.StatusBarTimerDirection
 local direction=channeling and directions.RemainingTime or directions.ElapsedTime
 -- Forever exposes an opaque duration whose values can be secret. The native
 -- timer renders it directly. If rejected, update using duration percentages.
 bar.manual=not pcall(bar.SetTimerDuration,bar,duration,Enum.StatusBarInterpolation.Immediate,direction)
 if bar.manual then bar:SetMinMaxValues(0,1) end
 if not bar.hideTime then updateTime(bar) end
 bar:Show()
end

local function hasActiveCast(unit)
 return UnitExists(unit) and (hasValue((UnitCastingInfo(unit))) or hasValue((UnitChannelInfo(unit))))
end

local function onUpdate(bar,delta)
 local duration=bar.duration
 if not hasValue(duration) then return end
 if bar.animateFlay then animateFlay(bar) end

 -- Native unit events keep the main bars current. Only check for a missed
 -- stop while a cast is displayed, without replacing its timer.
 if not bar.compound then
  bar.staleElapsed=bar.staleElapsed+delta
  if bar.staleElapsed>=staleCheckInterval then
   bar.staleElapsed=0
   local allowed,active=pcall(hasActiveCast,bar.unit)
   if not allowed or not active then
    clearCast(bar)
    return
   end
  end
 end

 if not bar.hideTime then
  bar.countdownElapsed=bar.countdownElapsed+delta
  if bar.countdownElapsed>=countdownInterval then
   bar.countdownElapsed=0
   -- Keep the numeric time in the display API, even when secret.
   updateTime(bar)
  end
 end
 if bar.manual then
  if bar.channeling then bar:SetValue(duration:GetRemainingPercent())
  else bar:SetValue(duration:GetElapsedPercent()) end
 end
end

-- Compound tokens do not reliably receive native unit cast events.
local driver=CreateFrame('Frame')
driver:Hide()
local elapsed=0
driver:SetScript('OnUpdate',function(_,delta)
 elapsed=elapsed+delta
 if elapsed<sampleInterval then return end
 elapsed=0
 if compoundBar then refresh(compoundBar) end
end)

local function positionStore()
 local positions=DakUnitFramesDB and DakUnitFramesDB.castPositions
 if type(positions)=='table' then return positions end
end

local function savedPosition(bar)
 if bar.id=='player' then return end -- the unit-frame display stays attached
 local positions=positionStore()
 local point=positions and positions[bar.id]
 if type(point)=='table' and type(point[1])=='number' and point[1]==point[1]
     and type(point[2])=='number' and point[2]==point[2] then return point end
end

local function barWidth(bar)
 local selected=bar.movable and optionDimension(bar.widthKey,70,600)
 if selected then return selected end
 if bar.id==standaloneID then return math.max(70,math.min(standaloneReferenceWidth,UIParent:GetWidth()*.28)) end
 local width=bar.owner:GetWidth()
 if width and width>0 then return width end
 return bar.compound and 140 or 280
end

local function outsideIcon(bar)
 return bar.id==standaloneID and option('castBarStandaloneOutsideIcon')~=false
end

local function clampPosition(bar,x,y,width,height)
 local halfWidth,halfHeight=UIParent:GetWidth()/2,UIParent:GetHeight()/2
 local ratio=bar:GetEffectiveScale()/UIParent:GetEffectiveScale()
 local xMin,xMax=8-halfWidth,halfWidth-8-width*ratio
 local overhang=0
 if outsideIcon(bar) and not enabled('castBarHideIcon') then
  local icon=optionDimension('castBarIconSize',8,40) or math.min(height,24)
  xMin=xMin+(icon+outsideGap)*ratio
  overhang=math.max(0,(icon-height)/2)*ratio
 end
 local yMin,yMax=8-halfHeight+height*ratio+overhang,halfHeight-8-overhang
 return math.max(xMin,math.min(xMax,x)),math.max(yMin,math.min(yMax,y))
end

local function setFont(region,size,unitFace)
 if addon.SetUIFont then addon.SetUIFont(region,size,unitFace)
 else region:SetFont('Fonts\\ARIALN.TTF',size,'OUTLINE') end
end

local function sizeContent(bar,width,height)
 local standalone=bar.id==standaloneID
 local iconSize=bar.iconSize or math.min(height,24)
 local right=bar.iconRight and not bar.hideIcon
 local outside=outsideIcon(bar)
 local iconSpace=(bar.hideIcon or outside) and 0 or iconSize+2
 local textSpace=width-iconSpace-8
 local timeEm=bar.hideTime and 0 or (bar.timeExtra or 2.6)
 local fontSize=bar.fontSize
 if not fontSize then
  local preferred=(height+7)*.54
  if standalone then
   -- Width adjusts the preferred glyph size, with room reserved for the
   -- spell name and countdown on narrow bars. Height caps the result.
   preferred=math.min(24,preferred*math.sqrt(width/standaloneReferenceWidth),textSpace/(timeEm+3))
  else
   preferred=math.min(17,preferred)
  end
  fontSize=math.max(8,math.floor(math.min(height-1,preferred)))
 end
 local timeSpace=bar.hideTime and 0 or math.max(27,fontSize*timeEm)
 if standalone then timeSpace=math.min(timeSpace,textSpace-4) end
 local rightInset=4+(right and iconSpace or 0)
 local leftTextInset=4+(right and 0 or iconSpace)
 local rightTextInset=rightInset+timeSpace
 local centeredInset
 if bar.unit=='player' then
  -- Balance the icon and timer reservations when there is room for the name.
  local inset=math.max(leftTextInset,rightTextInset)
  if width-inset*2>=fontSize*2 then centeredInset=inset end
 end
 if bar.mask then
  local clipIcon=not outside and iconSize<=height
  if clipIcon~=bar.clipIcon then
   if clipIcon then
    bar.iconEdge:AddMaskTexture(bar.mask)
    bar.icon:AddMaskTexture(bar.mask)
   elseif bar.clipIcon then
    bar.iconEdge:RemoveMaskTexture(bar.mask)
    bar.icon:RemoveMaskTexture(bar.mask)
   end
   bar.clipIcon=clipIcon
  end
 end
 if bar.contentHideIcon==bar.hideIcon and bar.outsideIcon==outside and bar.contentFont==fontSize and bar.contentIconSize==iconSize and bar.contentRight==right
     and bar.contentIconSpace==iconSpace and bar.contentTimeSpace==timeSpace
     and bar.contentCenteredInset==centeredInset then
  return
 end
 bar.contentFont,bar.contentIconSize,bar.contentRight=fontSize,iconSize,right
 bar.contentIconSpace,bar.contentTimeSpace,bar.contentCenteredInset=iconSpace,timeSpace,centeredInset
 bar.iconFrame:SetSize(iconSize,iconSize)
 bar.iconFrame:ClearAllPoints()
 bar.contentHideIcon,bar.outsideIcon=bar.hideIcon,outside
 if outside then bar.iconFrame:SetPoint('RIGHT',bar,'LEFT',-outsideGap,0)
 else bar.iconFrame:SetPoint(right and 'RIGHT' or 'LEFT',right and -2 or 2,0) end
 bar.iconFrame:SetShown(bar.hasIcon and not bar.hideIcon)
 bar.remaining:SetShown(not bar.hideTime)
 setFont(bar.spell,fontSize,not standalone)
 setFont(bar.remaining,fontSize,not standalone)
 bar.remaining:ClearAllPoints()
 bar.remaining:SetPoint('RIGHT',-rightInset,0)
 if standalone and not bar.hideTime then
  bar.remaining:SetPoint('LEFT',bar,'RIGHT',-rightInset-timeSpace+2,0)
 end
 bar.spell:ClearAllPoints()
 bar.spell:SetPoint('LEFT',centeredInset or leftTextInset,0)
 bar.spell:SetPoint('RIGHT',-(centeredInset or rightTextInset),0)
end

local function updateSpark(bar)
 local show=enabled('castBarShowSpark')
 if show and not bar.spark then
  local spark=bar:CreateTexture(nil,'OVERLAY')
  spark:SetWidth(2)
  spark:SetPoint('CENTER',bar.fill,'RIGHT',0,0)
  spark:SetColorTexture(1,.91,.68,.92)
  bar.spark=spark
 end
 if bar.spark then
  bar.spark:SetShown(show==true)
  if show then bar.spark:SetHeight(math.max(3,bar:GetHeight()-2)) end
 end
end

local function updateLayout(bar)
 if InCombatLockdown() then return end
 local width=barWidth(bar)
 local height=(bar.movable and optionDimension(bar.heightKey,8,48)) or bar.defaultHeight
 local point=savedPosition(bar)
 local explicitWidth=bar.movable and optionDimension(bar.widthKey,70,600)
 bar:ClearAllPoints()
 bar:SetHeight(height)
 if point then
  local x,y=clampPosition(bar,point[1],point[2],width,height)
  bar:SetWidth(width)
  bar:SetPoint('TOPLEFT',UIParent,'CENTER',x,y)
 elseif bar.id==standaloneID then
  local x,y=clampPosition(bar,-width/2,-UIParent:GetHeight()*.18,width,height)
  bar:SetWidth(width)
  bar:SetPoint('TOPLEFT',UIParent,'CENTER',x,y)
 elseif explicitWidth then
  bar:SetWidth(explicitWidth)
  bar:SetPoint('TOP',bar.owner,'BOTTOM',0,-3)
 else
  bar:SetPoint('TOPLEFT',bar.owner,'BOTTOMLEFT',0,-3)
  bar:SetPoint('TOPRIGHT',bar.owner,'BOTTOMRIGHT',0,-3)
 end
 sizeContent(bar,width,height)
 updateSpark(bar)
 updateTicks(bar)
end

local setPreview
local function displayEnabled(bar)
 if bar.id==standaloneID then return enabled('castBarStandalonePlayer')==true end
 if bar.id=='player' then return option('castBarUnitPlayer')~=false end
 return true
end

local function applyAppearance(bar)
 local key=option('castBarTheme')
 bar.palette=themes[key] or themes.gold
 bar.hideIcon=enabled('castBarHideIcon')==true
 bar.hideTime=enabled('castBarHideTime')==true
 bar.iconRight=bar.unit~='player' and option('castBarIconSide')=='right'
 bar.iconSize=optionDimension('castBarIconSize',8,40)
 bar.fontSize=optionDimension('castBarFontSize',8,24)
 local timePrecision=option('castBarTimePrecision')
 bar.timeFormat=timeFormats[timePrecision] or timeFormats[1]
 bar.timeExtra=timePrecision==2 and 3.1 or 2.6
 bar.opacity=(option('castBarOpacity') or 100)/100
 bar.showTicks=option('castBarShowChannelTicks')~=false
 bar.showFlayTick=enabled('castBarMindFlayTick')
 bar.showFlayLatency=enabled('castBarMindFlayLatency')
 bar.tickWidth=optionDimension('castBarTickWidth',1,4) or 1
 bar.tickColor=tickColors[option('castBarTickStyle')] or tickColors.light
 if bar.background then
  bar.background:SetColorTexture(.066667,.094118,.133333,(option('castBarBackgroundOpacity') or 95)/100)
 end
 local style=option('castBarBorderStyle')
 if style==nil then style=enabled('castBarGoldBorder') and 'gold' or 'slate' end
 addon.SetRoundedBarOutline(bar,borders[style])
 local wasSuppressed=bar.suppressed
 local available=displayEnabled(bar)
 bar.suppressed=not available or enabled('hideCastBars')==true
 local wantsPreview=bar.previewRequested and available or false
 if bar.preview~=wantsPreview then setPreview(bar,wantsPreview) end
 bar:SetAlpha((bar.preview or not bar.suppressed) and bar.opacity or 0)
 sizeContent(bar,barWidth(bar),bar:GetHeight())
 updateTicks(bar)
 if bar.preview then
  tint(bar)
  bar.remaining:SetFormattedText(bar.timeFormat,1.2)
 elseif hasValue(bar.duration) then
  tint(bar)
 end
 if not bar.preview then
  if bar.suppressed then
   clearCast(bar)
  elseif wasSuppressed then
   refresh(bar)
  elseif not bar.hideTime and hasValue(bar.duration) then
   updateTime(bar)
  end
 end
end

local function savePosition(bar,x,y)
 DakUnitFramesDB.castPositions=positionStore() or {}
 local width=barWidth(bar)
 local height=optionDimension(bar.heightKey,8,48) or bar.defaultHeight
 x,y=clampPosition(bar,x,y,width,height)
 DakUnitFramesDB.castPositions[bar.id]={x,y}
end

local function cursor()
 local x,y=GetCursorPosition()
 local scale=UIParent:GetEffectiveScale()
 return x/scale,y/scale
end

local function stopDrag(control)
 control:SetScript('OnUpdate',nil)
end

local function castLayoutSpec(bar)
 return {
  region=bar,
  name=editTitles[bar.id],
  page='Cast Bars',layerKey='cast_'..bar.id,
  note=bar.id=='player' and 'Follows the player unit frame’s position and width.' or nil,
  setPosition=bar.movable and function(x,y)
   if InCombatLockdown() or type(x)~='number' or type(y)~='number' or x~=x or y~=y then return end
   savePosition(bar,x,y)
   updateLayout(bar)
  end or nil,
  setSize=bar.movable and function(width,height)
   if InCombatLockdown() then return end
   if type(width)=='number' and width==width then
    addon.SetOptionValue(bar.widthKey,width<=0 and 0 or math.max(70,math.min(600,math.floor(width+.5))))
   end
   if type(height)=='number' and height==height then
    addon.SetOptionValue(bar.heightKey,height<=0 and 0 or math.max(8,math.min(48,math.floor(height+.5))))
   end
   updateLayout(bar)
  end or nil,
  reset=bar.movable and function()
   if InCombatLockdown() then return end
   local positions=positionStore()
   if positions then positions[bar.id]=nil end
   addon.SetOptionValue(bar.widthKey,nil)
   addon.SetOptionValue(bar.heightKey,nil)
   updateLayout(bar)
  end or nil,
 }
end

local function drag(control,bar,resize,spec)
 control:EnableMouse(true)
 if resize or bar.movable then control:RegisterForDrag('LeftButton') end
 control:SetScript('OnMouseDown',function(self) self.didDrag=false end)
 control:SetScript('OnMouseUp',function(self,button)
  if InCombatLockdown() or not bar.preview or self.didDrag then return end
  if button=='LeftButton' and addon.SelectLayout then
   addon.SelectLayout(spec)
  elseif button=='RightButton' and addon.OpenModuleOptions then
   addon.OpenModuleOptions(spec.page)
  end
 end)
 control:SetScript('OnDragStart',function(self)
  if InCombatLockdown() or not bar.preview or not (resize or bar.movable) then return end
  self.didDrag=true
  local startX,startY=cursor()
  local baseWidth,baseHeight=bar:GetSize()
  local ratio=bar:GetEffectiveScale()/UIParent:GetEffectiveScale()
  local x,y=bar:GetLeft(),bar:GetTop()
  local centerX,centerY=UIParent:GetCenter()
  if not (x and y and centerX and centerY) then return end
  local left,top=x*ratio-centerX,y*ratio-centerY
  local lastX,lastY,lastShift=startX,startY,IsShiftKeyDown()
  local baseOptionWidth,baseOptionHeight=option(bar.widthKey) or 0,option(bar.heightKey) or 0
  local widthDirection=(bar.id==standaloneID or savedPosition(bar)) and 1 or 2
  self:SetScript('OnUpdate',function(widget)
   if InCombatLockdown() or not bar.preview then stopDrag(widget);return end
   local nx,ny=cursor()
   local shift=IsShiftKeyDown()
   if nx==lastX and ny==lastY and shift==lastShift then return end
   lastX,lastY,lastShift=nx,ny,shift
   local dx,dy=nx-startX,ny-startY
   if resize then
    local width,height=baseWidth+dx*widthDirection/ratio,baseHeight-dy/ratio
    local widthStep,heightStep=shift and 1 or 4,shift and 1 or 2
    width=math.max(70,math.min(600,math.floor(width/widthStep+.5)*widthStep))
    height=math.max(8,math.min(48,math.floor(height/heightStep+.5)*heightStep))
    addon.SetOptionValue(bar.widthKey,math.abs(dx)<.5 and baseOptionWidth or width)
    addon.SetOptionValue(bar.heightKey,math.abs(dy)<.5 and baseOptionHeight or height)
   else
    x,y=left+dx,top+dy
    if not shift and addon.SnapToGrid then x,y=addon.SnapToGrid(x,y) end
    savePosition(bar,x,y)
   end
   updateLayout(bar)
  end)
 end)
 control:SetScript('OnDragStop',stopDrag)
 control:SetScript('OnHide',stopDrag)
end

local function editTooltip(widget,caption)
 widget:SetScript('OnEnter',function(self)
  GameTooltip:SetOwner(self,'ANCHOR_TOP')
  GameTooltip:SetText(caption)
  GameTooltip:Show()
 end)
 widget:SetScript('OnLeave',function(self)
  if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
 end)
end

local function editor(bar)
 local overlay=CreateFrame('Frame',nil,UIParent,'BackdropTemplate')
 overlay:SetAllPoints(bar)
 overlay:SetFrameStrata('HIGH')
 overlay:SetBackdrop({bgFile=white,edgeFile=white,edgeSize=1})
 overlay:SetBackdropColor(.07,.20,.33,.32)
 overlay:SetBackdropBorderColor(.44,.70,.94,.9)
 overlay:SetFrameLevel(20)
 local mouseHint=bar.movable and 'Drag to move. Right-click for options.' or 'Moves with the player unit frame. Right-click for options.'
 editTooltip(overlay,mouseHint)
 local spec=castLayoutSpec(bar)
 if addon.TrackLayoutComponent then addon.TrackLayoutComponent(overlay,spec) end
 drag(overlay,bar,false,spec)

 if spec.setSize then
  local grip=CreateFrame('Frame',nil,overlay)
  grip:SetSize(16,16)
  grip:SetPoint('BOTTOMRIGHT',overlay,'BOTTOMRIGHT',7,-4)
  grip:SetFrameLevel(overlay:GetFrameLevel()+1)
  local mark=grip:CreateTexture(nil,'OVERLAY')
  mark:SetAllPoints()
  mark:SetTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up')
  editTooltip(grip,'Resize '..editTitles[bar.id]:lower()..' (hold Shift for 1-pixel steps)')
  drag(grip,bar,true,spec)
  overlay.grip=grip
 end
 bar.editOverlay=overlay
 return overlay
end

setPreview=function(bar,show)
 bar.preview=show
 bar.duration=nil
 setChannelTicks(bar)
 updateTicks(bar)
 if not show then
  if bar.editOverlay then
   stopDrag(bar.editOverlay)
   if bar.editOverlay.grip then stopDrag(bar.editOverlay.grip) end
   bar.editOverlay:Hide()
  end
  bar:SetAlpha(bar.suppressed and 0 or bar.opacity)
  refresh(bar)
  return
 end
 bar:SetAlpha(bar.opacity)
 bar:SetMinMaxValues(0,1)
 bar:SetValue(.64)
 tint(bar)
 bar.spell:SetText(editTitles[bar.id])
 setIcon(bar,previewTexture)
 bar.remaining:SetFormattedText(bar.timeFormat,1.2)
 bar:Show()
 if not InCombatLockdown() then
  local overlay=bar.editOverlay or editor(bar)
  overlay:Show()
 end
end

local function createBar(frame,makeBar,label,id)
 local unit=id==standaloneID and 'player' or frame.unit
 local compact=unit=='targettarget'
 local height=id==standaloneID and 16 or compact and 10 or 12
 local bar=makeBar(frame,1,height,0)
 bar.id=id
 bar.unit=unit
 bar.compound=compact
 bar.movable=id~='player'
 bar.owner=frame
 bar.defaultHeight=height
 bar.widthKey=id..'CastWidth'
 bar.heightKey=id..'CastHeight'
 bar.fill=bar:GetStatusBarTexture()
 bar.ticks={}
 bar.preview=false
 bar.SetPreview=function(self,show)
  self.previewRequested=show
  local active=show and displayEnabled(self) or false
  if active~=self.preview then setPreview(self,active) end
 end

 -- Keep the spell art above the native fill, channel ticks and bar border.
 local iconFrame=CreateFrame('Frame',nil,bar)
 iconFrame:SetFrameLevel(bar:GetFrameLevel()+2)
 iconFrame:EnableMouse(false)
 local iconEdge=iconFrame:CreateTexture(nil,'BACKGROUND')
 iconEdge:SetAllPoints()
 iconEdge:SetColorTexture(.035,.041,.05,.96)
 bar.iconFrame=iconFrame
 bar.iconEdge=iconEdge
 bar.hasIcon=false
 bar.icon=iconFrame:CreateTexture(nil,'OVERLAY')
 bar.icon:SetPoint('TOPLEFT',1,-1)
 bar.icon:SetPoint('BOTTOMRIGHT',-1,1)
 bar.icon:SetTexCoord(.08,.92,.08,.92)

 local size=compact and 9 or 10
 local spell=label(bar,size)
 spell:SetPoint('LEFT',height+5,0)
 spell:SetPoint('RIGHT',-27,0)
 spell:SetJustifyH(unit=='player' and 'CENTER' or 'LEFT')
 spell:SetWordWrap(false)
 bar.spell=spell

 local remaining=label(bar,size)
 remaining:SetPoint('RIGHT',-4,0)
 if id==standaloneID then
  remaining:SetJustifyH('RIGHT')
  remaining:SetWordWrap(false)
 end
 bar.remaining=remaining

 bar:SetScript('OnUpdate',onUpdate)
 bar:SetScript('OnEvent',refresh)
 if id~=standaloneID then
  frame:HookScript('OnSizeChanged',function()
   if savedPosition(bar) and not optionDimension(bar.widthKey,70,600) then
    updateLayout(bar)
   elseif unit=='player' and not InCombatLockdown() then
    sizeContent(bar,barWidth(bar),bar:GetHeight())
   end
   if bar.tickCount or bar.preview then updateTicks(bar) end
  end)
 end
 if not compact then
  for _,event in ipairs(castEvents) do bar:RegisterUnitEvent(event,unit) end
 else
  bar:RegisterUnitEvent('UNIT_TARGET','target')
 end
 if unit~='player' then bar:RegisterEvent('PLAYER_TARGET_CHANGED') end
 bar:RegisterEvent('PLAYER_ENTERING_WORLD')
 bar:Hide()
 bars[id]=bar
 if addon.BindLayoutLayer then addon.BindLayoutLayer('cast_'..id,bar) end
 updateLayout(bar)
 applyAppearance(bar)
 if compact then
  compoundBar=bar
  driver:Show()
 end
 refresh(bar)
 return bar
end

function addon.CreateCastBar(frame,makeBar,label)
 return createBar(frame,makeBar,label,frame.unit)
end

local function canReparent(frame)
 return frame and frame.GetParent and frame.SetParent and not (frame.IsForbidden and frame:IsForbidden())
end

local function nativeParent(parent)
 return parent==UIParent or parent==PlayerFrame
     or GetBottomManagedFrameContainer and parent==GetBottomManagedFrameContainer()
end

local function deferCastBarRefresh()
 if nativeDriver then nativeDriver:RegisterEvent('PLAYER_REGEN_ENABLED') end
end

local synchronizeNativeCastBars
local function suppressNative(frame)
 if not canReparent(frame) then return end
 local parent=frame:GetParent()
 if nativeHolder and parent==nativeHolder then return end
 -- Edit Mode can move the frame back to Blizzard's layout containers. Leave
 -- a frame that another addon has taken while Dak's replacement was active.
 if nativeParents[frame] and not nativeParent(parent) then return end
 if not nativeHolder then nativeHolder=CreateFrame('Frame');nativeHolder:Hide() end
 nativeParents[frame]={parent=parent}
 frame:SetParent(nativeHolder)
 if not watchedNative[frame] and frame.HookScript then
  watchedNative[frame]=true
  frame:HookScript('OnShow',function(self)
   if nativeParents[self] and nativeParent(self:GetParent()) then synchronizeNativeCastBars() end
  end)
 end
end

synchronizeNativeCastBars=function()
 if InCombatLockdown() then deferCastBarRefresh();return end
 local standalone=bars[standaloneID] and enabled('castBarStandalonePlayer') and not enabled('hideCastBars')
 local replace=standalone or replaceNativeForUnitFrames
 local native,legacy=PlayerCastingBarFrame,CastingBarFrame
 for frame,record in pairs(nativeParents) do
  if not replace or (frame~=native and frame~=legacy) then
   nativeParents[frame]=nil
   if canReparent(frame) and frame:GetParent()==nativeHolder then frame:SetParent(record.parent) end
  end
 end
 if replace then
  suppressNative(native)
  if legacy~=native then suppressNative(legacy) end
 end
end

local function hookNativeCastLayout()
 if not hooksecurefunc then return end
 for _,name in ipairs({'PlayerFrame_AttachCastBar','PlayerFrame_DetachCastBar'}) do
  if not nativeHooks[name] and type(_G[name])=='function' then
   nativeHooks[name]=true
   hooksecurefunc(name,synchronizeNativeCastBars)
  end
 end
end

local function migratePlayerCastLayout(frame)
 local positions=positionStore()
 local options=DakUnitFramesDB and DakUnitFramesDB.options
 if options and options.castBarGoldBorder==true and options.castBarBorderStyle==nil then
  addon.SetOptionValue('castBarBorderStyle','gold')
 end
 if not positions or not positions.player then return end
 if not positions[standaloneID] then
  positions[standaloneID]=positions.player
  if not (options and options.standalonePlayerCastWidth) then
   local width=limitDimension(options and options.playerCastWidth,70,600) or (frame and frame:GetWidth())
   if number(width) and width>0 then addon.SetOptionValue('standalonePlayerCastWidth',width) end
  end
  if not (options and options.standalonePlayerCastHeight) then
   addon.SetOptionValue('standalonePlayerCastHeight',limitDimension(options and options.playerCastHeight,8,48) or 12)
  end
 end
 if not options or options.castBarStandalonePlayer==nil then addon.SetOptionValue('castBarStandalonePlayer',true) end
 if not options or options.castBarUnitPlayer==nil then addon.SetOptionValue('castBarUnitPlayer',false) end
 positions.player=nil
end

function addon.InitializeStandalonePlayerCastBar(makeBar,label,playerFrame)
 standaloneFactory=function() return createBar(UIParent,makeBar,label,standaloneID) end
 -- These are reload settings. Capture the same unit-frame choice Core made.
 replaceNativeForUnitFrames=playerFrame~=nil and DakUnitFramesDB and not DakUnitFramesDB.showBlizzard
 migratePlayerCastLayout(playerFrame)
 if not nativeDriver then
  nativeDriver=CreateFrame('Frame')
  nativeDriver:RegisterEvent('ADDON_LOADED')
  nativeDriver:RegisterEvent('PLAYER_ENTERING_WORLD')
  nativeDriver:SetScript('OnEvent',function(self,event)
   if event=='PLAYER_REGEN_ENABLED' then
    self:UnregisterEvent(event)
    addon.RefreshCastBars()
   else
    hookNativeCastLayout()
    synchronizeNativeCastBars()
   end
  end)
 end
 hookNativeCastLayout()
 addon.RefreshCastBars()
end

function addon.SetStandalonePlayerCastPreview(show)
 standalonePreview=show
 local standalone=bars[standaloneID]
 if standalone then standalone:SetPreview(show) end
end

function addon.RefreshCastBars()
 if InCombatLockdown() then deferCastBarRefresh();return end
 if standaloneFactory and enabled('castBarStandalonePlayer') and not bars[standaloneID] then
  local standalone=standaloneFactory()
  if standalonePreview then standalone:SetPreview(true) end
 end
 for _,bar in pairs(bars) do
  updateLayout(bar)
  applyAppearance(bar)
 end
 synchronizeNativeCastBars()
end

function addon.ResetCastBarLayout()
 if InCombatLockdown() then return end
 if DakUnitFramesDB then DakUnitFramesDB.castPositions=nil end
 if addon.SetOptionValue then
  for unit in pairs(editTitles) do
   addon.SetOptionValue(unit..'CastWidth',nil)
   addon.SetOptionValue(unit..'CastHeight',nil)
  end
 end
 addon.RefreshCastBars()
end
