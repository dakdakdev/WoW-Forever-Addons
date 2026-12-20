"""Offline checks for Forever's native aura cooldown binding contract."""

from pathlib import Path

from lupa.lua51 import LuaRuntime


ROOT = Path(__file__).resolve().parents[1]
MOCK = r'''
addon = {}
local frames = {}
local methods = {}
local frameType = { __index = methods }

function CreateFrame(kind, _, parent, template)
    assert(kind == "Cooldown" and parent, "aura swipe must be an owned Cooldown")
    local frame = setmetatable({ kind = kind, parent = parent, template = template, shown = true }, frameType)
    frames[#frames + 1] = frame
    return frame
end

function methods:SetAllPoints(anchor) self.anchor = anchor end
function methods:ClearAllPoints() self.anchor = nil end
function methods:SetFrameLevel(level) self.level = level end
function methods:SetReverse(value) self.reverse = value end
function methods:SetUseAuraDisplayTime(value) self.auraDisplayTime = value end
function methods:SetDrawEdge(value) self.edge = value end
function methods:SetDrawSwipe(value) self.swipe = value end
function methods:SetDrawBling(value) self.bling = value end
function methods:SetHideCountdownNumbers(value) self.numbersHidden = value end
function methods:SetSwipeTexture(path, r, g, b, a) self.texture = {path, r, g, b, a} end
function methods:SetSwipeColor(r, g, b, a) self.swipeColor = {r, g, b, a} end
function methods:SetEdgeTexture(path) self.edgeTexture = path end
function methods:SetEdgeScale(value) self.edgeScale = value end
function methods:EnableMouse(value) self.mouse = value end
function methods:EnableMouseMotion(value) self.mouseMotion = value end
function methods:Hide() self.shown = false end
function methods:Show() self.shown = true end
function methods:SetShown(value) self.shown = value end
function methods:IsShown() return self.shown end
function methods:IsForbidden() return self.forbidden == true end
function methods:Clear() self.activeDuration = nil end

-- Native CustomAuraButton:ApplyDurationCooldown forwards an opaque duration
-- object and sets clearIfZero when assigning or releasing an aura.
local nativeUpdate = false
function methods:SetCooldownFromDurationObject(duration, clearIfZero)
    assert(nativeUpdate, "addon's Lua tried to write Blizzard-owned aura duration")
    self.lastClearIfZero = clearIfZero
    if duration == zeroDuration then
        if clearIfZero then self.activeDuration = nil end
    else
        self.activeDuration = duration
    end
end
function methods:SetCooldown()
    error("addon's Lua tried to reconstruct a native aura's duration")
end
local function applyDuration(button, duration, assigned)
    nativeUpdate = true
    button.durationCooldown:SetCooldownFromDurationObject(duration, assigned)
    nativeUpdate = false
end
function NativeAssignDuration(button, duration) applyDuration(button, duration, true) end
function NativeRefreshDuration(button, duration) applyDuration(button, duration, false) end

function MakeButton(rejectBinding)
    local button = { length = 0, durationText = "existing native timer label", icon = "existing icon" }
    function button:GetFrameLevel() return 4 end
    function button:GetDurationCooldown() return self.durationCooldown end
    function button:IsForbidden() return false end
    function button:SetDurationCooldown(cooldown)
        self.length = self.length + 1
        assert(cooldown.parent == self and cooldown.kind == "Cooldown")
        if rejectBinding == "before binding" then error("native validator refused the cooldown") end
        assert(self.length == 1, "existing native duration display was registered again")
        self.durationCooldown = cooldown
        applyDuration(self, zeroDuration, false)
        if rejectBinding == "after binding" then
            applyDuration(self, opaqueDuration, true)
            error("native update failed after binding")
        end
    end
    return button
end

function CountFrames() return #frames end
zeroDuration = {}
local function noLuaInspection() error("attempt to inspect opaque aura duration") end
opaqueDuration = setmetatable({}, {
    __index = noLuaInspection, __lt = noLuaInspection, __le = noLuaInspection,
    __add = noLuaInspection, __sub = noLuaInspection, __tostring = noLuaInspection,
})
'''


