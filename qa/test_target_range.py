"""Exercise the target frame's spell-range fade against simulated Forever APIs."""

from lupa.lua51 import LuaRuntime

from test_aura_cooldown import GROUP_UI, MOCK, ROOT


TARGET_UI = r'''
local methods = getmetatable(UIParent).__index
for name in string.gmatch([[
    RegisterForDrag SetBackdrop SetBackdropColor SetBlendMode SetClampedToScreen
    SetDrawBling SetDurationText SetFrameStrata SetHighlightTexture SetPreview SetVertexColor
]], "%S+") do
    methods[name] = function() end
end

local objects = {}
local createFrame = CreateFrame
function CreateFrame(...)
    local frame = createFrame(...)
    objects[#objects + 1] = frame
    return frame
end

local secret = setmetatable({}, {
    __tostring = function() error("the addon tried to read a secret result") end,
})
secretRange = secret
function issecretvalue(value) return rawequal(value, secret) end

function methods:SetAlpha(alpha)
    assert(type(alpha) == "number" and not issecretvalue(alpha), "passed secret data to SetAlpha")
    assert(alpha >= 0 and alpha <= 1, "invalid opacity")
    self.alpha = alpha
end
function methods:GetAlpha() return self.alpha or 1 end
function methods:GetEffectiveAlpha()
    return self:GetAlpha() * (self.parent and self.parent:GetEffectiveAlpha() or 1)
end
function methods:CreateFontString() return CreateFrame("FontString", nil, self) end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:RegisterUnitEvent(event, ...) self.events[event] = {...} end
function methods:HookScript(script, fn)
    local prior = self.scripts[script]
    if prior then
        self.scripts[script] = function(...)
            prior(...)
            fn(...)
        end
    else
        self.scripts[script] = fn
    end
end

function TargetEvent(event, unit, ...)
    local count = #objects
    for i = 1, count do
        local frame = objects[i]
        local registration = frame.events[event]
        local matches = registration == true
        if type(registration) == "table" then
            for _, watchedUnit in ipairs(registration) do
                if unit == watchedUnit then matches = true end
            end
        end
        if matches and frame.scripts.OnEvent then
            frame.scripts.OnEvent(frame, event, unit, ...)
        end
    end
end

function Tick(seconds)
    for _, frame in ipairs(objects) do
        if frame:IsVisible() and frame.scripts.OnUpdate then
            frame.scripts.OnUpdate(frame, seconds)
        end
    end
end

SlashCmdList = {}
function RegisterUnitWatch() end
function UnregisterUnitWatch() end
function geterrorhandler() return error end
function UnitIsPlayer() return false end
function UnitReaction() return 3 end
function UnitClass() return "Priest", "PRIEST", 5 end
function UnitCanAttack(player, unit)
    assert(player == "player")
    return unit == "target" and not friendly
end
function UnitCanAssist(player, unit)
    assert(player == "player")
    return unit == "target" and friendly == true
end
function UnitIsUnit(a, b) return a == b end
function UnitIsDeadOrGhost(unit) return unit == "target" and dead == true end
function UnitExists(unit) return unit ~= "target" or not absent end

function addon.GetDefaultLayout() return {180, 36, 12}, {100, 100} end
function addon.CreateCastBar(parent) return CreateFrame("StatusBar", nil, parent) end
function addon.GetExecuteRule() return nil end
function addon.InvalidateExecuteRule() end
function addon.InitializeMinimap() return true end
function addon.StyleUIButton() end
function addon.ShowAlignmentGrid() end
function addon.HideAlignmentGrid() end
DakUnitFramesDB = {options = {unitFrameOpacity = 80, minimap = true, nameplates = false}}
'''


