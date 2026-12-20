"""Check target glow on live and recycled party and raid cells."""

from lupa.lua51 import LuaRuntime

from test_aura_cooldown import GROUP_UI, MOCK, ROOT
from test_group_aura_transitions import NATIVE_BUFF_FLOW
from test_group_chrome import CHROME_UI


TARGET_UI = r'''
local methods = getmetatable(UIParent).__index
local secretYes, secretNo = {}, {}
function issecretvalue(value) return value == secretYes or value == secretNo end
local setAlpha = methods.SetAlpha
function methods:SetAlpha(alpha)
    assert(not issecretvalue(alpha), "opaque target result reached SetAlpha")
    setAlpha(self, alpha)
end
function methods:SetAlphaFromBoolean(flag, yes, no)
    assert(type(flag) == "boolean" or issecretvalue(flag))
    if issecretvalue(flag) then
        self.secretTargetMatch = flag == secretYes
    end
    if flag == true or flag == secretYes then setAlpha(self, yes)
    else setAlpha(self, no) end
end
targetGUID, targetQueryBlocked = nil, false
local unitExists = UnitExists
function UnitExists(unit)
    if unit == "target" then return targetGUID ~= nil end
    return unitExists(unit)
end
function UnitIsUnit(unit, other)
    if unit == "target" then unit, other = other, unit end
    if other == "target" then
        assert(not targetQueryBlocked, "client rejected the target identity query")
        local same = targetGUID ~= nil and UnitGUID(unit) == targetGUID
        if combat then return same and secretYes or secretNo end
        return same
    end
    return UnitGUID(unit) == UnitGUID(other)
end
'''


def verify_group_target_glow(group_source, chrome_source):
    lua = LuaRuntime()
    lua.execute(MOCK + GROUP_UI + CHROME_UI + NATIVE_BUFF_FLOW + TARGET_UI)
    addon = lua.globals().addon
    for source in (chrome_source, group_source):
        lua.execute(source, "DakUnitFrames", addon)
    lua.execute(r'''
local function bind(header, index, unit)
    local cell = assert(header[index])
    cell:SetAttribute("unit", unit)
    cell:Show()
    return cell
end

local function expectGlow(cell, selected)
    local glow = assert(cell.targetGlow, "group cell has no target glow")
    assert(glow ~= cell.selfOutline, "target and self outlines must be independent")
    if selected then
        assert(glow.alpha and glow.alpha > 0 and glow:IsVisible(), "target glow is missing")
    else
        assert(glow.alpha == 0, "untargeted cell retained its target glow")
    end
end

local function checkHalo(cell)
    local glow = cell.targetGlow
    assert(glow.texturePath:match("NameplateHalo%.tga$"), "target outline should reuse the soft gold halo")
    local r, g, b, a = unpack(glow.vertexColor)
    assert(r > g and g > b and a > 0 and a < 1, "target outline should have a soft gold tint")
    local topLeft, bottomRight = unpack(glow.points)
    assert(topLeft[1] == "TOPLEFT" and topLeft[3] == "TOPLEFT")
    assert(bottomRight[1] == "BOTTOMRIGHT" and bottomRight[3] == "BOTTOMRIGHT")
    assert(topLeft[2] == cell.visual and bottomRight[2] == cell.visual, "glow should follow its own group cell")
end

local function select(guid)
    targetGUID = guid
    GroupEvent("PLAYER_TARGET_CHANGED")
end

opts.highlightSelf = true
partyKind = "party"
guid.party1, guid.raid2 = "Queued ally", "Queued ally"
addon.InitializeGroupRaid()
local party = assert(DakUF_PartyHeader)
local player = bind(party, 1, "player")
local ally = bind(party, 2, "party1")
local other = bind(party, 3, "party2")
expectGlow(player, false)
expectGlow(ally, false)
expectGlow(other, false)
checkHalo(ally)
assert(player.selfOutline.alpha == 1 and ally.selfOutline.alpha == 0)

select("Queued ally")
expectGlow(ally, true)
expectGlow(other, false)
select("player")
expectGlow(ally, false)
expectGlow(player, true)
assert(player.selfOutline.alpha == 1, "targeting yourself changed the self outline")

select("Non-group target")
expectGlow(player, false)
expectGlow(ally, false)
expectGlow(other, false)

combat = true
select("party2")
expectGlow(other, true)
expectGlow(ally, false)
assert(other.targetGlow.secretTargetMatch == true and ally.targetGlow.secretTargetMatch == false,
    "opaque target identity did not reach the native boolean setter")
targetQueryBlocked = true
GroupEvent("PLAYER_TARGET_CHANGED")
expectGlow(other, false)
targetQueryBlocked = false
GroupEvent("PLAYER_TARGET_CHANGED")
expectGlow(other, true)
select(nil)
expectGlow(other, false)
assert(player.selfOutline.alpha == 1, "clearing target also cleared the self outline")
combat = false

select("Queued ally")
party:Hide()
expectGlow(ally, false)
select("party2")
expectGlow(other, false)
select("party3")
other:SetAttribute("unit", "party3")
expectGlow(other, false)
party:Show()
expectGlow(ally, false)
expectGlow(other, true)

select("Queued ally")
GroupEvent("PLAYER_LEAVING_WORLD")
expectGlow(ally, false)
party:Hide()
partyKind = "raid"
GroupEvent("PLAYER_ENTERING_WORLD")
local raid = assert(DakUF_RaidHeader)
local row = bind(raid, 2, "raid2")
expectGlow(row, true)
checkHalo(row)
expectGlow(ally, false)
row:SetAttribute("unit", "raid3")
expectGlow(row, false)
row:SetAttribute("unit", "raid2")
expectGlow(row, true)
row:SetAttribute("unit", nil)
expectGlow(row, false)
''')
    print("PASS: party and raid target glow follows selection, combat, and cell recycling")


if __name__ == "__main__":
    source = ROOT / "DakUnitFrames"
    verify_group_target_glow(*(source.joinpath(name).read_text() for name in ("GroupRaid.lua", "BarChrome.lua")))
