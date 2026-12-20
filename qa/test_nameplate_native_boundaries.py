"""Exercise the nameplate event pipeline when native widgets reject access.

Run with Python and Lupa. Pass a Dak UI release ZIP to exercise the packaged Lua.
The fixture models denied native calls and rendering ownership.
"""

from pathlib import Path
import sys
from zipfile import ZipFile

from lupa.lua51 import LuaRuntime


ROOT = Path(__file__).resolve().parents[1]
UI_MOCK = r'''
local objects, plates, deferred = {}, {}, {}
local methods = {}
local objectType = { __index = methods }

-- Art setters do not affect ownership in this fixture. Unknown methods fail.
for key in string.gmatch([[
    AddMaskTexture EnableMouse SetBlendMode SetColorTexture SetFlowLayoutAnchorPoint
    SetFlowLayoutAxis SetFlowLayoutGrowthDirection
    SetFlowLayoutPadding SetEditModePreviewEnabled SetFrameLevel
    SetShadowColor SetShadowOffset SetStatusBarColor SetStatusBarTexture SetTexCoord
    SetTexture SetTextColor SetVertexColor SetWordWrap
]], "%S+") do methods[key] = function() end end

function CreateFrame(kind, _, parent)
    local frame = setmetatable({
        kind = kind, parent = parent, shown = true, alpha = 1, width = 154,
        height = 16, scale = 1, events = {}, scripts = {}, groups = {},
    }, objectType)
    objects[#objects + 1] = frame
    return frame
end
function methods:EnableMouse(value) self.mouse=value end
function methods:EnableMouseMotion(value) self.motion=value end
function methods:IsForbidden() return false end
function methods:IsShown() return self.shown end
function methods:Show() self.shown = true end
function methods:Hide() self.shown = false end
function methods:SetShown(value) self.shown = value end
function methods:SetAlpha(value) self.alpha = value end
function methods:GetAlpha() return self.alpha end
function methods:GetParent() return self.parent end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:GetSize() return self.width, self.height end
function methods:GetFrameLevel() return 1 end
function methods:GetEffectiveScale() return self.scale end
function methods:SetScale(value) self.scale = value end
function methods:SetWidth(value) self.width = value end
function methods:SetHeight(value) self.height = value end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:SetPoint(...) self.point = {...} end
function methods:SetAtlas(name) self.atlas = name end
function methods:GetAtlas() return self.atlas end
function methods:SetAllPoints(parent) self.anchor = parent end
function methods:ClearAllPoints() self.point, self.anchor = nil, nil end
function methods:GetPoint() if self.point then return unpack(self.point) end end
function methods:CreateTexture() return CreateFrame("Texture", nil, self) end
function methods:CreateFontString() return CreateFrame("FontString", nil, self) end
methods.CreateMaskTexture = methods.CreateTexture
function methods:GetStatusBarTexture()
    if not self.texture then self.texture = self:CreateTexture() end
    return self.texture
end
function methods:SetText(text) self.text = text end
function methods:SetFont(path, size, flags) self.font = {path, size, flags} end
function methods:GetFont() if self.font then return unpack(self.font) end end
function methods:SetJustifyH(value) self.justifyH = value end
function methods:SetJustifyV(value) self.justifyV = value end
function methods:SetIcon(icon) self.auraArtwork = icon end
function methods:SetDurationText(label, options) self.durationLabel, self.durationOptions = label, options end
function methods:SetApplicationCount(label) self.stackLabel = label end
function methods:SetFormattedText(format, ...) self.text = string.format(format, ...) end
function methods:SetTimerDuration(duration) self.durationSet = duration end
function methods:SetValue(value) self.value = value end
function methods:SetMinMaxValues(minimum, maximum) self.maximum = maximum end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:RegisterUnitEvent(event, unit) self.events[event] = unit end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:UnregisterAllEvents() self.events = {} end
function methods:SetScript(event, script) self.scripts[event] = script end
function methods:SetFlowLayoutMaximumLineSize(width) self.maximumLine = width end
function methods:AddAuraGroup(key, filter, info)
    local button = CreateFrame('AuraButton', nil, self)
    self.groups[key] = {button = button, filter = filter, options = info,
        candidateFilters = info.candidateFilters, layout = info.layout, maximum = info.maxFrameCount}
    info.initializeFrame(button)
end
function methods:SetAuraGroupEnabled(key, value) self.groups[key].enabled = value end
function methods:SetAuraGroupMaxFrameCount(key, value) self.groups[key].maximum = value end
function methods:SetAuraGroupCandidateFilters(key, filters) self.groups[key].candidateFilters = filters end
function methods:SetAuraGroupSortMethod(key, method, direction)
    local group = assert(self.groups[key])
    group.sortMethod, group.sortDirection = method, direction
end
function methods:SetAuraGroupLayout(key, layout) self.groups[key].layout = layout end
function methods:SetAuraGroupFilterString(key, filter) self.groups[key].filter = filter end
function methods:SetEnabled(enabled) self.enabled = enabled end
function methods:SetUnit(unit) self.unit = unit end
function methods:GetUnit() return self.unit end

UIParent = CreateFrame("Frame")
Enum = {
    StatusBarTimerDirection = { ElapsedTime = 0, RemainingTime = 1 },
    StatusBarInterpolation = { Immediate = 0, ExponentialEaseOut = 1 },
}
AnchorUtil = { FlowLayoutAxis = { Horizontal = 1 }, FlowDirection = { Up = 1, Right = 1, Left = -1 } }
AuraContainerSortMethod = {Default = 0, ExpirationOnly = 1, BigDefensive = 2, ImportantOnly = 3}
AuraContainerSortDirection = {Normal = 0, Reverse = 1}
CurveConstants = { ScaleTo100 = 100 }
C_Timer = { After = function(_, callback) deferred[#deferred + 1] = callback end }
C_NamePlate = {
    GetNamePlates = function() return plates end,
    GetNamePlateForUnit = function(unit, includeForbidden)
        assert(includeForbidden == false)
        return plates[unit]
    end,
}

addon = {}
settings = { enabled = true }
function UnitClass() return "Priest", "PRIEST" end
function UnitExists(unit) return plates[unit] ~= nil end
function UnitCanAttack() return true end
function UnitIsPlayer() return false end
function UnitIsUnit(unit, other) return other == 'target' and unit == selectedUnit end
function UnitReaction() return 3 end
function UnitAffectingCombat() return true end
function UnitName(unit) return unit end
function UnitLevel() return 60 end
function UnitHealth() return 80 end
function UnitHealthMax() return 100 end
function UnitHealthPercent() return 80 end
function UnitIsDeadOrGhost() return false end
function UnitClassification(unit) return plates[unit].classification end
function GetRaidTargetIndex(unit) return plates[unit] and plates[unit].raidTarget end
function UnitCastingInfo(unit)
    local plate = plates[unit]
    if plate.casting then
        return "Frostbolt", "Frostbolt", 133, 0, 5000, false, "Cast-41", false, 25304, 41
    end
end
function UnitCastingDuration()
    return { GetRemainingDuration = function() return 3 end }
end
function UnitChannelInfo() end
function UnitNameFromGUID(guid)
    if guid == "Player-42" then return "Etta" end
end
local inCombat = true
function InCombatLockdown() return inCombat end
function SetCombat(value) inCombat = value end
function GetTime() return 100 end
function CreateColor(r, g, b, a)
    return { GetRGBA = function() return r, g, b, a end }
end
function FireForUnit(unit, event, ...)
    for index = 1, #objects do
        local frame = objects[index]
        local registered = frame.events[event]
        if registered == true or registered ~= nil and rawequal(registered, unit) then
            frame.scripts.OnEvent(frame, event, ...)
        end
    end
end
function Fire(event, ...) FireForUnit(select(1, ...), event, ...) end
function nextFrame()
    local callbacks = deferred
    deferred = {}
    for _, callback in ipairs(callbacks) do callback() end
end
function visible(widget)
    if not widget or not widget.shown or widget.alpha == 0 then return false end
    return not widget.parent or visible(widget.parent)
end
function customPlate(nativeUnitFrame)
    for _, widget in ipairs(objects) do
        if widget.parent == nativeUnitFrame and widget.name and widget.tick then return widget end
    end
end
function customBadge(visual)
    for _, widget in ipairs(objects) do
        if widget.atlas == "nameplates-icon-elite-gold" or widget.atlas == "nameplates-icon-elite-silver" then
            local parent = widget.parent
            while parent do
                if parent == visual then return widget end
                parent = parent.parent
            end
        end
    end
end
function makePlate(unit, elite)
    local plate = CreateFrame("Frame")
    local native = CreateFrame("Frame", nil, plate)
    native.HealthBarsContainer = CreateFrame("Frame", nil, native)
    native.HealthBarsContainer.healthBar = CreateFrame("StatusBar", nil, native.HealthBarsContainer)
    native.CastBarsContainer = CreateFrame("Frame", nil, native)
    native.CastBarsContainer.castBar = CreateFrame("StatusBar", nil, native.CastBarsContainer)
    native.AurasFrame = CreateFrame("Frame", nil, native)
    native.name = CreateFrame("FontString", nil, native)
    local classification = CreateFrame("Frame", nil, native)
    classification.classificationIndicator = classification:CreateTexture()
    classification.classificationIndicator:SetPoint("CENTER")
    classification.classificationAtlasElement = elite and "nameplates-icon-elite-gold" or nil
    classification.classificationIndicator:SetAtlas(classification.classificationAtlasElement)
    native.ClassificationFrame = classification
    plate.UnitFrame, plate.unit = native, unit
    plate.classification = elite and "elite" or "normal"
    plates[unit] = plate
    return plate, native
end
function removePlate(plate)
    Fire("NAME_PLATE_UNIT_REMOVED", plate.unit)
    plates[plate.unit] = nil
    nextFrame()
end
function reusePlate(plate, unit)
    plate.unit = unit
    plates[unit] = plate
    Fire("NAME_PLATE_UNIT_ADDED", unit)
end
'''
REGRESSIONS = r'''
local controller = addon.CreateNameplateController(function() return settings end)
controller:Apply()

local function refuse(reason)
    return function() error(reason) end
end

do
    local plate, native = makePlate("nameplate1")
    local lookup = C_NamePlate.GetNamePlateForUnit
    C_NamePlate.GetNamePlateForUnit = refuse("plate lookup refused during native acquisition")
    Fire("NAME_PLATE_UNIT_ADDED", plate.unit)
    assert(visible(native.HealthBarsContainer.healthBar))
    C_NamePlate.GetNamePlateForUnit = lookup
    nextFrame()
    assert(visible(customPlate(native)) and not visible(native.HealthBarsContainer.healthBar))
    removePlate(plate)
end

do
    local plate, native = makePlate("nameplate2", true)
    local badge = native.ClassificationFrame.classificationIndicator
    badge.GetPoint = refuse("elite geometry restricted in combat")
    local castContainer = native.CastBarsContainer
    local nativeCast = castContainer.castBar
    local getParent = nativeCast.GetParent
    nativeCast.GetParent = refuse("cast parent restricted in combat")
    plate.casting = true
    Fire("NAME_PLATE_UNIT_ADDED", plate.unit)
    local visual = assert(customPlate(native))
    assert(visible(visual) and visible(nativeCast) and not visible(visual.cast))
    nativeCast.GetParent = getParent
    Fire("UNIT_SPELLCAST_START", plate.unit, "Cast-41", 25304, 41)
    assert(visible(visual.cast) and not visible(nativeCast))
    Fire("UNIT_SPELLCAST_INTERRUPTED", plate.unit, "Cast-41", 25304, "Player-42", 41)
    assert(visible(visual.cast.interruptResult) and visual.cast.resultText.text:find("Etta", 1, true))
    Fire("UNIT_SPELLCAST_START", plate.unit, "Cast-41", 25304, 41)
    nativeCast.GetParent = refuse("cast parent became restricted after takeover")
    Fire("UNIT_SPELLCAST_DELAYED", plate.unit, "Cast-41", 25304, 41)
    assert(visible(visual) and visible(nativeCast) and not visible(visual.cast))
    removePlate(plate)
end

do
    local plate, native = makePlate("nameplate3")
    local health = native.HealthBarsContainer.healthBar
    local setAlpha = health.SetAlpha
    health.SetAlpha = refuse("health bar cannot be masked")
    Fire("NAME_PLATE_UNIT_ADDED", plate.unit)
    assert(visible(health) and not visible(customPlate(native)))
    assert(visible(native.name) and visible(native.AurasFrame))
    health.SetAlpha = setAlpha
    nextFrame()
    assert(visible(customPlate(native)) and not visible(health))
    local getAlpha = native.name.GetAlpha
    native.name.GetAlpha = refuse("native decoration temporarily restricted")
    removePlate(plate)
    native.name.GetAlpha = getAlpha
    assert(visible(health) and not visible(customPlate(native)))
    SetCombat(false)
    Fire("PLAYER_REGEN_ENABLED")
    assert(visible(native.name), "deferred native text ownership was not restored")
end

do
    local plate, native = makePlate("nameplate4")
    local readHealth = UnitHealth
    UnitHealth = function(unit)
        if unit == plate.unit then error("health read failed after native masking") end
        return readHealth(unit)
    end
    Fire("NAME_PLATE_UNIT_ADDED", plate.unit)
    assert(visible(native.HealthBarsContainer.healthBar) and visible(native.AurasFrame))
    assert(not visible(customPlate(native)), "partial attach left a custom plate visible")
    UnitHealth = readHealth
    nextFrame()
    assert(visible(customPlate(native)), "rollback did not permit a fresh attach")
    removePlate(plate)
end
'''

