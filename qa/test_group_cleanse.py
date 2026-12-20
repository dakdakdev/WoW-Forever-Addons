"""Exercise the tint's native icon, its geometry, and merged helpful ordering."""

from lupa.lua51 import LuaRuntime

from test_aura_cooldown import GROUP_UI, MOCK, ROOT
from test_group_chrome import CHROME_UI
from test_group_status import STATUS_UI, READY_CHECK_UI


CHECKS = r'''
local methods=getmetatable(UIParent).__index
AuraContainerSortMethod.Default=0
AuraContainerSortMethod.Expiration=4
function methods:SetIcon(icon)
    assert(icon.parent==self and not self.icon, "native slot must own exactly one icon")
    self.icon=icon
end
function methods:EnableMouse(enabled) self.mouse=enabled end
function methods:EnableMouseMotion(enabled) self.motion=enabled end
function methods:SetAuraGroupFilterString(key,filter) self.groups[key].filter=filter end
function UnitIsVisible(unit) return not outOfRange[unit] end
C_UnitAuras=setmetatable({}, {__index=function() error('restricted aura read') end})
local function assignNativeEffect(cell)
    local slot=cell.cleanse.slots.cleanse
    local widget=slot.widget
    local shown=cell.cleanse.enabled and slot.enabled
    if shown then
        for _,effect in ipairs(auras[cell.boundUnit] or {}) do
            if effect.harmful and effect.dispellable then
                widget.icon:SetTexture(effect.texture)
                widget:Show()
                return
            end
        end
    end
    widget:Hide()
end

opts.groupLargeDispelIcon,opts.showGroupReadyCheck=true,true
addon.InitializeGroupRaid()
local function verify(kind,unit)
    local raid=kind=='raid'
    partyKind=kind
    GroupEvent('GROUP_ROSTER_UPDATE')
    local cell=BindCell(raid and DakUF_RaidHeader or DakUF_PartyHeader,unit)
    local slot=cell.cleanse.slots.cleanse
    local button=slot.widget
    local icon=assert(button.icon)
    local edge=icon.points[1][2]
    assert(slot.filter=='HARMFUL|RAID' and icon.parent==button and edge.parent==button)
    assert(button.mouse==false and button.motion==false and not button.shown)
    local function layout(w,h)
        opts[kind..'CellWidth'],opts[kind..'CellHeight']=w,h
        addon.ApplyGroupLayout()
        local right=w+edge.point[4]
        local left=right-edge.width
        local base=(raid and 11 or 14)*cell.buffs.scale
        assert(edge.point[1]=='BOTTOMRIGHT' and edge.point[2]==cell.visual)
        assert(right<=w-4-(raid and 28 or 34), "icon obscured the health readout")
        assert(edge.point[5]>=5 and edge.point[5]+edge.height<=h-(raid and 13 or 15),
            "icon obscured the name, role or resource")
        assert(edge.width==edge.height and edge.width-2>base, "dispel icon no larger than ordinary icons")
        assert(cell.buffClip.width+4<=left-1.99, "personal row overlaps enlarged icon")
        local effects=cell.debuffs.groups.effects.cap
        assert(effects>0 and effects*base+(effects-1)*2*cell.debuffs.scale+4<=left-1.99,
            "debuff row overlaps enlarged icon")
    end
    if raid then layout(48,24); layout(48,43); layout(74,32); layout(91,37)
    else layout(100,28); layout(160,50) end
    local disease,magic=secretTrue,secretFalse
    auras[unit]={{name='Bleed',harmful=true},
                 {name='Sickness',harmful=true,dispellable=true,texture=disease,dispelTypeIndex=3},
                 {name='Slow',harmful=true,dispellable=true,texture=magic,dispelTypeIndex=1}}
    combat=true
    assignNativeEffect(cell)
    local tint=cell.cleanse:SimulateNativeDispelColors()[1]
    assert(IconOpacity(icon)==1 and rawequal(icon.texturePath,disease) and tint[2]>tint[1])
    table.remove(auras[unit],2)
    assignNativeEffect(cell)
    tint=cell.cleanse:SimulateNativeDispelColors()[1]
    assert(rawequal(icon.texturePath,magic) and tint[1]>tint[2])
    responses[unit]='ready'
    GroupEvent('READY_CHECK')
    assert(IconOpacity(cell.incomingStatus)==1)
    assert(IconOpacity(icon)==(raid and 0 or 1), "colliding center marker did not take precedence")
    GroupEvent('READY_CHECK_FINISHED')
    expiries[#expiries]()
    assert(IconOpacity(icon)==1)
    outOfRange[unit]=true
    GroupEvent('UNIT_IN_RANGE_UPDATE',unit)
    assert(IconOpacity(icon)==0 and cell.buffs.groups.own.filter=='HELPFUL')
    assert(cell.buffs.groups.own.options.sortMethod==AuraContainerSortMethod.Expiration
        and not cell.buffs.groups.healer.enabled, "remote auras lost native ownership-first sorting")
    outOfRange[unit]=false
    GroupEvent('UNIT_IN_RANGE_UPDATE',unit)
    assert(IconOpacity(icon)==1)
    assert(cell.buffs.groups.own.filter=='HELPFUL|PLAYER' and cell.buffs.groups.healer.enabled)
    assert(cell.buffs.groups.own.options.layout.layoutIndex<cell.buffs.groups.healer.options.layout.layoutIndex)
    local limited=cell.buffClip.width
    opts.groupLargeDispelIcon=false
    addon.ApplyGroupLayout()
    assert(IconOpacity(icon)==1, "changed group layout in combat")
    combat=false
    GroupEvent('PLAYER_REGEN_ENABLED')
    assert(IconOpacity(icon)==0 and IconOpacity(edge)==0 and slot.enabled and cell.buffClip.width>=limited)
    opts.groupLargeDispelIcon=true
    addon.ApplyGroupLayout()
    assert(IconOpacity(icon)==1 and button.icon==icon)
    opts.hideDispelTint=true
    addon.ApplyGroupLayout()
    assignNativeEffect(cell)
    assert(not slot.enabled and IconOpacity(icon)==0)
    opts.hideDispelTint=false
    addon.ApplyGroupLayout()
    auras[unit]={{name='Bleed',harmful=true}}
    assignNativeEffect(cell)
    assert(IconOpacity(icon)==0 and IconOpacity(edge)==0)
    cell:SetAttribute('unit',nil)
    assert(not slot.enabled and not cell.cleanse.enabled)
end
verify('party','party1')
verify('raid','raid1')
'''


def verify_group_cleanse(group_source, cooldown_source, chrome_source, incoming_source):
    lua = LuaRuntime()
    lua.execute(MOCK + GROUP_UI + CHROME_UI + STATUS_UI + READY_CHECK_UI)
    for source in (cooldown_source, chrome_source, incoming_source, group_source):
        lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(CHECKS)
    print("PASS: enlarged native cleanse icons follow the tint, fit compact groups, respect status and range, and keep player buffs first")


if __name__ == "__main__":
    verify_group_cleanse(*[(ROOT / "DakUnitFrames" / name).read_text() for name in
                           ("GroupRaid.lua", "AuraCooldown.lua", "BarChrome.lua", "IncomingResurrection.lua")])
