"""Exercise priority and ordinary aura groups using a model of native filtering."""

from lupa.lua51 import LuaRuntime

from test_aura_cooldown import GROUP_UI, MOCK, ROOT
from test_nameplate_native_boundaries import UI_MOCK
from test_target_range import TARGET_UI


NATIVE_AURA_FILTERS = r'''
local nativeSortMethods = { Default = 0, ExpirationOnly = 1 }
AuraContainerSortMethod = nativeSortMethods
AuraContainerSortDirection = { Normal = 0, Reverse = 1 }

local function restricted()
    error("addon's Lua tried to read an opaque enemy aura")
end
-- Real aura data is inaccessible to the addon. The simulated client retains
-- the information needed for its built-in filters and comparators.
C_UnitAuras = setmetatable({}, { __index = restricted })
AuraUtil = setmetatable({}, { __index = restricted })
local nativeAuras = {}
local function SetNativeAuras(unit, list)
    nativeAuras[unit] = list
end
local function accepts(group, aura, assistable)
    if group.enabled == false then return false end
    for token in group.filter:gmatch("[^|]+") do
        if token ~= "INCLUDE_NAME_PLATE_ONLY" then
            local inverted = token:sub(1, 1) == "!"
            local tag = inverted and token:sub(2) or token
            if inverted == (aura[tag] == true) then return false end
        end
    end
    local filters = group.candidateFilters or group.options.candidateFilters or {}
    local identityAllowed = aura.neverSecret
        or (aura.HELPFUL and assistable)
        or (aura.HARMFUL and not assistable)
    if filters.includeSpellIDs and (not identityAllowed or not filters.includeSpellIDs[aura.spellID]) then return false end
    if filters.excludeSpellIDs and identityAllowed and filters.excludeSpellIDs[aura.spellID] then return false end
    if filters.maxDuration and (aura.duration == 0 or aura.duration > filters.maxDuration) then return false end
    return true
end

local function DisplayedAuras(container, assistable)
    local ordered, result = {}, {}
    if not container.shown or container.enabled == false or not container.unit then return result end
    for _, group in pairs(container.groups) do ordered[#ordered + 1] = group end
    table.sort(ordered, function(a, b)
        return (a.layout or a.options.layout).layoutIndex < (b.layout or b.options.layout).layoutIndex
    end)
    for _, group in ipairs(ordered) do
        local selected = {}
        for index, aura in ipairs(nativeAuras[container.unit] or {}) do
            if accepts(group, aura, assistable) then selected[#selected + 1] = { aura = aura, index = index } end
        end
        local sort = group.sortMethod or group.options.sortMethod
        if sort == nativeSortMethods.ExpirationOnly then
            table.sort(selected, function(a, b)
                local expiryA = a.aura.duration == 0 and math.huge or a.aura.expiry or a.aura.duration
                local expiryB = b.aura.duration == 0 and math.huge or b.aura.expiry or b.aura.duration
                if expiryA == expiryB then return a.index < b.index end
                if group.sortDirection == AuraContainerSortDirection.Reverse
                 or group.options.sortDirection == AuraContainerSortDirection.Reverse then
                    return expiryA > expiryB
                end
                return expiryA < expiryB
            end)
        end
        for i = 1, math.min(#selected, group.maximum or group.cap or group.options.maxFrameCount) do
            result[#result + 1] = selected[i].aura
        end
    end
    return result
end

local function HelpfulAuras()
    local list = {}
    -- Follow the user's screenshot, with generic minutes-long buffs filling
    -- every normal slot before the brief defensive appears.
    for i = 1, 16 do
        list[i] = { spellID = 1330000 + i, duration = 1800, HELPFUL = true, IMPORTANT = true }
    end
    return list
end

local function Occurrences(list, aura)
    local count, first = 0, nil
    for index, value in ipairs(list) do
        if value == aura then
            count = count + 1
            first = first or index
        end
    end
    return count, first
end
'''


NAMEPLATE_UI = r'''
function addon.OptionValue(key) return settings[key] end
'''


