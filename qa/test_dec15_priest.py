"""Patch-day scenarios using the real group, target and channel handlers."""
from lupa.lua51 import LuaRuntime

from test_aura_cooldown import MOCK, GROUP_UI, ROOT
from test_layers_cast import CHANNELS, UI_MOCK
from test_priority_auras import NATIVE_AURA_FILTERS, TARGET_AURA_UI
from test_target_priority import SPELLS
from test_target_range import TARGET_UI


COOLDOWNS = r"""
-- The cooldown fixture uses lightweight frames without an event table.
local create=CreateFrame
function CreateFrame(...)
    local f=create(...)
    f.events=f.events or {}
    return f
end
"""


BUFFS = r"""
-- Include client dispel-type constraints alongside the standard aura model.
local base=accepts
accepts=function(group, aura, assistable)
    if not base(group,aura,assistable) then return false end
    local f=group.candidateFilters or group.options.candidateFilters or {}
    if f.includeDispelTypes and not f.includeDispelTypes[aura.dispelName] then return false end
    return not (f.excludeDispelTypes and f.excludeDispelTypes[aura.dispelName])
end
friendly, partyKind, class, known[988] = true, "party", "PRIEST", true
DakUnitFramesDB.options.partyFrames = true
TargetEvent("PLAYER_LOGIN")
TargetEvent("PLAYER_ENTERING_WORLD")
local player, ally = DakUF_PartyHeader[1], DakUF_PartyHeader[2]
player:SetAttribute("unit","player")
ally:SetAttribute("unit","party1")
player:Show()
ally:Show()
local target = assert(DakUF_target.auras)

-- Distinct native aura instances with the same spell ID on both units.
local function buff(id, duration, mine)
    return {HELPFUL=true, PLAYER=mine, RAID_IN_COMBAT=true, DISPELLABLE=true,
        neverSecret=true, dispelName="Magic", spellID=id, duration=duration}
end
local mine, theirs = buff(10060,15,true), buff(10060,15,true)
local shield, other = buff(10901,30,true), buff(1234,7,false)
SetNativeAuras("player",{other,mine})
SetNativeAuras("party1",{other,theirs,shield})
SetNativeAuras("target",{other,theirs,shield})
TargetEvent("PLAYER_TARGET_CHANGED")
local function firstOnce(c, effect)
    local a = DisplayedAuras(c,true)
    assert(a[1]==effect and Occurrences(a,effect)==1, "lost or duplicated personal buff on "..c.unit)
end
firstOnce(player.buffs,mine)
firstOnce(ally.buffs,theirs)
firstOnce(target,theirs)
SetNativeAuras("player",{other})
assert(Occurrences(DisplayedAuras(player.buffs,true),mine)==0)
firstOnce(ally.buffs,theirs)
firstOnce(target,theirs)

-- When the enemy's spell IDs are available, both valuable dispels should
-- outrank a short generic Magic buff, regardless of incoming order.
friendly=false
local pi, barrier = buff(10060,15,false), buff(10901,30,false)
SetNativeAuras("target",{other,barrier,pi})
TargetEvent("PLAYER_TARGET_CHANGED")
local shown=DisplayedAuras(target,false)
assert(#shown==3 and shown[1]==pi and shown[2]==barrier and shown[3]==other)
firstOnce(ally.buffs,theirs)
"""

TIMING = r"""
-- Exercise all cast and channel variants through each unit's actual update.
start=0
settings.castBarShowChannelTicks=true
function UnitChannelInfo() return 'Channel',nil,1,start,finish,false,false,spell,false,nil,id end
for _,rank in ipairs({402174,1240720,1240721,1316995,402261,402277,
    1240732,1240733,1240734,1240736,1316992,1316994}) do
    spell,finish,id=rank,2000,rank
    check(1,false)
    for _,bar in ipairs(bars) do
        assert(math.abs(bar.ticks[1].point[4]-bar:GetWidth()/2)<.01)
    end
end
for _,rank in ipairs({755,3698,3699,3700,11693,11694,11695}) do
    spell,finish,id=rank,10000,rank
    check(9,false)
end
"""


def verify_dec15_priest(sources):
    lua=LuaRuntime()
    lua.execute(MOCK+GROUP_UI+TARGET_UI+TARGET_AURA_UI+SPELLS+COOLDOWNS)
    for name in ("Options","PriorityAuras","AuraCooldown","BarChrome","GroupRaid","Core"):
        lua.execute(sources[name+".lua"],"DakUnitFrames",lua.globals().addon)
    lua.execute(NATIVE_AURA_FILTERS+BUFFS)
    print("PASS: independent Power Infusion on Priest and ally, target swaps, enemy Power Infusion and shield priorities")
    lua=LuaRuntime()
    lua.execute(UI_MOCK)
    lua.execute(sources["CastBar.lua"],"DakUnitFrames",lua.globals().addon)
    lua.execute(CHANNELS+TIMING)
    print("PASS: Penance channel midpoint across spell variants and all seven Health Funnel ranks on three unit bars")


if __name__=="__main__":
    verify_dec15_priest({p.name:p.read_text() for p in (ROOT/"DakUnitFrames").glob("*.lua")})
