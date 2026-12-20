"""Exercise observed target handoffs, stale threat, and pooled nameplates."""

from lupa.lua51 import LuaRuntime
from test_nameplate_native_boundaries import ROOT, UI_MOCK

FIXTURE = r"""
local origExists,origSame,origPlate=UnitExists,UnitIsUnit,C_NamePlate.GetNamePlateForUnit
local now=50
function GetTime() return now end
function tick(dt)
    now=now+dt
    for _,object in ipairs(objects) do
        if object.events.UNIT_TARGET and object.scripts.OnUpdate then
            object.scripts.OnUpdate(object,dt)
        end
    end
end
function watching()
    for _,object in ipairs(objects) do
        if object.events.UNIT_TARGET and object.scripts.OnUpdate then return true end
    end
    return false
end
function methods:SetStatusBarColor(r,g,b) self.rgb={r,g,b} end
function methods:SetVertexColor(r,g,b) self.vertex={r,g,b} end
function addon.OptionValue(key) return settings[key] end
hidden={}
function issecretvalue(x) return rawequal(x,hidden) end
victims,states,details={},{},{}
function UnitExists(token)
    if victims[token] then return true end
    return origExists(token)
end
function UnitIsUnit(a,b)
    if b=="player" then
        if victims[a]=="denied" then error('comparison restricted') end
        if victims[a]==hidden then return hidden end
        return victims[a]=="Dak"
    end
    return origSame(a,b)
end
function C_NamePlate.GetNamePlateForUnit(unit, ...)
    return origPlate(unit=="target" and selectedUnit or unit,...)
end
function UnitThreatSituation(who,unit)
    assert(who=="player")
    return states[unit]
end
function UnitDetailedThreatSituation(who,unit)
    assert(who=="player")
    local d=details[unit]
    if d=="denied" then error('unreadable') end
    if d then return d[1],d[2] end
end
function UnitIsDeadOrGhost(unit) return unit==deadUnit end
function UnitIsTapDenied(unit) return unit==tappedUnit end
function UnitAffectingCombat() return not idle end
function UnitIsPlayer(unit) return unit==enemyPlayer end
function addon.GetUnitClassColor()
    return { GetRGB=function() return .57,.22,.88 end }
end
"""

SETUP = r"""
u="nameplate1"
selectedUnit=u
controller=addon.CreateNameplateController(function() return settings end)
controller:Apply()
stock,frame=makePlate(u,true)
Fire('NAME_PLATE_UNIT_ADDED',u)
plate=assert(customPlate(frame))
function same(rgb,r,g,b) return math.abs(rgb[1]-r)<.001 and math.abs(rgb[2]-g)<.001 and math.abs(rgb[3]-b)<.001 end
function orange()
    assert(same(plate.rgb,1,152/255,10/255) and plate.aggroStripe:IsShown(),'missing player aggro')
end
function red(reason)
    assert(same(plate.rgb,.898039,.180392,.207843) and not plate.aggroStripe:IsShown(),reason)
end
function status(value)
    states[u]=value
    Fire('UNIT_THREAT_LIST_UPDATE',u)
end
"""

HANDOFF = r"""
victims.targettarget='Dak'
status(3)
orange()
assert(plate.threatEdge:IsShown() and plate.holdingThreat)
-- The selected elite switches to the tank while the old status is still 3.
-- Its nameplate target is absent and the native cast widget remains shown.
assert(frame.CastBarsContainer.castBar:IsShown())
victims.targettarget='Boo'
Fire('UNIT_TARGET','target')
red('selected mob still orange after targeting Boo')
assert(plate.target and plate.selected.alpha==1 and same(plate.outline.vertex,1,.83,.30))
assert(not plate.holdingThreat and same(plate.threatEdge.vertex,.48,.64,.76))
tick(.6)
red('stale status reactivated aggro')
assert(not plate.threatEdge:IsShown())
victims.targettarget=nil
tick(.13)
red('temporary target gap reactivated aggro')
victims.targettarget='Dak'
tick(.13)
orange()
status(1)
red('high threat without aggro is still orange')
tick(.55)
assert(not watching(),'watcher survived the last loss cue')
status(2)
orange()
status(0)
red('status zero')
status(nil)
red('missing threat')
"""

DETAILS = r"""
details[u]={false,3}
status(3)
red('explicit loss despite stale basic status')
details[u]={true,3}
tick(.14)
orange()
details[u]={hidden,1}
Fire('UNIT_THREAT_SITUATION_UPDATE','player')
red('readable low detailed status')
details[u]={hidden,hidden}
victims.targettarget='Boo'
Fire('UNIT_TARGET',u)
red('unreadable details obscured readable target')
victims.targettarget='Dak'
tick(.14)
orange()
details[u]='denied'
victims.targettarget='denied'
victims[u..'target']='Boo'
tick(.13)
red('compound fallback')
victims.targettarget='Dak'
tick(.13)
orange()
victims.targettarget=hidden
victims[u..'target']=hidden
status(2)
orange()
status(hidden)
red('restricted broad status')
UnitDetailedThreatSituation=nil
victims.targettarget=nil
victims[u..'target']='Dak'
status(2)
orange()
deadUnit=u
Fire('UNIT_HEALTH',u)
red('dead mob still has threat')
deadUnit=nil
Fire('UNIT_HEALTH',u)
orange()
"""

REUSE = r"""
victims.targettarget='Boo'
victims[u..'target']='Dak'
status(3)
red('targettarget should win over a stale nameplate alias')
local other='nameplate2'
local _,otherFrame=makePlate(other)
states[other]=3
victims[other..'target']='Dak'
Fire('NAME_PLATE_UNIT_ADDED',other)
local otherBar=customPlate(otherFrame)
assert(otherBar.aggroStripe:IsShown(),'another mob inherited the selected victim')
selectedUnit=other
Fire('PLAYER_TARGET_CHANGED')
assert(not otherBar.aggroStripe:IsShown(),'selection swap left stale color')
orange()
victims[u..'target']='Boo'
tick(.13)
red('unselected target handoff without a threat event')
removePlate(stock)
u='nameplate3'
states[u]=3
reusePlate(stock,u)
assert(plate==customPlate(frame))
orange()
tappedUnit=u
Fire('UNIT_FLAGS',u)
assert(same(plate.rgb,.44,.46,.50) and not plate.aggroStripe:IsShown())
tappedUnit=nil
enemyPlayer=u
Fire('UNIT_FLAGS',u)
assert(same(plate.rgb,.57,.22,.88) and not plate.aggroStripe:IsShown())
enemyPlayer=nil
settings.nameplateThreatColors=false
controller:Apply()
red('disabled threat styling')
settings.nameplateThreatColors=true
controller:Apply()
orange()
settings.enabled=false
controller:Apply()
tick(.5)
assert(not watching())
"""


def verify_nameplate_threat(source):
    for body, desc in [(HANDOFF, 'selected mob handoff, correct red fill and retained gold outline'),
                       (DETAILS, 'tanking checks, restricted reads, fallback and death'),
                       (REUSE, 'multi-mob targeting, recycled plates, class colors and opt-out')]:
        lua = LuaRuntime()
        lua.execute(UI_MOCK + FIXTURE)
        lua.execute(source, 'DakUnitFrames', lua.globals().addon)
        lua.execute(SETUP + body)
        print('PASS: threat colors on ' + desc)


if __name__ == '__main__':
    verify_nameplate_threat((ROOT / 'DakUnitFrames' / 'Nameplates.lua').read_text())
