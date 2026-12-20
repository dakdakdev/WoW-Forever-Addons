"""Verify centered ready check, summon and resurrection indicators on the live group-frame path."""

from lupa.lua51 import LuaRuntime

from test_aura_cooldown import GROUP_UI, MOCK, ROOT
from test_group_chrome import CHROME_UI


STATUS_UI = r'''
local methods = getmetatable(UIParent).__index
local opaque = {}
local function secret(value)
    local token = {}
    opaque[token] = value
    return token
end
local function unwrap(value)
    if opaque[value] ~= nil then return opaque[value] end
    return value
end
function issecretvalue(value) return opaque[value] ~= nil end
secretTrue, secretFalse = secret(true), secret(false)
function methods:SetAtlas(atlas) self.atlas = atlas end
function methods:SetAlpha(value) self.alpha = unwrap(value) end
function methods:SetAlphaFromBoolean(flag, yes, no)
    if unwrap(flag) then self:SetAlpha(yes) else self:SetAlpha(no) end
end
function C_CurveUtil.EvaluateColorValueFromBoolean(flag, yes, no)
    local selected = unwrap(flag) and yes or no
    if issecretvalue(flag) then return secret(unwrap(selected)) end
    return selected
end

Enum.SummonStatus = { None = 0, Pending = 1, Accepted = 2, Declined = 3 }
summons, resurrects, dead, disconnected, outOfRange = {}, {}, {}, {}, {}
C_IncomingSummon = {}
function C_IncomingSummon.HasIncomingSummon(unit)
    return summons[unit] ~= nil and summons[unit] ~= Enum.SummonStatus.None
end
function C_IncomingSummon.IncomingSummonStatus(unit)
    return summons[unit] or Enum.SummonStatus.None
end
function UnitHasIncomingResurrection(unit) return resurrects[unit] or false end
function UnitIsDeadOrGhost(unit) return dead[unit] == true end
function UnitIsConnected(unit) return disconnected[unit] ~= true end
function UnitInRange(unit) return not outOfRange[unit], true end

function GroupEvent(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
    end
end

function BindCell(header, unit)
    local cell = assert(header[1])
    cell:SetAttribute("unit", unit)
    cell:Show()
    return cell
end

function IconOpacity(region)
    local opacity = 1
    while region do
        if not region.shown then return 0 end
        opacity = opacity * (region.alpha or 1)
        region = region.parent
    end
    return opacity
end

function CheckIconCenter(icon, cell)
    local region = icon
    while region and region.allPoints do region = region.allPoints end
    local point = region and region.point
    assert(point and point[1] == "CENTER", "status icon must have a centered anchor")
    local target = point[2] or region.parent
    assert(target == cell or target == cell.visual, "status center must use the full cell")
    assert((point[3] or "CENTER") == "CENTER" and (point[4] or 0) == 0 and (point[5] or 0) == 0,
        "status icon must have zero center offset")
    local width, height = region:GetSize()
    assert(width > 0 and height > 0 and width <= cell:GetWidth() and height <= cell:GetHeight(),
        "status icon must fit inside the cell")
end
'''



READY_CHECK_UI = r'''
responses, expiries, remaining = {}, {}, 0
function GetReadyCheckStatus(unit) return responses[unit] end
function GetReadyCheckTimeLeft() return remaining end
C_Timer = {After = function(delay, fn)
    assert(delay == 5)
    table.insert(expiries, fn)
end}
'''