ELITE_BADGE_REGRESSIONS = r'''
local plate, native = makePlate("nameplate5", true)
local owner = native.ClassificationFrame
local icon = owner.classificationIndicator
owner:SetAlpha(.79)
local nativeReads = 0
local function blockedGeometry()
    nativeReads = nativeReads + 1
    error("native elite geometry is restricted")
end
icon.GetPoint, icon.GetWidth = blockedGeometry, blockedGeometry
owner.GetPoint, owner.GetWidth = blockedGeometry, blockedGeometry
Fire("NAME_PLATE_UNIT_ADDED", plate.unit)
local visual = assert(customPlate(native))
local badge = assert(customBadge(visual), "restricted Blizzard layout prevented the close-in Dak badge")
assert(nativeReads == 0 and visible(badge) and not visible(icon), "elite renderer used or duplicated Blizzard's badge")
assert(badge.point[1] == "RIGHT" and badge.point[2] == visual and badge.point[3] == "LEFT" and
    badge.point[4] >= -5 and badge.point[4] <= 0, "Dak badge should sit just outside the health bar")

plate.raidTarget, owner.raidTargetIndex = 8, 8
owner.classificationAtlasElement = nil
owner:Hide()
Fire("RAID_TARGET_UPDATE")
nextFrame()
assert(not visible(badge) and owner:GetAlpha() == .79, "raid marker did not release elite ownership")
plate.raidTarget, owner.raidTargetIndex = nil, nil
owner.classificationAtlasElement = "nameplates-icon-elite-gold"
owner:Show()
Fire("RAID_TARGET_UPDATE")
nextFrame()
assert(visible(badge) and not visible(icon))

removePlate(plate)
assert(visible(icon) and owner:GetAlpha() == .79 and not visible(badge))
local fallback, fallbackNative = makePlate("nameplate6", true)
local fallbackOwner = fallbackNative.ClassificationFrame
local fallbackIcon = fallbackOwner.classificationIndicator
local function blockedMask() error("native badge opacity is restricted") end
fallbackOwner.SetAlpha, fallbackIcon.SetAlpha = blockedMask, blockedMask
Fire("NAME_PLATE_UNIT_ADDED", fallback.unit)
local fallbackVisual = assert(customPlate(fallbackNative))
assert(visible(fallbackVisual) and visible(fallbackIcon) and not visible(customBadge(fallbackVisual)),
    "blocked native mask must preserve health and the one Blizzard badge")
removePlate(fallback)
'''

