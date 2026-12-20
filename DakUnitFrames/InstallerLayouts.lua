local _, addon = ...
local unpack=unpack or table.unpack

local referenceWidth, referenceHeight = 2047, 1151
local playerCastHeight = 12
local presets = {
 {id='vanguard', name='Vanguard', description='A strong central combat stack with map and objectives on the left.',
  mapSide='left', partySide='right', chatSide='right', objectiveSide='left', pane='amber', offset=-.017,
  button=39, unit=205, party=185, mapWidth=245, raid=68},
 {id='field-medic', name='Field Medic', description='Large party and raid frames close to your cast bar.',
  mapSide='right', partySide='left', chatSide='right', objectiveSide='right', pane='mint', offset=.028,
  button=35, unit=190, party=224, mapWidth=237, raid=83},
 {id='shadowline', name='Shadowline', description='A lean bottom stack and subdued panels with room for the world.',
  mapSide='right', partySide='right', chatSide='left', objectiveSide='left', pane='slate', offset=0,
  button=32, unit=169, party=158, mapWidth=214, raid=61},
 {id='arc-light', name='Arc Light', description='A right-shifted combat stack with a bright, mirrored utility layout.',
  mapSide='left', partySide='left', chatSide='right', objectiveSide='right', pane='violet', offset=.060,
  button=37, unit=180, party=181, mapWidth=255, raid=69},
 {id='pathfinder', name='Pathfinder', description='A larger map and objective column for moving between encounters.',
  mapSide='right', partySide='left', chatSide='left', objectiveSide='right', pane='ocean', offset=-.045,
  button=35, unit=176, party=173, mapWidth=300, raid=63},
}
local dak = {
 id='dak', name='Dak Mode', description='Centered player and target frames with utility windows at the edges.',
 mapSide='right', partySide='left', chatSide='left', objectiveSide='right', pane='dak', offset=0,
 button=37, unit=193, party=198, mapWidth=257, raid=70,
}
local style = {
 dak={accent={.34,.61,.84}, cast='gold', alternate=false, opacity=92},
 amber={accent={.86,.66,.32}, cast='gold', gold=true, alternate=false, opacity=95},
 mint={accent={.32,.76,.63}, cast='cool', alternate=false, opacity=93},
 slate={accent={.46,.53,.75}, cast='cool', alternate=true, opacity=78},
 violet={accent={.73,.58,.92}, cast='highContrast', alternate=true, opacity=87},
 ocean={accent={.32,.62,.81}, cast='cool', alternate=false, opacity=89},
}
local caster = {MAGE=true, PRIEST=true, WARLOCK=true, DRUID=true, SHAMAN=true, PALADIN=true}
local groupSupport = {PRIEST=true, DRUID=true, SHAMAN=true, PALADIN=true}
local classColor = {
 WARRIOR={.78,.61,.43}, PALADIN={.96,.55,.73}, HUNTER={.67,.83,.45},
 ROGUE={1,.96,.41}, PRIEST={.9,.92,1}, SHAMAN={.25,.58,.96},
 MAGE={.41,.8,.94}, WARLOCK={.54,.43,.79}, DRUID={1,.49,.04},
}

local function round(value)
 return math.floor(value+.5)
end

local function clamp(value, lower, upper)
 return math.max(lower,math.min(upper,value))
end

local function finite(value)
 return type(value)=='number' and value==value and math.abs(value)<math.huge
end

local function otherSide(side)
 return side=='left' and 'right' or 'left'
end

local function findPreset(id)
 if id=='dak' then return dak end
 for _,preset in ipairs(presets) do
  if preset.id==id then return preset end
 end
end

function addon.GetInstallerPresets()
 local result={}
 for i,preset in ipairs(presets) do
  result[i]={id=preset.id,name=preset.name,description=preset.description}
 end
 return result
end

