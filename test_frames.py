from lupa import LuaRuntime
from pathlib import Path
from qa.test_player_surnames import UNIT_FRAMES as PLAYER_SURNAME_FRAMES, UNIT_NAMES as PLAYER_SURNAME_MOCK
lua=LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
objects={}; combat=false; watched={}; SlashCmdList={};
unpack=unpack or table.unpack
local methods={}
local unpackArgs=table.unpack or unpack
function methods:SetScript(k,v) self.scripts[k]=v end
function methods:HookScript(k,v)
 local previous=self.scripts[k]
 self.scripts[k]=previous and function(...) previous(...);v(...) end or v
end
function methods:RegisterEvent(k) self.events=self.events or {};self.events[k]=true end
function methods:RegisterUnitEvent(k,...) self.unitEvents=self.unitEvents or {};self.unitEvents[k]={...} end
function methods:SetAlpha(a) self.alpha=a end
function methods:SetAtlas(atlas) self.atlas=atlas end
function methods:SetAttribute(k,v) self.attrs[k]=v end
function methods:SetSize(w,h)
 local changed=self.w~=w or self.h~=h
 self.w=w;self.h=h
 if changed and self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self,w,h) end
end
function methods:SetWidth(w) self.w=w end
function methods:SetHeight(h) self.h=h end
function methods:GetWidth() return self.w or 1920 end
function methods:GetHeight() return self.h or 1080 end
function methods:GetSize() return self:GetWidth(),self:GetHeight() end
function methods:GetFrameLevel() return self.level or 1 end
function methods:SetFrameLevel(level) self.level=level end
function methods:GetEffectiveScale() return 0.8 end
function methods:GetCenter() return 500,400 end
function methods:SetPoint(...)
 self.point={...}
 self.points=self.points or {}
 self.points[self.point[1]]=self.point
end
function methods:ClearAllPoints() self.point=nil;self.points={};self.allPoints=nil end
function methods:SetAllPoints(frame) self.allPoints=frame or self.parent end
function methods:SetBackdrop(backdrop) self.backdrop=backdrop end
function methods:SetBackdropBorderColor(...) self.borderColor={...} end
function methods:EnableMouse(value) self.mouseEnabled=value end
function methods:SetAuraGroupMaxFrameCount(key,count) self.groups[key].cap=count end
function methods:SetShown(shown) self.shown=shown end
function GetCursorPosition() return cursorX,cursorY end
function IsShiftKeyDown() return shiftDown or false end
math.atan2=math.atan2 or math.atan
function methods:GetLeft() return 500 end
function methods:GetTop() return 400 end
function methods:Show() self.shown=true end
function methods:Hide() self.shown=false end
function methods:SetValue(v) self.value=v end
function methods:SetMinMaxValues(lo,hi) self.minValue=lo;self.maxValue=hi end
function methods:SetClipsChildren(value) self.clipsChildren=value end
function methods:SetReverseFill(value) self.reverseFill=value end
function methods:SetDrawSwipe(value) self.drawSwipe=value end
function methods:SetDrawEdge(value) self.drawEdge=value end
function methods:SetDurationCooldown(cooldown) self.durationCooldown=cooldown end
function methods:SetDurationText(text) self.durationLabel=text end
function methods:SetApplicationCount(text) self.applicationLabel=text end
function methods:SetTimerDuration(duration, interpolation, direction)
 self.timer=duration;self.direction=direction
end
function methods:SetParent(v) self.parent=v end
function methods:GetParent() return self.parent end
function methods:IsShown() return self.shown~=false end
function methods:IsVisible() return self.shown~=false end
function methods:SetText(v) self.text=v end
function methods:GetText() return self.text end
function methods:SetFormattedText(fmt,...) self.text=string.format(fmt,...) end
function methods:GetStringWidth() return #(self.text or '')*((self.font and self.font[2] or 11)*.54) end
function methods:SetFont(file,size,flags) self.font={file,size,flags};return true end
function methods:GetFont() if self.font then return unpackArgs(self.font) end end
function methods:SetJustifyH(value) self.justifyH=value end
function methods:SetWordWrap(value) self.wordWrap=value end
function methods:SetStatusBarColor(...) self.color={...} end
function methods:SetColorTexture(...) self.textureColor={...} end
function methods:SetTexture(...) self.texture={...};return true end
function methods:SetStatusBarTexture(...) self:GetStatusBarTexture():SetTexture(...) end
function methods:AddMaskTexture(mask)
 self.masks=self.masks or {}
 self.masks[mask]=true
