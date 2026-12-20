"""Check live assigned role icons on both sizes of group cell."""

from lupa.lua51 import LuaRuntime

from test_aura_cooldown import GROUP_UI, MOCK, ROOT
from test_group_chrome import CHROME_UI


ROLE_UI = r'''
local methods = getmetatable(UIParent).__index
function methods:SetAtlas(atlas) self.atlas = atlas end

roles = {}
local opaqueRole = {}
secretRole = opaqueRole
function issecretvalue(value) return value == opaqueRole end
function UnitGroupRolesAssigned(unit) return roles[unit] or "NONE" end
nativeRoleUpdates = 0
local function renderOpaqueRole(display)
    assert(roles[display.unit] == opaqueRole and display.optionTable.displayRoleIcon)
    assert(not display.optionTable.displayRaidRoleIcon and not display.optionTable.displayVehicleRoleIcon)
    local icon = display.roleIcon
    icon:SetAtlas(display.optionTable.textureMap.HEALER)
    icon:SetWidth(1)
    icon:Show()
    nativeRoleUpdates = nativeRoleUpdates + 1
end
UnitFrameUtil = {UpdateUnitFrameRoleIcon = renderOpaqueRole}
DakUnitFramesDB = {options = opts}
'''


def verify_group_roles(group_source, chrome_source, options_source):
    lua = LuaRuntime()
    lua.execute(MOCK + GROUP_UI + CHROME_UI + ROLE_UI)
    addon = lua.globals().addon
    for source in (chrome_source, options_source, group_source):
        lua.execute(source, "DakUnitFrames", addon)
    lua.execute(r'''
assert(addon.OptionEnabled("showGroupRoles"), "group roles must be on by default")
addon.InitializeGroupRaid()

local function bind(kind, name, unit)
    partyKind = kind
    GroupEvent("GROUP_ROSTER_UPDATE")
    local cell = assert(_G[name][1])
    cell:SetAttribute("unit", unit)
    cell:Show()
    return cell
end

local function checkAnchor(cell, size)
    local anchor = cell.role.point
    assert(anchor[1] == "TOPRIGHT" and anchor[2] == -4 and anchor[3] == -3)
    assert(cell.role.width == size and cell.role.height == size)
    assert(cell.nameText.point[1] == "TOPRIGHT" and cell.nameText.point[2] <= -size - 6,
        "name intrudes into role icon space")
end

roles.party1, roles.raid1 = "TANK", "DAMAGER"
local party = bind("party", "DakUF_PartyHeader", "party1")
local raid = bind("raid", "DakUF_RaidHeader", "raid1")
assert(party.role.shown and party.role.atlas == "groupfinder-icon-role-micro-tank")
assert(raid.role.shown and raid.role.atlas == "groupfinder-icon-role-micro-dps")
checkAnchor(party, 13)
checkAnchor(raid, 11)

combat = true
roles.raid1 = secretRole
GroupEvent("PLAYER_ROLES_ASSIGNED")
assert(nativeRoleUpdates == 1, "opaque role did not use the native display delegate")
assert(raid.role.shown and raid.role.atlas == "groupfinder-icon-role-micro-heal")
roles.raid1 = "DAMAGER"
GroupEvent("PLAYER_ROLES_ASSIGNED")
assert(raid.role.shown and raid.role.atlas == "groupfinder-icon-role-micro-dps")
checkAnchor(raid, 11)
combat = false

raid:SetAttribute("unit", "raid2")
assert(not raid.role.shown, "an unassigned replacement inherited the old member's role")
roles.raid2 = "HEALER"
GroupEvent("PLAYER_ROLES_ASSIGNED")
assert(raid.role.shown and raid.role.atlas == "groupfinder-icon-role-micro-heal")
opts.showGroupRoles = false
addon.RefreshGroupRaid()
assert(not raid.role.shown and raid.nameText.point[2] == -5)
opts.showGroupRoles = true
addon.RefreshGroupRaid()
assert(raid.role.shown)
checkAnchor(raid, 11)
raid:SetAttribute("unit", nil)
assert(not raid.role.shown, "an empty cell kept its previous role icon")
''')
    print("PASS: assigned role icons anchor at top right on party and raid frames, including opaque roles")


if __name__ == "__main__":
    src = ROOT / "DakUnitFrames"
    verify_group_roles(*(src.joinpath(name).read_text() for name in ("GroupRaid.lua", "BarChrome.lua", "Options.lua")))
