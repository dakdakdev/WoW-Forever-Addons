"""Check that pooled group cells use the same rounded chrome as unit frames."""

from lupa.lua51 import LuaRuntime

from test_aura_cooldown import GROUP_UI, MOCK, ROOT


CHROME_UI = r'''
local methods = getmetatable(UIParent).__index
local setPoint = methods.SetPoint
function methods:SetPoint(...)
    self.points = self.points or {}
    table.insert(self.points, {...})
    setPoint(self, ...)
end
function methods:SetAllPoints(anchor) self.allPoints = anchor or self.parent end
function methods:ClearAllPoints()
    self.point, self.points, self.allPoints = nil, nil, nil
end
function methods:CreateTexture(_, layer)
    local texture = CreateFrame("Texture", nil, self)
    texture.layer = layer
    self.textures = self.textures or {}
    table.insert(self.textures, texture)
    return texture
end
function methods:CreateMaskTexture()
    return CreateFrame("MaskTexture", nil, self)
end
function methods:AddMaskTexture(mask)
    self.masks = self.masks or {}
    table.insert(self.masks, mask)
end
function methods:SetTexture(path) self.texturePath = path end
function methods:SetColorTexture(...) self.color = {...} end
function methods:SetStatusBarTexture(path)
    self.fill = self.fill or self:CreateTexture(nil, "ARTWORK")
    self.fill:SetTexture(path)
end
function methods:GetStatusBarTexture() return self.fill end
function methods:SetMinMaxValues(low, high) self.minimum, self.maximum = low, high end
function methods:SetValue(value) self.value = value end
function methods:SetAlpha(alpha) self.alpha = alpha end
function methods:IsShown() return self.shown end
for method in string.gmatch([[
    SetFrameStrata SetClampedToScreen SetBackdrop SetBackdropColor SetBackdropBorderColor RegisterForDrag
]], "%S+") do methods[method] = function() end end

function UnitIsUnit(unit, other) return unit == other end
function UnitGroupRolesAssigned() return "HEALER" end

previews = {}
function addon.StyleUIButton() end
function addon.TrackLayoutComponent(frame, spec) previews[spec.layerKey] = frame end
'''


