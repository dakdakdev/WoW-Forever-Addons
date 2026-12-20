"""Exercise group layout tiers through preview controls and roster events."""

from lupa.lua51 import LuaRuntime

from test_aura_cooldown import GROUP_UI, MOCK, ROOT
from test_group_chrome import CHROME_UI


PROFILE_UI = r'''
local methods = getmetatable(UIParent).__index
local baseCreateFrame = CreateFrame
local buttons, specs = {}, {}
function CreateFrame(kind, name, parent, template)
    assert(not (combat and template == "SecureGroupHeaderTemplate"), "secure header created in combat")
    local frame = baseCreateFrame(kind, name, parent, template)
    if kind == "Button" and parent and parent == DakUILayoutWindow then
        buttons[#buttons + 1] = frame
    end
    return frame
end

local function checkGeometryWrite(frame)
    local secure = "SecureGroupHeaderTemplate"
    local isGroupCell = frame.kind == "Button" and frame.parent and frame.parent.template == secure
    assert(not (combat and (frame.template == secure or isGroupCell)), "protected group geometry changed in combat")
end

for _, name in ipairs({"SetPoint", "ClearAllPoints", "SetSize", "SetAttribute"}) do
    local base = methods[name]
    methods[name] = function(self, ...)
        checkGeometryWrite(self)
        return base(self, ...)
    end
end

function methods:SetText(text) self.text = text end
function addon.TrackLayoutComponent(frame, spec) specs[frame] = spec end

rosterCount, instanceType, instanceCapacity, instanceID = 0, "none", 0, 0
function GetNumGroupMembers() return rosterCount end
function GetRaidRosterInfo(index) return "Member " .. index, 0, math.ceil(index / 5) end
function GetInstanceInfo()
    return "Localized instance name", instanceType, 1, "", instanceCapacity, false, false, instanceID, rosterCount
end
function UnitFullName() return "Tester", "Forever" end
opaqueCapacity = {}
function issecretvalue(value) return value == opaqueCapacity end

function VisibleGroupPreview(count)
    local currentFrame, currentSpec
    for frame, spec in pairs(specs) do
        if frame:IsShown() then
            assert(not currentFrame, "two group previews are visible")
            currentFrame, currentSpec = frame, spec
        end
    end
    assert(currentFrame, "no group preview is visible")
    local shown = 0
    for _, cell in ipairs(currentFrame.cells) do
        if cell:IsShown() then shown = shown + 1 end
    end
    assert(shown == count, "preview shows " .. shown .. " members instead of " .. count)
    return currentFrame, currentSpec
end

function OpenGroupPreview(buttonTitle, count)
    for _, button in ipairs(buttons) do
        if button.text == buttonTitle then
            assert(button.scripts.OnClick, buttonTitle .. " has no click handler")
            button.scripts.OnClick(button, "LeftButton")
            return VisibleGroupPreview(count)
        end
    end
    local available = {}
    for _, button in ipairs(buttons) do available[#available + 1] = button.text or "?" end
    error("missing preview button " .. buttonTitle .. " (available: " .. table.concat(available, ", ") .. ")")
end
'''