TARGET_AURA_UI = r'''
local methods = getmetatable(UIParent).__index
local setAuraGroupEnabled = methods.SetAuraGroupEnabled
function methods:SetAuraGroupEnabled(key, enabled)
    local group = assert(self.groups[key])
    group.assignmentChanges = (group.assignmentChanges or 0) + 1
    setAuraGroupEnabled(self, key, enabled)
end
function methods:SetAuraGroupCandidateFilters(key, filters) assert(self.groups[key]).candidateFilters = filters end
function methods:SetAuraGroupFilterString(key, filter) assert(self.groups[key]).filter = filter end
function methods:SetAuraGroupLayout(key, layout) assert(self.groups[key]).layout = layout end
function methods:SetAuraGroupSortMethod(key, sort, direction)
    local group = assert(self.groups[key])
    group.sortMethod, group.sortDirection = sort, direction
end
function methods:SetEnabled(value) self.enabled = value end
function methods:IsShown() return self.shown end
'''


NAMEPLATE_CASES = r'''
local controller = addon.CreateNameplateController(function() return settings end)
controller:Apply()
local plate, nativeFrame = makePlate("nameplate1")
selectedUnit = plate.unit
Fire("NAME_PLATE_UNIT_ADDED", plate.unit)
local custom = assert(customPlate(nativeFrame))
local container = assert(custom.auras)
assert(visible(container) and not visible(nativeFrame.AurasFrame))
assert(container.groups.knownDefensive.candidateFilters.includeSpellIDs[11958],
    "the nameplate's native whitelist must carry the Forever Ice Block aura ID")

local buffs = HelpfulAuras()
local iceBlock = {
    spellID = 11958, duration = 10, HELPFUL = true, IMPORTANT = true,
    BIG_DEFENSIVE = true, EXTERNAL_DEFENSIVE = true,
}
SetNativeAuras(plate.unit, buffs)
assert(#DisplayedAuras(container, false) > 0, "ordinary buffs are not represented")
buffs[#buffs + 1] = iceBlock
local count, position = Occurrences(DisplayedAuras(container, false), iceBlock)
assert(count == 1 and position == 1,
    "Ice Block must lead the native defensive lane even when its spell identity is opaque")

iceBlock.BIG_DEFENSIVE, iceBlock.EXTERNAL_DEFENSIVE = nil, nil
count, position = Occurrences(DisplayedAuras(container, false), iceBlock)
assert(count == 1 and position == 1, "important Ice Block must sort ahead of the normal buffs when defensive tags are absent")
iceBlock.IMPORTANT = nil
count, position = Occurrences(DisplayedAuras(container, false), iceBlock)
assert(count == 1 and position == 1, "untagged Ice Block needs the short-duration fallback on enemy plates")
iceBlock.neverSecret = true
assert(Occurrences(DisplayedAuras(container, false), iceBlock) == 1,
    "a readable Ice Block appeared in both the spell whitelist and the short-duration fallback")
iceBlock.neverSecret, iceBlock.IMPORTANT = nil, true

settings.nameplateShowImportantBuffs = false
controller:Apply()
assert(Occurrences(DisplayedAuras(container, false), iceBlock) == 1,
    "the major-aura lane lost untagged Ice Block when ordinary important buffs were switched off")
settings.nameplateShowPriorityBuffs = false
controller:Apply()
assert(not visible(container) or Occurrences(DisplayedAuras(container, false), iceBlock) == 0,
    "disabling important and priority buffs left the defensive lane enabled")
settings.nameplateShowPriorityBuffs, settings.nameplateShowImportantBuffs = true, true
controller:Apply()

settings.auras = false
controller:Apply()
assert(not visible(container) and visible(nativeFrame.AurasFrame), "the global aura option did not restore Blizzard's own auras")
settings.auras = true
controller:Apply()
assert(visible(container) and Occurrences(DisplayedAuras(container, false), iceBlock) == 1,
    "reenabling Dak auras did not restore the major defensive")

removePlate(plate)
assert(not visible(container) and #DisplayedAuras(container, false) == 0, "a recycled nameplate kept the defensive visible")
reusePlate(plate, "nameplate2")
SetNativeAuras(plate.unit, HelpfulAuras())
assert(visible(container) and container.unit == plate.unit and Occurrences(DisplayedAuras(container, false), iceBlock) == 0,
    "a recycled nameplate used the previous unit's defensive")
'''


