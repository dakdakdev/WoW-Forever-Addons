"""Exercise the nameplate health fill through the addon's event pipeline."""

from lupa.lua51 import LuaRuntime

from test_nameplate_native_boundaries import ROOT, UI_MOCK


HEALTH_BAR_MOCK = r'''
local methods = getmetatable(UIParent).__index
local immediate = Enum.StatusBarInterpolation.Immediate
local smooth = Enum.StatusBarInterpolation.ExponentialEaseOut
local numbers = setmetatable({}, {__mode = "k"})
local unitState = {}

local function resolveNumber(value)
    return numbers[value] or value
end

function opaqueNumber(value)
    local token = setmetatable({}, {
        __add = function() error("opaque health used in Lua arithmetic") end,
        __sub = function() error("opaque health used in Lua arithmetic") end,
        __lt = function() error("opaque health compared in Lua") end,
        __tostring = function() error("opaque health turned into text in Lua") end,
    })
    numbers[token] = value
    return token
end
function issecretvalue(value) return numbers[value] ~= nil end

function setHealth(unit, current, maximum, dead)
    unitState[unit] = {current = current, maximum = maximum, dead = dead == true}
end
function UnitHealth(unit) return unitState[unit].current end
function UnitHealthMax(unit) return unitState[unit].maximum end
function UnitHealthPercent(unit)
    local state = unitState[unit]
    return 100 * resolveNumber(state.current) / resolveNumber(state.maximum)
end
function UnitIsDeadOrGhost(unit) return unitState[unit].dead end
function UnitGetIncomingHeals() return incomingHeals end
function UnitGetTotalAbsorbs() return totalAbsorbs end

function methods:SetMinMaxValues(low, high, mode)
    self.rangeWrites = (self.rangeWrites or 0) + 1
    self.rangeArgs = {low, high, mode or immediate}
    self.maximum = resolveNumber(high)
end
function methods:SetValue(value, mode)
    self.valueWrites = (self.valueWrites or 0) + 1
    self.valueArg = value
    self.value = resolveNumber(value)
    self.interpolation = mode or immediate
    if self.interpolation == immediate then self.displayedValue = self.value end
end
function methods:GetValue() error("Dak read the health fill value from the widget") end
function methods:GetInterpolatedValue() error("Dak read the interpolated fill value from the widget") end
function methods:SetToTargetValue()
    self:SetValue(self.valueArg, immediate)
end
function methods:SetSnapToPixelGrid(enabled) self.pixelSnap = enabled end
function methods:SetTexelSnappingBias(bias) self.texelBias = bias end
function methods:SetClipsChildren(enabled) self.clipsChildren = enabled end
function methods:SetFrameStrata() end
function methods:SetFormattedText(format, ...)
    local args = {...}
    for index, value in ipairs(args) do args[index] = resolveNumber(value) end
    self.text = string.format(format, unpack(args))
    self.formatArgs = {...}
end

-- The client owns the intermediate frames in production. Model one step
-- here so we can check movement and retargeting without pretending to know
-- the native easing speed.
function renderHealthFrame(bar)
    if bar.interpolation == smooth then
        bar.displayedValue = bar.displayedValue + (bar.value - bar.displayedValue) * 0.25
    end
    return bar.displayedValue
end
'''