READY_CHECK_TESTS = r'''
local function answer(cell, name)
    local marker = assert(cell.incomingStatus)
    local icon = marker.icon
    if not name then
        assert(IconOpacity(icon) == 0, "ready check left a stale answer")
        return
    end
    assert(icon.texturePath == "Interface\\RaidFrame\\ReadyCheck-" .. name and IconOpacity(icon) == 1,
        "wrong or hidden ready result "..name)
    CheckIconCenter(icon, cell)
end

partyKind = "party"
opts.showGroupReadyCheck = true
addon.InitializeGroupRaid()
local party = BindCell(DakUF_PartyHeader, "party1")
local player = DakUF_PartyHeader[2]
player:SetAttribute("unit", "player")
player:Show()
responses.party1, responses.player = "waiting", "ready"
outOfRange.party1 = true
GroupEvent("READY_CHECK", "Leader", 30)
answer(party, "Waiting")
answer(player, "Ready")
combat = true
responses.party1 = "notready"
GroupEvent("READY_CHECK_CONFIRM", "party1", false)
answer(party, "NotReady")
GroupEvent("UNIT_HEALTH", "party1")
answer(party, "NotReady")
summons.party1 = Enum.SummonStatus.Pending
GroupEvent("INCOMING_SUMMON_CHANGED", "party1")
answer(party, "NotReady")
opts.showGroupReadyCheck = false
addon.RefreshGroupRaid()
local marker = party.incomingStatus
assert(marker.atlas == "RaidFrame-Icon-SummonPending" and IconOpacity(marker.icon) > 0)
answer(player)
opts.showGroupReadyCheck = true
addon.RefreshGroupRaid()
answer(party, "NotReady")
responses = {}
GroupEvent("READY_CHECK_FINISHED")
answer(party, "NotReady")
answer(player, "Ready")
table.remove(expiries, 1)()
assert(marker.atlas == "RaidFrame-Icon-SummonPending" and IconOpacity(marker.icon) > 0)
answer(player)

summons.party1 = nil
combat = false
DakUF_PartyHeader:Hide()
partyKind = "raid"
GroupEvent("GROUP_ROSTER_UPDATE")
local raid = BindCell(DakUF_RaidHeader, "raid1")
responses.raid1 = "waiting"
GroupEvent("READY_CHECK", "Leader", 30)
answer(raid, "Waiting")
responses.raid1 = secretTrue
GroupEvent("READY_CHECK_CONFIRM", secretTrue)
answer(raid)
responses.raid1 = "waiting"
GroupEvent("READY_CHECK_CONFIRM", "player")
GroupEvent("READY_CHECK_FINISHED")
answer(raid, "NotReady")
responses.raid1 = "ready"
GroupEvent("READY_CHECK", "Leader", 30)
table.remove(expiries, 1)()
answer(raid, "Ready")
disconnected.raid1 = true
GroupEvent("UNIT_CONNECTION", "raid1")
answer(raid)
disconnected.raid1 = nil
GroupEvent("UNIT_CONNECTION", "raid1")
answer(raid, "Ready")
GroupEvent("READY_CHECK_FINISHED")
raid:SetAttribute("unit", "raid2")
answer(raid)
table.remove(expiries, 1)()
remaining, responses.raid2 = 15, "ready"
GroupEvent("PLAYER_ENTERING_WORLD")
answer(raid, "Ready")
GroupEvent("PLAYER_LEAVING_WORLD")
answer(raid)
remaining = 0
GroupEvent("PLAYER_ENTERING_WORLD")
answer(raid)
resurrects.raid2, dead.raid2 = true, true
GroupEvent("INCOMING_RESURRECT_CHANGED", "raid2")
GroupEvent("READY_CHECK", "Leader", 30)
answer(raid, "Ready")
GroupEvent("READY_CHECK_FINISHED")
table.remove(expiries, 1)()
assert(raid.incomingStatus.atlas == "RaidFrame-Icon-Rez" and IconOpacity(raid.incomingStatus.icon) > 0)
'''


