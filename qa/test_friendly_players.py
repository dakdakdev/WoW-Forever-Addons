"""Exercise real plate controller and UI options against both Forever layouts."""
from pathlib import Path
from lupa.lua51 import LuaRuntime
from test_nameplate_native_boundaries import UI_MOCK
from test_nameplate_health_flow import HEALTH_BAR_MOCK
from test_player_surnames import UNIT_NAMES
from test_minimap_header import _load_minimap

SETUP = r'''
local methods=getmetatable(UIParent).__index
local make=CreateFrame
friendlyVisuals={}
function CreateFrame(kind,name,parent,...)
 local f=make(kind,name,parent,...)
 if kind=='StatusBar' and parent and parent.HealthBarsContainer then
  local list=friendlyVisuals[parent] or {}
  list[#list+1]=f
  friendlyVisuals[parent]=list
 end
 return f
end
function friendly(native)
 for _,frame in ipairs(friendlyVisuals[native] or {}) do
  if frame.badge and visible(frame) then return frame end
 end
end
function methods:SetStatusBarColor(r,g,b,a) self.rgb={r,g,b,a} end
function methods:SetAlphaFromBoolean(v,t,f) self.usingBoolean=true;self.alpha=t end
local suspect=RestrictedNameplateTestName('Masked')
C_AddOns={IsAddOnLoaded=function(n) return n=='Plater' and plater end,
 GetAddOnEnableState=function(n,p) sentToAddons=p;return 0 end}
SetNameplateTestIdentity('player',suspect,nil,true)
RAID_CLASS_COLORS={
 MAGE={GetRGB=function() return .25,.78,.92 end},
 PRIEST={GetRGB=function() return 1,1,1 end}}
classes,types={},{}
function UnitClass(unit) return "Mage",classes[unit] end
function UnitCanAttack(_,unit) return types[unit]=='enemy' end
function UnitIsFriend(_,unit) return types[unit]=='friend' or types[unit]=='self' end
function UnitIsUnit(unit,other)
 if other=='player' then return types[unit]=='self' end
 if opaqueSelection then return suspect end
 return other=='target' and unit==selectedUnit
end
function makeUnit(unit,kind,height)
 types[unit],classes[unit]=kind,'MAGE'
 SetNameplateTestIdentity(unit,'Nacho','Enemy',true)
 setHealth(unit,100,100)
 local root,n=makePlate(unit)
 n.PlayerLevelDiffFrame=CreateFrame('Frame',nil,n)
 n.LevelFrame=CreateFrame('Frame',nil,n)
 n.selectionHighlight=n:CreateTexture()
 n.selectionHighlight:SetAlpha(.25)
 n.name:SetAlpha(.86)
 local bar=n.HealthBarsContainer.healthBar
 bar:SetSize(138,height or 20)
 return root,n,bar
end
'''
CASES = r'''
addon.InitializeOptions()
assert(not sentToAddons,'restricted identity forwarded to addon metadata')
local opts=DakUnitFramesDB.options
assert(addon.OptionValue('nameplateFriendly') and addon.OptionValue('nameplateFriendlyHeight')==80)
local ratio=hasWidth and .5 or 1
if hasWidth then
 opts.nameplateFriendlyWidth=nil
 assert(addon.OptionValue('nameplateFriendlyWidth')==50,'existing profile needs new default')
end
local ctl=addon.CreateNameplateController(function()
 return {enabled=addon.OptionEnabled('nameplates'),friendly=addon.OptionEnabled('nameplateFriendly')}
end)
local unit='nameplate1'
local root,n,bar=makeUnit(unit,'friend')
local _,other,enemyBar=makeUnit('nameplate2','enemy')
ctl:Apply()
local f=assert(friendly(n),'missing friendly')
assert(f.width==138*ratio and f.height==16 and f.point[2]==bar and bar.width==138)
assert(f.mouse==false and f.badge.mouse==false and f.rgb[2]==.78 and f.rgb[4]==.82)
assert(f.name.text=='Nacho Enemy' and f.percent.text=='100%' and f.level.text=='60')
assert(f.name.font[1]:find('LiberationSans%-Bold.ttf') and f.percent.font[1]==f.name.font[1] and f.level.font[1]==f.name.font[1])
assert(f.name.font[2]==(hasWidth and 10 or 12) and f.name.point[2]==f.percent and f.name.point[3]=='LEFT')
assert(not visible(bar) and not visible(n.name) and not visible(n.PlayerLevelDiffFrame))
assert(visible(n.CastBarsContainer) and visible(n.AurasFrame) and visible(n.ClassificationFrame))
assert(not f.cast and not f.tick and not f.auras and not f.healthValue and not f.glow.shown)
assert(visible(customPlate(other)) and not visible(enemyBar))
assert(customPlate(other).height==16 and customPlate(other).width==154)
if hasWidth then
 SetNameplateTestIdentity(unit,'Ol','Steve',true)
 setHealth(unit,24,100);Fire('UNIT_NAME_UPDATE',unit);Fire('UNIT_HEALTH',unit)
 assert(f.name.text=='Ol Steve' and visible(f.percent) and f.percent.text=='24%')
 for _,w in ipairs({50,75,100,70,50}) do
  opts.nameplateFriendlyWidth=w;ctl:Apply()
  assert(f.width==138*w/100 and f.height==16 and f.badge.width==23 and f.badge.height==16)
  assert(f.point[1]=='CENTER' and f.point[2]==bar and f.point[3]=='CENTER')
  assert(f.name.point[2]==f.percent and f.percent.point[2]==f and f.percent.shown)
  assert(f.name.font[2]==f.percent.font[2] and f.level.font[2]==10)
  assert(bar.width==138 and customPlate(other).width==154)
 end
 opts.nameplateFriendlyWidth=nil
 for _,w in ipairs({96,103.5,128,138,154,166,172.5,190,220.8}) do
  bar:SetSize(w,20);Fire('CVAR_UPDATE','nameplateSize');nextFrame()
  assert(math.abs(f.width-w*.5)<.001 and f.artWidth==f.width and f.percent.shown)
  assert(f.name.point[2]==f.percent and f.percent.text=='24%' and f.badge.width==23)
 end
 bar:SetSize(138,20);ctl:Apply()
end
local hp=opaqueNumber(33)
setHealth(unit,hp,opaqueNumber(150))
Fire('UNIT_MAXHEALTH',unit)
assert(f.maximum==150 and f.valueArg==hp and f.percent.text=='22%')
setHealth(unit,60,150)
Fire('UNIT_HEALTH',unit)
assert(f.percent.text=='40%' and f.interpolation==Enum.StatusBarInterpolation.ExponentialEaseOut)
selectedUnit=unit;Fire('PLAYER_TARGET_CHANGED')
assert(f.glow.shown and f.width==138*ratio and f.height==16)
opaqueSelection=true;Fire('PLAYER_TARGET_CHANGED');assert(f.glow.usingBoolean)
opaqueSelection=false;selectedUnit=nil;Fire('PLAYER_TARGET_CHANGED');assert(not f.glow.shown)
Fire('UNIT_SPELLCAST_START',unit);Fire('UNIT_THREAT_LIST_UPDATE',unit)
assert(f.rgb[1]==.25 and not f.cast and not f.auras)
AllowNativeTestNameFormatting(f.name)
local first,last=RestrictedNameplateTestName('Dak'),RestrictedNameplateTestName('Fi')
SetNameplateTestIdentity(unit,first,last,true)
Fire('UNIT_NAME_UPDATE',unit)
assert(rawequal(f.name.protectedNameArgs[2],last) and f.name.text=='Dak Fi')
SetNameplateTestIdentity(unit,'Dak','Fi',true)
opts.showPlayerSurnames=false;ctl:RefreshNames();assert(f.name.text=='Dak')
for _,h in ipairs({10,13,16,20,25,28,32}) do
 bar:SetSize(154,h)
 Fire('CVAR_UPDATE','nameplateSize');nextFrame()
 assert(friendly(n)==f and f.width==154*ratio and math.abs(f.height-h*.8)<.001)
end
bar:SetSize(138,20)
opts.nameplateFriendlyHeight=70;opts.nameplateFriendlyLevel=false;opts.nameplateShowPercent=false
opts.nameplateClassColors=false;ctl:Apply()
assert(f.height==14 and not f.badge.shown and not f.percent.shown and f.name.point[2]==f and f.rgb[2]==.78)
opts.nameplateFriendly=false;ctl:Apply()
assert(not friendly(n) and bar.alpha==1 and n.name.alpha==.86 and n.selectionHighlight.alpha==.25)
assert(visible(customPlate(other)))
opts.nameplateFriendly=true;opts.nameplates=false;ctl:Apply()
assert(friendly(n)==f and visible(enemyBar) and not visible(customPlate(other)))
opts.nameplates=true;ctl:Apply()
assert(friendly(n)==f and visible(customPlate(other)))
bar:Hide();Fire('CVAR_UPDATE','nameplateShowOnlyNameForFriendlyPlayerUnits');nextFrame()
assert(not friendly(n) and visible(n.name) and not bar.shown)
bar:Show();Fire('CVAR_UPDATE','nameplateShowOnlyNameForFriendlyPlayerUnits');nextFrame()
assert(friendly(n)==f)
types[unit]='enemy';Fire('UNIT_FACTION',unit)
assert(not friendly(n) and visible(customPlate(n)))
types[unit]='friend';Fire('UNIT_FACTION',unit)
assert(friendly(n)==f and not visible(customPlate(n)))
removePlate(root)
assert(bar.alpha==1 and n.name.alpha==.86 and n.selectionHighlight.alpha==.25 and n.PlayerLevelDiffFrame.alpha==1)
local u='nameplate3'
classes[u]='PRIEST';types[u]='friend';setHealth(u,35,100);SetNameplateTestIdentity(u,'Evil','Mikey',true)
reusePlate(root,u)
assert(friendly(n)==f and f.rgb[1]==1 and f.name.text=='Evil' and f.value==35)
for i,mode in ipairs({'neutral','self','npc','forbidden','denied','noClass','hidden','secretSize','restrictedChild'}) do
 local tok='nameplate'..(i+4)
 local r,p,b=makeUnit(tok,'friend')
 if mode=='self' or mode=='neutral' then types[tok]=mode
 elseif mode=='npc' then SetNameplateTestIdentity(tok,'Sentinel',nil,false)
 elseif mode=='forbidden' then function r:IsForbidden() return true end
 elseif mode=='restrictedChild' then function p.PlayerLevelDiffFrame:IsForbidden() return true end
 elseif mode=='denied' then function p.name:SetAlpha() error('protected') end
 elseif mode=='noClass' then classes[tok]=nil
 elseif mode=='hidden' then b:Hide()
 elseif mode=='secretSize' then b.height=opaqueNumber(16) end
 Fire('NAME_PLATE_UNIT_ADDED',tok);nextFrame()
 assert(not friendly(p) and not customPlate(p) and b.alpha==1 and p.name.alpha==.86,mode)
 removePlate(r)
end
local r,p,b=makeUnit('nameplate20','friend')
b:Hide();Fire('NAME_PLATE_UNIT_ADDED',r.unit)
b:Show();Fire('NAME_PLATE_UNIT_REMOVED',r.unit);nextFrame();assert(not friendly(p))
Fire('NAME_PLATE_UNIT_ADDED',r.unit);assert(friendly(p));removePlate(r)
local late,lateFrame,lateBar=makeUnit('nameplate21','friend')
local setAlpha=lateFrame.name.SetAlpha
function lateFrame.name:SetAlpha(a)
 if InCombatLockdown() then error('denied in combat') end
 setAlpha(self,a)
end
Fire('NAME_PLATE_UNIT_ADDED',late.unit);nextFrame()
assert(not friendly(lateFrame) and lateBar.alpha==1)
SetCombat(false);Fire('PLAYER_REGEN_ENABLED')
assert(friendly(lateFrame) and lateBar.alpha==0)
removePlate(late)
assert(lateBar.alpha==1 and lateFrame.name.alpha==.86)
SetCombat(true)
Fire('PLAYER_ENTERING_WORLD');assert(friendly(n)==f and visible(customPlate(other)))
plater=true;Fire('ADDON_LOADED','Plater')
assert(visible(bar) and visible(n.name) and visible(enemyBar) and not friendly(n))
'''
def verify_friendly_players(sources, has_width=True):
    lua=LuaRuntime()
    lua.globals().hasWidth=has_width
    for fixture in (UI_MOCK,HEALTH_BAR_MOCK,UNIT_NAMES,SETUP):
        lua.execute(fixture)
    for m in ('Typography','ClassColors','UnitNames','Options','Nameplates'):
        lua.execute(sources[m+'.lua'],'DakUnitFrames',lua.globals().addon)
    lua.execute(CASES)
    if has_width:
        print('PASS: friendly width defaults to 50%, native center and badge unchanged, HP and Ol Steve layout, nine widths and slider overrides')
    print('PASS: class colors, 80% native height at seven sizes, inline Dak fonts, native casts and restricted HP and names')
    print('PASS: independent sides, friendly level and percent switches, faction flips, reuse, hidden and forbidden plates, handoff rollback, and Plater')
    lua=_load_minimap(sources['Minimap.lua'],sources['Typography.lua'])
    lua.execute(r"""
options.minimapCoordinates=true;options.minimapSize=244
C_Map={GetBestMapForUnit=function() return 1440 end,GetPlayerMapPosition=function() error('position denied') end}
assert(addon.InitializeMinimap({options=options}))
local footer=DakUFMinimapFooter
assert(not footer.coordinates:IsShown())
function C_Map.GetPlayerMapPosition() return {GetXY=function() error('restricted vector') end} end
addon.RefreshMinimap();assert(footer.coordinates.text=='')
function C_Map.GetPlayerMapPosition() return {GetXY=function() return .625,.42 end} end
addon.RefreshMinimap();assert(footer.coordinates.text=='62.5, 42.0')
""")
    print('PASS: minimap clears denied positions and resumes readable coordinates')
if __name__=='__main__':
    verify_friendly_players({p.name:p.read_text() for p in Path('DakUnitFrames').glob('*.lua')})