MINION_REGRESSIONS = r'''
DakUnitFramesDB={nameplateLayout={x=9,y=12,width=120}}
local pet=true
function UnitIsOtherPlayersPet() return pet end
function addon.StyleAuraCooldown(button,icon)
    if icon then button.swipe=CreateFrame("Cooldown",nil,button) end
    return button.swipe
end
local controller=addon.CreateNameplateController(function() return settings end)
controller:Apply()
local stock,native=makePlate("nameplate18")
Fire("NAME_PLATE_UNIT_ADDED",stock.unit)
local v=assert(customPlate(native))
local function centered()
    assert(v.point[1]=="CENTER" and v.point[2]==native.HealthBarsContainer.healthBar)
    assert(v.point[4]==0 and v.point[5]==0)
    assert(v.auras.point[5]>=v.appearance.NameSize+4)
    assert(v.auras.point[4]+v.auras.maximumLine<=v.width+v.specialAuras.point[4]-v.specialAuras.maximumLine)
    for _,c in ipairs({v.auras,v.specialAuras}) do
        assert(c.mouse==false and c.motion==false)
        for _,g in pairs(c.groups) do
            local b=g.button
            assert(b.mouse==false and b.motion==false and b.swipe.mouse==false)
            assert(b.durationLabel.parent.mouse==false)
        end
    end
end
centered()
selectedUnit=stock.unit
Fire("PLAYER_TARGET_CHANGED")
centered()
pet=false
stock.classification="normal"
Fire("UNIT_CLASSIFICATION_CHANGED",stock.unit)
assert(v.point[4]==9 and v.point[5]==12 and v.width==120)
stock.classification="minus"
Fire("UNIT_CLASSIFICATION_CHANGED",stock.unit)
centered()
removePlate(stock)
stock.classification="normal"
reusePlate(stock,"nameplate19")
assert(customPlate(native)==v and v.point[4]==9 and v.point[5]==12 and v.width==120)
removePlate(stock)
'''