def verify_group_chrome(group_source, chrome_source, layout_source):
    lua = LuaRuntime()
    lua.execute(MOCK + GROUP_UI + CHROME_UI)
    addon = lua.globals().addon
    lua.execute(chrome_source, "DakUnitFrames", addon)
    lua.execute(group_source, "DakUnitFrames", addon)
    lua.execute(layout_source, "DakUnitFrames", addon)
    lua.execute(r'''
local soft = assert(addon.RoundedBarStroke)
local function checkColor(texture, expected)
    local color = assert(texture.color, "rounded stroke has no color")
    for index = 1, 4 do
        assert(color[index] == expected[index], "group stroke diverged from the unit-frame palette")
    end
end

local function checkInset(mask, bar)
    local points = assert(mask.points, "missing inset points")
    local first, last = points[1], points[2]
    assert(first[1] == "TOPLEFT" and first[2] == bar and first[3] == "TOPLEFT")
    assert(first[4] == 1 and first[5] == -1)
    assert(last[1] == "BOTTOMRIGHT" and last[2] == bar and last[3] == "BOTTOMRIGHT")
    assert(last[4] == -1 and last[5] == 1)
end

local function checkChrome(bar)
    local outline = assert(bar.roundedOutline, "group bar still has a square outline")
    local fillMask = assert(bar.mask, "group bar is missing its corner mask")
    local outer, cutout = unpack(outline.masks)
    assert(outline.allPoints == bar and outline.shown)
    assert(outer.allPoints == bar and outer.texturePath:match("RoundMask%.tga$"))
    assert(cutout.texturePath:match("RoundMaskInverse%.tga$"))
    assert(fillMask.texturePath == outer.texturePath and bar.fill.masks[1] == fillMask)
    local maskedBackground = false
    for _, texture in ipairs(bar.textures) do
        if texture.layer == "BACKGROUND" and texture.masks and texture.masks[1] == fillMask then
            maskedBackground = true
        end
    end
    assert(maskedBackground, "square background showed through the rounded corners")
    checkInset(cutout, bar)
    checkInset(fillMask, bar)
    return outline
end

local function checkHighlight(row, color)
    local health, power = unpack(row.selfBorder)
    assert(#row.selfBorder == 2, "self highlighting still draws a square border")
    assert(row.selfOutline:GetFrameLevel() > row.role.parent:GetFrameLevel())
    assert(health.allPoints == row.health and power.allPoints == row.power)
    checkColor(health, color)
    checkColor(power, color)
    for _, stroke in ipairs(row.selfBorder) do
        assert(stroke.masks[1].texturePath:match("RoundMask%.tga$") and
            stroke.masks[2].texturePath:match("RoundMaskInverse%.tga$"))
    end
end

local function join(kind, headerName, slots, unit)
    partyKind = kind
    GroupEvent("GROUP_ROSTER_UPDATE")
    local header = assert(_G[headerName])
    local row = assert(header[1])
    row:SetAttribute("unit", unit)
    row:Show()
    for index = 1, slots do
        checkColor(checkChrome(header[index].health), soft)
        checkColor(checkChrome(header[index].power), soft)
    end
    assert(row.role.shown, "group role disappeared behind the skin")
    assert(row.buffs.unit == unit and row.debuffs.unit == unit, "group auras lost their unit binding")
    local bindings = row.cleanse.slots.cleanse.widget.dispelTextures
    local tint, border = bindings[1].texture, bindings[2].texture
    assert(#bindings == 2 and tint.masks[1] == row.health.mask, "dispel tint can spill outside the outline")
    assert(border.allPoints == row.health and #border.masks == 2, "dispel highlight lacks the rounded outline")
    assert(border.masks[1].texturePath:match("RoundMask%.tga$") and
        border.masks[2].texturePath:match("RoundMaskInverse%.tga$"))
    assert(row.power.height == 4, "group resource strip changed height")
    assert(row.alpha == .82 and row.visual.alpha == 1, "group opacity no longer reaches the bar visuals")
    return row
end

opts.groupFrameOpacity = 82
opts.showGroupRoles = true
opts.highlightSelf = true
addon.InitializeGroupRaid()
local party = join("party", "DakUF_PartyHeader", 5, "player")
local raid = join("raid", "DakUF_RaidHeader", 40, "raid1")
assert(party.selfOutline.alpha == 1 and raid.selfOutline.alpha == 0, "self highlighting was lost")
checkHighlight(party, {.65,.83,1,1})

local partyHealth, partyPower = party.health.roundedOutline, party.power.roundedOutline
local widthBefore = party:GetWidth()
opts.partyCellWidth = widthBefore + 22
opts.groupGoldBorder = true
combat = true
addon.ApplyGroupLayout()
assert(party:GetWidth() == widthBefore, "group frame resized during combat")
checkColor(partyHealth, soft)
combat = false
GroupEvent("PLAYER_REGEN_ENABLED")
assert(party:GetWidth() == widthBefore + 22, "group frame did not resize after combat")
checkColor(checkChrome(party.health), {.86,.68,.35,1})
checkColor(checkChrome(raid.health), {.86,.68,.35,1})
checkColor(checkChrome(party.power), soft)
checkColor(checkChrome(raid.power), soft)
checkHighlight(party, {1,.81,.26,1})
assert(partyHealth == party.health.roundedOutline and partyPower == party.power.roundedOutline,
    "layout refresh allocated new stroke textures")
opts.groupGoldBorder = false
addon.ApplyGroupLayout()
checkColor(checkChrome(party.health), soft)
checkColor(checkChrome(party.power), soft)
checkHighlight(party, {.65,.83,1,1})

partyKind = "party"
addon.ShowLayoutTools()
local partyPreview = assert(previews.party)
local partySample = partyPreview.cells[1]
assert(partyPreview:IsShown() and partySample:GetWidth() == party:GetWidth())
assert(partySample.power.height == 4 and partySample.power.value == partySample.power.maximum)
assert(partySample.health.value == partySample.health.maximum)
checkColor(checkChrome(partySample.health), soft)
checkColor(checkChrome(partySample.power), soft)
opts.groupGoldBorder = true
addon.RefreshGroupLayoutPreview()
checkColor(checkChrome(partySample.health), {.86,.68,.35,1})
checkColor(checkChrome(partySample.power), soft)

partyKind = "raid"
addon.ShowLayoutTools()
local raidPreview = assert(previews.raid)
local raidSample = raidPreview.cells[1]
assert(raidPreview:IsShown() and not partyPreview:IsShown())
assert(raidSample:GetWidth() == raid:GetWidth())
checkColor(checkChrome(raidSample.health), {.86,.68,.35,1})
checkColor(checkChrome(raidSample.power), soft)
addon.HideLayoutTools(false)
assert(not raidPreview:IsShown())
''')
    print("PASS: party and raid frames and previews share rounded chrome through border and layout changes")


if __name__ == "__main__":
    addon_path = ROOT / "DakUnitFrames"
    verify_group_chrome(
        (addon_path / "GroupRaid.lua").read_text(),
        (addon_path / "BarChrome.lua").read_text(),
        (addon_path / "LayoutTools.lua").read_text(),
    )