def verify_group_status(group_source, chrome_source, resurrection_source):
    lua = LuaRuntime()
    lua.execute(MOCK + GROUP_UI + CHROME_UI + STATUS_UI)
    addon = lua.globals().addon
    lua.execute(chrome_source, "DakUnitFrames", addon)
    lua.execute(resurrection_source, "DakUnitFrames", addon)
    lua.execute(group_source, "DakUnitFrames", addon)
    lua.execute(r'''
local pending, accepted, declined, none = Enum.SummonStatus.Pending, Enum.SummonStatus.Accepted,
    Enum.SummonStatus.Declined, Enum.SummonStatus.None
local summonAtlas, resurrectionAtlas = "RaidFrame-Icon-SummonPending", "RaidFrame-Icon-Rez"

local function status(cell, atlas)
    local marker = assert(cell.incomingStatus, "group cell has no status marker")
    local icon = assert(marker.icon, "group marker has no icon")
    if atlas then
        assert(icon.atlas == atlas and IconOpacity(icon) > 0, "expected visible " .. atlas)
    else
        assert(IconOpacity(icon) == 0, "stale center icon")
    end
    return icon
end

partyKind = "party"
addon.InitializeGroupRaid()
local party = BindCell(assert(DakUF_PartyHeader), "party1")
CheckIconCenter(status(party), party)

summons.party1 = pending
GroupEvent("INCOMING_SUMMON_CHANGED", "party1")
local summon = status(party, summonAtlas)
local opacity = IconOpacity(summon)
outOfRange.party1 = true
GroupEvent("UNIT_IN_RANGE_UPDATE", "party1")
assert(IconOpacity(summon) == opacity and party.visual.alpha < 1,
    "range fade made an incoming summon harder to see")
for _, status in ipairs({accepted, declined, none}) do
    summons.party1 = status
    GroupEvent("INCOMING_SUMMON_CHANGED", "party1")
    assert(IconOpacity(summon) == 0, "a resolved summon is still pending")
end

summons.party1, resurrects.party1, dead.party1 = pending, true, true
GroupEvent("INCOMING_RESURRECT_CHANGED", "party1")
status(party, summonAtlas)
summons.party1 = none
GroupEvent("INCOMING_SUMMON_CHANGED", "party1")
status(party, resurrectionAtlas)
combat = true
resurrects.party1 = secretFalse
GroupEvent("INCOMING_RESURRECT_CHANGED", "party1")
status(party)
resurrects.party1 = secretTrue
GroupEvent("INCOMING_RESURRECT_CHANGED", "party1")
status(party, resurrectionAtlas)
combat = false

opts.hideIncomingResurrection = true
GroupEvent("INCOMING_RESURRECT_CHANGED", "party1")
status(party)
summons.party1 = pending
GroupEvent("INCOMING_SUMMON_CHANGED", "party1")
status(party, summonAtlas)
opts.hideIncomingResurrection = false
disconnected.party1 = true
GroupEvent("UNIT_CONNECTION", "party1")
status(party)
disconnected.party1 = false
GroupEvent("UNIT_CONNECTION", "party1")
status(party, summonAtlas)
party:SetAttribute("unit", nil)
status(party)
BindCell(DakUF_PartyHeader, "party2")
status(party)

DakUF_PartyHeader:Hide()
partyKind = "raid"
summons.raid1 = pending
GroupEvent("GROUP_ROSTER_UPDATE")
local raid = BindCell(assert(DakUF_RaidHeader), "raid1")
CheckIconCenter(status(raid, summonAtlas), raid)
summons.raid1, resurrects.raid1, dead.raid1 = none, true, true
GroupEvent("INCOMING_RESURRECT_CHANGED", "raid1")
status(raid, resurrectionAtlas)
resurrects.raid1, dead.raid1 = false, false
GroupEvent("UNIT_HEALTH", "raid1")
status(raid)
''')
    print("PASS: centered party and raid icons, summon priority, resurrection transitions and rebinding")


    if "READY_CHECK_FINISHED" in group_source:
        lua = LuaRuntime()
        lua.execute(MOCK + GROUP_UI + CHROME_UI + STATUS_UI + READY_CHECK_UI)
        addon = lua.globals().addon
        for source in (chrome_source, resurrection_source, group_source):
            lua.execute(source, "DakUnitFrames", addon)
        lua.execute(READY_CHECK_TESTS)
        print("PASS: party and raid ready responses, timeout, rebinding, overlapping checks and restored center icons")


if __name__ == "__main__":
    src = ROOT / "DakUnitFrames"
    verify_group_status(
        *(src.joinpath(name).read_text() for name in ("GroupRaid.lua", "BarChrome.lua", "IncomingResurrection.lua"))
    )