AURA_FALLBACK_REGRESSIONS = r'''
SetCombat(true)
DakUnitFramesDB = { nameplateLayout = { x = 3, y = 35 } }
local controller = addon.CreateNameplateController(function() return settings end)
controller:Apply()
local boss, bossNative = makePlate("nameplate7", true)
local guard, guardNative = makePlate("nameplate8")
boss.casting=true
local bossAura, guardAura = bossNative.AurasFrame, guardNative.AurasFrame
local setBossAlpha, getGuardAlpha = bossAura.SetAlpha, guardAura.GetAlpha
local function denied() error("Blizzard aura widget is restricted") end
bossAura.SetAlpha, bossAura.SetPoint, bossAura.GetPoint = denied, denied, denied
guardAura.GetAlpha = denied
selectedUnit = boss.unit
Fire("NAME_PLATE_UNIT_ADDED", boss.unit)
Fire("NAME_PLATE_UNIT_ADDED", guard.unit)
local bossVisual, guardVisual = assert(customPlate(bossNative)), assert(customPlate(guardNative))

local function checkFallback(native, visual)
    local health = native.HealthBarsContainer.healthBar
    local point = visual.point
    assert(visible(visual) and not visible(health) and visible(native.AurasFrame))
    assert(not visible(visual.auras) and not visible(visual.specialAuras))
    if centeredFallback then
        assert(point[1]=="CENTER" and point[2]==health and point[3]=="CENTER" and point[4]==0 and point[5]==0)
        assert(visual.name.point[3]=="BOTTOMRIGHT" and visual.level.point[3]=="BOTTOMRIGHT")
        assert(visual.arrow.point[3]=="BOTTOMLEFT")
        if visual.cast then assert(visual.cast.point[5] <= -(visual.appearance.NameSize+6)) end
        return
    end
    assert(point[1] == "TOP" and point[2] == health and point[3] == "BOTTOM", "fallback overlaps stock auras")
    assert(point[4] == 3 and point[5] <= -(visual.appearance.NameSize + 6), "positive layout offset ate title clearance")
end

local function checkCustom(native, visual)
    local health = native.HealthBarsContainer.healthBar
    local point = visual.point
    assert(visible(visual) and not visible(health) and not visible(native.AurasFrame))
    assert(visible(visual.auras) and visible(visual.specialAuras))
    if centeredFallback then
        assert(visual.name.point[3]=="TOPRIGHT" and visual.level.point[3]=="TOPRIGHT")
        if visual.cast then assert(visual.cast.point[5]==-visual.appearance.CastGap) end
    end
    assert(point[1] == "CENTER" and point[2] == health and point[3] == "CENTER" and point[5] == 35)
end

checkFallback(bossNative, bossVisual)
checkFallback(guardNative, guardVisual)
assert(bossVisual.scale > guardVisual.scale)
selectedUnit = guard.unit
Fire("PLAYER_TARGET_CHANGED")
checkFallback(bossNative, bossVisual)
checkFallback(guardNative, guardVisual)
assert(guardVisual.scale > bossVisual.scale)

bossAura.SetAlpha, guardAura.GetAlpha = setBossAlpha, getGuardAlpha
controller:Apply()
checkCustom(bossNative, bossVisual)
checkCustom(guardNative, guardVisual)

local setUnit = bossVisual.auras.SetUnit
bossVisual.auras.SetUnit = denied
controller:Apply()
checkFallback(bossNative, bossVisual)
checkCustom(guardNative, guardVisual)
bossVisual.auras.SetUnit = setUnit
controller:Apply()
checkCustom(bossNative, bossVisual)

bossAura.SetAlpha = denied
settings.auras = false
controller:Apply()
assert(bossVisual.nativeAuraRestorePending and not visible(bossVisual.auras) and not visible(bossVisual.specialAuras))
bossAura.SetAlpha = setBossAlpha
SetCombat(false)
Fire("PLAYER_REGEN_ENABLED")
checkFallback(bossNative, bossVisual)
checkFallback(guardNative, guardVisual)
assert(not bossVisual.nativeAuraRestorePending)
removePlate(boss)
removePlate(guard)
assert(visible(bossAura) and visible(guardAura) and not bossVisual.nativeAuraFallback and not guardVisual.nativeAuraFallback)
'''

