"""Check the group leader crown through party and raid roster changes."""

from lupa.lua51 import LuaRuntime

from test_aura_cooldown import GROUP_UI, MOCK, ROOT
from test_group_chrome import CHROME_UI


def verify_group_leader(group_source, chrome_source, leader_source):
    lua = LuaRuntime()
    lua.execute(MOCK + GROUP_UI + CHROME_UI + r'''
local methods = getmetatable(UIParent).__index
function methods:SetAtlas(atlas) self.atlas = atlas end
function methods:SetAlpha(alpha) self.alpha = alpha end
secretYes, secretNo = {}, {}
function issecretvalue(value) return value == secretYes or value == secretNo end
function methods:SetAlphaFromBoolean(flag, yes, no)
    assert(issecretvalue(flag))
    self.alpha = flag == secretYes and yes or no
end
leaders = {}
function UnitIsGroupLeader(unit) return leaders[unit] or false end
''')
    addon = lua.globals().addon
    for source in (chrome_source, leader_source, group_source):
        lua.execute(source, "DakUnitFrames", addon)
    lua.execute(r'''
addon.InitializeGroupRaid()
local function bind(header, index, unit)
    local cell = assert(header[index])
    cell:SetAttribute("unit", unit)
    cell:Show()
    return cell
end
local function checkCrown(cell, size)
    local icon = assert(cell.leaderIcon)
    assert(icon.atlas == "UI-HUD-UnitFrame-Player-Group-LeaderIcon")
    assert(icon.point[1] == "TOPLEFT" and icon.point[2] == cell.nameText.parent)
    assert(icon.point[3] == "TOPLEFT" and icon.point[4] == 5 and icon.point[5] == -3)
    assert(icon.width == size and icon.height == size and icon.shown and icon.alpha == 1)
    assert(cell.nameText.point[1] == "TOPLEFT" and cell.nameText.point[2] > 5 + size)
end

leaders.party1, partyKind = true, "party"
GroupEvent("GROUP_ROSTER_UPDATE")
local party = assert(DakUF_PartyHeader)
local old = bind(party, 1, "party1")
local new = bind(party, 2, "party2")
checkCrown(old, 13)
assert(not new.leaderIcon.shown)
leaders.party1, leaders.party2 = false, true
combat = true
GroupEvent("PARTY_LEADER_CHANGED")
assert(not old.leaderIcon.shown and old.nameText.point[2] == 5)
checkCrown(new, 13)

leaders.party2 = secretNo
GroupEvent("PARTY_LEADER_CHANGED")
assert(new.leaderIcon.alpha == 0, "a restricted non-leader must not display the crown")
leaders.party2 = secretYes
GroupEvent("PARTY_LEADER_CHANGED")
checkCrown(new, 13)
new:SetAttribute("unit", nil)
assert(not new.leaderIcon.shown and new.nameText.point[2] == 5)

combat = false
party:Hide()
leaders.raid1, partyKind = true, "raid"
GroupEvent("GROUP_ROSTER_UPDATE")
local raid = assert(DakUF_RaidHeader)
local recycled = bind(raid, 1, "raid1")
checkCrown(recycled, 11)
recycled:SetAttribute("unit", "raid2")
assert(not recycled.leaderIcon.shown and recycled.nameText.point[2] == 5)
leaders.raid1, leaders.raid2 = false, true
GroupEvent("GROUP_ROSTER_UPDATE")
checkCrown(recycled, 11)
partyKind = nil
GroupEvent("GROUP_ROSTER_UPDATE")
assert(not recycled.leaderIcon.shown)
''')
    print("PASS: top-left party and raid leader crowns follow promotion, restricted results, and recycled units")


if __name__ == "__main__":
    source = ROOT / "DakUnitFrames"
    verify_group_leader(*(source.joinpath(name).read_text() for name in ("GroupRaid.lua", "BarChrome.lua", "LeaderIndicator.lua")))