HEALTH_FLOW = r'''
function addon.OptionValue(key) return settings[key] end
local controller = addon.CreateNameplateController(function() return settings end)
controller:Apply()
local immediate = Enum.StatusBarInterpolation.Immediate
local smooth = Enum.StatusBarInterpolation.ExponentialEaseOut
local unit = "nameplate1"
setHealth(unit, 80, 100)
local nativePlate, nativeUnitFrame = makePlate(unit)
Fire("NAME_PLATE_UNIT_ADDED", unit)
local bar = assert(customPlate(nativeUnitFrame))

local function unsnapped(texture)
    return texture.pixelSnap == false and texture.texelBias == 0
end

assert(bar.interpolation == immediate and bar.displayedValue == 80 and bar.maximum == 100,
    "a fresh plate must initialize before showing")
assert(unsnapped(bar:GetStatusBarTexture()) and unsnapped(bar.aggroStripe),
    "the moving health edge or stripe still snaps to whole pixels")
local nativeHealth = nativeUnitFrame.HealthBarsContainer.healthBar
assert(nativeHealth:GetStatusBarTexture().pixelSnap == nil and nativeHealth:GetStatusBarTexture().texelBias == nil,
    "the native health fill should not be restyled")

local ranges = bar.rangeWrites
setHealth(unit, 40, 100)
Fire("UNIT_HEALTH", unit)
assert(bar.value == 40 and bar.interpolation == smooth and bar.displayedValue == 80,
    "damage should animate from the displayed fill instead of snapping")
assert(bar.healthValue.text == "40 / 100" and bar.percent.text == "40%",
    "readouts must use live HP before the fill catches up")
assert(bar.rangeWrites == ranges, "regular damage must not reset the main range")
local damaged = renderHealthFrame(bar)
assert(damaged > 40 and damaged < 80)

local updates = bar.valueWrites
incomingHeals, totalAbsorbs = 18, 12
Fire("UNIT_HEAL_PREDICTION", unit)
Fire("UNIT_ABSORB_AMOUNT_CHANGED", unit)
assert(bar.healPrediction.value == 18 and bar.shieldPrediction.value == 12,
    "the prediction layers should still update")
assert(unsnapped(bar.healPrediction:GetStatusBarTexture()) and unsnapped(bar.shieldPrediction:GetStatusBarTexture()),
    "prediction edges should follow the moving fill without snapping")
selectedUnit = unit
Fire("PLAYER_TARGET_CHANGED")
SetCombat(false)
controller:ApplyLayout()
settings.nameplateTargetArrow = false
controller:Apply()
Fire("SPELLS_CHANGED")
nextFrame()
assert(bar.rangeWrites == ranges and bar.valueWrites == updates and bar.displayedValue == damaged,
    "a prediction, target change, layout or refresh reset the running health animation")
assert(renderHealthFrame(bar) < damaged, "native easing should continue after an unrelated event")

local beforeHeal = bar.displayedValue
setHealth(unit, 90, 100)
Fire("UNIT_HEALTH", unit)
assert(bar.value == 90 and bar.interpolation == smooth and bar.displayedValue == beforeHeal,
    "healing during a damage animation must start from the displayed fill")
assert(renderHealthFrame(bar) > beforeHeal and bar.displayedValue < 90, "healing did not animate upward")
assert(bar.healthValue.text == "90 / 100" and bar.percent.text == "90%")

setHealth(unit, 120, 160)
Fire("UNIT_MAXHEALTH", unit)
assert(bar.rangeWrites == ranges + 1 and bar.maximum == 160 and bar.value == 120,
    "an actual max-HP change must update both the range and value")
assert(bar.interpolation == smooth and bar.healthValue.text == "120 / 160" and bar.percent.text == "75%",
    "a living max-HP change must preserve easing and update the live readout")

local hiddenHealth, hiddenMax = opaqueNumber(80), opaqueNumber(150)
setHealth(unit, hiddenHealth, hiddenMax)
SetCombat(true)
Fire("UNIT_MAXHEALTH", unit)
assert(rawequal(bar.rangeArgs[2], hiddenMax) and rawequal(bar.valueArg, hiddenHealth) and bar.interpolation == smooth,
    "opaque HP and maximum must reach the native interpolation path unchanged")
assert(rawequal(bar.healthValue.formatArgs[1], hiddenHealth) and rawequal(bar.healthValue.formatArgs[2], hiddenMax),
    "the HP readout must pass opaque values directly to the native formatter")

setHealth(unit, 0, 150, true)
Fire("UNIT_HEALTH", unit)
assert(bar.interpolation == immediate and bar.displayedValue == 0,
    "dead units should reach empty immediately")

setHealth(unit, 60, 150)
Fire("UNIT_HEALTH", unit)
assert(bar.interpolation == smooth and bar.value == 60 and bar.displayedValue < 60)
SetCombat(false)
settings.nameplateSmoothHealth = false
controller:Apply()
assert(bar.interpolation == immediate and bar.displayedValue == 60,
    "disabling smoothing must finish an active animation immediately")
setHealth(unit, 120, 150)
Fire("UNIT_HEALTH", unit)
assert(bar.interpolation == immediate and bar.displayedValue == 120,
    "health changes should be immediate when smoothing is disabled")

settings.nameplateSmoothHealth = true
controller:Apply()
setHealth(unit, 20, 150)
Fire("UNIT_HEALTH", unit)
assert(bar.interpolation == smooth and bar.displayedValue == 120 and bar.value == 20)
removePlate(nativePlate)
local nextUnit = "nameplate2"
setHealth(nextUnit, 36, 200)
reusePlate(nativePlate, nextUnit)
assert(customPlate(nativeUnitFrame) == bar and bar.displayedValue == 36 and bar.maximum == 200,
    "a recycled frame must seed the new unit immediately instead of animating from the old unit")

local preview
function addon.AttachLayoutHandles(spec) preview = spec.region end
addon.ShowNameplateLayout()
assert(preview and unsnapped(preview:GetStatusBarTexture()), "preview uses a different health fill renderer")
'''


def verify_nameplate_health_flow(nameplates_source):
    lua = LuaRuntime()
    lua.execute(UI_MOCK)
    lua.execute(HEALTH_BAR_MOCK)
    lua.execute(nameplates_source, "DakUnitFrames", lua.globals().addon)
    lua.execute(HEALTH_FLOW)
    print("PASS: nameplate health eases through damage, healing, refreshes, and max-HP changes without pixel snapping")


if __name__ == "__main__":
    verify_nameplate_health_flow((ROOT / "DakUnitFrames" / "Nameplates.lua").read_text())