def verify_aura_cooldown(source):
    lua = LuaRuntime()
    lua.execute(MOCK)
    lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r'''
local style = assert(addon.StyleAuraCooldown, "missing shared aura cooldown styling")
local button, icon = MakeButton(), {}
local first = assert(style(button, icon, true), "visible aura must have a countdown swipe")
assert(button.durationCooldown == first and button.length == 1 and CountFrames() == 1)
assert(first.anchor == icon and first.level == button:GetFrameLevel() + 1)
assert(first.reverse == true and first.auraDisplayTime == true)
assert(first.numbersHidden == true and first.bling == false)
assert(first.edge == true and first.swipe == true)
assert(first.texture[1] == "Interface\\HUD\\UI-HUD-CoolDownManager-Icon-Swipe")
assert(first.texture[2] == 0 and first.texture[3] == 0 and first.texture[4] == 0)
assert(math.abs(first.texture[5] - .5) < .001)
assert(not first.activeDuration, "an unassigned aura carried a stale sweep")

NativeAssignDuration(button, opaqueDuration)
assert(rawequal(first.activeDuration, opaqueDuration) and first.lastClearIfZero)
style(button, nil, false)
assert(first.edge == false and first.swipe == false and button.length == 1 and CountFrames() == 1)
assert(rawequal(first.activeDuration, opaqueDuration), "visual toggle replaced the native countdown")
NativeRefreshDuration(button, opaqueDuration)
assert(rawequal(first.activeDuration, opaqueDuration) and not first.lastClearIfZero)
style(button, nil, true)
assert(first.edge == true and first.swipe == true and CountFrames() == 1 and button.length == 1)
NativeAssignDuration(button, zeroDuration)
assert(not first.activeDuration, "released aura kept its previous native countdown")
NativeAssignDuration(button, opaqueDuration)
assert(rawequal(first.activeDuration, opaqueDuration))

local unsupported = { GetFrameLevel = button.GetFrameLevel }
assert(style(unsupported, {}, true) == nil and CountFrames() == 1)
local unbound = MakeButton()
assert(style(unbound, nil, true) == nil and CountFrames() == 1, "refresh allocated a swipe without icon anchors")

local invalid = MakeButton("before binding")
assert(style(invalid, {}, true) == nil, "native binder error was not isolated")
assert(invalid.length == 1 and not invalid.durationCooldown)
assert(invalid.durationText == "existing native timer label" and invalid.icon == "existing icon")
local afterFailure = CountFrames()
assert(style(invalid, nil, false) == nil)
assert(style(invalid, {}, true) == nil)
assert(CountFrames() == afterFailure and invalid.length == 1, "refresh retried an incompatible native binding")

local partiallyBound = MakeButton("after binding")
assert(style(partiallyBound, {}, true) == nil)
local stranded = assert(partiallyBound.durationCooldown)
assert(rawequal(stranded.activeDuration, opaqueDuration), "test did not reach the native partial update")
assert(stranded.edge == false and stranded.swipe == false and stranded.numbersHidden,
    "a partially bound native timer obscured the existing aura icon or text")
''')
    print("PASS: native aura countdown style, reusable toggle, opaque duration, release, and rejected binding")