SPELLBOOK = r'''
local spells, slots, lines = {}, {}, {}
class, classID = "PRIEST", 5
distance, talentBonus = 20, 0
spellBookScans, rangeChecks, probeIDs = 0, 0, {}

function UnitClass() return class, class, classID end
Enum.SpellBookSpellBank = {Player = 0, Pet = 1}
Enum.SpellBookItemType = {None = 0, Spell = 1, Flyout = 2, PetAction = 3, FutureSpell = 4}

function SetSpellBook(active, general, inactive)
    slots, lines = {}, {}
    for tab, entries in ipairs({general or {}, active, inactive or {}}) do
        lines[tab] = {
            name = tab == 1 and "General" or "Specialization",
            itemIndexOffset = #slots,
            numSpellBookItems = #entries,
            offSpecID = tab == 3 and 256 or nil,
        }
        for _, spell in ipairs(entries) do
            slots[#slots + 1] = spell
            spells[spell.spellID] = spell
            spells[spell.actionID] = spell
        end
    end
end

function MakeSpell(id, max, options)
    options = options or {}
    return {
        spellID = options.override or id,
        actionID = id,
        name = "Spell " .. id,
        isPassive = options.passive or false,
        isOffSpec = options.offSpec or false,
        itemType = options.future and Enum.SpellBookItemType.FutureSpell or Enum.SpellBookItemType.Spell,
        minRange = options.min or 0,
        maxRange = max,
        helpful = options.helpful or false,
        harmful = not options.helpful,
        canExtend = options.canExtend or false,
        noUnitTarget = options.noUnitTarget or false,
        unknown = options.unknown,
    }
end

local function requirePlayerBank(bank)
    assert(bank == Enum.SpellBookSpellBank.Player, "target range scanned a pet bank")
end
local function inRange(spell, unit)
    rangeChecks = rangeChecks + 1
    assert(unit == "target" or unit == nil, "target range queried an unrelated unit")
    if not spell or spell.isPassive or spell.isOffSpec or spell.noUnitTarget
     or spell.itemType ~= Enum.SpellBookItemType.Spell or spell.helpful == not friendly
     or absent or dead then return nil end
    if spell.unknown == "secret" then return secretRange end
    if spell.unknown == "invalid" then return nil end
    if spell.unknown == "error" then error("range unavailable") end
    return distance >= spell.minRange and distance <= spell.maxRange + (spell.canExtend and talentBonus or 0)
end

C_SpellBook = {
    GetNumSpellBookSkillLines = function() spellBookScans = spellBookScans + 1; return #lines end,
    GetSpellBookSkillLineInfo = function(tab) return lines[tab] end,
    GetSpellBookItemInfo = function(slot, bank) requirePlayerBank(bank); return slots[slot] end,
    IsSpellKnown = function(id)
        for _, item in ipairs(slots) do
            if (item.spellID == id or item.actionID == id) and item.itemType == Enum.SpellBookItemType.Spell
             and not item.isOffSpec then return true end
        end
        return false
    end,
}
C_Spell = {
    GetSpellInfo = function(id) return spells[id] end,
    IsSpellHarmful = function(id) return spells[id] and spells[id].harmful or false end,
    IsSpellHelpful = function(id) return spells[id] and spells[id].helpful or false end,
    IsSpellInRange = function(id, unit)
        probeIDs[id] = (probeIDs[id] or 0) + 1
        return inRange(spells[id], unit)
    end,
}
'''


