"""Exercise WoW Forever display names through Dak's actual frame handlers."""

from lupa.lua51 import LuaRuntime

UNIT_NAMES = r'''
local identities = {}
local opaqueNames = {}
local defaultUnitName = UnitName
local defaultIsPlayer = UnitIsPlayer
local isSecret = issecretvalue

function SetNameplateTestIdentity(unit, first, surname, player)
    identities[unit] = {first = first, surname = surname, player = player}
end

function RestrictedNameplateTestName(displayName)
    local function refuse()
        error("Tried to inspect a restricted name in Lua")
    end
    local token = setmetatable({}, {__concat = refuse, __tostring = refuse, __index = refuse})
    opaqueNames[token] = displayName
    return token
end

function issecretvalue(value)
    return opaqueNames[value] ~= nil or (isSecret and isSecret(value)) or false
end

function RegionalUniqueNamesEnabled()
    return disableRegionalTestNames ~= true
end

function UnitName(unit)
    local info = identities[unit]
    if info then return info.first, info.surname end
    return defaultUnitName(unit)
end

function UnitIsPlayer(unit)
    local info = identities[unit]
    if info then return info.player end
    return defaultIsPlayer(unit)
end

Constants = Constants or {}
Constants.CharacterNameSeparatorConsts = {CHARACTERNAME_SURNAME_SEPARATOR = " "}

function AllowNativeTestNameFormatting(label)
    local setFormattedText = label.SetFormattedText
    function label:SetFormattedText(format, ...)
        self.protectedNameArgs = {...}
        local readable = {...}
        for index, value in ipairs(readable) do
            readable[index] = opaqueNames[value] or value
        end
        setFormattedText(self, format, unpack(readable))
    end
end
'''


NAMEPLATES = r'''
function addon.GetUnitClassColor() end
local controller = addon.CreateNameplateController(function() return settings end)
controller:Apply()

local unit = "nameplate1"
local plate, native = makePlate(unit)
SetNameplateTestIdentity(unit, "Etta", "Brightstar", true)
Fire("NAME_PLATE_UNIT_ADDED", unit)
local visual = assert(customPlate(native))
assert(visible(visual), "The player nameplate detached during initialization")
assert(visual.name.text == "Etta Brightstar", "Player nameplate omitted the surname")

SetNameplateTestIdentity(unit, "Etta", "", true)
Fire("UNIT_NAME_UPDATE", unit)
assert(visual.name.text == "Etta", "Empty surname left extra characters")

SetNameplateTestIdentity(unit, "Etta Brightstar", nil, true)
Fire("UNIT_NAME_UPDATE", unit)
assert(visual.name.text == "Etta Brightstar", "A complete name was changed")

local opaqueFirst = RestrictedNameplateTestName("Etta")
local opaqueSurname = RestrictedNameplateTestName("Brightstar")
AllowNativeTestNameFormatting(visual.name)
SetNameplateTestIdentity(unit, opaqueFirst, opaqueSurname, true)
Fire("UNIT_NAME_UPDATE", unit)
assert(visual.name.text == "Etta Brightstar", "Native label did not render the restricted full name")
assert(rawequal(visual.name.protectedNameArgs[1], opaqueFirst) and
       rawequal(visual.name.protectedNameArgs[2], opaqueSurname), "Restricted name was inspected before native display")

SetNameplateTestIdentity(unit, opaqueFirst, nil, true)
Fire("UNIT_NAME_UPDATE", unit)
assert(rawequal(visual.name.text, opaqueFirst), "Restricted first name was not forwarded for native display")

SetNameplateTestIdentity(unit, "Etta", "Brightstar", true)
Fire("UNIT_NAME_UPDATE", unit)
assert(visual.name.text == "Etta Brightstar", "Public surname did not return after a restriction")

local showSurnames = false
function addon.OptionValue(key)
    if key == "showPlayerSurnames" then return showSurnames end
end
controller:RefreshNames()
assert(visual.name.text == "Etta", "Option did not refresh an existing nameplate")

SetNameplateTestIdentity(unit, "Etta Brightstar", nil, true)
Fire("UNIT_NAME_UPDATE", unit)
assert(visual.name.text == "Etta", "The opt-out did not shorten an already-combined public name")

showSurnames = true
controller:RefreshNames()
assert(visual.name.text == "Etta Brightstar", "Option did not restore surname on the same nameplate")

disableRegionalTestNames = true
SetNameplateTestIdentity(unit, "Etta", "OldRealm", true)
Fire("UNIT_NAME_UPDATE", unit)
assert(visual.name.text == "Etta", "A legacy realm name was used as a surname")
disableRegionalTestNames = false

removePlate(plate)
unit = "nameplate2"
SetNameplateTestIdentity(unit, "Scarlet Centurion", nil, false)
reusePlate(plate, unit)
assert(visual.name.text == "Scarlet Centurion", "Recycled NPC plate kept the old player's name")
'''


