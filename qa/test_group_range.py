"""Check party and raid range styling with public and opaque unit data."""

from lupa.lua51 import LuaRuntime

from test_aura_cooldown import GROUP_UI, MOCK, ROOT
from test_group_chrome import CHROME_UI


RANGE_UI = r'''
local secrets = {}
local function opaque(value)
    local token = {}
    secrets[token] = value
    return token
end
function issecretvalue(value) return secrets[value] ~= nil end
local function reveal(value)
    if issecretvalue(value) then return secrets[value] end
    return value
end

opaqueFalse, opaqueTrue, opaqueUnit = opaque(false), opaque(true), opaque("party1")
secretSelections = {}
local function selectValue(condition, yes, no)
    local result = reveal(condition)
    assert(type(result) == "boolean", "native range selector needs a boolean")
    if result then return yes end
    return no
end
function C_CurveUtil.EvaluateColorValueFromBoolean(condition, yes, no)
    local result = selectValue(condition, yes, no)
    if issecretvalue(condition) then
        secretSelections[condition] = true
        return opaque(reveal(result))
    end
    return result
end

function CreateColor(r, g, b, a)
    return {
        r = r, g = g, b = b, a = a or 1,
        GetRGB = function() return r, g, b end,
        GetRGBA = function() return r, g, b, a or 1 end,
    }
end
local methods = getmetatable(UIParent).__index
function methods:SetAlpha(alpha) self.alpha = reveal(alpha) end
function methods:SetAlphaFromBoolean(condition, yes, no)
    self:SetAlpha(selectValue(condition, yes, no))
end
function methods:SetVertexColor(r, g, b)
    self.vertexColor = {reveal(r), reveal(g), reveal(b)}
end
function methods:SetStatusBarColor(r, g, b)
    self:GetStatusBarTexture():SetVertexColor(r, g, b)
end
function GroupEvent(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
    end
end

range, classes, powers = {}, {}, {}
function UnitInRange(unit)
    assert(type(unit) == "string", "addon queried range with an opaque event payload")
    local result = range[unit]
    if result then return result[1], result[2] end
    return true, true
end
function addon.GetUnitClassColor(unit)
    local color = classes[unit]
    if color then return CreateColor(unpack(color)) end
end
PowerBarColor.ENERGY = {r = 1, g = .85, b = 0}
function UnitPowerType(unit) return 0, powers[unit] or "MANA" end
'''


def verify_group_range(group_source, chrome_source):
    lua = LuaRuntime()
    lua.execute(MOCK + GROUP_UI + CHROME_UI + RANGE_UI)
    addon = lua.globals().addon
    lua.execute(chrome_source, "DakUnitFrames", addon)
    lua.execute(group_source, "DakUnitFrames", addon)
    lua.execute(r'''
local function assertColor(bar, r, g, b)
    local color = assert(bar:GetStatusBarTexture().vertexColor, "bar is missing its fill color")
    assert(color[1] == r and color[2] == g and color[3] == b, "bar lost its current in-range color")
end

local function assertGray(bar)
    local color = assert(bar:GetStatusBarTexture().vertexColor, "bar is missing its fill color")
    local r, g, b = unpack(color)
    assert(r == g and g == b and r > 0 and r < 1, "out-of-range fill must be gray")
end

local function bind(header, index, unit)
    local cell = assert(header[index])
    cell:SetAttribute("unit", unit)
    cell:Show()
    return cell
end

local function checkOut(cell)
    assertGray(cell.health)
    assertGray(cell.power)
    assert(cell.alpha == .8 and cell.visual.alpha == .55, "range fade replaced the configured group opacity")
    assert(cell.cleanse.alpha == 0 and cell.cleanse:IsAuraSlotEnabled("cleanse"),
        "out-of-range dispel tint must be hidden without disabling the native aura slot")
    assert(cell.health.value == 720 and cell.power.value == 50, "range styling changed health or power")
end

local function checkNormal(cell, r, g, b, powerR, powerG, powerB)
    assertColor(cell.health, r, g, b)
    assertColor(cell.power, powerR, powerG, powerB)
    assert(cell.visual.alpha == 1 and cell.cleanse.alpha == 1, "normal state carried a range fade")
end

opts.groupFrameOpacity = 80
partyKind = "party"
classes.party1, classes.party2 = {.9,.4,.1}, {.2,.5,.9}
range.party1, range.party2 = {false,true}, {false,false}
addon.InitializeGroupRaid()
local party = assert(DakUF_PartyHeader)
local one = bind(party, 1, "party1")
local two = bind(party, 2, "party2")
checkOut(one)
checkNormal(two, .2,.5,.9, 0,0,1)

combat = true
range.party1 = {opaqueFalse,opaqueTrue}
GroupEvent("UNIT_IN_RANGE_UPDATE", "party1")
checkOut(one)
assert(secretSelections[opaqueFalse] and secretSelections[opaqueTrue],
    "opaque range and checked flags did not reach the native boolean selector")
range.party1 = {opaqueFalse,opaqueFalse}
GroupEvent("UNIT_IN_RANGE_UPDATE", "party1")
checkNormal(one, .9,.4,.1, 0,0,1)

range.party1 = {false,true}
GroupEvent("UNIT_IN_RANGE_UPDATE", "party1")
classes.party1, powers.party1 = {.65,.2,.85}, "ENERGY"
GroupEvent("UNIT_NAME_UPDATE", "party1")
GroupEvent("UNIT_DISPLAYPOWER", "party1")
checkOut(one)
range.party1, range.party2 = {opaqueTrue,opaqueTrue}, {false,true}
GroupEvent("UNIT_IN_RANGE_UPDATE", opaqueUnit)
checkNormal(one, .65,.2,.85, 1,.85,0)
checkOut(two)
combat = false

local recycled = bind(party, 2, "party3")
assert(recycled == two and recycled.buffs.unit == "party3")
checkNormal(recycled, .27,.34,.45, 0,0,1)
range.party3 = {false,true}
GroupEvent("UNIT_IN_RANGE_UPDATE", "party3")
checkOut(recycled)
recycled:SetAttribute("unit", nil)
assert(not recycled.boundUnit and recycled.visual.alpha == 1 and recycled.cleanse.alpha == 1,
    "pooled group cell kept an earlier unit's range fade")

party:Hide()
partyKind = "raid"
GroupEvent("GROUP_ROSTER_UPDATE")
classes.raid1 = {.7,.78,.8}
range.raid1 = {false,true}
local raid = bind(assert(DakUF_RaidHeader), 1, "raid1")
checkOut(raid)
range.raid1 = {true,true}
GroupEvent("UNIT_IN_RANGE_UPDATE", "raid1")
checkNormal(raid, .7,.78,.8, 0,0,1)
''')
    print("PASS: party and raid grayscale, live range changes, opaque flags, and pooled cell reset")


if __name__ == "__main__":
    addon_path = ROOT / "DakUnitFrames"
    verify_group_range(
        (addon_path / "GroupRaid.lua").read_text(),
        (addon_path / "BarChrome.lua").read_text(),
    )