RANGE_CASES = r'''
local shadowWordPain = MakeSpell(589, 30, {canExtend = true})
local shortSpell = MakeSpell(15407, 20)
local scouts = {MakeSpell(2096, 100)}
SetSpellBook({
    shortSpell, shadowWordPain,
    MakeSpell(8001, 150, {passive = true}),
    MakeSpell(8002, 150, {future = true}),
    MakeSpell(8003, 25, {noUnitTarget = true}),
}, scouts, {MakeSpell(8004, 150, {offSpec = true})})

assert(addon.OptionEnabled("dimOutOfRangeTarget"), "new installs must show the target range cue")
TargetEvent("PLAYER_LOGIN")
local target = assert(DakUF_target)
local dimmedAlpha = .8 * rangeOpacityFactor
local function expectAlpha(wanted, message)
    local actual = target.health:GetEffectiveAlpha()
    assert(math.abs(actual - wanted) < .001, message .. " (expected " .. wanted .. ", got " .. actual .. ")")
    local base = addon.OptionValue("unitFrameOpacity") / 100
    assert(math.abs(DakUF_player.health:GetEffectiveAlpha() - base) < .001
        and math.abs(DakUF_targettarget.health:GetEffectiveAlpha() - base) < .001,
        "range fade leaked to the player frame or target of target")
end
local function moveTo(yards)
    distance = yards
    Tick(.25)
end

moveTo(27)
expectAlpha(.8, "the longest learned harmful spell still reaches")
local scans = spellBookScans
moveTo(35)
expectAlpha(dimmedAlpha, "out-of-range targets apply the range fade to configured opacity")
assert(spellBookScans == scans, "ordinary movement rescanned the whole spell book")
assert(not probeIDs[2096] and not probeIDs[8001] and not probeIDs[8002] and not probeIDs[8004],
       "scouting, passive, future, or off-spec entries affected target range")

talentBonus = 6 -- the native range probe sees the talent; GetSpellInfo still reports 30.
TargetEvent("PLAYER_TALENT_UPDATE")
Tick(.25)
expectAlpha(.8, "the same target is in range after a spell range talent")
assert(spellBookScans > scans, "talent updates did not invalidate the spell book")
moveTo(37)
expectAlpha(dimmedAlpha, "the fade resumes beyond the talent-extended range")

combat = true
shadowWordPain.unknown = "secret"
Tick(.25)
expectAlpha(.8, "an opaque native check cannot prove the target is beyond maximum range")
shadowWordPain.unknown = "error"
Tick(.25)
expectAlpha(.8, "a rejected native range check is uncertain")
shadowWordPain.unknown = "invalid"
shortSpell.unknown = "invalid"
Tick(.25)
expectAlpha(.8, "missing range information cannot prove range")
shadowWordPain.unknown, shortSpell.unknown = nil, nil
Tick(.25)
expectAlpha(dimmedAlpha, "ordinary confirmed range still dims in combat")
combat = false

distance = 15
TargetEvent("PLAYER_TARGET_CHANGED")
expectAlpha(.8, "swapping targets updates range immediately")
moveTo(37)
expectAlpha(dimmedAlpha, "the previous range fade is restored only with confirmed range")
absent = true
local probes = rangeChecks
TargetEvent("PLAYER_TARGET_CHANGED")
Tick(.25)
expectAlpha(.8, "clearing a target resets the fade")
assert(rangeChecks == probes, "queried spell range with no target")
absent, dead = false, true
TargetEvent("PLAYER_TARGET_CHANGED")
Tick(.25)
expectAlpha(.8, "corpses remain at configured opacity")
dead = false

local heal = MakeSpell(2061, 40, {helpful = true})
local talentedSpell = MakeSpell(34914, 45, {override = 7012})
SetSpellBook({shortSpell, heal, talentedSpell})
TargetEvent("SPELLS_CHANGED")
friendly = true
TargetEvent("PLAYER_TARGET_CHANGED")
moveTo(38)
expectAlpha(.8, "friendly casts use the learned helpful spell range")
moveTo(42)
expectAlpha(dimmedAlpha, "out-of-range friendly targets dim using helpful spell range")
friendly = false
TargetEvent("PLAYER_TARGET_CHANGED")
expectAlpha(.8, "refresh uses a newly learned overriding spell")
assert(probeIDs[7012], "the native check used the overridden spell ID")
moveTo(49)
expectAlpha(dimmedAlpha, "fading resumes beyond the replacement's range")

addon.SetOptionValue("dimOutOfRangeTarget", false)
addon.ApplyOption("dimOutOfRangeTarget")
probes = rangeChecks
Tick(.25)
expectAlpha(.8, "disabling the range cue restores the user's opacity")
assert(rangeChecks == probes, "the disabled cue still polled range")
addon.SetOptionValue("dimOutOfRangeTarget", true)
addon.ApplyOption("dimOutOfRangeTarget")
Tick(.25)
expectAlpha(dimmedAlpha, "reenabling applies the current range")
addon.SetOptionValue("unitFrameOpacity", 70)
addon.ApplyOption("unitFrameOpacity")
expectAlpha(.7 * rangeOpacityFactor, "the range fade tracks a changed base opacity")
addon.SetOptionValue("unitFrameOpacity", 80)
addon.ApplyOption("unitFrameOpacity")
assert(addon.StartLayoutFromOptions())
Tick(.25)
expectAlpha(.8, "the layout preview is not faded by the current target's range")
addon.FinishLayout(false)
Tick(.25)
expectAlpha(dimmedAlpha, "leaving the layout preview resumes target range checks")

-- A Hunter's minimum ranged cast distance is not its maximum range.
class, classID = "HUNTER", 3
local melee = MakeSpell(2973, 5)
local ranged = MakeSpell(75, 35, {min = 8})
local nearCheck = MakeSpell(5001, 12)
SetSpellBook({melee, ranged}, {MakeSpell(1130, 100)})
TargetEvent("SPELLS_CHANGED")
moveTo(7)
expectAlpha(.8, "an ambiguous Hunter dead-zone reading cannot prove beyond max range")
moveTo(3)
expectAlpha(.8, "an in-range melee spell suppresses the fade when ranged spells are too close")
function UnitIsVisible(unit) return unit == "target" end
function CheckInteractDistance(unit, interaction)
    assert(unit == "target" and interaction == 4, "wrong fallback proximity check")
    return distance <= 28
end
moveTo(7)
expectAlpha(.8, "the proximity fallback leaves a Hunter's nearby dead-zone target at normal opacity")
moveTo(40)
expectAlpha(dimmedAlpha, "the proximity fallback proves a distant target is beyond the ranged spell's minimum")
if testLockdown then
    local original, probes = CheckInteractDistance, 0
    function CheckInteractDistance() probes=probes+1;return false end
    combat=true
    moveTo(41)
    assert(probes==0, "combat attempted a restricted interaction query")
    expectAlpha(.8, "an uncertain minimum range in combat must not dim the target")
    combat=false
    CheckInteractDistance=original
end
SetSpellBook({melee, ranged, nearCheck}, {MakeSpell(1130, 100)})
TargetEvent("SPELLS_CHANGED")
CheckInteractDistance = nil
moveTo(40)
expectAlpha(dimmedAlpha, "a zero-minimum spell proves the target is beyond the ranged spell's minimum")
assert(not probeIDs[1130], "Hunter's Mark should not hide the practical range cue")
'''


def verify_target_range(range_source, core_source, options_source, *, opacity_factor=0.7, check_lockdown=True):
    lua = LuaRuntime()
    lua.globals().testLockdown = check_lockdown
    lua.globals().rangeOpacityFactor = opacity_factor
    lua.execute(MOCK + GROUP_UI + TARGET_UI + SPELLBOOK)
    addon = lua.globals().addon
    lua.execute(options_source, "DakUnitFrames", addon)
    lua.execute("function addon.InitializeOptions() end")
    lua.execute(range_source, "DakUnitFrames", addon)
    lua.execute(core_source, "DakUnitFrames", addon)
    lua.execute(RANGE_CASES)
    print("PASS: talent-aware target-only spell range fade, opacity, combat, invalidation, and unknown range")


if __name__ == "__main__":
    addon_path = ROOT / "DakUnitFrames"
    verify_target_range(*(addon_path.joinpath(name).read_text() for name in (
        "TargetRange.lua", "Core.lua", "Options.lua",
    )))