TIMER_ALIGNMENT_REGRESSIONS = r'''
local target, native = makePlate("nameplate9")
selectedUnit = target.unit
function addon.OptionValue(key) return settings[key] end
local controller = addon.CreateNameplateController(function() return settings end)
controller:Apply()
Fire("NAME_PLATE_UNIT_ADDED", target.unit)
local visual = assert(customPlate(native))
local function assertCentered(button)
    local label, artwork = assert(button.durationLabel), assert(button.auraArtwork)
    local point = label.point or {}
    assert(label.justifyH == "CENTER" and label.justifyV == "MIDDLE", "aura text is shifted within its bounds")
    assert(label.anchor == artwork or (point[1] == "CENTER" and point[2] == artwork and point[3] == "CENTER" and
        (point[4] or 0) == 0 and (point[5] or 0) == 0), "timer bounds are shifted relative to the artwork")
    assert(button.stackLabel ~= label, "aura stack count replaced its native duration label")
    local stackPoint = assert(button.stackLabel.point)
    assert(stackPoint[1] == "BOTTOMRIGHT" and stackPoint[2] == artwork and stackPoint[3] == "BOTTOMRIGHT")
end
local function assertAllGroups()
    for _, groups in ipairs({visual.auras.groups, visual.specialAuras.groups}) do
        for _, group in pairs(groups) do assertCentered(group.button) end
    end
end
assertAllGroups()
local appearance = visual.appearance
settings.nameplateAuraSize, settings.nameplateSpecialAuraSize = 10, 40
settings.nameplateAuraTimerSize = 22
controller:Apply()
assert(visual.appearance ~= appearance)
assert(visual.auras.groups.personal.button:GetWidth() == 10)
assert(visual.specialAuras.groups.special.button:GetWidth() == 40)
assertAllGroups()
settings.nameplateShowAuraTimers = false
controller:Apply()
assert(visual.auras.groups.personal.button.durationLabel:GetAlpha() == 0)
assert(visual.auras.groups.personal.button.stackLabel:GetAlpha() == 1)
settings.nameplateShowAuraTimers = true
controller:Apply()
assert(visual.auras.groups.personal.button.durationLabel:GetAlpha() == 1)
assertAllGroups()
removePlate(target)
'''


INTERRUPTER_REGRESSIONS = r'''
local restrictedGuid, restrictedName = newproxy(true), newproxy(true)
local function deniedInspection() error("addon attempted to read a restricted interrupt value") end
for _, opaque in ipairs({restrictedGuid, restrictedName}) do
    local meta = getmetatable(opaque)
    meta.__tostring, meta.__index, meta.__concat = deniedInspection, deniedInspection, deniedInspection
end
function issecretvalue(value)
    return rawequal(value, restrictedGuid) or rawequal(value, restrictedName)
end

local resolveMode, calls, renderedName = "named", 0, nil
function UnitNameFromGUID(guid)
    assert(rawequal(guid, restrictedGuid), "native lookup did not receive the original GUID")
    calls = calls + 1
    if resolveMode == "denied" then error("client refused lookup") end
    if resolveMode == "named" then return restrictedName end
end
local controller = addon.CreateNameplateController(function() return settings end)
controller:Apply()
local plate, native = makePlate("nameplate10")
plate.casting = true
Fire("NAME_PLATE_UNIT_ADDED", plate.unit)
local cast = assert(customPlate(native).cast)
function cast.resultText:SetFormattedText(template, value)
    assert(rawequal(value, restrictedName), "formatting did not receive the original name")
    assert(template == "Interrupted by %s" or template == "%s · Interrupted")
    renderedName = value
    self.text = "Interrupt with a protected name"
end

local function interrupt(mode)
    resolveMode, renderedName = mode, nil
    local before = calls
    Fire("UNIT_SPELLCAST_START", plate.unit, "Cast-41", 25304, 41)
    Fire("UNIT_SPELLCAST_INTERRUPTED", plate.unit, "Cast-41", 25304, restrictedGuid, 41)
    assert(calls > before, "the addon's cast handler discarded the opaque interrupt GUID")
    assert(visible(cast.interruptResult))
end
interrupt("named")
assert(rawequal(renderedName, restrictedName))
interrupt("denied")
assert(not renderedName and cast.resultText.text == "Interrupted")
interrupt("unavailable")
assert(not renderedName and cast.resultText.text == "Interrupted")
removePlate(plate)
'''


