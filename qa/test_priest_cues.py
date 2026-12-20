"""Exercise real group bindings and the native slot configuration without reading auras."""

from lupa.lua51 import LuaRuntime
from test_aura_cooldown import GROUP_UI, MOCK, ROOT
from test_group_chrome import CHROME_UI
from test_group_status import STATUS_UI


def verify_priest_cues(group_source, chrome_source, priest_source):
    lua = LuaRuntime()
    lua.execute(MOCK + GROUP_UI + CHROME_UI + STATUS_UI)
    addon = lua.globals().addon
    for source in (chrome_source, priest_source, group_source):
        lua.execute(source, 'DakUnitFrames', addon)
    lua.execute(r"""
local methods=getmetatable(UIParent).__index
function methods:SetIcon(icon) self.icon=icon end
local class='PRIEST'
function UnitClass() return class,class end
local assist,attack=true,false
function UnitCanAssist() return assist end
function UnitCanAttack() return attack end
C_UnitAuras=setmetatable({}, {__index=function() error('direct aura query') end})
partyKind='party'
addon.InitializeGroupRaid()
local cell=BindCell(DakUF_PartyHeader,'party1')
local frame={health=CreateFrame('Frame',nil,UIParent)}
addon.RefreshPriestCues(frame,'player')
assert(not cell.priestCues and not frame.priestCues)
local original=cell.roleNameRight
opts.priestDispelShapes=true
opts.priestWeakenedSoul=true
opts.priestPurgeCue=true
opts.hideDispelTint=true
class='MAGE'
addon.RefreshGroupRaid()
addon.RefreshPriestCues(frame,'player')
assert(not cell.priestCues and not frame.priestCues)
class='PRIEST'
addon.RefreshGroupRaid()
local c=cell.priestCues.container
assert(c.enabled and c.unit=='party1' and cell.roleNameRight<original)
local slots=c.slots
assert(not cell.cleanse.slots.cleanse.widget:IsShown())
for _,slot in pairs(slots) do assert(not slot.widget:IsShown()) end
for key,kind in pairs({magic='Magic',disease='Disease'}) do
 local slot=slots[key]
 assert(slot.enabled and slot.filter=='HARMFUL|RAID')
 assert(slot.options.candidateFilters.includeDispelTypes[kind])
end
assert(slots.soul.enabled and slots.soul.filter=='HARMFUL')
assert(slots.soul.options.candidateFilters.includeSpellIDs[6788] and slots.soul.widget.icon)
opts.priestDispelShapes=false
addon.RefreshGroupRaid()
assert(not slots.magic.enabled and not slots.disease.enabled and slots.soul.enabled)
cell:SetAttribute('unit','party2')
assert(c.unit=='party2' and c.enabled)
cell:SetAttribute('unit',nil)
assert(not c.enabled)
cell:SetAttribute('unit','party1')
cell.priestCellWidth=26
addon.RefreshGroupRaid()
assert(not c.enabled and cell.roleNameRight==original)
addon.RefreshPriestCues(frame,'player')
local u=frame.priestCues.container
assert(u.enabled and u.unit=='player' and u.slots.soul.enabled and not u.slots.purge)
addon.RefreshPriestCues(frame,'target')
assert(u.unit=='target' and u.slots.soul.enabled)
assist,attack=false,true
addon.RefreshPriestCues(frame,'target')
local p=u.slots.purge
assert(not p.widget:IsShown())
assert(p.enabled and not u.slots.soul.enabled and p.widget.icon)
assert(p.filter=='HELPFUL' and p.options.candidateFilters.includeDispelTypes.Magic)
local count=u.updates
addon.RefreshPriestCues(frame,'target')
assert(u.updates>count and u.slots.purge==p)
assist,attack=secretTrue,secretFalse
addon.RefreshPriestCues(frame,'target')
assert(not u.enabled)
assist,attack=false,true
addon.RefreshPriestCues(frame,'target')
assert(u.enabled and p.enabled)
opts.priestPurgeCue=false
addon.RefreshPriestCues(frame,'target')
assert(not u.enabled)
addon.RefreshPriestCues(frame,'player')
addon.RefreshPriestCues(frame,nil)
assert(not u.enabled)
""")


if __name__ == '__main__':
    verify_priest_cues(*[(ROOT / 'DakUnitFrames' / name).read_text() for name in
                        ('GroupRaid.lua', 'BarChrome.lua', 'PriestCues.lua')])
    print('Priest cue checks passed')