LAYOUT_TEST = r'''
local function geometry(w, h, x, y)
    return { w, h, x, y }
end

local function checkGeometry(w, h, x, y, expected, label)
    assert(w == expected[1] and h == expected[2] and x == expected[3] and y == expected[4],
        ("%s: expected %dx%d at %d,%d but got %dx%d at %d,%d"):format(
            label, expected[1], expected[2], expected[3], expected[4], w, h, x, y))
end

local function checkLayout(kind, capacity, expected, label)
    local w, h, x, y = addon.GetGroupLayout(kind, capacity)
    checkGeometry(w, h, x, y, expected, label)
end

local function checkFrame(header, expected, label)
    local point = assert(header.point)
    assert(point[1] == "TOPLEFT" and point[2] == UIParent and point[3] == "TOPLEFT")
    checkGeometry(header[1]:GetWidth(), header[1]:GetHeight(), point[4], -point[5], expected, label)
    assert(header[#header]:GetWidth() == expected[1] and header[#header]:GetHeight() == expected[2],
        label .. " left recycled cells with stale dimensions")
end

local function editTier(title, size, expected)
    local frame, spec = OpenGroupPreview(title, size)
    local columns = math.ceil(size / 5)
    spec.setPosition(expected[3] - UIParent:GetWidth() / 2, UIParent:GetHeight() / 2 - expected[4])
    spec.setSize(columns * expected[1] + (columns - 1) * 4, 5 * expected[2] + 4 * 3)
    local point = assert(frame.point)
    checkGeometry(frame.cells[1]:GetWidth(), frame.cells[1]:GetHeight(), point[4], -point[5], expected, title)
end

local function join(kind, count, zoneType, capacity, zoneID, event)
    partyKind, rosterCount = kind, count
    instanceType, instanceCapacity, instanceID = zoneType, capacity, zoneID
    GroupEvent(event or "GROUP_ROSTER_UPDATE")
end

local legacyParty = geometry(132, 44, 115, 144)
local legacyRaid = geometry(114, 46, 74, 187)
local party = geometry(148, 58, 125, 330)
local raid10 = geometry(126, 48, 125, 330)
local raid20 = geometry(92, 40, 220, 270)
local raid40 = geometry(63, 32, 30, 420)

DakUnitFramesDB = {
    options = {
        partyFrames = true, raidFrames = true,
        partyCellWidth = legacyParty[1], partyCellHeight = legacyParty[2],
        raidCellWidth = legacyRaid[1], raidCellHeight = legacyRaid[2],
    },
    groupPositions = { party = {legacyParty[3], legacyParty[4]}, raid = {legacyRaid[3], legacyRaid[4]} },
}
addon.InitializeProfiles()
addon.InitializeGroupRaid()
assert(not DakUF_PartyHeader and not DakUF_RaidHeader, "starting solo eagerly created secure groups")
checkLayout("party", true, legacyParty, "legacy party geometry")
for _, capacity in ipairs({10, 20}) do
    checkLayout("raid", capacity, legacyRaid, "legacy raid geometry for " .. capacity)
end
do
    local w, h, x, y = addon.GetGroupLayout("raid", 40)
    assert(x == legacyRaid[3] and y == legacyRaid[4], "large raids lost their saved legacy anchor")
    assert(w < legacyRaid[1] and h < legacyRaid[2], "large raids inherited oversized legacy cells")
end

addon.ShowLayoutTools()
editTier("Raid 10", 10, raid10)
editTier("Party 5", 5, party)
editTier("Raid 20", 20, raid20)
editTier("Raid 40", 40, raid40)
checkLayout("party", true, party, "independent party geometry")
checkLayout("raid", 10, raid10, "independent ten-player geometry")
checkLayout("raid", 20, raid20, "independent twenty-player geometry")
checkLayout("raid", 40, raid40, "independent forty-player geometry")
do
    local _, spec = OpenGroupPreview("Raid 20", 20)
    combat = true
    spec.reset()
    spec.setPosition(0, 0)
    spec.setSize(400, 400)
    checkLayout("raid", 20, raid20, "combat cannot change saved preview geometry")
    combat = false

    spec.reset()
    local w, h = addon.GetGroupLayout("raid", 20)
    assert(w ~= legacyRaid[1] or h ~= legacyRaid[2], "reset did not restore automatic size for this tier")
    checkLayout("raid", 10, raid10, "reset affected neighboring ten-player tier")
    checkLayout("raid", 40, raid40, "reset affected neighboring forty-player tier")
    spec.setPosition(raid20[3] - UIParent:GetWidth() / 2, UIParent:GetHeight() / 2 - raid20[4])
    spec.setSize(4 * raid20[1] + 3 * 4, 5 * raid20[2] + 4 * 3)
end
addon.HideLayoutTools(false)

local payload = assert(addon.ExportProfile())
local imported = assert(addon.ImportProfile(payload, "Imported Group Layouts"))
local profile = assert(DakUnitFramesDB.profileStore.profiles[imported])
for key, expected in pairs({party = party, raid10 = raid10, raid20 = raid20, raid40 = raid40}) do
    local position = assert(profile.groupPositions[key], "profile export lost " .. key .. " position")
    assert(position[1] == expected[3] and position[2] == expected[4], "profile export changed " .. key .. " position")
    assert(profile.options[key .. "CellWidth"] == expected[1] and profile.options[key .. "CellHeight"] == expected[2],
        "profile export lost " .. key .. " size")
end

join("party", 5, "none", 0, 0)
checkFrame(assert(DakUF_PartyHeader), party, "native party header")
combat = true
join("raid", 9, "none", 0, 0)
assert(not DakUF_RaidHeader, "first raid header initialized in combat")
combat = false
GroupEvent("PLAYER_REGEN_ENABLED")
local raidHeader = assert(DakUF_RaidHeader, "raid header was not initialized after combat")
checkFrame(raidHeader, raid10, "nine-player raid")
join("raid", 12, "none", 0, 0)
checkFrame(raidHeader, raid20, "twelve-player raid")
join("raid", 22, "none", 0, 0)
checkFrame(raidHeader, raid40, "twenty-two-player raid")
join("raid", 8, "raid", 20, 173, "PLAYER_ENTERING_WORLD")
checkFrame(raidHeader, raid20, "partially filled twenty-player raid instance")
join("raid", 12, "raid", opaqueCapacity, 173)
checkFrame(raidHeader, raid20, "raid with restricted instance capacity")
join("raid", 8, "pvp", 0, 529, "PLAYER_ENTERING_WORLD")
checkFrame(raidHeader, raid20, "Arathi Basin with unknown capacity")
join("raid", 8, "pvp", 10, 489, "PLAYER_ENTERING_WORLD")
checkFrame(raidHeader, raid10, "Warsong Gulch raid")

combat = true
join("raid", 8, "pvp", 0, 30, "PLAYER_ENTERING_WORLD")
checkFrame(raidHeader, raid10, "combat-deferred Alterac Valley geometry")
combat = false
GroupEvent("PLAYER_REGEN_ENABLED")
checkFrame(raidHeader, raid40, "partially filled Alterac Valley with unknown capacity")
addon.ShowLayoutTools()
assert(VisibleGroupPreview(40))
addon.HideLayoutTools(false)
join("raid", 5, "pvp", 40, 30)
checkFrame(raidHeader, raid40, "Alterac Valley roster fluctuation")
do
    local saved = DakUnitFramesDB.groupPositions.raid40
    local previousX = saved[1]
    saved[1] = UIParent:GetWidth()
    addon.ApplyGroupLayout()
    local w, h, x, y = addon.GetGroupLayout("raid", 40)
    local rightAligned = geometry(w, h, x, y)
    assert(x + (8 * w + 7 * 4) <= UIParent:GetWidth(), "raid preview extends beyond the screen")
    checkFrame(raidHeader, rightAligned, "partially filled raid keeps its full-size preview anchor")
    join("raid", 40, "pvp", 40, 30)
    checkFrame(raidHeader, rightAligned, "filling the roster preserves cell sizes and anchor")
    saved[1] = previousX
end
join("raid", 6, "none", 0, 0, "PLAYER_ENTERING_WORLD")
checkFrame(raidHeader, raid10, "raid after leaving Alterac Valley")
join("party", 4, "none", 0, 0)
checkFrame(DakUF_PartyHeader, party, "party after leaving raid")
'''


def verify_group_layout_profiles(group_source, chrome_source, layout_source, profile_source, options_source):
    lua = LuaRuntime()
    lua.execute(MOCK + GROUP_UI + CHROME_UI + PROFILE_UI)
    addon = lua.globals().addon
    for source in (profile_source, chrome_source, options_source, group_source, layout_source):
        lua.execute(source, "DakUnitFrames", addon)
    lua.execute(LAYOUT_TEST)
    print("PASS: independent group layout tiers, solo editing, legacy profiles, instance capacity, Alterac Valley, and combat deferral")


if __name__ == "__main__":
    addon_path = ROOT / "DakUnitFrames"
    verify_group_layout_profiles(*(addon_path.joinpath(name).read_text() for name in (
        "GroupRaid.lua", "BarChrome.lua", "LayoutTools.lua", "Profiles.lua", "Options.lua",
    )))
