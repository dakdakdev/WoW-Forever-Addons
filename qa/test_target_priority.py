"""Simulate native target-group selection, learned dispels and secret transitions."""

from lupa.lua51 import LuaRuntime

from test_aura_cooldown import GROUP_UI, MOCK, ROOT
from test_priority_auras import NATIVE_AURA_FILTERS, TARGET_AURA_UI
from test_target_range import TARGET_UI


SPELLS = r'''
Enum.SpellBookSpellBank={Player=0,Pet=1}
known={}
function UnitClass() return class,class end
C_SpellBook={IsSpellKnown=function(id,bank)
    assert(bank==(class=="WARLOCK" and 1 or 0))
    return known[id]
end}
C_Secrets={ShouldAurasBeSecret=function() return restrictedAuras end}
C_Timer={After=function(delay,fn) assert(delay==0 and not pending); pending=fn end}
'''


CASES = r'''
-- Extend the priority-aura model with Blizzard's type include/exclude maps.
local acceptsBase=accepts
accepts=function(group,aura,assistable)
    if not acceptsBase(group,aura,assistable) then return false end
    local f=group.candidateFilters or group.options.candidateFilters or {}
    local name=not restrictedAuras and aura.dispelName
    if f.includeDispelTypes and not f.includeDispelTypes[name] then return false end
    if f.excludeDispelTypes and f.excludeDispelTypes[name] then return false end
    return true
end
TargetEvent("PLAYER_LOGIN")
assert(addon.OptionEnabled("targetDispelPriority"))
local target=DakUF_target
local c=target.auras
local own={HELPFUL=true,PLAYER=true,duration=3100,spellID=17,DISPELLABLE=true,dispelName="Magic"}
local ownDefense={HELPFUL=true,PLAYER=true,duration=20,BIG_DEFENSIVE=true,EXTERNAL_DEFENSIVE=true}
local defense={HELPFUL=true,duration=5,spellID=11958,BIG_DEFENSIVE=true}
local dot={HARMFUL=true,PLAYER=true,duration=9}
local frigid={HELPFUL=true,DISPELLABLE=true,dispelName="Magic",spellID=1326891,duration=60,neverSecret=true}
local urgent={HELPFUL=true,DISPELLABLE=true,dispelName="Magic",IMPORTANT=true,duration=20}
local enraged={HELPFUL=true,DISPELLABLE=true,IMPORTANT=true,duration=2}
local small={HELPFUL=true,DISPELLABLE=true,dispelName="Magic",duration=7}
-- The live flag wins. A Ward without the dispellable flag stays ordinary.
local normal={HELPFUL=true,duration=0,spellID=1326056,IMPORTANT=true}
local list={normal,small,enraged,frigid,dot,urgent,defense,ownDefense,own}
SetNativeAuras("target",list)
local function check()
    local result=DisplayedAuras(c,friendly)
    assert(result[1]==ownDefense and result[2]==own and result[3]==defense,"own helpful effects must lead")
    for i,value in ipairs(list) do
        assert(Occurrences(result,value)==1,"missing/duplicate aura #"..i)
    end
    return result
end
assert(not c.groups.purge.enabled)
local busy=HelpfulAuras()
busy[#busy+1],busy[#busy+2]=own,ownDefense
SetNativeAuras("target",busy)
local first=DisplayedAuras(c,true)
assert(first[1]==ownDefense and first[2]==own,"a full row displaced self-casts")
SetNativeAuras("target",list)
known[spell]=true
TargetEvent("SPELLS_CHANGED")
if class=="PALADIN" then
    assert(not c.groups.purge.enabled,"friendly-only cleansing enabled an enemy purge")
    return
end
local result=check()
assert(c.groups.purge.enabled)
assert(accepts(c.groups.buffs,normal,false) and not accepts(c.groups.importantPurge,normal,false))
local edge=c.groups.purge.widget.dispelTextures[1].options
local points=edge.customDispelColorCurve.points
local kind=class=="HUNTER" and 9 or 1
assert(edge.showAlways and points[kind]:GetRGBA()==1 and points[kind+1]:GetRGBA()<.1)
if class=="HUNTER" then
    assert(result[4]==enraged and result[5]==dot,"Tranquilizing Shot promoted a magic buff")
else
    assert(result[4]==urgent and result[5]==frigid and result[6]==small and result[7]==dot)
end
friendly=true
TargetEvent("UNIT_FACTION","target")
assert(not c.groups.purge.enabled and check()[4]==dot)
friendly=false
TargetEvent("PLAYER_TARGET_CHANGED")
assert(c.groups.purge.enabled)
addon.SetOptionValue("targetDispelPriority", false)
addon.ApplyOption("targetDispelPriority")
assert(not c.groups.purge.enabled and check()[4]==dot)
addon.SetOptionValue("targetDispelPriority", true)
addon.ApplyOption("targetDispelPriority")
assert(c.groups.purge.enabled)
TargetEvent("ADDON_RESTRICTION_STATE_CHANGED")
TargetEvent("ADDON_RESTRICTION_STATE_CHANGED")
restrictedAuras=true
frigid.neverSecret=nil
pending(); pending=nil
local hidden=check()
assert(not c.groups.otherDispel.enabled and hidden[4]==enraged and hidden[5]==urgent)
assert(not c.groups.purge.candidateFilters.includeDispelTypes,"opaque enemy buffs would disappear")
TargetEvent("ADDON_RESTRICTION_STATE_CHANGED")
restrictedAuras=false
pending(); pending=nil
assert(c.groups.otherDispel.enabled)
known[spell]=secretRange
if class=="WARLOCK" then TargetEvent("UNIT_PET","player")
else TargetEvent("SPELLS_CHANGED") end
assert(not c.groups.purge.enabled and check()[4]==dot,"stale spell or pet after change")
'''


def verify_target_priority(priority_source, core_source, options_source):
    for cls, spell in (("PRIEST", 527), ("PRIEST", 988), ("SHAMAN", 8012),
                       ("WARLOCK", 19736), ("HUNTER", 19801), ("PALADIN", 4987)):
        lua = LuaRuntime()
        lua.globals()["class"], lua.globals()["spell"] = cls, spell
        lua.execute(MOCK + GROUP_UI + TARGET_UI + TARGET_AURA_UI + SPELLS)
        addon = lua.globals().addon
        lua.execute(options_source, "DakUnitFrames", addon)
        lua.execute("function addon.InitializeOptions() end")
        lua.execute(priority_source, "DakUnitFrames", addon)
        lua.execute(core_source, "DakUnitFrames", addon)
        lua.execute(NATIVE_AURA_FILTERS + CASES)
    print("PASS: personal buffs first, class and pet dispels, defensive priority and restricted transitions")


if __name__ == "__main__":
    verify_target_priority(*((ROOT / "DakUnitFrames" / name).read_text()
                             for name in ("PriorityAuras.lua", "Core.lua", "Options.lua")))