GROUP_UI = r'''
local createCooldown = CreateFrame
local methods, frames = {}, {}
local widgetType = { __index = methods }
opts = { partyFrames = true, raidFrames = true }
partyKind, combat = nil, false
auras = {}
guid = {}
AuraContainerSortMethod = { ExpirationOnly = 1, UnitFrameDebuff = 2 }
AnchorUtil = { FlowLayoutAxis = { Horizontal = 1 }, FlowDirection = { Right = 1, Up = 1 } }
CurveConstants = { ScaleTo100 = 100 }
PowerBarColor = { MANA = {r = 0, g = 0, b = 1} }
Enum = {LuaCurveType = {Step = 1}, CustomAuraButtonDispelTypeTextureStyle = {PreserveAsset = 1}}

function CreateColor(r, g, b, a)
    return {GetRGBA = function() return r, g, b, a end}
end
C_CurveUtil = {CreateColorCurve = function()
    local curve = {points = {}}
    function curve:SetType(mode) self.mode = mode end
    function curve:AddPoint(index, color) self.points[index] = color end
    return curve
end}

for key in string.gmatch([[
    AddMaskTexture ClearAllPoints EnableMouse EnableMouseMotion RegisterForClicks SetAllPoints
    SetAtlas SetColorTexture SetEditModePreviewEnabled SetFlowLayoutAnchorPoint SetFlowLayoutAxis
    SetFlowLayoutGrowthDirection SetFlowLayoutMaximumLineSize SetFlowLayoutPadding SetIcon
    SetMinMaxValues SetPoint SetStatusBarColor SetStatusBarTexture SetText SetTextColor
    SetFormattedText SetTexCoord SetTexture SetValue SetWordWrap SetJustifyH SetAlpha
]], "%S+") do methods[key] = function() end end

function CreateFrame(kind, name, parent, template)
    if kind == "Cooldown" then return createCooldown(kind, name, parent, template) end
    local frame = setmetatable({
        kind = kind, parent = parent, template = template, events = {}, scripts = {},
        attrs = {}, shown = template ~= "SecureGroupHeaderTemplate",
        width = 120, height = 36, groups = {}, slots = {}, updates = 0,
    }, widgetType)
    frames[#frames + 1] = frame
    if name then _G[name] = frame end
    return frame
end
function methods:CreateTexture() return CreateFrame("Texture", nil, self) end
function methods:SetTexture(path) self.texturePath = path end
function methods:SetVertexColor(...) self.vertexColor = {...} end
methods.CreateMaskTexture = methods.CreateTexture
function methods:GetStatusBarTexture() return self:CreateTexture() end
function methods:GetFrameLevel() return self.level or 1 end
function methods:SetFrameLevel(value) self.level = value end
function methods:SetClipsChildren(value) self.clipsChildren = value end
function methods:SetFlowLayoutMaximumLineSize(value) self.flowLineSize = value end
function methods:SetScale(value) self.scale = value end
function methods:SetPoint(...) self.point = {...} end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:GetSize() return self.width, self.height end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:SetWidth(w) self.width = w end
function methods:SetHeight(h) self.height = h end
function methods:Show()
    if self.shown then return end
    self.shown = true
    if self.template == "SecureGroupHeaderTemplate" and self.attrs.startingIndex <= 0 then
        -- Forever's secure preseed populates the child attributes before runtime.
        for n = 1, 1 - self.attrs.startingIndex do
            self[n] = CreateFrame("Button", nil, self)
            self.attrs["child" .. n] = self[n]
        end
    end
    if self.scripts.OnShow then self.scripts.OnShow(self) end
end
function methods:Hide() self.shown = false end
function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function methods:SetShown(value) if value then self:Show() else self:Hide() end end
function methods:SetScript(event, fn) self.scripts[event] = fn end
function methods:HookScript(event, fn) self.scripts[event] = fn end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:SetAttribute(key, value)
    local before = self.attrs[key]
    self.attrs[key] = value
    if before ~= value and self.scripts.OnAttributeChanged then
        self.scripts.OnAttributeChanged(self, key, value)
    end
end
function methods:GetAttribute(key) return self.attrs[key] end
function methods:SetEnabled(enabled)
    if (self.enabled ~= false) == enabled then return end
    self.enabled = enabled
    self:UpdateAllAuras()
end
function methods:SetUnit(unit)
    assert(type(unit) == "string", "native custom aura container unit must be a string")
    if self.unit == unit then return end
    self.unit = unit
    self:UpdateAllAuras()
end
function methods:SetDurationCooldown(cooldown)
    assert(cooldown.parent == self and not self.durationCooldown)
    self.durationCooldown = cooldown
end
function methods:SetApplicationCount(label) self.applicationLabel = label end
function methods:UpdateAllAuras() self.updates = self.updates + 1 end
function methods:AddAuraGroup(key, filter, options)
    local widget = CreateFrame("AuraButton", nil, self)
    self.groups[key] = { filter = filter, options = options, cap = options.maxFrameCount, enabled = true,
        widget = widget }
    options.initializeFrame(widget)
end
function methods:AddAuraSlot(key, filter, options)
    local widget = CreateFrame("AuraButton", nil, self)
    self.slots[key] = { filter = filter, enabled = true, options = options, widget = widget }
    options.initializeFrame(widget)
end
function methods:AddDispelTypeTexture(texture, options)
    assert(texture.parent == self, "native binding requires the texture to belong to the aura button")
    self.dispelTextures = self.dispelTextures or {}
    table.insert(self.dispelTextures, { texture = texture, options = options })
end
function methods:IsAuraGroupEnabled(key) return self.groups[key].enabled end
function methods:IsAuraSlotEnabled(key) return self.slots[key].enabled end
function methods:SetAuraGroupEnabled(key, enabled) self.groups[key].enabled = enabled end
function methods:SetAuraSlotEnabled(key, enabled) self.slots[key].enabled = enabled end
function methods:SetAuraGroupMaxFrameCount(key, value)
    assert(value >= 0 and math.floor(value) == value)
    self.groups[key].cap = value
end
local function includes(effect, filter)
    if filter == "HARMFUL" then return effect.harmful end
    if filter == "HARMFUL|RAID" then return effect.harmful and effect.dispellable end
    if filter == "HELPFUL|PLAYER" then return not effect.harmful and effect.isMine end
    if filter == "HELPFUL|!PLAYER|RAID_IN_COMBAT" then
        return not effect.harmful and not effect.isMine and effect.raidFlag
    end
    return false
end
function methods:SimulateNativeVisibleAuras(key, isSlot)
    local slot = (isSlot and self.slots or self.groups)[key]
    local visible = {}
    if self.enabled == false or not slot.enabled then return visible end
    for _, effect in ipairs(auras[self.unit] or {}) do
        if #visible == (slot.cap or 1) then break end
        if includes(effect, slot.filter) then visible[#visible + 1] = effect.name end
    end
    return visible
end
function methods:SimulateNativeClippedFlow()
    assert(self.parent.clipsChildren, "the shared buff row needs to clip its descendants")
    assert(self.flowLineSize == nil, "buff overflow must stay on the same line")
    local ordered = {}
    for key, group in pairs(self.groups) do
        ordered[#ordered + 1] = { key = key, layout = group.options.layout }
    end
    table.sort(ordered, function(a, b) return a.layout.layoutIndex < b.layout.layoutIndex end)
    local visible, cursor = {}, 0
    local width, height = self.parent:GetSize()
    for _, group in ipairs(ordered) do
        local layout = group.layout
        local active = self:SimulateNativeVisibleAuras(group.key)
        if cursor > 0 and #active > 0 then cursor = cursor + (layout.groupSpacing or 0) * self.scale end
        assert(not layout.forceNewLine, "buff groups must stay on a shared line")
        local iconWidth = layout.elementWidth * self.scale
        assert(layout.elementHeight * self.scale <= height + .001, "buff is cut off vertically")
        for _, effect in ipairs(active) do
            if cursor < width - .001 then
                assert(cursor + iconWidth <= width + .001, "buff is partially visible at the clip edge")
                visible[#visible + 1] = effect
            end
            cursor = cursor + iconWidth + (layout.elementSpacing or 0) * self.scale
        end
    end
    return visible
end
function methods:SimulateNativeDispelColors()
    local slot = self.slots.cleanse
    if not slot.enabled then return end
    local bindings = assert(slot.widget.dispelTextures, "dispel tint did not register a native color renderer")
    local chosen
    for _, effect in ipairs(auras[self.unit] or {}) do
        if includes(effect, slot.filter) then chosen = effect; break end
    end
    if not chosen then return end
    local colors = {}
    for _, binding in ipairs(bindings) do
        local options = binding.options
        local curve = options.customDispelColorCurve
        assert(options.style == Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset)
        assert(curve.mode == Enum.LuaCurveType.Step)
        colors[#colors + 1] = { curve.points[chosen.dispelTypeIndex]:GetRGBA() }
    end
    return colors
end

UIParent = CreateFrame("Frame")
UIParent:SetSize(1600, 900)
function RegisterStateDriver(frame) frame:Show() end
function GetNumGroupMembers() return 4 end
function IsInRaid() return partyKind == "raid" end
function IsInGroup() return partyKind ~= nil end
function GetRaidRosterInfo() return "Member", 0, 1 end
function UnitExists(unit) return unit ~= nil end
function UnitGUID(unit) return guid[unit] or unit end
function UnitName(unit) return unit end
function UnitIsConnected() return true end
function UnitIsDeadOrGhost() return false end
function UnitHealthMax() return 1000 end
function UnitHealth() return 720 end
function UnitHealthPercent() return 72 end
function UnitInRange() return true, true end
function UnitPowerMax() return 100 end
function UnitPower() return 50 end
function UnitPowerType() return 0, "MANA" end
function InCombatLockdown() return combat end
function GroupEvent(event)
    for _, frame in ipairs(frames) do
        if frame.events[event] then frame.scripts.OnEvent(frame, event) end
    end
end
function addon.OptionValue(key) return opts[key] end
function addon.OptionEnabled(key) return opts[key] == true end
function addon.GetUnitClassColor() end
function addon.NewUIFontString(parent) return CreateFrame("FontString", nil, parent) end
'''