INTERRUPT_ATTRIBUTION_REGRESSIONS = r'''
local eventUnit, eventGUID, resolvedUnit = newproxy(true), newproxy(true), newproxy(true)
local function deny() error("protected event identity was inspected") end
for _, value in ipairs({ eventUnit, eventGUID, resolvedUnit }) do
    local meta = getmetatable(value)
    meta.__tostring, meta.__index, meta.__concat, meta.__eq = deny, deny, deny, deny
end
function issecretvalue(value)
    return rawequal(value, eventUnit) or rawequal(value, eventGUID) or rawequal(value, resolvedUnit)
end
local controller = addon.CreateNameplateController(function() return settings end)
controller:Apply()
local plate, native = makePlate("nameplate17")
local other, otherNative = makePlate("nameplate18")
plate.casting, other.casting = true, true
Fire("NAME_PLATE_UNIT_ADDED", plate.unit)
Fire("NAME_PLATE_UNIT_ADDED", other.unit)
local visual, otherVisual = customPlate(native), customPlate(otherNative)
local cast = assert(visual.cast)
local castingInfo = UnitCastingInfo
local allowCastID = true
function UnitCastingInfo(unit)
    local name, text, icon, start, finish, trade, guid, lockout, spell, id = castingInfo(unit)
    if unit == plate.unit and name and not allowCastID then return name, text, icon, start, finish, trade, eventGUID, lockout, spell end
    return name, text, icon, start, finish, trade, guid, lockout, spell, id
end

local nameMode, tokenCalls, cachedCalls = "token", 0, 0
function UnitNameFromGUID(guid)
    if rawequal(guid, eventGUID) then return UNKNOWNOBJECT or "" end
end
function UnitTokenFromGUID(guid)
    assert(rawequal(guid, eventGUID))
    tokenCalls = tokenCalls + 1
    if nameMode == "token" then return resolvedUnit end
end
function UnitName(unit)
    if rawequal(unit, resolvedUnit) then return "Ravenkick" end
    return unit
end
function GetPlayerInfoByGUID(guid)
    assert(rawequal(guid, eventGUID))
    cachedCalls = cachedCalls + 1
    if nameMode == "cache" then return "Rogue", "ROGUE", "Human", "Human", 2, "Cachekick" end
end
local function hit(registeredUnit, castId, source)
    FireForUnit(registeredUnit, "UNIT_SPELLCAST_INTERRUPTED", eventUnit, eventGUID, 25304, source, castId)
end
hit(plate.unit, 41, eventGUID)
assert(visible(cast.interruptResult) and cast.resultText.text == "Ravenkick · Interrupted")
assert(tokenCalls == 1 and cachedCalls == 0)
assert(not visible(otherVisual.cast.interruptResult), "opaque dispatch selected an unrelated plate")

nameMode = "cache"
Fire("UNIT_SPELLCAST_START", plate.unit, "Cast-41", 25304, 41)
hit(plate.unit, 41, eventGUID)
assert(cast.resultText.text == "Cachekick · Interrupted" and cachedCalls == 1)

Fire("UNIT_SPELLCAST_START", plate.unit, "Cast-41", 25304, 41)
hit(plate.unit, 42, eventGUID)
assert(not visible(cast.interruptResult), "stale ID attributed to the current cast")
hit(plate.unit, 41, nil)
assert(visible(cast.interruptResult) and cast.resultText.text == "Interrupted")
assert(tokenCalls == 2 and cachedCalls == 1, "looked up an identity without a GUID")

-- The event can precede the unit cast state clearing. Keep exactly one deferred check.
allowCastID = false
Fire("UNIT_SPELLCAST_START", plate.unit, eventGUID, 25304)
hit(plate.unit, nil, eventGUID)
assert(not visible(cast.interruptResult))
plate.casting = false
Fire("UNIT_SPELLCAST_STOP", plate.unit, eventGUID, 25304)
nextFrame()
assert(visible(cast.interruptResult) and cast.resultText.text == "Cachekick · Interrupted")

plate.casting = true
Fire("UNIT_SPELLCAST_START", plate.unit, eventGUID, 25304)
hit(plate.unit, nil, eventGUID)
allowCastID = true
Fire("UNIT_SPELLCAST_START", plate.unit, "Cast-41", 25304, 41)
nextFrame()
assert(not visible(cast.interruptResult), "pending interrupt replaced a newer cast")

local oldUnit = plate.unit
removePlate(plate)
assert(visual.events.UNIT_SPELLCAST_INTERRUPTED == nil)
reusePlate(plate, "nameplate19")
hit(oldUnit, 41, eventGUID)
assert(not visible(cast.interruptResult), "previous nameplate binding survived unit recycle")
hit(plate.unit, 41, eventGUID)
assert(visible(cast.interruptResult))
removePlate(plate)

-- A native client can deny unit-specific registration; preserve the public-token route.
visual.RegisterUnitEvent = function() error("client refused scoped registration") end
reusePlate(plate, "nameplate20")
Fire("UNIT_SPELLCAST_INTERRUPTED", plate.unit, "Cast-41", 25304, eventGUID, 41)
assert(visible(cast.interruptResult) and cast.resultText.text == "Cachekick · Interrupted")
removePlate(plate)

plate.casting = false
local channeling = true
function UnitChannelInfo(unit)
    if unit == plate.unit and channeling then
        return "Blizzard", "Blizzard", 133, 0, 5000, false, false, 10, false, 0, 41
    end
end
UnitChannelDuration = UnitCastingDuration
visual.RegisterUnitEvent = nil
reusePlate(plate, "nameplate21")
channeling = false
FireForUnit(plate.unit, "UNIT_SPELLCAST_CHANNEL_STOP", eventUnit, eventGUID, 10, eventGUID, 41)
assert(visible(cast.interruptResult) and cast.resultText.text == "Cachekick · Interrupted")
channeling = true
Fire("UNIT_SPELLCAST_CHANNEL_START", plate.unit, eventGUID, 10, 41)
channeling = false
FireForUnit(plate.unit, "UNIT_SPELLCAST_CHANNEL_STOP", eventUnit, eventGUID, 10, nil, 41)
assert(not visible(cast.interruptResult), "normal channel completion displayed an interrupt")

removePlate(plate)
removePlate(other)
'''


