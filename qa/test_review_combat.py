"""Exercise target switching in a crowd and role settings on pooled cells."""

from lupa.lua51 import LuaRuntime

from test_aura_cooldown import GROUP_UI, MOCK, ROOT
from test_group_chrome import CHROME_UI
from test_group_roles import ROLE_UI
from test_nameplate_native_boundaries import UI_MOCK


SWITCH_TARGET = r'''
local controller = addon.CreateNameplateController(function() return settings end)
controller:Apply()
local bars, reads = {}, {}
function UnitHealth(unit)
    reads[unit] = (reads[unit] or 0) + 1
    return 80
end
for i = 1, 40 do
    local unit = "nameplate" .. i
    local _, native = makePlate(unit)
    Fire("NAME_PLATE_UNIT_ADDED", unit)
    bars[i] = assert(customPlate(native))
end
selectedUnit = "nameplate1"
Fire("PLAYER_TARGET_CHANGED")
assert(bars[1].target)
reads = {}
selectedUnit = "nameplate2"
Fire("PLAYER_TARGET_CHANGED")
assert(not bars[1].target and bars[2].target)
assert(reads.nameplate1 == 1 and reads.nameplate2 == 1)
for i = 3, 40 do
    assert(not reads["nameplate" .. i], "target swap refreshed an unrelated unit")
end
Fire("UNIT_HEALTH", "nameplate3")
assert(reads.nameplate3 == 1, "unselected plates must still process health changes")
'''


POOLED_ROLE = r'''
addon.InitializeGroupRaid()
for _, kind in ipairs({"party", "raid"}) do
    partyKind = kind
    GroupEvent("GROUP_ROSTER_UPDATE")
    local header = kind == "party" and DakUF_PartyHeader or DakUF_RaidHeader
    local cell = header[1]
    local unit = kind .. "1"
    roles[unit] = "HEALER"
    cell:SetAttribute("unit", unit)
    for _, enabled in ipairs({false, true}) do
        cell:Hide()
        opts.showGroupRoles = enabled
        addon.RefreshGroupRaid()
        cell:Show()
        assert(cell.role.shown == enabled)
        local expected = enabled and -cell.roleSize - 6 or -5
        local right
        for _, point in ipairs(cell.nameText.points) do
            if point[1] == "TOPRIGHT" then right = point[2] end
        end
        assert(right == expected, "hidden " .. kind .. " slot kept the old role inset")
    end
end
'''


def verify_review_combat(nameplate_source, group_source, chrome_source, options_source):
    lua = LuaRuntime()
    lua.execute(UI_MOCK)
    lua.execute(nameplate_source, "DakUnitFrames", lua.globals().addon)
    lua.execute(SWITCH_TARGET)
    lua = LuaRuntime()
    lua.execute(MOCK + GROUP_UI + CHROME_UI + ROLE_UI)
    for source in (chrome_source, options_source, group_source):
        lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(POOLED_ROLE)
    print("PASS: target swaps refresh health only on changed plates and reused party/raid cells respect role spacing")


if __name__ == "__main__":
    src = ROOT / "DakUnitFrames"
    verify_review_combat(*(src.joinpath(name).read_text() for name in (
        "Nameplates.lua", "GroupRaid.lua", "BarChrome.lua", "Options.lua")))