end
function methods:RemoveMaskTexture(mask) if self.masks then self.masks[mask]=nil end end
local noop=function() end
local mt={__index=function(t,k) return methods[k] or (k:match("^[A-Z]") and noop or nil) end}
function object(name)
 local o=setmetatable({scripts={},attrs={},name=name},mt);objects[#objects+1]=o
 if name then _G[name]=o end
 return o
end
function CreateFrame(typ,name,parent,template) local f=object(name);f.kind=typ;f.parent=parent;return f end
function methods:CreateTexture(_,layer) local o=object();o.parent=self;o.layer=layer;return o end
function methods:CreateMaskTexture() local o=object();o.parent=self;return o end
function methods:CreateFontString() return CreateFrame('FontString',nil,self) end
function methods:GetStatusBarTexture()
 self.statusBarTexture=self.statusBarTexture or object()
 return self.statusBarTexture
end
function methods:AddAuraGroup(k,filter,opts)
 assert(opts.maxFrameCount==10)
 self.groups=self.groups or {}
 local buttons={}
 self.groups[k]={filter=filter,options=opts,buttons=buttons}
 for i=1,10 do
  local button=CreateFrame('AuraButton',nil,self)
  buttons[i]=button
  opts.initializeFrame(button)
 end
end
UIParent=object('UIParent');Minimap=object('Minimap');PlayerFrame=object('PlayerFrame');TargetFrame=object('TargetFrame');PlayerCastingBarFrame=object('PlayerCastingBarFrame');GameTooltip=object()
function RegisterUnitWatch(f) watched[f]=true end
function UnregisterUnitWatch(f) watched[f]=nil end
function InCombatLockdown() return combat end
function IsInGroup() return grouped or false end
function UnitIsGroupLeader(unit) return unit=='player' and playerIsLeader or false end
absentUnits={};deadUnits={};incomingHeals={};healthMaximums={};healthValues={};secretAmounts={};absorbs={};resurrections={}
function UnitExists(u) return not absentUnits[u] end
function UnitGetIncomingHeals(u)
 if u==unavailablePredictionUnit then error('Unit heal prediction unavailable') end
 return incomingHeals[u]
end
function UnitGetTotalAbsorbs(u)
 if u==unavailableAbsorbUnit then error('Unit absorbs unavailable') end
 return absorbs[u]
end
function UnitIsUnit(a,b)
 return a==b or (selfTarget and ((a=='player' and b=='target') or (a=='target' and b=='player'))) or false
end
function UnitHasIncomingResurrection(u) return resurrections[u] end
casts={};channels={}
duration={GetRemainingDuration=function() return 1.25 end}
function UnitCastingInfo(unit)
 local name=casts[unit]
 if name then return name,name,1,0,2500,false,'cast',false end
end
function UnitChannelInfo(unit)
 local name=channels[unit]
 if name then return name,name,1,0,2500,false,false,1,false end
end
function UnitCastingDuration(unit) if casts[unit] then return duration end end
function UnitChannelDuration(unit) if channels[unit] then return duration end end
function UnitGUID(u) return u end
function GetTime() return 1 end
function UnitName(u) return u end
function UnitIsPlayer(u) return u~='targettarget' or targettargetPlayer==true end
secretClass={}
function UnitClass(u)
 if u=='target' then return 'Mage',classRestricted and secretClass or 'MAGE' end
 if u=='targettarget' then return 'Warrior','WARRIOR' end
 return 'Priest','PRIEST'
end
AnchorUtil={FlowLayoutAxis={Horizontal=0},FlowDirection={Right=1,Up=1}}
RAID_CLASS_COLORS={
 MAGE={GetRGB=function() return .25,.78,.92 end},
 PRIEST={GetRGB=function() return 1,1,1 end},
 WARRIOR={GetRGB=function() return .78,.61,.43 end},
}
C_ClassColor={GetClassColor=function(value)
 assert(value==secretClass);return RAID_CLASS_COLORS.MAGE
end}
function UnitCanAttack(a,u) return not friendlyTarget end
function UnitIsDeadOrGhost(u) return deadUnits[u] or (u=='target' and deadTarget) or false end
function UnitHealth(u) return healthValues[u] or 200 end
function UnitHealthMax(u) return healthMaximums[u] or 1000 end
function UnitPower(u) return 800 end
function UnitPowerMax(u) return 1000 end
function UnitPowerType(u) return 0,'MANA' end
function UnitReaction() return 3 end
PowerBarColor={MANA={r=.1,g=.4,b=1}}
CurveConstants={ScaleTo100=100};Enum={LuaCurveType={Step=1},StatusBarInterpolation={Immediate=0},StatusBarTimerDirection={ElapsedTime=0,RemainingTime=1}}
function CreateColor(r,g,b,a) return {GetRGBA=function() return r,g,b,a end} end
knownSpells={[1309636]=true}
C_SpellBook={IsSpellKnown=function(id) return knownSpells[id] end}
C_SpecializationInfo={GetActiveSpecGroup=function() return 1 end, GetCombatConfigIDForSpecGroup=function() return 3 end}
talentCommitted=true
C_Traits={
 GetConfigInfo=function() return {treeIDs={9}} end, GetTreeNodes=function() return {10} end,
 GetNodeInfo=function() return {entryIDsWithCommittedRanks=talentCommitted and {11} or {}, activeEntry={entryID=11,rank=1}} end,
 GetEntryInfo=function() return {definitionID=12} end, GetDefinitionInfo=function() return {spellID=1310076} end,
}
C_CurveUtil={CreateColorCurve=function()
 local curve=object();curve.points={}
 curve.AddPoint=function(self,value,color) self.points[#self.points+1]={value,color} end
 return curve
end}
function UnitHealthPercent(u,p,c)
 if c==100 then return 100*(targetPercent or .2) end
 local found
 for _,point in ipairs(c.points) do if point[1]<=(targetPercent or .2) then found=point[2] end end
 return found
end
function AbbreviateNumbers(value) return value==1000 and '1k' or tostring(value) end
function BreakUpLargeNumbers(value) return value==1250 and '1,250' or tostring(value) end
function issecretvalue(value) return value==secretClass or secretAmounts[value]==true end
''')
addon=lua.table()
lua.execute(Path('DakUnitFrames/Typography.lua').read_text(),'DakUnitFrames',addon)
lua.execute(Path('DakUnitFrames/BarChrome.lua').read_text(),'DakUnitFrames',addon)
lua.execute(Path('DakUnitFrames/AuraCooldown.lua').read_text(),'DakUnitFrames',addon)
lua.execute(Path('DakUnitFrames/ClassColors.lua').read_text(),'DakUnitFrames',addon)
lua.execute(Path('DakUnitFrames/AlignmentGrid.lua').read_text(),'DakUnitFrames',addon)
lua.execute(Path('DakUnitFrames/CastBar.lua').read_text(),'DakUnitFrames',addon)
lua.execute(Path('DakUnitFrames/DefaultLayout.lua').read_text(),'DakUnitFrames',addon)
lua.execute(Path('DakUnitFrames/ExecuteRules.lua').read_text(),'DakUnitFrames',addon)
lua.execute(Path('DakUnitFrames/HealthPrediction.lua').read_text(),'DakUnitFrames',addon)
lua.execute(Path('DakUnitFrames/IncomingResurrection.lua').read_text(),'DakUnitFrames',addon)
lua.execute(Path('DakUnitFrames/LeaderIndicator.lua').read_text(),'DakUnitFrames',addon)
lua.execute(Path('DakUnitFrames/UnitNames.lua').read_text(),'DakUnitFrames',addon)
lua.execute(r'''
local _,addon = ...
function addon.InitializeOptions() end
function addon.OptionEnabled(key) return selections and selections[key] end
function addon.SetOptionValue(key,value) selections=selections or {};selections[key]=value end
function addon.InitializeGroupRaid() end
function addon.OpenOptions() openedOptions=true end
function addon.OpenLootHistory() openedLootHistory=true end
''','DakUnitFrames',addon)
lua.execute(Path('DakUnitFrames/Core.lua').read_text(),'DakUnitFrames',addon)
lua.execute('''
local _,addon = ...
local boot
for _,o in ipairs(objects) do if o.events and o.events.PLAYER_REGEN_DISABLED then boot=o end end
assert(boot);boot.scripts.OnEvent(boot,'PLAYER_LOGIN')
assert(PlayerCastingBarFrame.parent and not PlayerCastingBarFrame.parent.shown)
assert(DakUF_player.attrs.unit=='player' and DakUF_target.attrs['*type1']=='target')
assert(DakUF_targettarget.attrs['*type2']=='togglemenu')
for _,frame in ipairs({DakUF_player,DakUF_target,DakUF_targettarget}) do
 assert(frame.cast.parent==frame and frame.cast.unit==frame.unit and not frame.cast.shown)
end
local function readoutInset(frame,label,corner)
 local anchor=assert(label.points and label.points[corner],frame.unit..' health readout has no '..corner..' anchor')
 local point,relative,relativePoint,x,y=table.unpack(anchor)
 assert(point==corner,frame.unit..' health readout is not bottom anchored at '..corner)
 if type(relative)=='number' then
  x,y=relative,relativePoint
  relative,relativePoint=label.parent,point
 end
 assert(relativePoint==corner and (relative==frame.health or relative.allPoints==frame.health),
  frame.unit..' health readout is not anchored against health bar bounds')
 assert(type(x)=='number' and (corner=='BOTTOMLEFT' and x>0 or corner=='BOTTOMRIGHT' and x<0))
 assert(type(y)=='number' and y>0)
 return x,y
end
local function checkTextLayout(frame,compact)
 local nameAnchor=frame.name.point
 assert(nameAnchor[1]==(compact and 'BOTTOMLEFT' or 'TOPLEFT') and nameAnchor[2]==frame.health)
 assert(frame.name.font[1]:lower():find('bold',1,true) and frame.hp.font[1]~=frame.name.font[1],
  frame.unit..' name has no dedicated bold face')
 assert(frame.hp.font[1]==frame.percent.font[1] and frame.hp.font[3]==frame.percent.font[3],
  frame.unit..' health numbers use different type styles')
 local _,leftY=readoutInset(frame,frame.hp,'BOTTOMLEFT')
 local amountRight,amountY=readoutInset(frame,frame.hp,'BOTTOMRIGHT')
 local percentRight,rightY=readoutInset(frame,frame.percent,'BOTTOMRIGHT')
 assert(leftY==amountY and leftY==rightY and frame.hp:IsShown() and frame.percent:IsShown(),
  frame.unit..' health numbers are missing or do not share a baseline')
 assert(amountRight<percentRight-frame.percent:GetWidth(),frame.unit..' amount can overlap percent')
 assert(frame.hp.justifyH=='LEFT' and frame.percent.justifyH=='RIGHT')
end
for _,frame in ipairs({DakUF_player,DakUF_target}) do checkTextLayout(frame) end
function checkRoundedStroke(bar,visible)
 local stroke=assert(bar.roundedOutline,'bar has no rounded outline')
 local outer,cutout
 for mask in pairs(stroke.masks) do
  if mask.allPoints==bar then outer=mask else cutout=mask end
 end
 assert(stroke.parent==bar and stroke.allPoints==bar and stroke.layer=='BACKGROUND')
 assert(outer.texture[1]:find('RoundMask.tga',1,true) and cutout.texture[1]:find('RoundMaskInverse.tga',1,true))
 assert(cutout.texture[2]=='CLAMPTOWHITE' and cutout.points.TOPLEFT[4]==1 and cutout.points.TOPLEFT[5]==-1)
 assert(bar:GetStatusBarTexture().masks[bar.mask] and bar.background.masks[bar.mask])
 assert(stroke:IsShown()==visible and stroke.textureColor[4]>0)
 if visible then
  assert(bar.mask.points.TOPLEFT[4]==1 and bar.mask.points.BOTTOMRIGHT[4]==-1)
 else
  assert(bar.mask.allPoints==bar and not next(bar.mask.points))
 end
 return stroke.textureColor
end
local function checkStroke(bar)
 return checkRoundedStroke(bar,true)
end
local units={DakUF_player,DakUF_target,DakUF_targettarget}
for _,frame in ipairs(units) do
 local steel=checkStroke(frame.health)
 assert(steel[3]>steel[1] and steel[4]<.82 and frame.health.mask and frame.cast.mask)
 if frame.power then
  local power=checkStroke(frame.power)
  assert(power[3]>power[1] and frame.power.roundedOutline~=frame.health.roundedOutline)
  assert(frame.power.point[2]==frame.health and frame.power.point[3]=='BOTTOMLEFT' and frame.power.point[5]<0)
 end
end
selections={unitFrameGoldBorder=true}
addon.ApplyOption('unitFrameGoldBorder')
for _,frame in ipairs(units) do
 local gold=checkStroke(frame.health)
 assert(gold[1]>gold[3])
 if frame.power then
  local steel=checkStroke(frame.power)
  assert(steel[3]>steel[1])
 end
end
selections.unitFrameGoldBorder=false
addon.ApplyOption('unitFrameGoldBorder')
for _,frame in ipairs(units) do
 local steel=checkStroke(frame.health)
 assert(steel[3]>steel[1])
end
selections=nil
local readOption=addon.OptionValue
local healthStyle='green'
addon.OptionValue=function(key)
 if key=='unitFrameHealthStyle' then return healthStyle end
 if readOption then return readOption(key) end
end
local outlines={}
for _,frame in ipairs(units) do outlines[frame]=frame.health.roundedOutline end
addon.ApplyOption('unitFrameHealthStyle')
for _,frame in ipairs(units) do
 local fill=frame.health:GetStatusBarTexture()
 assert(fill.texture[1]:find('HealthGradient.tga',1,true) and fill.masks[frame.health.mask])
 assert(frame.health.roundedOutline==outlines[frame] and frame.health.color[1]==1 and frame.health.color[2]==1)
end
healthStyle='class'
targettargetPlayer=true
addon.ApplyOption('unitFrameHealthStyle')
for _,frame in ipairs(units) do
 local fill=frame.health:GetStatusBarTexture()
 assert(fill.texture[1]:find('WHITE8X8',1,true) and fill.masks[frame.health.mask])
 assert(frame.health.roundedOutline==outlines[frame])
end
assert(DakUF_targettarget.health.color[1]==.78 and DakUF_targettarget.health.color[2]==.61)
targettargetPlayer=nil
addon.OptionValue=readOption
addon.ApplyOption('unitFrameHealthStyle')
for _,frame in ipairs({DakUF_player,DakUF_target}) do
 local previous=DakUnitFramesDB.sizes[frame.unit]
 DakUnitFramesDB.sizes[frame.unit]={140,16,4}
 addon.ApplyFrameDimensions(frame.unit)
 checkTextLayout(frame,true)
 assert(checkStroke(frame.health)[4]>0 and checkStroke(frame.power)[4]>0)
 if frame==DakUF_target then
  assert(frame.auras.point[5]>3 and not frame.executeLabel:IsShown())
  DakUnitFramesDB.sizes[frame.unit]={140,34,4}
  addon.ApplyFrameDimensions(frame.unit)
  checkTextLayout(frame)
  assert(frame.auras.point[5]==3 and not frame.executeLabel:IsShown())
 end
 DakUnitFramesDB.sizes[frame.unit]=previous
 addon.ApplyFrameDimensions(frame.unit)
 checkTextLayout(frame)
end
assert(DakUF_target.auras.point[5]==3 and DakUF_target.executeLabel:IsShown())
casts.player='Mind Blast'
DakUF_player.cast.scripts.OnEvent(DakUF_player.cast,'UNIT_SPELLCAST_START','player')
assert(DakUF_player.cast.shown and DakUF_player.cast.spell.text=='Mind Blast' and DakUF_player.cast.direction==0)
casts.player=nil
DakUF_player.cast.scripts.OnEvent(DakUF_player.cast,'UNIT_SPELLCAST_STOP','player')
assert(not DakUF_player.cast.shown)
do
 local oldChannel,oldDuration=UnitChannelInfo,UnitChannelDuration
 local start,finish,id=0,3000,1
 function UnitChannelInfo() return 'Mind Flay',nil,1,start,finish,false,false,15407,false,nil,id end
 function UnitChannelDuration() return duration end
 local cast=DakUF_player.cast
 cast.scripts.OnEvent(cast,'UNIT_SPELLCAST_CHANNEL_START','player')
 assert(cast.ticks[2].shown)
 finish=2000
 cast.scripts.OnEvent(cast,'UNIT_SPELLCAST_CHANNEL_UPDATE','player')
 assert(cast.ticks[1].shown and not cast.ticks[2].shown)
 start,finish,id=2000,4000,2
 cast.scripts.OnEvent(cast,'UNIT_SPELLCAST_CHANNEL_START','player')
 assert(cast.ticks[2].shown,'fresh channel inherited removed tick from previous shortened channel')
 UnitChannelInfo,UnitChannelDuration=oldChannel,oldDuration
 cast.scripts.OnEvent(cast,'UNIT_SPELLCAST_CHANNEL_STOP','player')
end
channels.target='Drain Life'
DakUF_target.cast.scripts.OnEvent(DakUF_target.cast,'PLAYER_TARGET_CHANGED')
assert(DakUF_target.cast.shown and DakUF_target.cast.spell.text=='Drain Life' and DakUF_target.cast.direction==1)
channels.target=nil
casts.targettarget='Frostbolt'
for _,o in ipairs(objects) do
 if o.scripts.OnUpdate and not o.unit then o.scripts.OnUpdate(o,.2) end
end
assert(DakUF_targettarget.cast.shown and DakUF_targettarget.cast.spell.text=='Frostbolt')
casts.targettarget=nil
DakUF_targettarget.cast.scripts.OnEvent(DakUF_targettarget.cast,'UNIT_TARGET','target')
assert(not DakUF_targettarget.cast.shown)
assert(DakUF_target.health.value==200)
assert(DakUF_target.health.color[2]==.78 and DakUF_player.health.color[1]==1)
assert(DakUF_targettarget.health.color[1]==.898039) -- NPC reaction, despite WARRIOR UnitClass.
classRestricted=true
DakUF_target.scripts.OnEvent(DakUF_target,'UNIT_HEALTH','target')
assert(DakUF_target.health.color[2]==.78)
classRestricted=false
assert(not DakUFAlignmentGrid.shown)
local auras=DakUF_target.auras
assert(auras.point[1]=='BOTTOMLEFT' and auras.point[2]==DakUF_target.health and auras.point[5]==3)
local personal,buffs=auras.groups.personal,auras.groups.buffs
assert(personal.filter=='HARMFUL|PLAYER')
assert(buffs.filter=='HELPFUL' and buffs.options.layout.forceNewLine)
assert(personal.options.layout.layoutIndex<buffs.options.layout.layoutIndex)
local debuff=personal.buttons[1]
local buff=buffs.buttons[1]
local swipe=assert(debuff.durationCooldown)
assert(swipe.drawSwipe and swipe.drawEdge and buff.durationCooldown.drawSwipe)
assert(debuff.durationLabel.parent~=debuff and debuff.durationLabel.parent==debuff.applicationLabel.parent)
selections={hideTargetAuraSwipe=true}
addon.ApplyOption('hideTargetAuraSwipe')
assert(not swipe.drawSwipe and not swipe.drawEdge and not buff.durationCooldown.drawSwipe)
selections.hideTargetAuraSwipe=false
addon.ApplyOption('hideTargetAuraSwipe')
assert(swipe.drawSwipe and swipe.drawEdge and debuff.durationCooldown==swipe)
assert(DakUF_target.name.point[1]=='TOPLEFT' and DakUF_player.name.point[1]=='TOPLEFT')
assert(DakUF_target.executeTick.shown and DakUF_target.execute.alpha==1)
targetPercent=.21
DakUF_target.scripts.OnEvent(DakUF_target,'UNIT_HEALTH','target')
assert(DakUF_target.executeTick.shown and DakUF_target.execute.alpha==0)
targetPercent=.15
friendlyTarget=true
DakUF_target.scripts.OnEvent(DakUF_target,'UNIT_HEALTH','target')
assert(not DakUF_target.executeTick.shown and DakUF_target.execute.alpha==0)
friendlyTarget=false
talentCommitted=false
local traitWatcher
for _,o in ipairs(objects) do if o.events and o.events.TRAIT_CONFIG_UPDATED then traitWatcher=o;break end end
traitWatcher.scripts.OnEvent()
DakUF_target.scripts.OnEvent(DakUF_target,'UNIT_HEALTH','target')
assert(not DakUF_target.executeTick.shown) -- staged talent does not enable marker
talentCommitted=true
traitWatcher.scripts.OnEvent()
DakUF_target.scripts.OnEvent(DakUF_target,'UNIT_HEALTH','target')
assert(DakUF_target.executeTick.shown and DakUF_target.execute.alpha==1)
selections={abbreviatedHealth=true}
DakUF_target.scripts.OnEvent(DakUF_target,'UNIT_HEALTH','target')
assert(DakUF_target.hp.text=='200 / 1k')
SlashCmdList.DAKUNITFRAMES('options')
assert(openedOptions)
assert(DakUF_target.health.w==280 and DakUF_target.health.h==130 and DakUF_target.power.h==15)
local function findGrip(anchor)
 for _,o in ipairs(objects) do
  if o.scripts.OnDragStart and o.point and o.point[2]==anchor then return o end
 end
end
local gear=DakUFMoveButton
gear.scripts.OnMouseDown(gear)
gear.scripts.OnClick(gear)
assert(not watched[DakUF_target])
assert(DakUF_player.cast.preview and DakUF_target.cast.shown and DakUF_targettarget.cast.shown)
assert(DakUFAlignmentGrid.shown)
local mover
for _,o in ipairs(objects) do
 if o.scripts.OnDragStart and o.kind=='Frame' and o.parent==UIParent then mover=o;break end
end
assert(mover)
cursorX,cursorY=400,320
mover.scripts.OnDragStart(mover)
cursorX,cursorY=415.2,297.6
mover.scripts.OnUpdate(mover)
assert(DakUnitFramesDB.positions.player[1]==16 and DakUnitFramesDB.positions.player[2]==-32)
shiftDown=true
mover.scripts.OnUpdate(mover)
assert(math.abs(DakUnitFramesDB.positions.player[1]-19)<.01)
assert(math.abs(DakUnitFramesDB.positions.player[2]+28)<.01)
shiftDown=false
mover.scripts.OnDragStop(mover)
local healthGrip=findGrip(DakUF_target.health)
local powerGrip=findGrip(DakUF_target.power)
assert(healthGrip and powerGrip)
cursorX,cursorY=400,320
healthGrip.scripts.OnDragStart(healthGrip)
cursorX,cursorY=336,368
healthGrip.scripts.OnUpdate(healthGrip)
healthGrip.scripts.OnDragStop(healthGrip)
assert(DakUF_target.health.w==200 and DakUF_target.health.h==70 and DakUF_target.power.h==15)
assert(DakUF_target.power.w==200 and DakUF_target.h==88)
assert(DakUF_target.auras.groups.personal.cap==7 and DakUF_target.auras.groups.buffs.cap==7)
assert(DakUF_target.executeTick.point[4]==40)
powerGrip.scripts.OnDragStart(powerGrip)
cursorY=360
powerGrip.scripts.OnUpdate(powerGrip)
powerGrip.scripts.OnDragStop(powerGrip)
assert(DakUF_target.power.h==25 and DakUF_target.health.h==70 and DakUF_target.h==98)
assert(DakUnitFramesDB.sizes.target[3]==25)
local function matchButton(caption)
 for _,o in ipairs(objects) do if o.text==caption and o.scripts.OnClick then return o end end
end
local matchTarget=assert(matchButton('Match Target'))
matchTarget.scripts.OnClick(matchTarget)
assert(DakUF_player.health.w==200 and DakUF_player.health.h==70 and DakUF_player.power.h==25)
cursorX,cursorY=400,320
healthGrip.scripts.OnDragStart(healthGrip)
cursorX,cursorY=404,317.6
healthGrip.scripts.OnUpdate(healthGrip)
assert(DakUF_target.health.w==200 and DakUF_target.health.h==70)
shiftDown=true
healthGrip.scripts.OnUpdate(healthGrip)
assert(DakUF_target.health.w==205 and DakUF_target.health.h==73)
shiftDown=false
healthGrip.scripts.OnDragStop(healthGrip)
local matchPlayer=assert(matchButton('Match Player'))
matchPlayer.scripts.OnClick(matchPlayer)
assert(DakUF_target.health.w==200 and DakUF_target.health.h==70 and DakUF_target.power.h==25)
gear.scripts.OnMouseDown(gear)
gear.scripts.OnDragStart(gear)
cursorX,cursorY=400,400
gear.scripts.OnUpdate(gear)
gear.scripts.OnDragStop(gear)
gear.scripts.OnClick(gear)
assert(not watched[DakUF_target] and math.abs(DakUnitFramesDB.minimapAngle-math.pi/2)<.0001)
local iconPointY=gear.point[5]
cursorX,cursorY=400,320
healthGrip.scripts.OnDragStart(healthGrip)
combat=true
SlashCmdList.DAKUNITFRAMES('reset');assert(not watched[DakUF_target])
boot.scripts.OnEvent(boot,'PLAYER_REGEN_DISABLED')
assert(not healthGrip.scripts.OnUpdate and not DakUFAlignmentGrid.shown)
assert(not DakUF_target.cast.preview and not DakUF_target.cast.shown)
combat=false;boot.scripts.OnEvent(boot,'PLAYER_REGEN_ENABLED');assert(watched[DakUF_target])
boot.scripts.OnEvent(boot,'PLAYER_LOGIN')
assert(DakUFMoveButton.point[5]==iconPointY)
assert(DakUF_target.health.w==200 and DakUF_target.health.h==70 and DakUF_target.power.h==25)
SlashCmdList.DAKUNITFRAMES('reset')
assert(next(DakUnitFramesDB.positions)==nil and next(DakUnitFramesDB.sizes)==nil)
assert(DakUF_target.health.w==280 and DakUF_target.health.h==130 and DakUF_target.power.h==15)
UIParent:SetSize(1025,576)
UIParent.scripts.OnSizeChanged(UIParent)
assert(DakUF_target.health.w==210 and DakUF_target.health.h==98)
assert(DakUF_target.point[4]==53 and DakUF_target.point[5]==-131)
SlashCmdList.DAKUNITFRAMES('blizzard');assert(DakUnitFramesDB.showBlizzard)
''','DakUnitFrames',addon)
lua.execute('''
local _,addon=...
for index,frame in ipairs({DakUF_player,DakUF_target,DakUF_targettarget}) do
 local bar=frame.health.incomingHealBar
 assert(bar.parent.clipsChildren and bar.parent.parent==frame.health)
 assert(bar.point[2]==frame.health:GetStatusBarTexture() and bar.point[3]=='RIGHT')
 assert(frame.unitEvents.UNIT_HEAL_PREDICTION[1]==frame.unit)
 assert(bar.w==frame.health.w and bar.h==frame.health.h)
 assert(not bar.shown)
 incomingHeals[frame.unit]=index*100
 frame.scripts.OnEvent(frame,'UNIT_HEAL_PREDICTION',frame.unit)
 assert(bar.shown and bar.value==index*100 and bar.maxValue==1000)
end

local target=DakUF_target
local bar=target.health.incomingHealBar
function GameTooltip:IsOwned(owner) return self.owner==owner end
GameTooltip:Show()
GameTooltip.owner=UIParent
target.scripts.OnLeave(target)
assert(GameTooltip.shown,'leaving a unit frame dismissed another owner’s tooltip')
GameTooltip.owner=target
target.scripts.OnLeave(target)
assert(not GameTooltip.shown,'unit tooltip survived leaving its owner')
GameTooltip.owner=nil
healthMaximums.target=1400
target.scripts.OnEvent(target,'UNIT_MAXHEALTH','target')
assert(bar.shown and bar.maxValue==1400)
local function refuseNumericOperation() error('Restricted prediction values reached Lua math') end
local secretMeta={__lt=refuseNumericOperation,__le=refuseNumericOperation,__add=refuseNumericOperation,__div=refuseNumericOperation}
local secretAmount=setmetatable({},secretMeta)
local secretMaximum=setmetatable({},secretMeta)
secretAmounts[secretAmount]=true
secretAmounts[secretMaximum]=true
incomingHeals.target=secretAmount
healthMaximums.target=secretMaximum
target.scripts.OnEvent(target,'UNIT_HEAL_PREDICTION','target')
assert(bar.shown and rawequal(bar.value,secretAmount) and rawequal(bar.maxValue,secretMaximum))
healthMaximums.target=nil
incomingHeals.target=0
target.scripts.OnEvent(target,'UNIT_HEAL_PREDICTION','target')
assert(not bar.shown)
incomingHeals.target=200
unavailablePredictionUnit='target'
target.scripts.OnEvent(target,'UNIT_HEAL_PREDICTION','target')
assert(not bar.shown)
unavailablePredictionUnit=nil
target.scripts.OnEvent(target,'PLAYER_TARGET_CHANGED')
assert(bar.shown and bar.value==200)
deadTarget=true
target.scripts.OnEvent(target,'UNIT_HEALTH','target')
assert(not bar.shown)
deadTarget=false
target.scripts.OnEvent(target,'UNIT_HEALTH','target')
assert(bar.shown)
absentUnits.target=true
target.scripts.OnEvent(target,'PLAYER_TARGET_CHANGED')
assert(not bar.shown)
absentUnits.target=false
target.scripts.OnEvent(target,'PLAYER_TARGET_CHANGED')
assert(bar.shown)
incomingHeals.targettarget=nil
DakUF_targettarget.scripts.OnUpdate(DakUF_targettarget,.2)
assert(not DakUF_targettarget.health.incomingHealBar.shown)
selections={hideUnitHealPrediction=true}
addon.ApplyOption('hideUnitHealPrediction')
assert(not bar.shown and not DakUF_player.health.incomingHealBar.shown)
selections={}
addon.ApplyOption('hideUnitHealPrediction')
assert(bar.shown and DakUF_player.health.incomingHealBar.shown)

local player=DakUF_player
local playerAbsorb=assert(player.health.absorbPredictionBar,'player frame must render absorbs')
local absorb=assert(target.health.absorbPredictionBar,'target frame must render absorbs')
local resurrection=assert(target.health.incomingResurrection)
local playerBadge=assert(player.health.absorbPredictionBadge)
local targetBadge=assert(target.health.absorbPredictionBadge)
local function assertShield(frame,amount)
 local parent=frame.health
 assert(parent.absorbPredictionBadge:IsShown())
 assert(parent.absorbPredictionText.text=='Shield '..amount)
 assert(frame.name:GetWidth()+parent.absorbPredictionBadge:GetWidth()<parent:GetWidth()-12,
  'shield badge must reserve separate space from the unit name')
end
local function assertNoShield(frame)
 assert(not frame.health.absorbPredictionBadge:IsShown())
 assert(frame.name:GetWidth()==frame.health:GetWidth()-12,'hiding a shield should restore the unit name width')
end
local function registeredFor(frame,unit)
 for _,registered in ipairs(frame.unitEvents.UNIT_ABSORB_AMOUNT_CHANGED or {}) do
  if registered==unit then return true end
 end
end
assert(not player.health.incomingResurrection and not DakUF_targettarget.health.absorbPredictionBar)
assert(not playerAbsorb.shown and not absorb.shown and not resurrection.shown)
assertNoShield(player)
assertNoShield(target)
assert(registeredFor(player,'player') and registeredFor(player,'target'))
assert(registeredFor(target,'target') and registeredFor(target,'player'))
assert(not DakUF_targettarget.unitEvents.UNIT_ABSORB_AMOUNT_CHANGED)
assert(playerAbsorb.color[3]>playerAbsorb.color[2] and absorb.color[3]>absorb.color[2])
assert(playerAbsorb.mouseEnabled==false and absorb.mouseEnabled==false)
healthValues.player=1000
healthValues.target=1000
absorbs.player=260
absorbs.target=120
player.scripts.OnEvent(player,'UNIT_HEALTH','player')
target.scripts.OnEvent(target,'UNIT_HEALTH','target')
assert(player.health.value==1000 and playerAbsorb.shown and playerAbsorb.reverseFill
 and playerAbsorb.value==260 and playerAbsorb.maxValue==1000)
assert(target.health.value==1000 and absorb.shown and absorb.reverseFill and absorb.value==120 and absorb.maxValue==1000)
assertShield(player,'260')
assertShield(target,'120')
local playerCrown=assert(player.leaderIcon)
assert(playerCrown.atlas=='UI-HUD-UnitFrame-Player-Group-LeaderIcon')
assert(playerCrown.point[1]=='TOPLEFT' and playerCrown.point[2].parent==player.health)
assert(playerCrown.point[3]=='TOPLEFT' and playerCrown.point[4]==6 and playerCrown.point[5]==-3)
assert(not playerCrown.shown and not target.leaderIcon and not DakUF_targettarget.leaderIcon)
assert(player.events.PARTY_LEADER_CHANGED and player.events.GROUP_ROSTER_UPDATE)
local regularNameWidth=player.name:GetWidth()
grouped,playerIsLeader=true,true
player.scripts.OnEvent(player,'PARTY_LEADER_CHANGED')
assert(playerCrown.shown and player.name.point[4]==22 and player.name:GetWidth()==regularNameWidth-16)
local levels={player=59,target=61}
function UnitLevel(u) return levels[u] end
selections.showUnitLevels=true
addon.ApplyOption('showUnitLevels')
assert(player.levelText.shown and player.levelText.text=='59' and target.levelText.text=='61')
assert(not DakUF_targettarget.levelText and player.unitEvents.UNIT_LEVEL and target.unitEvents.UNIT_LEVEL)
assert(player.levelText.point[1]=='TOPRIGHT' and player.levelText.point[4]==-6)
assert(playerBadge.point[4]+5<=player.levelText.point[4]-player.levelText:GetWidth())
assert(player.name:GetWidth()+playerBadge:GetWidth()+player.health.levelInset+16+12<=player.health:GetWidth())
local savedSize=DakUnitFramesDB.sizes.player
player.name:SetText('A Very Long Character Surname')
for _,height in ipairs({16,30,34,44,60}) do
 DakUnitFramesDB.sizes.player={140,height,10}
 addon.ApplyFrameDimensions('player')
 player.health.UpdateAbsorbPredictionText(1250)
 assert(player.health.absorbPredictionText.text=='1,250')
 player.health.UpdateAbsorbPredictionText(123456789)
 assert(player.health.absorbPredictionText.text=='123.5M')
 assert(player.name:GetWidth()+playerBadge:GetWidth()+5+player.health.levelInset+(height<34 and 0 or 16)+12<=140)
 assert(playerBadge.point[4]+5<=player.levelText.point[4]-player.levelText:GetWidth())
 assert(playerBadge.point[1]==player.levelText.point[1])
 if height==34 or height==44 or height==16 then
  assert(playerAbsorb.point[1]=='BOTTOMRIGHT' and playerAbsorb:GetHeight()==2)
 end
end
DakUnitFramesDB.sizes.player=savedSize
addon.ApplyFrameDimensions('player')
player.health.UpdateAbsorbPredictionText(260)
assertShield(player,'260')
levels.player=60
player.scripts.OnEvent(player,'PLAYER_LEVEL_UP',60)
assert(player.levelText.text=='60')
levels.target=-1
target.scripts.OnEvent(target,'PLAYER_TARGET_CHANGED')
assert(target.levelText.text=='??')
levels.target=0
target.scripts.OnEvent(target,'UNIT_LEVEL','target')
assert(target.levelText.text=='')
levels.target=60
target.scripts.OnEvent(target,'UNIT_LEVEL','target')
assert(target.levelText.text=='60')
absentUnits.target=true
target.scripts.OnEvent(target,'PLAYER_TARGET_CHANGED')
assert(target.levelText.text=='')
absentUnits.target=false
target.scripts.OnEvent(target,'PLAYER_TARGET_CHANGED')
selections.showUnitLevels=false
addon.ApplyOption('showUnitLevels')
assert(not player.levelText.shown and playerBadge.point[4]==-6 and player.name:GetWidth()==regularNameWidth-16)
assertShield(player,'260')
playerIsLeader=false
player.scripts.OnEvent(player,'PARTY_LEADER_CHANGED')
assert(not playerCrown.shown and player.name.point[4]==6 and player.name:GetWidth()==regularNameWidth)
playerIsLeader=true
player.scripts.OnEvent(player,'GROUP_ROSTER_UPDATE')
assert(playerCrown.shown)
grouped,playerIsLeader=false,true
player.scripts.OnEvent(player,'GROUP_ROSTER_UPDATE')
assert(not playerCrown.shown and player.name:GetWidth()==regularNameWidth)
assert(playerBadge.point[5]<=0 and targetBadge.point[5]<=0)
assert(playerAbsorb:GetHeight()>=6 and absorb:GetHeight()>=6)
healthValues.player=545
absorbs.player=210
player.scripts.OnEvent(player,'UNIT_HEALTH','player')
assert(player.health.value==545 and playerAbsorb.shown and playerAbsorb.value==210)
assertShield(player,'210')
absorbs.player=175
player.scripts.OnEvent(player,'UNIT_ABSORB_AMOUNT_CHANGED','player')
assert(playerAbsorb.shown and playerAbsorb.value==175 and absorb.value==120)
assertShield(player,'175')
local opaqueUnit={}
secretAmounts[opaqueUnit]=true
healthValues.target=700
target.scripts.OnEvent(target,'UNIT_HEALTH',opaqueUnit)
assert(target.health.value==700,'scoped health refresh dropped an opaque event token')
absorbs.target=77
target.scripts.OnEvent(target,'UNIT_ABSORB_AMOUNT_CHANGED',opaqueUnit)
assert(absorb.value==77,'scoped shield refresh dropped an opaque event token')
healthValues.target=690
absorbs.target=40
target.scripts.OnEvent(target,'UNIT_HEALTH','target')
assert(target.health.value==690 and absorb.shown and absorb.value==40 and playerAbsorb.value==175)
assertShield(target,'40')
absorbs.target=1250
target.scripts.OnEvent(target,'UNIT_ABSORB_AMOUNT_CHANGED','target')
assert(absorb.value==1250)
assertShield(target,'1,250')

absorbs.player,absorbs.target=310,310
player.scripts.OnEvent(player,'UNIT_ABSORB_AMOUNT_CHANGED','target')
target.scripts.OnEvent(target,'UNIT_ABSORB_AMOUNT_CHANGED','player')
assert(playerAbsorb.value==175 and absorb.value==1250,'unrelated unit events must not update the other frame')
selfTarget=true
player.scripts.OnEvent(player,'UNIT_ABSORB_AMOUNT_CHANGED','target')
target.scripts.OnEvent(target,'UNIT_ABSORB_AMOUNT_CHANGED','player')
assert(playerAbsorb.value==310 and absorb.value==310)
assertShield(player,'310')
assertShield(target,'310')
selfTarget=false
absorbs.target=40
target.scripts.OnEvent(target,'UNIT_ABSORB_AMOUNT_CHANGED','target')

DakUnitFramesDB.sizes.player={190,30,15}
DakUnitFramesDB.sizes.target={190,30,15}
addon.ApplyFrameDimensions('player')
addon.ApplyFrameDimensions('target')
assert(bar:GetWidth()==190 and absorb:GetWidth()<190 and resurrection:GetWidth()==26)
assert(playerAbsorb:GetWidth()==absorb:GetWidth() and playerAbsorb:GetHeight()==absorb:GetHeight())
assert(playerBadge.point[5]>0 and targetBadge.point[5]>0,'compact badges must clear the health readout')
assert(target.auras.point[5]>=targetBadge.point[5]+targetBadge:GetHeight(),'target auras overlap the compact shield badge')
assertShield(player,'310')
assertShield(target,'40')
selections.showUnitLevels=true
addon.ApplyOption('showUnitLevels')
assert(target.levelText.point[1]=='BOTTOMRIGHT' and target.levelText.point[5]==target.name.point[5])
assert(targetBadge.point[4]<target.levelText.point[4]-target.levelText:GetWidth())
selections.showUnitLevels=false
addon.ApplyOption('showUnitLevels')
local groupHealth=CreateFrame('StatusBar')
groupHealth:SetSize(190,30)
addon.InitializeAbsorbPrediction(groupHealth)
assert(groupHealth.absorbPredictionBar:GetHeight()<=4)
assert(absorb:GetHeight()>groupHealth.absorbPredictionBar:GetHeight())
assert(not groupHealth.absorbPredictionBadge and not groupHealth.absorbPredictionText)

absorbs.player=0
player.scripts.OnEvent(player,'UNIT_ABSORB_AMOUNT_CHANGED','player')
assert(not playerAbsorb.shown)
assertNoShield(player)
absorbs.player=175
unavailableAbsorbUnit='player'
player.scripts.OnEvent(player,'UNIT_ABSORB_AMOUNT_CHANGED','player')
assert(not playerAbsorb.shown and absorb.shown)
assertNoShield(player)
assertShield(target,'40')
unavailableAbsorbUnit=nil
player.scripts.OnEvent(player,'UNIT_ABSORB_AMOUNT_CHANGED','player')
assert(playerAbsorb.shown)
deadUnits.player=true
player.scripts.OnEvent(player,'UNIT_HEALTH','player')
assert(not playerAbsorb.shown and absorb.shown)
assertNoShield(player)
deadUnits.player=false
player.scripts.OnEvent(player,'UNIT_HEALTH','player')
assert(playerAbsorb.shown)

deadTarget=true
resurrections.target=true
target.scripts.OnEvent(target,'UNIT_HEALTH','target')
assert(resurrection.shown and not absorb.shown)
assertNoShield(target)
resurrections.target=false
target.scripts.OnEvent(target,'INCOMING_RESURRECT_CHANGED','raid1')
assert(not resurrection.shown)
resurrections.target=true
target.scripts.OnEvent(target,'INCOMING_RESURRECT_CHANGED','target')
assert(resurrection.shown)
absentUnits.target=true
target.scripts.OnEvent(target,'PLAYER_TARGET_CHANGED')
assert(not resurrection.shown and not absorb.shown)
assertNoShield(target)
absentUnits.target=false
target.scripts.OnEvent(target,'PLAYER_TARGET_CHANGED')
assert(resurrection.shown)
selections.hideIncomingResurrection=true
addon.ApplyOption('hideIncomingResurrection')
assert(not resurrection.shown)
deadTarget=false
target.scripts.OnEvent(target,'UNIT_HEALTH','target')
assert(absorb.shown)
selections.hideUnitAbsorbPrediction=true
addon.ApplyOption('hideUnitAbsorbPrediction')
assert(not absorb.shown and not playerAbsorb.shown)
assertNoShield(player)
assertNoShield(target)
selections.hideUnitAbsorbPrediction=false
addon.ApplyOption('hideUnitAbsorbPrediction')
assert(absorb.shown and playerAbsorb.shown)
assertShield(player,'175')
assertShield(target,'40')
absorbs.player=secretAmount
healthMaximums.player=secretMaximum
player.scripts.OnEvent(player,'UNIT_ABSORB_AMOUNT_CHANGED','player')
assert(playerAbsorb.shown and rawequal(playerAbsorb.value,secretAmount)
 and rawequal(playerAbsorb.maxValue,secretMaximum))
assertNoShield(player)
healthMaximums.player=nil
absorbs.player=nil
player.scripts.OnEvent(player,'UNIT_ABSORB_AMOUNT_CHANGED','player')
assert(not playerAbsorb.shown)
assertNoShield(player)
local getAbsorbs=UnitGetTotalAbsorbs
UnitGetTotalAbsorbs=nil
local unsupported=CreateFrame('StatusBar')
addon.InitializeAbsorbPrediction(unsupported)
assert(not unsupported.absorbPredictionBar)
assert(not unsupported.absorbPredictionBadge and not unsupported.absorbPredictionText)
UnitGetTotalAbsorbs=getAbsorbs
combat=true
SlashCmdList.DAKUNITFRAMES('LOOT')
assert(openedLootHistory)
combat=false
''','DakUnitFrames',addon)
settings=lua.table()
lua.execute(Path('DakUnitFrames/Options.lua').read_text(),'DakUnitFrames',settings)
lua.execute('''
local addon,settings=...
DakUnitFramesDB.options={castBarStandalonePlayer=true}
addon.OptionValue=settings.OptionValue
addon.OptionEnabled=settings.OptionEnabled
addon.SetOptionValue=settings.SetOptionValue
assert(addon.OptionEnabled('showUnitLevels'))
assert(addon.OptionValue('castBarBorderStyle')=='slate','Cast Styling does not default to slate')
addon.RefreshCastBars()
local standalone
for _,widget in ipairs(objects) do
 if widget.id=='standalonePlayer' then standalone=widget;break end
end
local castBars={DakUF_player.cast,DakUF_target.cast,DakUF_targettarget.cast,assert(standalone)}
local attached=DakUF_player.cast
local function checkPlayerCastAlignment(bar)
 if bar==standalone and addon.OptionEnabled('castBarStandaloneOutsideIcon') then
  local point=bar.iconFrame.points.RIGHT
  assert(point[2]==bar and point[3]=='LEFT' and point[4]==-4 and point[5]==0)
  assert(not bar.iconFrame.points.LEFT and not bar.clipIcon and bar.contentIconSpace==0)
 else
  assert(bar.iconFrame.points.LEFT[2]==2 and not bar.iconFrame.points.RIGHT)
 end
 assert(bar.spell.justifyH=='CENTER' and bar.spell.points.LEFT[2]==-bar.spell.points.RIGHT[2])
end
checkPlayerCastAlignment(attached)
checkPlayerCastAlignment(standalone)
assert(addon.OptionEnabled('castBarStandaloneOutsideIcon') and addon.OptionEnabled('showGroupReadyCheck'))
addon.SetOptionValue('castBarStandaloneOutsideIcon',false)
addon.ApplyOption('castBarStandaloneOutsideIcon')
checkPlayerCastAlignment(standalone)
assert(standalone.clipIcon and standalone.icon.masks[standalone.mask])
addon.SetOptionValue('castBarStandaloneOutsideIcon',true)
addon.ApplyOption('castBarStandaloneOutsideIcon')
checkPlayerCastAlignment(standalone)
assert(not standalone.icon.masks[standalone.mask])
addon.SetOptionValue('castBarIconSide','right')
addon.ApplyOption('castBarIconSide')
checkPlayerCastAlignment(attached)
checkPlayerCastAlignment(standalone)
for _,bar in ipairs({DakUF_target.cast,DakUF_targettarget.cast}) do
 assert(bar.iconFrame.points.RIGHT[2]==-2 and bar.spell.justifyH=='LEFT')
end
addon.SetOptionValue('castBarIconSide',nil)
addon.ApplyOption('castBarIconSide')

-- A compact bar uses the available text space rather than centering through its timer.
DakUnitFramesDB.options.standalonePlayerCastWidth=70
addon.RefreshCastBars()
assert(standalone.spell.justifyH=='CENTER'
    and standalone.spell.points.LEFT[2]<-standalone.spell.points.RIGHT[2]
    and standalone.spell.points.LEFT[2]-standalone.spell.points.RIGHT[2]<70)
DakUnitFramesDB.options.standalonePlayerCastWidth=nil
addon.RefreshCastBars()
checkPlayerCastAlignment(standalone)

local playerWidth,playerHeight=DakUF_player:GetSize()
DakUF_player:SetSize(300,playerHeight)
DakUnitFramesDB.options.castBarIconSize=40
DakUnitFramesDB.options.castBarFontSize=24
DakUnitFramesDB.options.castBarTimePrecision=2
addon.RefreshCastBars()
checkPlayerCastAlignment(attached)
DakUF_player:SetSize(140,playerHeight)
assert(attached.spell.justifyH=='CENTER'
    and attached.spell.points.LEFT[2]<-attached.spell.points.RIGHT[2]
    and attached.spell.points.LEFT[2]-attached.spell.points.RIGHT[2]<140)
DakUF_player:SetSize(300,playerHeight)
checkPlayerCastAlignment(attached)
DakUF_player:SetSize(playerWidth,playerHeight)
DakUnitFramesDB.options.castBarIconSize=nil
DakUnitFramesDB.options.castBarFontSize=nil
DakUnitFramesDB.options.castBarTimePrecision=nil
addon.RefreshCastBars()

local unitEdge=DakUF_player.health.roundedOutline.textureColor
local strokes={}
local function assertBorder(visible,color)
 for index,bar in ipairs(castBars) do
  local stroke=assert(bar.roundedOutline,'cast bar has no rounded outline')
  assert(stroke==strokes[index] or not strokes[index],'cast bar outline was recreated')
  strokes[index]=stroke
  local actual=checkRoundedStroke(bar,visible)
  assert(bar.iconFrame:GetFrameLevel()>bar:GetFrameLevel() and bar.iconFrame.mouseEnabled==false)
  if bar==standalone then
   assert(not (bar.icon.masks and bar.icon.masks[bar.mask]))
   assert(not (bar.iconEdge.masks and bar.iconEdge.masks[bar.mask]))
  else
   assert(bar.icon.masks[bar.mask] and bar.iconEdge.masks[bar.mask])
  end
  if color then
   for channel,value in ipairs(color) do assert(math.abs(actual[channel]-value)<.0001) end
  end
 end
end
local function setStyle(value)
 addon.SetOptionValue('castBarBorderStyle',value)
 addon.ApplyOption('castBarBorderStyle')
end
assertBorder(true,unitEdge)
setStyle('gold')
assertBorder(true,{.86,.68,.35,1})
setStyle('none')
assertBorder(false)
addon.RefreshCastBars()
assertBorder(false)
setStyle(nil)
assertBorder(true,unitEdge)
DakUnitFramesDB.options.castBarGoldBorder=true
addon.InitializeStandalonePlayerCastBar(function() error('existing standalone bar was recreated') end,nil,DakUF_player)
assert(DakUnitFramesDB.options.castBarBorderStyle=='gold')
assertBorder(true,{.86,.68,.35,1})
DakUnitFramesDB.options.playerCastWidth=570
DakUnitFramesDB.options.playerCastHeight=40
DakUnitFramesDB.options.standalonePlayerCastWidth=420
DakUnitFramesDB.options.standalonePlayerCastHeight=30
DakUnitFramesDB.castPositions={player={-330,-210}}
addon.RefreshCastBars()
assert(attached.points.TOPLEFT[2]==DakUF_player and attached.points.TOPLEFT[3]=='BOTTOMLEFT')
assert(attached.points.TOPRIGHT[2]==DakUF_player and attached.points.TOPRIGHT[3]=='BOTTOMRIGHT')
assert(attached:GetHeight()==12 and standalone:GetWidth()==420 and standalone:GetHeight()==30)
attached:SetPreview(true)
assert(attached.editOverlay and not attached.editOverlay.grip)
checkPlayerCastAlignment(attached)
standalone:SetPreview(true)
checkPlayerCastAlignment(standalone)
assert(standalone.iconFrame:IsShown())
function GetNetStats() return 0,0,75,90 end
addon.SetOptionValue('castBarMindFlayLatency',true)
addon.ApplyOption('castBarMindFlayLatency')
assert(standalone.flayLatency.caption.point[2]==standalone.iconFrame)
addon.SetOptionValue('castBarHideIcon',true)
addon.ApplyOption('castBarHideIcon')
assert(not standalone.iconFrame:IsShown() and standalone.flayLatency.caption.point[2]==standalone)
addon.SetOptionValue('castBarHideIcon',false)
addon.SetOptionValue('castBarMindFlayLatency',false)
addon.ApplyOption('castBarHideIcon')
assert(standalone.iconFrame:IsShown() and not standalone.flayLatency:IsShown())
local previous=DakUnitFramesDB.castPositions.standalonePlayer
DakUnitFramesDB.castPositions.standalonePlayer={-9999,9999}
addon.SetOptionValue('castBarIconSize',40)
addon.ApplyOption('castBarIconSize')
checkPlayerCastAlignment(standalone)
assert(standalone.point[4]-44>=-UIParent:GetWidth()/2+8)
assert(standalone.point[5]+5<=UIParent:GetHeight()/2-8)
DakUnitFramesDB.castPositions.standalonePlayer=previous
addon.SetOptionValue('castBarIconSize',nil)
addon.ApplyOption('castBarIconSize')
standalone:SetPreview(false)
attached:SetPreview(false)
DakUnitFramesDB.options.standalonePlayerCastWidth=nil
DakUnitFramesDB.options.standalonePlayerCastHeight=nil
addon.InitializeStandalonePlayerCastBar(function() error('existing standalone bar was recreated') end,nil,DakUF_player)
assert(not DakUnitFramesDB.castPositions.player and DakUnitFramesDB.castPositions.standalonePlayer[1]==-330)
assert(standalone:GetWidth()==570 and standalone:GetHeight()==40 and attached:GetHeight()==12)
''',addon,settings)
print('PASS: Rounded unit and cast outlines, health-gradient toggle, anchored and centered player cast layout, legacy standalone migration, unit typography, compact resize, layout editing, player/target shield readouts, player leader crown, heal predictions and loot history.')
lua.execute(PLAYER_SURNAME_MOCK)
lua.execute(PLAYER_SURNAME_FRAMES,'DakUnitFrames',addon)
print('PASS: Player and target surnames, restricted names, NPC names, and live opt-out.')
