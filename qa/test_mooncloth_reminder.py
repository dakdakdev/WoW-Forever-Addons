"""Exercise the current character's Mooncloth reminder against native API mocks."""

from pathlib import Path

from lupa.lua51 import LuaRuntime
from test_minimap_header import _load_minimap


MOCK = r'''
addon={}
local secret={}
local now,serverTime=1000,1700000000
local guid='Player-1-00000001'
local known,legacyKnown=true,false
local deadline,legacyInfo
local durationMode='readable'
local durationCalls,legacyCalls,spellbookCalls=0,0,0

function issecretvalue(value) return value==secret end
function GetTime() return now end
function GetServerTime() return serverTime end
function UnitGUID(unit)
 assert(unit=='player','only the current character has a live Mooncloth timer')
 return guid
end

local playerBank=0
Enum={SpellBookSpellBank={Player=playerBank}}
C_SpellBook={
 IsSpellKnown=function(spell,bank)
  assert(spell==18560 and (bank==nil or bank==playerBank))
  spellbookCalls=spellbookCalls+1
  return known
 end,
}
function IsPlayerSpell(spell)
 assert(spell==18560)
 spellbookCalls=spellbookCalls+1
 return legacyKnown
end
C_Spell={
 GetSpellCooldownDuration=function(spell,ignoreGCD)
  assert(spell==18560 and ignoreGCD==true,'query the Mooncloth cooldown without the global cooldown')
  durationCalls=durationCalls+1
  if durationMode=='missing' then return nil end
  if durationMode=='error' then error('cooldown temporarily unavailable') end
  if durationMode=='secret object' then return secret end
  return {GetRemainingDuration=function()
   if durationMode=='secret remaining' then return secret end
   return deadline and math.max(0,deadline-now) or 0
  end}
 end,
 GetSpellCooldown=function(spell)
  assert(spell==18560)
  legacyCalls=legacyCalls+1
  return legacyInfo
 end,
}

local function advance(seconds)
 now,serverTime=now+seconds,serverTime+seconds
end

local function expect(timer,full,isReady)
 local displayed,short,ready=timer(true)
 assert(displayed==full,'expected '..full..', got '..tostring(displayed))
 assert(type(short)=='string' and #short>0 and #short<#full,'countdown needs a compact display')
 assert((ready==true)==isReady,'incorrect ready status for '..full)
end

local function expectUnavailable(timer)
 local displayed,_,ready=timer(true)
 assert(displayed==nil or displayed=='Mooncloth —','an unavailable cooldown must not invent a time')
 assert(ready~=true,'an unavailable cooldown must not become ready')
end

function verifyReminder()
 local settings={}
 local timer=addon.CreateMoonclothReminder(settings)
 local before=durationCalls+legacyCalls+spellbookCalls
 assert(timer(false)==nil and durationCalls+legacyCalls+spellbookCalls==before,
  'the disabled timer must be hidden without scanning cooldowns')
 deadline=now+2*86400+3*3600+5
 expect(timer,'Mooncloth 2d 3h',false)
 before=durationCalls+legacyCalls+spellbookCalls
 expect(timer,'Mooncloth 2d 3h',false)
 assert(durationCalls+legacyCalls+spellbookCalls==before,'consecutive renders must reuse the sample')

 advance(3)
 deadline=now+12*60+34
 expect(timer,'Mooncloth 12m 34s',false)
 durationMode='secret remaining'
 legacyInfo={startTime=secret,duration=secret,isEnabled=true}
 advance(12*60+2)
 expect(timer,'Mooncloth 32s',false)

 -- Relaunch with a different monotonic clock while the same character's native cooldown is opaque.
 now=75
 local afterReload=addon.CreateMoonclothReminder(settings)
 expect(afterReload,'Mooncloth 32s',false)
 guid='Player-1-00000002'
 expectUnavailable(addon.CreateMoonclothReminder(settings))
 guid='Player-1-00000001'
 advance(32)
 expect(afterReload,'Mooncloth ready',true)

 known,legacyKnown=false,false
 advance(3)
 assert(afterReload(true)==nil,'a character that unlearns Mooncloth must not see a ready reminder')
 known=true
 durationMode='readable'
 deadline=nil
 expect(addon.CreateMoonclothReminder({}),'Mooncloth ready',true)

 -- In the absence of a readable duration object, use the clock and the full spell cooldown.
 known,legacyKnown=false,true
 durationMode='error'
 legacyInfo={startTime=now-100,duration=854,modRate=1,isEnabled=true}
 expect(addon.CreateMoonclothReminder({}),'Mooncloth 12m 34s',false)

 -- A cooldown that started before this clock cycle is still active.
 now=50
 legacyInfo.startTime=now-100+4294967.296
 legacyInfo.duration=853.75
 expect(addon.CreateMoonclothReminder({}),'Mooncloth 12m 34s',false)
 local expected=legacyInfo.startTime
 legacyInfo.startTime=now+150
 expectUnavailable(addon.CreateMoonclothReminder({}))
 legacyInfo.startTime=expected

 -- A fresh readable Ready supersedes a previously stored deadline.
 local resetSettings={}
 durationMode='readable'
 legacyInfo=nil
 deadline=now+300
 expect(addon.CreateMoonclothReminder(resetSettings),'Mooncloth 5m 0s',false)
 deadline=nil
 expect(addon.CreateMoonclothReminder(resetSettings),'Mooncloth ready',true)
 durationMode='error'
 expectUnavailable(addon.CreateMoonclothReminder(resetSettings))

 -- Global cooldowns and protected/unknown API payloads never create an apparent cooldown or ready state.
 known,legacyKnown=true,false
 durationMode='missing'
 legacyInfo={startTime=now,duration=1.5,modRate=1,isEnabled=true,isOnGCD=true}
 expectUnavailable(addon.CreateMoonclothReminder({}))
 durationMode='secret object'
 legacyInfo=secret
 expectUnavailable(addon.CreateMoonclothReminder({}))
end
'''