TARGET_CASES = r'''
TargetEvent("PLAYER_LOGIN")
local container = assert(DakUF_target.auras)
assert(container.groups.knownDefensive.options.candidateFilters.includeSpellIDs[11958],
    "the target frame's native whitelist must carry the Forever Ice Block aura ID")
local buffs = HelpfulAuras()
local iceBlock = {
    spellID = 11958, duration = 10, HELPFUL = true, IMPORTANT = true,
    BIG_DEFENSIVE = true, EXTERNAL_DEFENSIVE = true,
}
SetNativeAuras("target", buffs)
combat = true
TargetEvent("PLAYER_TARGET_CHANGED")
local normalCount = #DisplayedAuras(container, false)
assert(normalCount > 0 and normalCount < #buffs, "the ordinary aura row must fill before this scenario adds Ice Block")
buffs[#buffs + 1] = iceBlock
local count, position = Occurrences(DisplayedAuras(container, false), iceBlock)
assert(count == 1 and position == 1, "unit frames dropped or duplicated Ice Block behind the full ordinary buff row")

iceBlock.BIG_DEFENSIVE, iceBlock.EXTERNAL_DEFENSIVE, iceBlock.IMPORTANT = nil, nil, nil
count, position = Occurrences(DisplayedAuras(container, false), iceBlock)
assert(count == 1 and position == 1, "untagged Ice Block must sort ahead of the ordinary long-duration buffs")
iceBlock.neverSecret = true
assert(Occurrences(DisplayedAuras(container, false), iceBlock) == 1,
    "a readable Ice Block showed up twice on the target frame")

combat = false
addon.SetOptionValue("hideTargetAuras", true)
addon.ApplyOption("hideTargetAuras")
assert(#DisplayedAuras(container, false) == 0, "Hide Target Auras kept the defensive visible")
addon.SetOptionValue("hideTargetAuras", false)
addon.ApplyOption("hideTargetAuras")
assert(Occurrences(DisplayedAuras(container, false), iceBlock) == 1, "reenabling unit frame auras dropped Ice Block")

local assignments = {}
for key, group in pairs(container.groups) do assignments[key] = group.assignmentChanges or 0 end
SetNativeAuras("target", HelpfulAuras())
TargetEvent("PLAYER_TARGET_CHANGED")
assert(Occurrences(DisplayedAuras(container, false), iceBlock) == 0, "unit frame retained previous target's defensive")
for key, group in pairs(container.groups) do
    assert(group.assignmentChanges >= assignments[key] + 2,
        "target swap must release native assignments even though the target unit token is unchanged: " .. key)
end
absent = true
TargetEvent("PLAYER_TARGET_CHANGED")
assert(#DisplayedAuras(container, false) == 0, "a missing target retained the aura row")
'''


def verify_priority_auras(aura_source, nameplates_source, core_source, options_source):
    lua = LuaRuntime()
    lua.execute(UI_MOCK + NAMEPLATE_UI)
    addon = lua.globals().addon
    lua.execute(aura_source, "DakUnitFrames", addon)
    lua.execute(nameplates_source, "DakUnitFrames", addon)
    lua.execute(NATIVE_AURA_FILTERS + NAMEPLATE_CASES)

    lua = LuaRuntime()
    lua.execute(MOCK + GROUP_UI + TARGET_UI + TARGET_AURA_UI)
    addon = lua.globals().addon
    lua.execute(options_source, "DakUnitFrames", addon)
    lua.execute("function addon.InitializeOptions() end")
    lua.execute(aura_source, "DakUnitFrames", addon)
    lua.execute(core_source, "DakUnitFrames", addon)
    lua.execute(NATIVE_AURA_FILTERS + TARGET_CASES)
    print("PASS: priority defensives stay visible ahead of full aura rows, combat identity, and frame recycling")


if __name__ == "__main__":
    addon_path = ROOT / "DakUnitFrames"
    verify_priority_auras(*(addon_path.joinpath(name).read_text() for name in (
        "PriorityAuras.lua", "Nameplates.lua", "Core.lua", "Options.lua",
    )))