def verify_group_auras(group_source, cooldown_source, verify_dispel_colors=False, chrome_source=None, *,
                       priority_clip=False):
    lua = LuaRuntime()
    lua.execute(MOCK + GROUP_UI)
    lua.execute(cooldown_source, "DakUnitFrames", lua.globals().addon)
    if chrome_source is not None:
        lua.execute(chrome_source, "DakUnitFrames", lua.globals().addon)
    lua.execute(group_source, "DakUnitFrames", lua.globals().addon)
    lua.globals().verifyDispelColors = verify_dispel_colors
    lua.globals().priorityClip = priority_clip
    lua.execute(r'''
local poolEffects = {
    { name = "Ordinary bleed", harmful = true },
    { name = "I can dispel", harmful = true, dispellable = true },
    { name = "My Renew", isMine = true, raidFlag = true },
    { name = "Ally Renew", raidFlag = true },
    { name = "Ally Rejuvenation", raidFlag = true },
    { name = "Unflagged long buff" },
}
addon.InitializeGroupRaid()
local function layout(kind, width, height)
    opts[kind .. "CellWidth"] = width
    opts[kind .. "CellHeight"] = height
    addon.ApplyGroupLayout()
end
local function checkCapacity(row, kind)
    local unitSize = kind == "raid" and 11 or 14
    local buffY = row.buffs.parent.point[5]
    local debuffY = row.debuffs.parent.point[5]
    local iconSize = unitSize * row.buffs.scale
    local step = (unitSize + 2) * row.buffs.scale
    local iconRoom = row:GetWidth() - (kind == "raid" and 28 or 34) - 8
    local own, ally, harmful = row.buffs.groups.own, row.buffs.groups.healer, row.debuffs.groups.effects
    local function totalWidth(cap)
        return cap > 0 and iconSize + (cap - 1) * step or 0
    end
    assert(row.buffs.parent ~= row.debuffs.parent and row.buffs.scale == row.debuffs.scale)
    assert(debuffY > buffY + iconSize, "buff and debuff rows overlap")
    assert(debuffY + iconSize <= row:GetHeight() - (kind == "raid" and 13 or 15), "rows cover name text")
    assert(totalWidth(harmful.cap) <= iconRoom + .001, "debuff row overruns the reserved readout")
    if priorityClip then
        local clip = assert(row.buffClip, "buffs need one shared viewport")
        local slots = math.min(kind == "raid" and 3 or 6, math.floor((iconRoom + step - iconSize) / step + .001))
        assert(clip == row.buffs.parent and clip.clipsChildren)
        assert(own.cap == slots and ally.cap == slots, "personal buffs must claim every fitting slot")
        local clipWidth, clipHeight = clip:GetSize()
        assert(math.abs(clipWidth - totalWidth(slots)) < .001 and math.abs(clipHeight - iconSize) < .001,
            "clipping viewport must span exactly one row of whole icons")
        assert(clipWidth <= iconRoom + .001, "buff row overruns the reserved health readout")
    else
        assert(totalWidth(own.cap + ally.cap) <= iconRoom + .001, "buff row overruns the reserved readout")
    end
end
local function checkPriority(row, token)
    local buffs = row.buffs
    local capacity = buffs.groups.own.cap
    local function effects(ownCount)
        local result = {{name = "Unflagged long buff"}, {name = "Unrelated bleed", harmful = true}}
        for index = 1, capacity + 2 do
            result[#result + 1] = {name = "Ally " .. index, raidFlag = true}
        end
        for index = 1, ownCount do
            result[#result + 1] = {name = "Own " .. index, isMine = true, raidFlag = true}
        end
        auras[token] = result
        local visible = buffs:SimulateNativeClippedFlow()
        assert(#visible == capacity, "only the available whole-icon slots should be filled")
        for index, name in ipairs(visible) do
            local expected = index <= ownCount and "Own " .. index or "Ally " .. (index - ownCount)
            assert(name == expected, "personal and ally flow did not follow priority order")
        end
    end
    effects(capacity + 2)
    effects(1)
    effects(0)
    auras[token] = poolEffects
end
local function checkGroup(kind, headerName, token)
    partyKind = kind
    auras[token] = poolEffects
    GroupEvent("GROUP_ROSTER_UPDATE")
    local header = assert(_G[headerName])
    local row = assert(header[1])
    row:SetAttribute("unit", token)
    row:Show()
    local own, ally, harmful = row.buffs.groups.own, row.buffs.groups.healer, row.debuffs.groups.effects
    assert(harmful.filter == "HARMFUL" and own.filter == "HELPFUL|PLAYER")
    assert(ally.filter == "HELPFUL|!PLAYER|RAID_IN_COMBAT")
    assert(own.options.layout.layoutIndex < ally.options.layout.layoutIndex, "own buffs should precede allies")
    assert(row.debuffs:SimulateNativeVisibleAuras("effects")[1] == "Ordinary bleed")
    assert(row.buffs:SimulateNativeVisibleAuras("own")[1] == "My Renew")
    local other = row.buffs:SimulateNativeVisibleAuras("healer")
    assert(other[1] == "Ally Renew" and (#other == 1 or other[2] == "Ally Rejuvenation"))
    if not priorityClip then
        assert(#other <= (kind == "party" and 2 or 1), "external HoTs exceed the group budget")
    end
    assert(row.cleanse:SimulateNativeVisibleAuras("cleanse", true)[1] == "I can dispel")
    if verifyDispelColors then
        local current = auras[token]
        auras[token] = {{harmful = true, dispelTypeIndex = 1}}
        assert(not row.cleanse:SimulateNativeDispelColors(), "a non-dispellable effect tinted the group frame")
        local function verifyColor(category, check)
            auras[token] = {{harmful = true, dispellable = true, dispelTypeIndex = category}}
            local colors = assert(row.cleanse:SimulateNativeDispelColors())
            assert(#colors >= 1 and check(unpack(colors[1])), "wrong group dispel fill color or opacity")
        end
        verifyColor(1, function(r,g,b,a) return r > .82 and r > b and b > g and a > 0 and a < .75 end)
        verifyColor(3, function(r,g,b,a) return g > r and g > b and a > 0 and a < .75 end)
        opts.hideDispelTint = true
        addon.ApplyGroupLayout()
        assert(not row.cleanse:SimulateNativeDispelColors(), "hide dispel tint did not disable the native renderer")
        opts.hideDispelTint = nil
        addon.ApplyGroupLayout()
        auras[token] = current
    end
    for _, def in ipairs({own, ally, harmful}) do
        local button = def.widget
        assert(button.applicationLabel.parent:GetFrameLevel() > button.durationCooldown.level,
            "stack counter is behind the native aura swipe")
    end

    checkCapacity(row, kind)
    layout(kind, kind == "party" and 100 or 74)
    assert(harmful.cap == 2 and ally.cap >= 1 and own.cap >= 2, "rows must have independent width budgets")
    checkCapacity(row, kind)
    if priorityClip then checkPriority(row, token) end
    if kind == "raid" then
        layout(kind, 48)
        local expectedAlly = priorityClip and 1 or 0
        assert(harmful.cap == 1 and ally.cap == expectedAlly and own.cap == 1, "tiny raid still fits one icon in each row")
        checkCapacity(row, kind)
        if priorityClip then checkPriority(row, token) end
        layout(kind, 48, 24)
        checkCapacity(row, kind)
        layout(kind, 74)
    else
        layout(kind, 100, 28)
        checkCapacity(row, kind)
        layout(kind, 100)
    end
    opts.hideGroupDebuffs = true
    local buffY = row.buffs.parent.point[5]
    addon.ApplyGroupLayout()
    assert(not harmful.enabled and own.enabled and ally.enabled and row.buffs.parent.point[5] == buffY)
    assert(row.cleanse:SimulateNativeVisibleAuras("cleanse", true)[1] == "I can dispel",
        "debuff visibility must not disable dispel tint")
    opts.hideGroupDebuffs = nil
    addon.ApplyGroupLayout()
    opts.hideGroupBuffs = true
    addon.ApplyGroupLayout()
    assert(not own.enabled and ally.enabled, "personal toggle also hid other healers")
    opts.hideGroupHealerAuras = true
    combat = true
    addon.ApplyGroupLayout()
    assert(ally.enabled, "protected roster layout changed before combat ended")
    combat = false
    GroupEvent("PLAYER_REGEN_ENABLED")
    assert(not ally.enabled and harmful.enabled, "deferred option did not apply")
    opts.hideGroupHealerAuras, opts.hideGroupBuffs = nil, nil
    addon.ApplyGroupLayout()
    assert(ally.enabled and own.enabled)
    row:SetAttribute("unit", nil)
    assert(not ally.enabled and not harmful.enabled and not own.enabled)
    row:Hide()
    header:Hide()
end
checkGroup("party", "DakUF_PartyHeader", "party1")
checkGroup("raid", "DakUF_RaidHeader", "raid1")
''')
    print("PASS: separate group aura rows, own buffs first, ordinary debuffs, ally HoTs, bounded layout, and combat defer")
    if priority_clip:
        print("PASS: personal buffs use all available slots before allied buffs, and overflow clips to whole icons")
    if verify_dispel_colors:
        print("PASS: native dispel gating and translucent pink Magic/green Disease on party and raid")