PRIORITY_BUFF_REGRESSIONS = r'''
function addon.OptionValue(key) return settings[key] end
local target, native = makePlate("nameplate11")
selectedUnit = target.unit
local controller = addon.CreateNameplateController(function() return settings end)
controller:Apply()
Fire("NAME_PLATE_UNIT_ADDED", target.unit)
local visual = assert(customPlate(native))
local regular, special = visual.auras, visual.specialAuras
local groups = regular.groups
local keys = {"defensive", "externalDefensive", "knownDefensive"}
for _, key in ipairs(keys) do
    local group = assert(groups[key], "missing major temporary buff group: " .. key)
    if priorityFirst then
        assert(group.enabled and group.layout.layoutIndex < groups.important.layout.layoutIndex,
            "major buff row does not sort before the ordinary left aura rows")
    else
        assert(group.enabled and group.layout.forceNewLine and group.layout.layoutIndex > groups.important.layout.layoutIndex,
            "major buff row does not start above the ordinary left aura rows")
    end
end
local normalY = regular.point[5]
assert(regular.point[4]+regular.maximumLine <= visual:GetWidth()+special.point[4]-special.maximumLine,
    "priority lane intrudes on the separate special/CC lane")

-- Model native filter and candidate behavior, including maxDuration's
-- exclusion of permanent buffs and spell ID tests on eligible auras.
local knownSpell = assert(next(groups.knownDefensive.candidateFilters.includeSpellIDs))
local function accepted(group, aura)
    if not group.enabled then return false end
    for token in group.filter:gmatch("[^|]+") do
        if token ~= "INCLUDE_NAME_PLATE_ONLY" then
            local isExcluded = token:sub(1,1) == "!"
            if isExcluded then token = token:sub(2) end
            if isExcluded == (aura[token] == true) then return false end
        end
    end
    local filters = group.candidateFilters or {}
    if filters.maxDuration and (aura.duration == 0 or aura.duration > filters.maxDuration) then return false end
    if filters.includeSpellIDs and not filters.includeSpellIDs[aura.spellID] then return false end
    if filters.excludeSpellIDs and filters.excludeSpellIDs[aura.spellID] then return false end
    return true
end
local function onlyGroup(aura, expected)
    local keysToCheck = {"important", unpack(keys)}
    local actual = {}
    for _, key in ipairs(keysToCheck) do
        if accepted(groups[key], aura) then actual[#actual+1] = key end
    end
    assert((not expected and #actual == 0) or (#actual == 1 and actual[1] == expected),
        "wrong or duplicate enemy buff in " .. table.concat(actual, ", "))
end
local defensive = {HELPFUL=true, IMPORTANT=true, BIG_DEFENSIVE=true, EXTERNAL_DEFENSIVE=true, duration=15, spellID=1}
onlyGroup(defensive, "defensive")
onlyGroup({HELPFUL=true, IMPORTANT=true, EXTERNAL_DEFENSIVE=true, duration=25, spellID=2}, "externalDefensive")
onlyGroup({HELPFUL=true, IMPORTANT=true, duration=30, spellID=knownSpell}, "knownDefensive")
onlyGroup({HELPFUL=true, IMPORTANT=true, duration=90, spellID=3}, "important")
onlyGroup({HELPFUL=true, BIG_DEFENSIVE=true, duration=0, spellID=4}, nil)
settings.nameplateShowPriorityBuffs = false
controller:Apply()
onlyGroup(defensive, "important")
assert(regular.point[5] == normalY, "disabling the major lane moved the ordinary aura baseline")
settings.nameplateShowPriorityBuffs = true
controller:Apply()
onlyGroup(defensive, "defensive")
removePlate(target)
assert(not visible(regular) and not regular.enabled, "releasing the plate left its aura container active")
reusePlate(target, "nameplate12")
assert(visible(regular) and regular.enabled and regular.unit == "nameplate12", "pooled plate kept the prior aura unit")
removePlate(target)
'''