-- A small deterministic variation within each preset. It never changes the
-- global random state or the exact proportions of Dak Mode.
local function seeded(seed)
 local state=seed
 return function(range)
  state=(state*48271)%2147483647
  return (2*state/2147483647-1)*range
 end
end

local function rect(id,label,x,y,w,h,color)
 return {id=id,label=label,x=x,y=y,w=w,h=h,color=color and {unpack(color)} or nil}
end

local function overlap(a,b,gap)
 local w=math.min(a.x+a.w+gap,b.x+b.w)-math.max(a.x-gap,b.x)
 if w<=0 then return 0 end
 local h=math.min(a.y+a.h+gap,b.y+b.h)-math.max(a.y-gap,b.y)
 return w*math.max(0,h)
end

-- Try actual free edges as well as the preferred point. The preferred anchor
-- wins when it already fits. For a very small viewport the least obstructive
-- valid rectangle wins, with inactive windows sharing their separate layer.
local function place(box,occupied,left,top,right,bottom,gap)
 local maxX,maxY=math.max(left,right-box.w),math.max(top,bottom-box.h)
 local preferredX,preferredY=clamp(box.x,left,maxX),clamp(box.y,top,maxY)
 box.x,box.y=preferredX,preferredY
 local blocked
 for _,peer in ipairs(occupied) do
  if overlap(peer,box,gap)>0 then blocked=true; break end
 end
 if not blocked then return box end

 local xs,ys={preferredX,left,maxX},{preferredY,top,maxY}
 for _,peer in ipairs(occupied) do
  xs[#xs+1]=clamp(peer.x-box.w-gap,left,maxX)
  xs[#xs+1]=clamp(peer.x+peer.w+gap,left,maxX)
  ys[#ys+1]=clamp(peer.y-box.h-gap,top,maxY)
  ys[#ys+1]=clamp(peer.y+peer.h+gap,top,maxY)
 end
 local bestPenalty,bestDistance=math.huge,math.huge
 local bestX,bestY=preferredX,preferredY
 for _,x in ipairs(xs) do
  for _,y in ipairs(ys) do
   local distance=(x-preferredX)^2+(y-preferredY)^2
   if bestPenalty>0 or distance<bestDistance then
    box.x,box.y=x,y
    local penalty=0
    for _,peer in ipairs(occupied) do penalty=penalty+overlap(peer,box,gap) end
    if penalty<bestPenalty or penalty==bestPenalty and distance<bestDistance then
     bestPenalty,bestDistance=penalty,distance
     bestX,bestY=x,y
    end
   end
  end
 end
 box.x,box.y=bestX,bestY
 return box
end

local function optionsFor(preset,class,legacyRoles)
 local palette=style[preset.pane]
 local gold=palette.gold==true
 local showGroupRoles=not legacyRoles or preset.id=='field-medic' or groupSupport[class] and preset.id~='dak'
 return {
  unitFrames=true, buttonBar=true, buttonBarMenuButtons=true, playerAuras=true,
  partyFrames=true, raidFrames=true, minimap=true, objectives=true,
  damageMeter=true, chat=true, chatCompactControls=true, bagBar=true, bagWindow=true,
  lootWindows=true, nameplates=true, tooltips=true, worldMap=true, crafting=true,
  auction=true, mailbox=true, minimapCoordinates=true, bagWindowSnapToBar=true,
  castBarStandalonePlayer=true, castBarUnitPlayer=true, castBarTheme=palette.cast,
  castBarBorderStyle=gold and 'gold' or 'slate', castBarShowSpark=preset.id=='arc-light',
  unitFrameGoldBorder=gold, groupGoldBorder=gold,
  showGroupRoles=showGroupRoles==true,
  groupHealthBrightness=preset.id=='field-medic' and 84 or 72,
  unitFrameOpacity=preset.id=='shadowline' and 91 or 100,
  minimapGoldBorder=gold, damageMeterGoldBorder=gold, buttonBarGoldBorder=false,
  objectivesGoldBorder=gold, chatGoldBorder=gold, damageMeterOpacity=palette.opacity,
  chatPanelOpacity=preset.id=='shadowline' and 45 or 60,
  objectivesOpacity=preset.id=='shadowline' and 45 or 60,
  worldMapStyle=palette.alternate and 'dark' or 'navy',
  worldMapAccent=gold and 'gold' or 'muted', tooltipAccent=gold and 'gold' or 'muted',
 }
end

function addon.BuildInstallerLayout(id,width,height,class,seed,savedRevision)
 local preset=findPreset(id)
 if not preset or not finite(width) or not finite(height)
  or width<320 or height<240 or width>32768 or height>32768 then return end
 local exact=id=='dak'
 local legacyLayout=savedRevision==true or savedRevision==0
 local legacyMail=legacyLayout or savedRevision==1
 local legacyMinimap=legacyMail or savedRevision==2
 local legacyRoles=legacyMinimap or savedRevision==3
 local dakRaidDock=exact and not legacyLayout
 seed=finite(seed) and (math.max(1,math.floor(math.abs(seed)))-1)%32767+1 or 1
 local variance=seeded(seed)
 local scale=math.min(width/referenceWidth,height/referenceHeight)
 local ui=style[preset.pane]
 local function u(pixels,minimum,maximum)
  return clamp(round(pixels*scale),minimum or 0,maximum or math.huge)
 end
 local function variation(pixels)
  return exact and 0 or round(variance(pixels)*scale)
 end
 local margin,gap=u(8,5),u(9,6)
 local objectMargin=u(4,3)
 local left,right=margin,width-margin
 local function dockX(side,w,inset)
  return side=='left' and (inset or left) or width-(inset or left)-w
 end
 local profile={positions={},sizes={},groupPositions={},castPositions={},nativeLayout={},options=optionsFor(preset,class,legacyRoles)}
 local options=profile.options
 local preview,occupied={},{}
 local function add(box,solid)
  preview[#preview+1]=box
  if solid then occupied[#occupied+1]=box end
  return box
 end
 local function centerPoint(x,y) return {x-width/2,height/2-y} end
 local function native(box,includeSize)
  local point=centerPoint(box.x,box.y)
  profile.nativeLayout[box.id]={x=point[1],y=point[2],width=includeSize and box.w or nil,height=includeSize and box.h or nil}
 end

 -- Reserve space for action bars when placing the surrounding widgets.
 local buttonSize=u(preset.button,18,66)
 local buttonGap=u(4,2,10)
 local sideSize=u(20,12,44)
 local sideButtonGap=u(2,1,8)
 local sideGap,rowGap=u(5,4),u(4,3)
 local barW=12*buttonSize+11*buttonGap
 local barH=4*buttonSize+3*rowGap
 local barBottom=u(5,5)
 local sideH=4*sideSize+3*sideButtonGap
 local barCenter=width*(.5+preset.offset)+variation(12)
 barCenter=clamp(barCenter,margin+barW/2,width-margin-barW/2-sideGap-sideSize)
 local barTop=height-barBottom-barH
 occupied[#occupied+1]={x=barCenter-barW/2,y=barTop,w=barW,h=barH}
 occupied[#occupied+1]={x=barCenter+barW/2+sideGap,y=height-barBottom-sideH,w=sideSize,h=sideH}

 local castW=u(exact and 269 or caster[class] and 255 or 227,98,600)
 local castH=u(exact and 15 or caster[class] and 19 or 16,9,48)
 local castY=barTop-u(21,9)-castH
 local cast=add(rect('cast','Cast bar',barCenter-castW/2,castY,castW,castH,
  {math.min(1,ui.accent[1]+.12),math.min(1,ui.accent[2]+.08),ui.accent[3]}),true)
 profile.castPositions.standalonePlayer=centerPoint(cast.x,cast.y)
 options.standalonePlayerCastWidth,options.standalonePlayerCastHeight=castW,castH

 local unitGap=u(34,12)
 local unitW=u(preset.unit,140,math.min(600,math.floor((width-2*margin-unitGap)/2)))
 local hp=u(exact and 43 or 44,34,112)
 local power=u(14,5,36)
 local unitH=hp+power+3
 local unitCenter=clamp(barCenter,margin+unitW+unitGap/2,width-margin-unitW-unitGap/2)
 local unitY=math.min(barTop-u(133,64),castY-unitH-u(24,playerCastHeight+5))
 local player=add(rect('player','Player',unitCenter-unitGap/2-unitW,unitY,unitW,unitH,classColor[class] or {.79,.85,.92}),true)
 local target=add(rect('target','Target',unitCenter+unitGap/2,unitY,unitW,unitH,{.37,.66,.47}),true)
 local totW,totH=u(106,72,260),u(19,16,45)
 local totX,totY=target.x+target.w+u(6,5),unitY+u(46,25)
 if totX+totW>right then
  totX,totY=target.x+target.w-totW,unitY-totH-u(30,16)
 end
 local tot=add(rect('targettarget','Target of target',totX,totY,totW,totH,{.49,.62,.53}),true)
 for _,box in ipairs({player,target,tot}) do
  profile.positions[box.id]=centerPoint(box.x,box.y)
  profile.sizes[box.id]=box==tot and {box.w,box.h} or {box.w,hp,power}
 end
 options.targetCastHeight=u(12,8,24)
 options.targettargetCastHeight=u(10,8,23)
 for _,box in ipairs({player,target,tot}) do
  local height=box==player and playerCastHeight or box==tot and options.targettargetCastHeight or options.targetCastHeight
  add(rect(box.id..'Cast',box.id=='player' and 'Player cast' or 'Target cast',box.x,box.y+box.h+3,
   box.w,height),true)
 end
 options.nameplateWidth=u(id=='shadowline' and 138 or 154,98,222)
 options.nameplateHeight=u(exact and 20 or 17,12,33)
 options.nameplateThreatPalette=preset.pane=='amber' and 'amber' or 'bright'

 local chatW=u(preset.id=='shadowline' and 394 or 453,132,math.floor(width*.30))
 local chatH=u(preset.id=='vanguard' and 210 or 230,76,math.floor(height*.26))
 local chat=rect('chat','Chat',dockX(preset.chatSide,chatW,u(29,9)),height-chatH-u(25,12),chatW,chatH,{.30,.43,.56})
 local fitRaidCell=math.max(24,math.floor((width-24-28)/8))
 local raidW=u(preset.raid,math.min(48,fitRaidCell),math.min(160,fitRaidCell))
 local raidH=u(preset.id=='field-medic' and 43 or 36,24,82)
 local raidExtent,raidHeight=raidW*8+28,raidH*5+12
 local compactRaid
 local compactRaidWidth=dakRaidDock and 720 or 790
 if width<compactRaidWidth and height<450 and unitY-left-gap>=raidHeight then
  -- Give the full raid priority on compact screens. Dak Mode keeps its
  -- grid at the chat inset, below the top edge and clear of the unit frames.
  local x,y=(width-raidExtent)/2,left
  if dakRaidDock then x,y=chat.x,unitY-gap-raidHeight end
  compactRaid=rect('raid','Raid',x,y,raidExtent,raidHeight,{.45,.57,.73})
  occupied[#occupied+1]=compactRaid
 end
 local dockChatFirst=compactRaid and dakRaidDock
 if dockChatFirst then occupied[#occupied+1]=chat end

 -- The minimap shell has a header, base border and footer. Its saved
 -- module dimensions cover only the map image between these controls.
 local mapWidth=u(preset.mapWidth,100,math.min(395,math.floor(width*.30)))
 local mapHeight=u(exact and 194 or preset.mapWidth*.76,75,math.min(295,math.floor(height*.28)))
 if legacyMinimap then
  options.minimapWidth,options.minimapHeight=mapWidth,mapHeight
 else
  -- Keep the earlier map's shorter side so the square does not grow into the tracker.
  local size=math.min(mapWidth,mapHeight)
  mapWidth,mapHeight=size,size
  options.minimapSize=size
 end
 local mapTop=math.max(u(21,14),margin)
 local header,footer=26,25
 local mapOuter=rect('minimap','Minimap',dockX(preset.mapSide,mapWidth+4,exact and 0 or objectMargin),mapTop,
  mapWidth+4,mapHeight+header+footer,ui.accent)
 if compactRaid then place(mapOuter,occupied,objectMargin,left,width-objectMargin,height-objectMargin,gap) end
 add(mapOuter,true)
 local mapImage={x=mapOuter.x+2,y=mapOuter.y+header,width=mapWidth,height=mapHeight}
 profile.minimapPosition=centerPoint(mapImage.x,mapImage.y)
 profile.minimapPosition.growLeft=preset.mapSide=='right'

 local meterSide=otherSide(preset.mapSide)
 local meterW=u(preset.id=='shadowline' and 237 or 303,135,math.floor(width*.33))
 local meterH=u(preset.id=='shadowline' and 168 or 245,76,math.floor(height*.31))
 local meter=rect('meter','Damage meter',dockX(meterSide,meterW),left,meterW,meterH,{.25,.40,.56})
 if compactRaid then place(meter,occupied,left,left,right,height-objectMargin,gap) end
 -- Reserve room near the meter without applying layout to Blizzard's windows.
 occupied[#occupied+1]=meter

 local menuSide=otherSide(preset.chatSide)
 local menuW,menuH=u(289,91,math.floor(width*.38)),u(37,20)
 local bagW,bagH=u(245,80,math.floor(width*.30)),u(34,19)
 local menu=add(rect('MicroMenu','Menu buttons',dockX(menuSide,menuW,objectMargin),height-menuH-objectMargin,
  menuW,menuH,{.31,.43,.56}),true)
 local bags=add(rect('bags','Bag bar',dockX(menuSide,bagW,objectMargin),menu.y-bagH-gap,bagW,bagH,{.35,.45,.58}),true)
 native(menu,true)
 native(bags,true)

 if not dockChatFirst then place(chat,occupied,left,meterH+gap,right,height-objectMargin,gap) end
 add(chat,not dockChatFirst)
 native(chat,true)

 local objectiveW=u(preset.id=='pathfinder' and 284 or 249,106,math.floor(width*.29))
 local objectiveH=compactRaid and 100 or u(preset.id=='pathfinder' and 407 or 384,100,math.floor(height*.39))
 local objectiveSide=preset.objectiveSide
 local objectiveGap=exact and u(6,4) or gap
 local objectiveY=objectiveSide==preset.mapSide and mapOuter.y+mapOuter.h+objectiveGap or meter.y+meter.h+gap
 local objectives=rect('objectives','Objectives',dockX(objectiveSide,objectiveW,u(6,5)),objectiveY,
  objectiveW,objectiveH,{.40,.49,.65})
 add(place(objectives,occupied,left,left,right,height-objectMargin,objectiveGap),true)
 native(objectives,true)

 local auraW=u(385,124,math.floor(width*.31))
 local auraX=preset.mapSide=='right' and mapOuter.x-gap-auraW or mapOuter.x+mapOuter.w+gap
 local buffs=rect('playerBuffs','Player buffs',auraX,u(36,12),auraW,u(129,36),{.42,.51,.66})
 add(place(buffs,occupied,left,left,right,math.max(height*(compactRaid and .65 or .45),buffs.h+left),gap),true)
 local debuffW=u(270,100,math.floor(width*.22))
 local debuffX=preset.mapSide=='right' and buffs.x+buffs.w-debuffW or buffs.x
 local debuffs=rect('playerDebuffs','Player debuffs',debuffX,buffs.y+buffs.h+objectMargin,
  debuffW,u(84,32),{.43,.48,.58})
 add(place(debuffs,occupied,left,left,right,math.max(height*(compactRaid and .74 or .53),debuffs.h+left),gap),true)
 native(buffs,false)
 native(debuffs,false)
 profile.nativeLayout.playerBuffs.scale=clamp(scale,.45,1.75)
 profile.nativeLayout.playerDebuffs.scale=profile.nativeLayout.playerBuffs.scale

 if compactRaid then
  for i,box in ipairs(occupied) do
   if box==compactRaid then table.remove(occupied,i) break end
  end
 end

 local partyW=u(preset.party,100,300)
 local partyH=u(exact and 63 or preset.id=='field-medic' and 66 or 57,28,100)
 local preferredY=exact and height*.434 or height*(preset.id=='field-medic' and .36 or .42)+variation(14)
 local partyX=preset.partySide=='left' and player.x-u(65,12)-partyW or target.x+target.w+u(65,12)
 partyX=partyX+variation(16)
 local party=rect('party','Party',partyX,preferredY,partyW,5*partyH+12,{.42,.57,.69})
 add(place(party,occupied,left,left,right,height-gap,gap),false)
 options.partyCellWidth,options.partyCellHeight=partyW,partyH
 profile.groupPositions.party={party.x,party.y}

 local raidX=preset.partySide=='left' and partyX or target.x+target.w+u(50,12)-raidExtent
 local raid=compactRaid or rect('raid','Raid',raidX,preferredY-u(36,12),raidExtent,raidHeight,{.45,.57,.73})
 if dakRaidDock then
  local dockLeft=clamp(chat.x,8,width-raidExtent-8)
  -- Leave room above the chat message area for its tabs and controls.
  local dockBottom=chat.y-u(56,26)
  raid.x,raid.y=dockLeft,dockBottom-raid.h
  place(raid,occupied,dockLeft,8,dockLeft+raid.w,dockBottom,gap)
 elseif not compactRaid then
  place(raid,occupied,left,left,right,height-gap,gap)
 end
 -- Party and raid headers are alternatives and never consume both areas.
 add(raid,false)
 options.raidCellWidth,options.raidCellHeight=raidW,raidH
 profile.groupPositions.raid={raid.x,raid.y}

 local lootW,lootH=u(282,136),u(131,69)
 local lootX=exact and barCenter+unitW+unitGap or dockX(otherSide(preset.partySide),lootW,width*.14)
 local loot=rect('lootRolls','Loot rolls',lootX,height*.59,lootW,lootH,{.58,.51,.66})
 if dakRaidDock then occupied[#occupied+1]=raid end
 add(place(loot,occupied,left,left,right,height-gap,gap),false)
 native(loot,false)

 local modalWindows={{'map',.16,.12,.67,.67}}
 -- Replay former defaults so existing presets can retain manually moved windows.
 if legacyLayout then
  modalWindows[#modalWindows+1]={'crafting',.21,.15,.56,.67}
  modalWindows[#modalWindows+1]={'auction',.18,.15,.62,.64}
 end
 if legacyMail then
  modalWindows[#modalWindows+1]={'mailbox',.22,.16,.44,.66}
  modalWindows[#modalWindows+1]={'mailMessage',.36,.20,.42,.63}
 end
 for _,record in ipairs(modalWindows) do
  local id,x,y,w,h=unpack(record)
  if preset.mapSide=='left' then x=1-x-w end
  local modal=rect(id,id,width*x,height*y,width*w,height*h)
  native(modal,true)
 end
 profile.tooltipLayout={x=width*(menuSide=='right' and .29 or -.43),y=-height*.14}
 profile.goldTrackerLayout={x=meter.x-width/2,y=height/2-meter.y-meter.h-gap-20}

 return {id=id,name=preset.name,description=preset.description,seed=seed,width=width,height=height,
  profile=profile,minimap=mapImage,preview=preview,accent={unpack(ui.accent)}}
end