DRAWER_UI = r'''
local baseCreate = CreateFrame
local nativeCall = false
function RegisterStateDriver(header)
    header:Show()
    if header == DakUF_RaidHeader then
        local cell=header:GetAttribute("child1")
        cell:SetAttribute("unit", "raid1")
        cell:Show()
    end
end
function CreateFrame(kind, name, parent, template)
    local widget = baseCreate(kind, name, parent, template)
    if kind == "Cooldown" then return widget end
    widget.points = {}
    widget.disabledLayers = {}
    function widget:CheckLockdown()
        assert(not combat or not self.nativeProtected or nativeCall, "addon changed a protected drawer during combat")
    end
    function widget:ClearAllPoints() self:CheckLockdown(); self.points = {} end
    function widget:SetAllPoints(relative) self:CheckLockdown(); self.anchor = relative or self.parent end
    function widget:SetPoint(...)
        self:CheckLockdown()
        local point = {...}
        for index, current in ipairs(self.points) do
            if current[1] == point[1] then self.points[index] = point; return end
        end
        self.points[#self.points + 1] = point
        self.point = point
    end
    function widget:GetPoint(index) return unpack(self.points[index or 1] or {}) end
    function widget:GetNumPoints() return #self.points end
    function widget:GetFrameStrata() return self.strata or "LOW" end
    function widget:SetFrameStrata(value) self:CheckLockdown(); self.strata = value end
    function widget:IsClampedToScreen() return self.clamped == true end
    function widget:SetClampedToScreen(value) self:CheckLockdown(); self.clamped = value end
    function widget:IsMouseEnabled() return self.mouse == true end
    function widget:EnableMouse(value) self:CheckLockdown(); self.mouse = value end
    function widget:IsMouseMotionEnabled() return self.mouseMotion == true end
    function widget:EnableMouseMotion(value) self:CheckLockdown(); self.mouseMotion = value end
    function widget:SetAlpha(value) self.alpha = value end
    function widget:GetAlpha() return self.alpha or 1 end
    function widget:GetEffectiveAlpha()
        local parentAlpha = self.parent and self.parent.GetEffectiveAlpha and self.parent:GetEffectiveAlpha() or 1
        return self:GetAlpha() * parentAlpha
    end
    function widget:GetParent() return self.parent end
    function widget:SetParent(value) self:CheckLockdown(); self.parent = value end
    function widget:IsShown() return self.shown end
    function widget:IsForbidden() return self.forbidden == true end
    function widget:SetBackdrop() end
    function widget:SetBackdropColor() end
    function widget:GetName() return name end
    function widget:IsProtected() return self.nativeProtected == true end
    function widget:IsDrawLayerEnabled(layer) return not self.disabledLayers[layer] end
    function widget:DisableDrawLayer(layer) self:CheckLockdown(); self.disabledLayers[layer] = true end
    function widget:EnableDrawLayer(layer) self:CheckLockdown(); self.disabledLayers[layer] = nil end
    function widget:HookScript(event, fn)
        local previous = self.scripts[event]
        self.scripts[event] = function(...) if previous then previous(...) end; fn(...) end
    end
    local originalShow = widget.Show
    function widget:Show() self:CheckLockdown(); originalShow(self) end
    function widget:Hide()
        self:CheckLockdown()
        if not self.shown then return end
        self.shown = false
        if self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function widget:SetSize(width, height)
        self:CheckLockdown()
        if width == self.width and height == self.height then return end
        self.width, self.height = width, height
        if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, width, height) end
    end
    function widget:SetHeight(height) self:SetSize(self.width, height) end
    function widget:SetWidth(width) self:SetSize(width, self.height) end
    return widget
end

function hooksecurefunc(tableOrName, keyOrHook, callback)
    local owner, key = tableOrName, keyOrHook
    if type(tableOrName) == "string" then
        owner, key, callback = _G, tableOrName, keyOrHook
    end
    local original = assert(owner[key], "fixture is missing a named Blizzard hook")
    owner[key] = function(...)
        original(...)
        local wasNative = nativeCall
        nativeCall = false
        callback(...)
        nativeCall = wasNative
    end
end

local manager = CreateFrame("Frame", "CompactRaidFrameManager", UIParent)
local function nativeWidget(kind, name, parent)
    local frame = CreateFrame(kind, name, parent or manager)
    frame.nativeProtected = true
    return frame
end
manager:SetSize(222, 140)
manager:EnableMouse(true)
manager:Hide()
manager.nativeProtected = true
manager.displayFrame = nativeWidget("Frame", "CompactRaidFrameManagerDisplayFrame")
manager.displayFrame:SetPoint("TOPLEFT", manager, "TOPLEFT", 0, 0)
manager.displayFrame:SetPoint("BOTTOMRIGHT", manager, "BOTTOMRIGHT", 0, 0)
manager.Background = nativeWidget("Texture")
manager.Background.drawLayer = "ARTWORK"
manager.Background:SetAlpha(.73)
manager.toggleButtonForward = nativeWidget("Button", "CompactRaidFrameManagerToggleButtonForward")
manager.toggleButtonBack = nativeWidget("Button", "CompactRaidFrameManagerToggleButtonBack")
manager.toggleButtonForward:EnableMouse(true)
manager.toggleButtonBack:EnableMouse(true)
manager.BottomButtons = nativeWidget("Frame")
manager.GamepadInputIcon = nativeWidget("Frame")
manager.container = nativeWidget("Frame", "CompactRaidFrameContainer")
local function dividerPool()
    local active = {}
    return {
        EnumerateActive = function() return pairs(active) end,
        Acquire = function()
            local divider = nativeWidget("Texture")
            active[divider] = true
            divider.drawLayer = "ARTWORK"
            divider:SetPoint("CENTER", manager.displayFrame, "CENTER", 0, 0)
            return divider
        end,
        ReleaseAll = function()
            for divider in pairs(active) do divider:Hide() end
            active = {}
        end,
    }
end
manager.dividerVerticalPool = dividerPool()
manager.dividerHorizontalPool = dividerPool()

local ready = nativeWidget("Button", "DakQANativeReadyCheck", manager.displayFrame)
local leave = nativeWidget("Button", "CompactRaidFrameManagerLeavePartyButton", manager.BottomButtons)
ready:SetScript("OnClick", function() ready.pressed = (ready.pressed or 0) + 1 end)
leave:SetScript("OnClick", function() leave.pressed = (leave.pressed or 0) + 1 end)
function CompactRaidFrameManager_Expand()
    manager.collapsed = false
    manager:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, -140)
    manager.displayFrame:Show()
    manager.toggleButtonBack:Show()
    manager.toggleButtonForward:Hide()
    manager.BottomButtons:Show()
end
function CompactRaidFrameManager_Collapse()
    manager.collapsed = true
    manager:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -200, -140)
    manager.displayFrame:Hide()
    manager.toggleButtonBack:Hide()
    manager.toggleButtonForward:Show()
    manager.BottomButtons:Hide()
end
function CompactRaidFrameManager_RefreshOpenBinding() end
function CompactRaidFrameManager_UpdateOptionsFlowContainer()
    manager.BottomButtons:SetShown(IsInGroup())
    for _, pool in ipairs({manager.dividerVerticalPool, manager.dividerHorizontalPool}) do
        pool:ReleaseAll()
        pool:Acquire():Show()
    end
    manager:SetHeight(manager:GetHeight() + 5)
end
function CompactRaidFrameManager_UpdateShown()
    manager:SetShown(IsInGroup())
    CompactRaidFrameManager_UpdateOptionsFlowContainer()
    CompactRaidFrameManager_RefreshOpenBinding(manager)
end
function CallNative(callback)
    nativeCall = true
    callback()
    nativeCall = false
end
function DrawerRendered(widget)
    return widget:IsVisible() and widget:GetEffectiveAlpha() > .01
        and (not widget.drawLayer or widget:GetParent():IsDrawLayerEnabled(widget.drawLayer))
end
CompactRaidFrameManager_Collapse()
manager.GamepadInputIcon:Hide()
'''