CAST_FONT_REGRESSIONS = r'''
function addon.OptionValue(key) return settings[key] end
local controller = addon.CreateNameplateController(function() return settings end)
controller:Apply()

local plate, native = makePlate("nameplate1")
plate.casting = true
Fire("NAME_PLATE_UNIT_ADDED", plate.unit)
local visual = assert(customPlate(native))
local cast = assert(visual.cast)
local expected = CreateFrame("FontString")
addon.SetUIFont(expected, 10)
local face = expected:GetFont()
assert(face:match("LiberationSans%-Bold%.ttf$"))

local function checkCastFont(size)
    for _, label in ipairs({cast.name, cast.progress, cast.resultText}) do
        local file, points, flags = label:GetFont()
        assert(file == face and flags == "OUTLINE", "cast text differs from Dak's bold face")
        assert(points >= size and points <= cast:GetHeight(), "cast font did not fit the bar")
    end
end

assert(visible(cast) and cast.name.text == "Frostbolt" and cast.progress.text == "3.0")
assert(cast.name.font[2] == 10 and cast.progress.font[2] == 10)
checkCastFont(10)
assert(visual.name.font[1] == "Fonts\\ARIALN.TTF" and visual.percent.font[1] == "Fonts\\ARIALN.TTF")

settings.nameplateCastHeight = 18
settings.nameplateShowCastProgress = false
controller:Apply()
assert(cast:GetHeight() == 18 and cast.name.font[2] == 14 and not cast.progress:IsShown())
checkCastFont(14)
Fire("UNIT_SPELLCAST_INTERRUPTED", plate.unit, "Cast-41", 25304, "Player-42", 41)
assert(visible(cast.interruptResult) and cast.resultText.text:find("Etta", 1, true))
checkCastFont(14)
'''


def verify_native_boundaries(source, verify_timer_alignment=False, verify_priority_buffs=False,
                             verify_interrupt_attribution=False, cast_typography_source=None, priority_aura_source=None):
    def make_fixture(typography=None):
        lua = LuaRuntime()
        lua.execute(UI_MOCK)
        addon = lua.globals().addon
        for module in (priority_aura_source, typography, source):
            if module is not None:
                lua.execute(module, "DakUnitFrames", addon)
        return lua

    lua = make_fixture()
    lua.execute(REGRESSIONS)
    print("PASS: native lookup, elite geometry, cast ownership, attach rollback, and deferred native restoration")
    if "nameplates-icon-elite-gold" in source:
        lua.execute(ELITE_BADGE_REGRESSIONS)
        print("PASS: close-in elite badge without Blizzard layout reads, raid marker release, and safe mask fallback")
    if "nativeAuraFallback" in source:
        lua = make_fixture()
        lua.globals().centeredFallback = "passAuraMouse" in source
        lua.execute(AURA_FALLBACK_REGRESSIONS)
        if lua.globals().centeredFallback:
            make_fixture().execute(MINION_REGRESSIONS)
            print("PASS: pet and minor plate centering, aura click-through, late classification and recycled offsets")
        print("PASS: stock aura fallback clears the title through target changes, denied binding, and combat restoration")
    if verify_timer_alignment:
        lua = make_fixture()
        lua.execute(TIMER_ALIGNMENT_REGRESSIONS)
        print("PASS: native duration labels center on both icon axes after size and visibility changes")
        lua = make_fixture()
        lua.execute(INTERRUPTER_REGRESSIONS)
        print("PASS: callback forwards restricted interrupter GUID and name intact, with generic fallback")
    if verify_interrupt_attribution:
        lua = make_fixture()
        lua.execute(INTERRUPT_ATTRIBUTION_REGRESSIONS)
        print("PASS: unit-scoped interrupts preserve opaque attribution, exact identity fallbacks, and cast lifecycle")
    if verify_priority_buffs:
        lua = make_fixture()
        lua.globals().priorityFirst = priority_aura_source is not None
        lua.execute(PRIORITY_BUFF_REGRESSIONS)
        print("PASS: timed defensive buff row, disjoint lanes and native filters, toggle, and unit recycling")
    if cast_typography_source is not None:
        lua = make_fixture(cast_typography_source)
        lua.execute(CAST_FONT_REGRESSIONS)
        print("PASS: nameplate spell, countdown and interrupt text share Dak's bold cast face through resizing")

if __name__ == "__main__":
    if len(sys.argv) == 2:
        with ZipFile(sys.argv[1]) as release:
            catalog_path = "DakUnitFrames/PriorityAuras.lua"
            catalog = release.read(catalog_path).decode("utf-8-sig") if catalog_path in release.namelist() else None
            verify_native_boundaries(release.read("DakUnitFrames/Nameplates.lua").decode("utf-8-sig"),
                                     priority_aura_source=catalog)
    else:
        addon_path = ROOT / "DakUnitFrames"
        catalog_path = addon_path / "PriorityAuras.lua"
        verify_native_boundaries((addon_path / "Nameplates.lua").read_text(), True, True, True,
                                 cast_typography_source=(addon_path / "Typography.lua").read_text(),
                                 priority_aura_source=catalog_path.read_text() if catalog_path.exists() else None)