def verify_mooncloth_reminder(source):
    lua = LuaRuntime()
    lua.execute(MOCK)
    lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.globals().verifyReminder()
    print("PASS: optional Mooncloth reminder, native cooldown and ready, reload, character isolation, and unavailable data")


def verify_mooncloth_footer(minimap_source, typography_source, reminder_source, recover_clock=True):
    lua = _load_minimap(minimap_source, typography_source)
    lua.globals().recoverClock = recover_clock
    lua.execute(reminder_source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r'''
local now,deadline,flight,queries=100,100+754,nil,0
function GetTime() return now end
function GetServerTime() return 1700000000+now end
function UnitGUID() return 'Player-1-00000001' end
C_SpellBook={IsSpellKnown=function(spell) assert(spell==18560); return true end}
C_Spell={GetSpellCooldownDuration=function(spell,noGCD)
 queries=queries+1
 assert(spell==18560 and noGCD)
 return {GetRemainingDuration=function() return math.max(deadline-now,0) end}
end}
C_Map={
 GetBestMapForUnit=function() return 1414 end,
 GetPlayerMapPosition=function() return {GetXY=function() return .612,.171 end} end,
}
addon.CreateTaxiTimer=function() return function() return flight end end
options.minimapSize,options.minimapCoordinates=280,true
assert(addon.InitializeMinimap({options=options}))
local footer=DakUFMinimapFooter

local function checkSpacing()
 local function bounds(region)
  if region==footer then return 0,Minimap:GetWidth()+4 end
  local point,parent,target,offset=unpack(region.point)
  if type(parent)=='number' then parent,target,offset=footer,point,parent end
  local anchor,parentWidth=bounds(parent)
  local width=region.kind=='FontString' and region:GetStringWidth() or region:GetWidth()
  return anchor+(target=='RIGHT' and parentWidth or 0)+offset-(point=='RIGHT' and width or 0),width
 end
 local readouts={}
 for _,region in ipairs({footer.context,footer.coordinates,footer.clock,footer.dayNight,DakUFMinimapLauncher}) do
  if region:IsShown() then
   local x,width=bounds(region)
   readouts[#readouts+1]={left=x,right=x+width}
  end
 end
 table.sort(readouts,function(a,b) return a.left<b.left end)
 local rightEdge=0
 for _,readout in ipairs(readouts) do
  assert(readout.left>=rightEdge and readout.right<=Minimap:GetWidth()+4,
   'a Mooncloth readout overlapped another footer control or crossed the footer edge')
  rightEdge=readout.right
 end
end

assert(not footer.context:IsShown() and queries==0,'the setting must default off')
options.minimapMoonclothReminder=true
addon.RefreshMinimap()
assert(footer.context:IsShown() and footer.context.text=='Mooncloth 12m 34s')
assert(footer.clock:IsShown() and footer.coordinates:IsShown() and footer.dayNight:IsShown())
checkSpacing()

options.minimapSize=240
addon.RefreshMinimap()
assert(footer.context.text=='12m34s' and footer.clock:IsShown() and footer.coordinates:IsShown(),
 'the compact reminder should make space for the existing readouts')
checkSpacing()

if recoverClock then
 options.minimapSize=125
 addon.RefreshMinimap()
 assert(not footer.coordinates:IsShown() and footer.clock:IsShown(), 'restore clock after dropping coordinates')
 checkSpacing()
 options.minimapHideClock=true
 addon.RefreshMinimap()
 assert(not footer.clock:IsShown())
 options.minimapHideClock=false
end
options.minimapSize=75
addon.RefreshMinimap()
assert(footer.context:IsShown() and footer.context.text=='12m34s')
checkSpacing()
flight='Flight 2:03'
footer.scripts.OnUpdate(footer,.5)
assert(footer.context:IsShown() and footer.context.text=='2:03','a flight must take over the reminder slot')
checkSpacing()

flight=nil
now=deadline
options.minimapSize=280
addon.RefreshMinimap()
assert(footer.context.text=='Mooncloth ready' and footer.context.color[2]==.91,
 'the green Ready reminder should return after landing')
checkSpacing()
options.minimapMoonclothReminder=false
addon.RefreshMinimap()
assert(not footer.context:IsShown() and footer.clock:IsShown())
checkSpacing()
''')
    print("PASS: Mooncloth minimap toggle, compact spacing, flight priority, and Ready indicator")


if __name__ == "__main__":
    addon_dir = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    reminder = (addon_dir / "MoonclothReminder.lua").read_text()
    verify_mooncloth_reminder(reminder)
    verify_mooncloth_footer((addon_dir / "Minimap.lua").read_text(), (addon_dir / "Typography.lua").read_text(),
                            reminder)