def verify_group_controls(group_source, chrome_source=None):
    lua = LuaRuntime()
    lua.execute(MOCK + GROUP_UI + DRAWER_UI)
    if chrome_source is not None:
        lua.execute(chrome_source, "DakUnitFrames", lua.globals().addon)
    lua.execute(group_source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r'''
local manager = CompactRaidFrameManager
local display, footer = manager.displayFrame, manager.BottomButtons
local ready, leave = DakQANativeReadyCheck, CompactRaidFrameManagerLeavePartyButton
local function assertDrawerClosed()
    for _, widget in ipairs({display, footer, manager.Background, manager.toggleButtonForward, manager.toggleButtonBack}) do
        assert(not DrawerRendered(widget), "stock drawer came back without a Dak Group click")
    end
    assert(not manager.toggleButtonForward:IsVisible() and not manager.toggleButtonBack:IsVisible(),
        "hidden stock arrows still receive clicks")
    for _, pool in ipairs({manager.dividerVerticalPool, manager.dividerHorizontalPool}) do
        for divider in pool:EnumerateActive() do
            assert(not DrawerRendered(divider), "a freshly acquired stock divider escaped the closed drawer")
        end
    end
end
local function join(kind, nativeFirst)
    partyKind = kind
    if nativeFirst then CallNative(CompactRaidFrameManager_UpdateShown) end
    GroupEvent("GROUP_ROSTER_UPDATE")
    if not nativeFirst then CallNative(CompactRaidFrameManager_UpdateShown) end
end
addon.InitializeGroupRaid()
join("party", true)
local launcher = assert(DakUIGroupToolsButton, "recognize Forever's two native drawer toggles")
assert(DrawerRendered(launcher) and manager:GetParent() == UIParent)
assertDrawerClosed()
CallNative(CompactRaidFrameManager_Expand)
CallNative(CompactRaidFrameManager_UpdateOptionsFlowContainer)
assertDrawerClosed()
launcher.scripts.OnClick(launcher)
assert(DrawerRendered(ready) and DrawerRendered(leave), "Dak Group did not expose party actions and footer")
assert(not DrawerRendered(manager.toggleButtonForward) and not DrawerRendered(manager.toggleButtonBack))
ready.scripts.OnClick(ready)
leave.scripts.OnClick(leave)
assert(ready.pressed == 1 and leave.pressed == 1, "native action callbacks did not survive integration")
CallNative(CompactRaidFrameManager_UpdateShown)
assert(DrawerRendered(ready), "native updates interrupted an explicitly open drawer")
launcher.scripts.OnClick(launcher)
assertDrawerClosed()

combat = true
CallNative(CompactRaidFrameManager_UpdateShown)
CallNative(CompactRaidFrameManager_Collapse)
CallNative(CompactRaidFrameManager_Expand)
launcher.scripts.OnClick(launcher)
assertDrawerClosed()
opts.groupBlizzardControls = true
addon.RefreshGroupControls()
assertDrawerClosed()
combat = false
GroupEvent("PLAYER_REGEN_ENABLED")
assert(not DrawerRendered(launcher))
assert(DrawerRendered(manager.Background) and manager.Background:GetAlpha() == .73)
assert(not DrawerRendered(manager.toggleButtonForward) and DrawerRendered(manager.toggleButtonBack))
assert(display:GetParent() == manager and footer:GetParent() == manager and manager:IsMouseEnabled())
assert(manager:GetParent() == UIParent)

opts.groupBlizzardControls = nil
addon.RefreshGroupControls()
assertDrawerClosed()
join(nil, true)
assert(not DrawerRendered(launcher))
join("party", false)
assert(DrawerRendered(launcher))
assertDrawerClosed()
launcher.scripts.OnClick(launcher)
assert(DrawerRendered(ready))
join("raid", true)
assert(DrawerRendered(launcher))
assertDrawerClosed()
addon.SetGroupLayoutPreview(true)
assert(not DrawerRendered(launcher))
assertDrawerClosed()
addon.SetGroupLayoutPreview(false)
assert(DrawerRendered(launcher))
assertDrawerClosed()
''')
    print("PASS: Forever party drawer stays hidden through native reopens, roster and combat, with actions and stock restoration")


if __name__ == "__main__":
    addon_path = ROOT / "DakUnitFrames"
    source = (addon_path / "AuraCooldown.lua").read_text()
    verify_aura_cooldown(source)
    verify_group_auras((addon_path / "GroupRaid.lua").read_text(), source,
                       chrome_source=(addon_path / "BarChrome.lua").read_text(), priority_clip=True)