UNIT_FRAMES = r'''
local _, addon = ...
local player, target, targetTarget = DakUF_player, DakUF_target, DakUF_targettarget
assert(addon.OptionValue("showPlayerSurnames") == true, "Player surnames option must default on")
SetNameplateTestIdentity("player", "Dak", "Starbloom", true)
player.scripts.OnEvent(player, "UNIT_NAME_UPDATE", "player")
assert(player.name.text == "Dak Starbloom", "Dak player frame omitted the surname")

SetNameplateTestIdentity("target", "Etta", "Brightstar", true)
target.scripts.OnEvent(target, "PLAYER_TARGET_CHANGED")
assert(target.name.text == "Etta Brightstar", "Dak target frame omitted the surname")

local opaqueFirst = RestrictedNameplateTestName("Etta")
local opaqueSurname = RestrictedNameplateTestName("Brightstar")
AllowNativeTestNameFormatting(target.name)
SetNameplateTestIdentity("target", opaqueFirst, opaqueSurname, true)
target.scripts.OnEvent(target, "UNIT_NAME_UPDATE", "target")
assert(target.name.text == "Etta Brightstar", "Dak target frame could not render restricted names")
assert(rawequal(target.name.protectedNameArgs[1], opaqueFirst) and
       rawequal(target.name.protectedNameArgs[2], opaqueSurname), "Dak target frame inspected restricted names")

SetNameplateTestIdentity("target", "Scarlet Centurion", nil, false)
target.scripts.OnEvent(target, "PLAYER_TARGET_CHANGED")
assert(target.name.text == "Scarlet Centurion", "Dak target frame kept the previous surname for an NPC")

SetNameplateTestIdentity("targettarget", "Corvin", "Northwind", true)
targetTarget.scripts.OnEvent(targetTarget, "UNIT_NAME_UPDATE", "targettarget")
assert(targetTarget.name.text == "Corvin", "Compact target-of-target label unexpectedly started showing surnames")

local refreshed = 0
function addon.CreateNameplateController(options)
    assert(options().enabled, "Nameplate controller did not get the enabled state")
    return {
        Apply = function() end,
        IsActive = function() return true end,
        RefreshNames = function() refreshed = refreshed + 1 end,
    }
end
addon.SetOptionValue("nameplates", true)
addon.ApplyOption("nameplates")
addon.SetOptionValue("showPlayerSurnames", false)
addon.ApplyOption("showPlayerSurnames")
assert(player.name.text == "Dak", "Option did not refresh the existing player label")
assert(target.name.text == "Scarlet Centurion", "Option changed an NPC name")
assert(refreshed == 1, "Surnames option did not refresh the running nameplate controller")
'''


def verify_player_surnames(surname_source, nameplate_source):
    from test_nameplate_native_boundaries import UI_MOCK

    lua = LuaRuntime()
    lua.execute(UI_MOCK)
    lua.execute(UNIT_NAMES)
    addon = lua.globals().addon
    lua.execute(surname_source, "DakUnitFrames", addon)
    lua.execute(nameplate_source, "DakUnitFrames", addon)
    lua.execute(NAMEPLATES)
    print("PASS: nameplates show player surnames, refresh late names, and preserve restricted and NPC names")
