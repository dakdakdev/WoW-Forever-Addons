local addonName, addon = ...
local media = "Interface\\AddOns\\" .. addonName .. "\\Media\\"
local gold = { 1, .81, .26 }
local navy = { .066667, .094118, .133333, .95 }
local edgeDark = { .04, .045, .055, 1 }
local edgeSelected = { 1, .83, .30, 1 }
local hostile = { .898039, .180392, .207843 }
local idleHostile = { 160/255, 71/255, 73/255 }
local neutral = { .780392, .67451, .313725 }
local tapDenied = { .44, .46, .50 }
local lightThreat = { 1, .96, .63, 1 }
local threatGainEdge = { 1, .10, .16 }
local threatLossEdge = { .48, .64, .76 }
local threatPalettes = {
    bright = { 1, 152/255, 10/255 },
    original = { 1, 113/255, 8/255 },
    amber = { 1, .70, .14 },
}
local auraColors = {
    personal = { .78, .62, 1, 1 }, important = { 1, .34, .20, 1 },
    cc = { 1, .83, .22, 1 }, special = { 1, .83, .22, 1 }, defensive = { .43, .82, 1, 1 },
}
local specialAuras = { [15269] = true } -- Blackout's applied stun, independent of the caster.
local defensiveAuras = addon.PriorityAuraSpellIDs or {}
local white = "Interface\\Buttons\\WHITE8X8"
local appearanceDefaults = {
    Width = 154, Height = 16, SelectedHeight = 0, SelectedScale = 130,
    FriendlyWidth = 50, FriendlyHeight = 80, FriendlyLevel = true,
    QuietIdle = true, IdleScale = 80,
    CastHeight = 12, CastGap = 2, NameSize = 12,
    AuraSize = 21, AuraTimerSize = 10, AurasPerRow = 4, AuraOffset = 17, SpecialAuraSize = 22,
    ClassColors = true, ThreatColors = true, ThreatFlash = true, ThreatPalette = "bright", AggroStripe = true,
    SmoothHealth = true, ShowHealth = true, ShowPercent = true, ShowLevel = true,
    TargetGlow = true, TargetArrow = true, ShowCast = true, ShowCastProgress = true,
    ShowInterruptResult = true, InterruptLinger = 1.5,
    DangerCasts = false, DangerSound = false,
    ShowPersonalAuras = true, ShowImportantBuffs = true, ShowPriorityBuffs = true, ShowCrowdControl = true,
    ShowSpecialAuras = true, ShowAuraTimers = true, ShowAuraSwipe = true,
    AuraPandemicColors = true,
    ShowHealPrediction = true, ShowShieldPrediction = true,
}

local function appearance()
    local result = {}
    for key, default in pairs(appearanceDefaults) do
        local value = addon.OptionValue and addon.OptionValue("nameplate" .. key)
        if type(value) == type(default) then result[key] = value
        else result[key] = default end
    end
    return result
end

local rivalAddOns = {
    "Plater", "Platynator", "Kui_Nameplates", "NeatPlates", "ThreatPlates", "TidyPlates_ThreatPlates",
}

-- Canonical spell names identify ranked families. Only active player's learned
-- spellbook entries can enter the priority filter; all other applied personal
-- debuffs continue to use the engine's normal player/pet ownership filter.
local familySeeds = {
    DRUID = { 8921, 5570, 1822, 1079, 339 },
    HUNTER = { 1978, 1130, 3034, 2974, 19386 },
    MAGE = { 12654, 12824, 122, 120, 12355 },
    PALADIN = { 853, 20185, 20186, 20188, 20066 },
    PRIEST = { 589, 2944, 15407, 15487, 15286 },
    ROGUE = { 1943, 703, 408, 1833, 2094, 6770 },
    SHAMAN = { 8050, 8056, 17364 },
    WARLOCK = { 172, 348, 980, 603, 702, 1490, 18265, 5782 },
    WARRIOR = { 772, 1715, 11597, 12323, 12328, 12721 },
}

local function secret(value)
    return issecretvalue and issecretvalue(value)
end

local function plainString(value)
    return not secret(value) and type(value) == "string"
end

local function available(region)
    return region and not (region.IsForbidden and region:IsForbidden())
end

local function playerAuraPriority()
    local _, class = UnitClass("player")
    local seeds = plainString(class) and familySeeds[class]
    local book = C_SpellBook
    local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    local result = {}
    if not seeds or not book or not bank or not C_Spell or not C_Spell.GetSpellName then
        return result
    end

    local families = {}
    for _, id in ipairs(seeds) do
        local name = C_Spell.GetSpellName(id)
        if plainString(name) and name ~= "" then families[name] = true end
        if book.IsSpellKnown and book.IsSpellKnown(id, bank) then result[id] = true end
    end

    if not book.GetNumSpellBookSkillLines or not book.GetSpellBookSkillLineInfo or not book.GetSpellBookItemInfo then
        return result
    end

    for line = 1, book.GetNumSpellBookSkillLines() do
        local info = book.GetSpellBookSkillLineInfo(line)
        if info and not info.isGuild and not info.shouldHide then
            for index = 1, info.numSpellBookItems do
                local item = book.GetSpellBookItemInfo(info.itemIndexOffset + index, bank)
                if item and item.spellID and not item.isPassive and not item.isOffSpec
                    and plainString(item.name) and families[item.name]
                    and (not book.IsSpellKnown or book.IsSpellKnown(item.spellID, bank))
                then
                    result[item.spellID] = true
                end
            end
        end
    end
    return result
end

local function setFont(label, size, useUIFace)
    if addon.SetUIFont then
        addon.SetUIFont(label, size, not useUIFace)
        return
    end
    label:SetFont("Fonts\\ARIALN.TTF", size, "OUTLINE")
    label:SetShadowColor(0, 0, 0, .9)
    label:SetShadowOffset(1, -1)
end

local function makeLabel(parent, size, useUIFace)
    local label = parent:CreateFontString(nil, "OVERLAY")
    setFont(label, size, useUIFace)
    label:SetWordWrap(false)
    return label
end

local function makeTexture(frame, layer, color)
    local texture = frame:CreateTexture(nil, layer)
    texture:SetColorTexture(unpack(color))
    return texture
end

local durationFormatter, pandemicCurve
local function auraTimerOptions(view, category)
    local rounding = Enum.NumericRuleFormatRounding
    if not durationFormatter and rounding and C_StringUtil and C_StringUtil.CreateNumericRuleFormatter then
        durationFormatter = C_StringUtil.CreateNumericRuleFormatter()
        -- Format in the native duration binding, including when the time is secret.
        durationFormatter:SetBreakpoints({
            { threshold = 0, step = 1, rounding = rounding.Up, format = "%d" },
            { threshold = 60, format = "%dm", components = { { div = 60, step = 1, rounding = rounding.Down } } },
            { threshold = 3600, format = "%dh", components = { { div = 3600, step = 1, rounding = rounding.Down } } },
            { threshold = 86400, format = "%dd", components = { { div = 86400, step = 1, rounding = rounding.Down } } },
        })
    end
    local options = { textFormatter = durationFormatter or (addon.GetCompactAuraFormatter and addon.GetCompactAuraFormatter()) }
    local binding = Enum.DurationTextBindingProperty
    if not (view.AuraPandemicColors and category == "personal" and binding
        and C_CurveUtil and C_CurveUtil.CreateColorCurve and Enum.LuaCurveType) then
        return options
    end
    if not pandemicCurve then
        pandemicCurve = C_CurveUtil.CreateColorCurve()
        pandemicCurve:SetType(Enum.LuaCurveType.Step)
        pandemicCurve:AddPoint(0, CreateColor(1, 0, 0, 1))
        pandemicCurve:AddPoint(.15, CreateColor(1, .65, 0, 1))
        pandemicCurve:AddPoint(.25, CreateColor(1, 1, 1, 1))
    end
    options.textColor = { curve = pandemicCurve, property = binding.RemainingPercent }
    return options
end

local function auraTextMetrics(view, dim)
    local artworkHeight = dim - 2
    local timerSize = math.min(view.AuraTimerSize, math.max(7, artworkHeight - 9))
    local countSize = math.max(6, math.min(8, math.floor(dim / 3)))
    local countBottom = math.min(0, artworkHeight - timerSize - countSize - 1)
    return timerSize, countSize, countBottom
end

local function auraTextOverhang(view)
    local _, _, regularBottom = auraTextMetrics(view, view.AuraSize)
    local _, _, specialBottom = auraTextMetrics(view, view.SpecialAuraSize)
    if not view.ShowSpecialAuras then specialBottom = 0 end
    if not (view.ShowPersonalAuras or view.ShowImportantBuffs or view.ShowPriorityBuffs or view.ShowCrowdControl) then
        regularBottom = 0
    end
    -- The artwork already sits one unit inside the button.
    return math.max(0, -math.min(regularBottom, specialBottom) - 1)
end

local function positionAuraText(labels, view, dim)
    local timerSize, countSize, countBottom = auraTextMetrics(view, dim)
    setFont(labels.time, timerSize)
    labels.time:SetWidth(dim)
    labels.time:SetPoint("CENTER", labels.artwork, "CENTER", 0, 0)
    setFont(labels.applications, countSize)
    labels.applications:SetWidth(dim)
    labels.applications:SetPoint("BOTTOMRIGHT", labels.artwork, "BOTTOMRIGHT", 0, countBottom)
end

-- Nameplate art can overlap another unit's native click area. Configure
-- only Dak-owned widgets, before the native aura provider restricts them.
local function passAuraMouse(frame)
    if frame.EnableMouse then frame:EnableMouse(false) end
    if frame.EnableMouseMotion then frame:EnableMouseMotion(false) end
end

local function createAuraIcon(button, container, category)
    passAuraMouse(button)
    local view = container.dakAppearance
    local dim = category == "special" and view.SpecialAuraSize or view.AuraSize
    button:SetSize(dim, dim)
    local edge = makeTexture(button, "BACKGROUND", auraColors[category])
    edge:SetAllPoints()
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(.08, .92, .08, .92)
    button:SetIcon(icon)

    if addon.StyleAuraCooldown then
        local cooldown = addon.StyleAuraCooldown(button, icon, view.ShowAuraSwipe)
        if cooldown then passAuraMouse(cooldown) end
    end
    local numbers = CreateFrame("Frame", nil, button)
    passAuraMouse(numbers)
    numbers:SetAllPoints()
    numbers:SetFrameLevel(button:GetFrameLevel() + 3)
    local time = makeLabel(numbers, view.AuraTimerSize)
    time:SetJustifyH("CENTER")
    time:SetJustifyV("MIDDLE")
    time:SetAlpha(view.ShowAuraTimers and 1 or 0)
    local applications = makeLabel(numbers, 9)
    applications:SetJustifyH("RIGHT")
    applications:SetJustifyV("BOTTOM")
    local labels = { time = time, applications = applications, artwork = icon, category = category }
    positionAuraText(labels, view, dim)
    button:SetDurationText(time, auraTimerOptions(view, category))
    button:SetApplicationCount(applications, {})
    container.dakIcons[button] = labels
end

local ordinaryImportantBuffs = "HELPFUL|IMPORTANT|INCLUDE_NAME_PLATE_ONLY"
local nonDefensiveBuffs = "HELPFUL|!BIG_DEFENSIVE|!EXTERNAL_DEFENSIVE|INCLUDE_NAME_PLATE_ONLY"
local auraGroups = {
    { key = "priority", filter = "HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", category = "personal", count = 4 },
    { key = "personal", filter = "HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", category = "personal", count = 4 },
    { key = "important", filter = ordinaryImportantBuffs, category = "important", count = 2 },
    { key = "special", filter = "HARMFUL|INCLUDE_NAME_PLATE_ONLY", category = "special", count = 2,
        candidates = { includeSpellIDs = specialAuras } },
    { key = "cc", filter = "HARMFUL|CROWD_CONTROL|INCLUDE_NAME_PLATE_ONLY", category = "cc", count = 3 },
}

-- Native filters partition the tagged buffs. This keeps a defensive that
-- has both tags, or both an ID and a tag, from taking two slots.
local priorityBuffGroups = {
    { key = "defensive", filter = "HELPFUL|BIG_DEFENSIVE|INCLUDE_NAME_PLATE_ONLY", category = "defensive",
        count = 3, candidates = { maxDuration = math.huge } },
    { key = "externalDefensive", filter = "HELPFUL|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE|INCLUDE_NAME_PLATE_ONLY",
        category = "defensive", count = 3, candidates = { maxDuration = math.huge } },
    { key = "knownDefensive", filter = nonDefensiveBuffs, category = "defensive", count = 3,
        candidates = { includeSpellIDs = defensiveAuras, maxDuration = math.huge } },
    -- Forever can deny exact spell-ID filters for enemy buffs, even when
    -- the aura itself is visible. Native duration filters still catch short
    -- untagged effects such as Ice Block without reading its spell ID in Lua.
    { key = "shortDefensive", filter = nonDefensiveBuffs .. "|!IMPORTANT", category = "defensive",
        count = 3, candidates = { excludeSpellIDs = defensiveAuras, maxDuration = 15 },
        sortMethod = "ExpirationOnly" },
}

local auraSpacing = 2
local function auraLayout(view, group, order)
    local dim = group.category == "special" and view.SpecialAuraSize or view.AuraSize
    local lineSpacing = auraSpacing + auraTextOverhang(view)
    local defensive = group.category == "defensive"
    local layoutIndex = order
    if defensive then layoutIndex = order - #priorityBuffGroups - 1
    elseif group.key == "important" and view.ShowPriorityBuffs then layoutIndex = 0 end
    return {
        elementWidth = dim, elementHeight = dim, elementSpacing = auraSpacing,
        groupSpacing = auraSpacing, lineSpacing = lineSpacing,
        groupLineSpacing = lineSpacing + (defensive and 2 or 0), forceNewLine = defensive, layoutIndex = layoutIndex,
    }
end

local function addAuraGroup(container, view, group, order)
    container:AddAuraGroup(group.key, group.filter, {
        maxFrameCount = group.count,
        candidateFilters = group.candidates or {},
        sortMethod = AuraContainerSortMethod and AuraContainerSortMethod[group.sortMethod],
        layout = auraLayout(view, group, order),
        initializeFrame = function(button)
            createAuraIcon(button, container, group.category)
        end,
    })
end

local function configureAuraGeometry(container, plate, right)
    local view = plate.appearance
    local regularSize, specialSize = view.AuraSize, math.max(view.AuraSize, view.SpecialAuraSize)
    local leftLimit = view.AurasPerRow * (regularSize + auraSpacing) - auraSpacing
    local rightLimit = 4 * (specialSize + auraSpacing) - auraSpacing
    local width = (plate.auraLayoutWidth or view.Width) - 3
    local spread = 0
    if (view.ShowPersonalAuras or view.ShowImportantBuffs or view.ShowPriorityBuffs)
        and (view.ShowSpecialAuras or view.ShowCrowdControl) then
        local gap = 6
        local minimumWidth = regularSize + specialSize + gap
        spread = math.max(0, minimumWidth - width) / 2
        width = math.max(width, minimumWidth)
        -- Give the left flow whole icon slots, then use the remainder on the right.
        local leftWidth = math.min(leftLimit, width - specialSize - gap)
        local leftSlots = math.floor((leftWidth + auraSpacing) / (regularSize + auraSpacing))
        leftLimit = leftSlots * (regularSize + auraSpacing) - auraSpacing
        rightLimit = math.min(rightLimit, width - leftLimit - gap)
    else
        leftLimit = math.max(regularSize, math.min(leftLimit, width))
        rightLimit = math.max(specialSize, math.min(rightLimit, width))
    end
    container:ClearAllPoints()
    local corner = right and "RIGHT" or "LEFT"
    container:SetPoint("BOTTOM" .. corner, plate, "TOP" .. corner, right and -2 + spread or 1 - spread,
        math.max(view.AuraOffset, view.NameSize + 4) + auraTextOverhang(view))
    container:SetFlowLayoutMaximumLineSize(right and rightLimit or leftLimit)
end

local function createAuras(plate, right)
    local ok, container = pcall(CreateFrame, "AuraContainer", nil, plate, "CustomAuraContainerTemplate")
    if not ok or not container then return end

    local configured = pcall(function()
        local view = plate.appearance
        container.dakAppearance = view
        passAuraMouse(container)
        container.dakIcons = {}
        container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
        container:SetFlowLayoutAnchorPoint(right and "BOTTOMRIGHT" or "BOTTOMLEFT")
        container:SetFlowLayoutGrowthDirection(
            right and AnchorUtil.FlowDirection.Left or AnchorUtil.FlowDirection.Right,
            AnchorUtil.FlowDirection.Up)
        container:SetFlowLayoutPadding(0, 0, 0, 0)
        container:SetEditModePreviewEnabled(false)
        configureAuraGeometry(container, plate, right)

        for order = right and 4 or 1, right and #auraGroups or 3 do
            addAuraGroup(container, view, auraGroups[order], order)
        end
    end)

    container:Hide()
    if configured then return container end
end

local function restyleAura(container, plate, right)
    if container.dakAppearance == plate.appearance then return end
    local previous = container.dakAppearance
    local view = plate.appearance
    container.dakAppearance = view
    configureAuraGeometry(container, plate, right)
    if container.SetAuraGroupLayout then
        for order = right and 4 or 1, right and #auraGroups or 3 do
            local group = auraGroups[order]
            container:SetAuraGroupLayout(group.key, auraLayout(view, group, order))
        end
        for order = 1, container.dakPriorityBuffCount or 0 do
            local group = priorityBuffGroups[order]
            container:SetAuraGroupLayout(group.key, auraLayout(view, group, order))
        end
    end
    for button, icon in pairs(container.dakIcons) do
        local dim = icon.category == "special" and view.SpecialAuraSize or view.AuraSize
        button:SetSize(dim, dim)
        positionAuraText(icon, view, dim)
        icon.time:SetAlpha(view.ShowAuraTimers and 1 or 0)
        if previous.AuraPandemicColors ~= view.AuraPandemicColors then
            button:SetDurationText(icon.time, auraTimerOptions(view, icon.category))
            if not view.AuraPandemicColors then icon.time:SetTextColor(1, 1, 1, 1) end
        end
        if previous.ShowAuraSwipe ~= view.ShowAuraSwipe and addon.StyleAuraCooldown then
            addon.StyleAuraCooldown(button, nil, view.ShowAuraSwipe)
        end
    end
end

local function updatePriorityBuffGroups(auras, view)
    -- The native template allocates a batch for each group. A profile that
    -- leaves the option off should not allocate additional aura buttons.
    if not auras.SetAuraGroupFilterString then return end
    local count = auras.dakPriorityBuffCount or 0
    if view.ShowPriorityBuffs then
        for order = count + 1, #priorityBuffGroups do
            addAuraGroup(auras, view, priorityBuffGroups[order], order)
            auras.dakPriorityBuffCount = order
        end
    elseif count == 0 then return end
    if view.ShowPriorityBuffs and auras.dakImportantBuffsEnabled ~= view.ShowImportantBuffs then
        -- The important row owns the IMPORTANT-tagged effects when enabled.
        -- If it is off, let the short-effect group include those buffs too.
        local shortFilter = view.ShowImportantBuffs and priorityBuffGroups[#priorityBuffGroups].filter or nonDefensiveBuffs
        auras:SetAuraGroupFilterString("shortDefensive", shortFilter)
        auras.dakImportantBuffsEnabled = view.ShowImportantBuffs
    end
    if auras.dakPriorityBuffsEnabled == view.ShowPriorityBuffs then return end
    for order = 1, auras.dakPriorityBuffCount or 0 do
        auras:SetAuraGroupEnabled(priorityBuffGroups[order].key, view.ShowPriorityBuffs)
    end
    -- Split the ordinary helpful row by the same native tags and ID filter.
    local filter = view.ShowPriorityBuffs and ordinaryImportantBuffs .. "|!BIG_DEFENSIVE|!EXTERNAL_DEFENSIVE"
        or ordinaryImportantBuffs
    auras:SetAuraGroupFilterString("important", filter)
    auras:SetAuraGroupCandidateFilters("important", view.ShowPriorityBuffs and { excludeSpellIDs = defensiveAuras } or {})
    if auras.SetAuraGroupSortMethod and AuraContainerSortMethod and AuraContainerSortDirection then
        local method = view.ShowPriorityBuffs and AuraContainerSortMethod.ExpirationOnly or AuraContainerSortMethod.Default
        auras:SetAuraGroupSortMethod("important", method, AuraContainerSortDirection.Normal)
    end
    auras.dakPriorityBuffsEnabled = view.ShowPriorityBuffs
end

local function createExecuteCurve(rule)
    if not rule or not C_CurveUtil or not C_CurveUtil.CreateColorCurve or not UnitHealthPercent then return end
    local cutoff = rule.threshold
    if type(cutoff) ~= "number" or cutoff <= 0 or cutoff >= 1 then return end

    local curve = C_CurveUtil.CreateColorCurve()
    curve:SetType(Enum.LuaCurveType.Step)
    curve:AddPoint(0, CreateColor(1, 1, 1, 0))
    curve:AddPoint(.000000001, CreateColor(1, .81, .26, 1))
    curve:AddPoint(cutoff + (rule.strict and 0 or .00000002), CreateColor(1, 1, 1, 0))
    return curve
end

local function setExecuteVisibility(plate)
    local visible = plate.alive and plate.cutoff ~= nil and plate.barWidth ~= nil or false
    plate.tick:SetShown(visible)
    plate.flare:SetShown(visible)
    plate.executeCore:SetShown(visible)
    plate.executeLabel:SetShown(visible and plate.barWidth >= 118)
end

local function fitProfileArt(plate, width, height)
    if plate.artWidth == width and plate.artHeight == height then return end
    plate.artWidth, plate.artHeight = width, height
    -- All three textures share the same 246x24 silhouette in a 256x32 canvas.
    -- The selection effect sits outside that silhouette, with no fill wash.
    local x, y = width * 5 / 246, height / 6
    plate.mask:SetPoint("TOPLEFT", plate, "TOPLEFT", -x, y)
    plate.mask:SetPoint("BOTTOMRIGHT", plate, "BOTTOMRIGHT", x, -y)
    plate.outline:SetPoint("TOPLEFT", plate, "TOPLEFT", -x, y)
    plate.outline:SetPoint("BOTTOMRIGHT", plate, "BOTTOMRIGHT", x, -y)
    plate.glow:SetPoint("TOPLEFT", plate, "TOPLEFT", -x, y)
    plate.glow:SetPoint("BOTTOMRIGHT", plate, "BOTTOMRIGHT", x, -y)
end

local function alignLayers(plate)
    local width, height = plate:GetSize()
    if secret(width) or secret(height) or not width or width <= 0 or not height or height <= 0 then
        plate.barWidth = nil
        setExecuteVisibility(plate)
        return
    end

    fitProfileArt(plate, width, height)
    plate.barWidth = width
    local view = plate.appearance
    plate.healthValue:SetShown(view.ShowHealth and width >= 105)
    plate.percent:SetShown(view.ShowPercent)
    if plate.cutoff then
        plate.tick:ClearAllPoints()
        plate.tick:SetPoint("BOTTOM", plate, "BOTTOMLEFT", width * plate.cutoff, 0)
    end
    setExecuteVisibility(plate)
end

local function applyPlateBorder(plate, goldBorder)
    plate.goldBorder = goldBorder == true
    local color = plate.target and (plate.appearance.TargetGlow or plate.goldBorder) and edgeSelected or edgeDark
    if plate.edgeColor == color then return end
    plate.edgeColor = color
    plate.outline:SetVertexColor(unpack(color))
end

local function allowSubpixelFill(texture)
    if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
    if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
end

local function createHealthBar(parent, inheritScale)
    local plate = CreateFrame("StatusBar", nil, parent)
    plate:EnableMouse(false)
    plate:SetStatusBarTexture(white)
    plate:SetFrameLevel(parent:GetFrameLevel() + 8)
    plate:Hide()
    plate.appearance = appearanceDefaults
    if not inheritScale and parent ~= UIParent and plate.SetIgnoreParentScale and plate.SetScale and UIParent and UIParent.GetEffectiveScale then
        plate.fixedUIScale = pcall(plate.SetIgnoreParentScale, plate, true)
    end

    local background = makeTexture(plate, "BACKGROUND", navy)
    background:SetAllPoints()
    local mask = plate:CreateMaskTexture(nil, "ARTWORK")
    mask:SetTexture(media .. "NameplateMask.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    plate.mask = mask
    local fill = plate:GetStatusBarTexture()
    fill:AddMaskTexture(mask)
    allowSubpixelFill(fill)
    background:AddMaskTexture(mask)

    local readout = CreateFrame("Frame", nil, plate)
    readout:SetAllPoints(plate)
    readout:SetFrameLevel(plate:GetFrameLevel() + 4)
    readout:EnableMouse(false)
    plate.hiddenNative = {}
    return plate, readout, fill, mask
end

local function createPlate(parent)
    local plate, readout, fill, mask = createHealthBar(parent, false)
    plate.name = makeLabel(readout, 11)
    plate.name:SetPoint("BOTTOMLEFT", plate, "TOPLEFT", 1, 2)
    plate.name:SetPoint("BOTTOMRIGHT", plate, "TOPRIGHT", -24, 2)
    plate.name:SetJustifyH("LEFT")
    plate.level = makeLabel(readout, 11)
    plate.level:SetPoint("BOTTOMRIGHT", plate, "TOPRIGHT", -1, 2)

    plate.healthValue = makeLabel(readout, 11)
    plate.healthValue:SetPoint("LEFT", 6, 0)

    plate.percent = makeLabel(readout, 11)
    plate.percent:SetPoint("RIGHT", -6, 0)

    plate.aggroStripe = makeTexture(plate, "ARTWORK", lightThreat)
    allowSubpixelFill(plate.aggroStripe)
    plate.aggroStripe:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, -1)
    plate.aggroStripe:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, -1)
    plate.aggroStripe:SetHeight(1.5)
    plate.aggroStripe:AddMaskTexture(mask)
    plate.aggroStripe:Hide()

    plate.selected = CreateFrame("Frame", nil, plate)
    plate.selected:SetAllPoints()
    plate.selected:SetFrameLevel(plate:GetFrameLevel() + 2)
    plate.selected:EnableMouse(false)
    plate.arrow = makeLabel(plate.selected, 16)
    plate.arrow:SetPoint("BOTTOMRIGHT", plate, "TOPLEFT", -2, -1)
    plate.arrow:SetText(">")
    plate.arrow:SetTextColor(unpack(gold))
    plate.glow = plate.selected:CreateTexture(nil, "BACKGROUND")
    plate.glow:SetTexture(media .. "NameplateHalo.tga")
    plate.glow:SetBlendMode("ADD")
    plate.glow:SetVertexColor(1, .72, .25, .8)

    local outline = readout:CreateTexture(nil, "ARTWORK")
    outline:SetTexture(media .. "NameplateOutline.tga")
    plate.outline = outline
    applyPlateBorder(plate, false)
    local threatEdge = readout:CreateTexture(nil, "ARTWORK", nil, 1)
    threatEdge:SetTexture(media .. "NameplateOutline.tga")
    threatEdge:SetAllPoints(outline)
    threatEdge:Hide()
    plate.threatEdge = threatEdge

    plate.tick = makeTexture(readout, "OVERLAY", { gold[1], gold[2], gold[3], .35 })
    plate.tick:SetSize(2, 4)
    plate.tick:Hide()
    plate.flare = readout:CreateTexture(nil, "OVERLAY", nil, 4)
    plate.flare:SetTexture(media .. "ExecuteGlow.tga")
    plate.flare:SetBlendMode("ADD")
    plate.flare:SetSize(23, 21)
    plate.flare:SetPoint("BOTTOM", plate.tick, "BOTTOM", 0, -5)
    plate.flare:Hide()
    plate.executeCore = makeTexture(readout, "OVERLAY", { 1, 1, .91, 1 })
    plate.executeCore:SetSize(2, 8)
    plate.executeCore:SetPoint("BOTTOM", plate.tick, "BOTTOM", 0, 0)
    plate.executeCore:Hide()

    plate.executeLabel = makeLabel(readout, 11)
    plate.executeLabel:SetPoint("RIGHT", plate, "RIGHT", -36, 0)
    plate.executeLabel:SetTextColor(unpack(gold))
    plate.executeLabel:Hide()

    plate:SetScript("OnSizeChanged", alignLayers)
    return plate
end

local function maskNative(plate, region)
    if not available(region) then return false end
    if plate.hiddenNative[region] ~= nil then return true end
    local ok, alpha = pcall(region.GetAlpha, region)
    if ok and not secret(alpha) and type(alpha) == "number" and pcall(region.SetAlpha, region, 0) then
        plate.hiddenNative[region] = alpha
        return true
    end
    return false
end

local function unmaskNative(plate, region)
    local alpha = region and plate.hiddenNative[region]
    if alpha == nil then return true end
    if not available(region) then return false end
    local ok, current = pcall(region.GetAlpha, region)
    if not ok or secret(current) then return false end
    if current == 0 and not pcall(region.SetAlpha, region, alpha) then return false end
    plate.hiddenNative[region] = nil
    return true
end

local function nativeCastBar(frame)
    local container = frame and frame.CastBarsContainer
    return frame and ((container and (container.castBar or container.CastBar)) or frame.castBar or frame.CastBar)
end

local function nativeCastContainer(frame, bar)
    local container = frame.CastBarsContainer
    -- The renderer resets its own alpha when starting, finishing and reusing
    -- a cast. The containing frame keeps the entire native row transparent.
    if available(container) and available(bar) then
        local ok, parent = pcall(bar.GetParent, bar)
        if ok and not secret(parent) and parent == container then return container end
    end
end

local goldEliteAtlas, silverEliteAtlas = "nameplates-icon-elite-gold", "nameplates-icon-elite-silver"

local function restoreEliteIcon(plate)
    if plate.eliteBadge then plate.eliteBadge:Hide() end
    if not unmaskNative(plate, plate.eliteNative) then return false end
    plate.eliteNative = nil
    return true
end

local function eliteArtworkAtlas(plate, frame, artwork)
    if GetRaidTargetIndex then
        local ok, index = pcall(GetRaidTargetIndex, plate.unit)
        if ok and not secret(index) and type(index) == "number" and index > 0 then return end
    end
    local visible, shown = pcall(frame.IsShown, frame)
    if visible and not secret(shown) and shown == false then return end
    -- Blizzard's displayed atlas incorporates its rarity, PvP and raid-mark
    -- rules. A texture can retain its old atlas while its frame is hidden.
    local atlas = frame.classificationAtlasElement
    if secret(atlas) then return end
    if not plainString(atlas) and visible and not secret(shown) and shown and available(artwork) then
        local ok, value = pcall(artwork.GetAtlas, artwork)
        if ok then atlas = value end
    end
    if plainString(atlas) and (atlas == goldEliteAtlas or atlas == silverEliteAtlas) then return atlas end
end

local function applyEliteIcon(plate)
    local frame = plate.nativeFrame.ClassificationFrame
    if not frame then return restoreEliteIcon(plate) end
    local artwork = frame.classificationIndicator
    local atlas = eliteArtworkAtlas(plate, frame, artwork)
    if not atlas then return restoreEliteIcon(plate) end

    local badge = plate.eliteBadge
    if not badge then
        badge = plate:CreateTexture(nil, "OVERLAY")
        badge:Hide()
        badge:SetPoint("RIGHT", plate, "LEFT", -3, 0)
        badge:SetSize(20, 20)
        plate.eliteBadge = badge
    end
    if plate.eliteAtlas ~= atlas then
        badge:SetAtlas(atlas, false)
        plate.eliteAtlas = atlas
    end
    if not plate.eliteNative or plate.hiddenNative[plate.eliteNative] == nil then
        if maskNative(plate, frame) then plate.eliteNative = frame
        elseif maskNative(plate, artwork) then plate.eliteNative = artwork
        else return restoreEliteIcon(plate) end
    end
    if plate.hiddenNative[plate.eliteNative] == 0 then return restoreEliteIcon(plate) end
    badge:Show()
    return true
end

local function paint(plate, color, stripe)
    if plate.fillColor ~= color then
        plate.fillColor = color
        plate:SetStatusBarColor(unpack(color))
    end
    plate.aggroStripe:SetShown(stripe == true)
end

-- A missing or restricted unit comparison is not a confirmed target swap.
local function targetsPlayer(token)
    local exists = UnitExists(token)
    if secret(exists) or not exists then return end
    local ok, player = pcall(UnitIsUnit, token, "player")
    if ok and not secret(player) and type(player) == "boolean" then return player end
end

local function holdsAggro(plate)
    -- The selected mob's target-of-target can be available even when
    -- nameplateNtarget is absent or still refers to its previous victim.
    local mine
    if plate.target then mine = targetsPlayer("targettarget") end
    if mine == nil then mine = targetsPlayer(plate.unit .. "target") end
    if mine ~= nil then plate.otherVictim = not mine end
    -- Keep a confirmed handoff through a brief target gap or deselection.
    -- The health fill must never depend on the visibility of a cast widget.
    if plate.otherVictim then return false end
    if UnitDetailedThreatSituation then
        local ok, tanking, status = pcall(UnitDetailedThreatSituation, "player", plate.unit)
        if ok then
            if not secret(tanking) and tanking == false then return false end
            if not secret(status) and (status == 0 or status == 1) then return false end
        end
    end
    return true
end

local function setColor(plate, dead)
    local unit, view = plate.unit, plate.appearance
    local player = UnitIsPlayer(unit)
    if secret(player) then
        plate.otherVictim = nil
        paint(plate, hostile, false)
        return false
    end
    if player then
        plate.otherVictim = nil
        if view.ClassColors then
            local color = addon.GetUnitClassColor(unit)
            if color then
                plate.fillColor = nil
                plate:SetStatusBarColor(color:GetRGB())
                plate.aggroStripe:Hide()
                return false
            end
        end
        paint(plate, hostile, false)
        return false
    end

    local tapped = UnitIsTapDenied and UnitIsTapDenied(unit)
    if not secret(tapped) and tapped then
        plate.otherVictim = nil
        paint(plate, tapDenied, false)
        return false
    end

    local reaction = UnitReaction(unit, "player")
    local fighting = UnitAffectingCombat and UnitAffectingCombat(unit)
    local knowsCombat = not secret(fighting)
    local knowsReaction = not secret(reaction) and type(reaction) == "number"
    local baseColor = knowsReaction and reaction == 4 and (not knowsCombat or not fighting) and neutral or hostile
    local enemy = knowsReaction and reaction <= 4 and not secret(tapped)
    local styleThreat = enemy and view.ThreatColors and UnitThreatSituation
    local idle = view.QuietIdle and enemy and reaction < 4 and knowsCombat and fighting == false
        and not secret(dead) and not dead
    local observed = styleThreat and knowsCombat
    local useThreatColor = styleThreat and (not knowsCombat or fighting ~= false)
    local status
    if UnitThreatSituation and (useThreatColor or idle) then
        local reportedThreat = UnitThreatSituation("player", unit)
        if secret(reportedThreat) then
            observed, idle = false, false
        else
            -- A threat-table entry can arrive before the unit's combat flag.
            if reportedThreat ~= nil then idle = false end
            if useThreatColor then status = reportedThreat end
        end
    end

    local high = (status == 2 or status == 3) and not secret(dead) and not dead
    if idle then
        local casting = nativeCastBar(plate.nativeFrame)
        local shown = available(casting) and casting:IsShown()
        local victim = UnitExists(unit .. "target")
        local controlled = UnitPlayerControlled and UnitPlayerControlled(unit)
        idle = not secret(victim) and not victim and not secret(shown) and not shown
            and not secret(controlled) and not controlled
    end
    -- Status 1 is high threat without aggro. Only the tanking states can
    -- trigger orange. Keep checking those states while the API catches up.
    if not high then plate.otherVictim = nil end
    local holding = high and holdsAggro(plate)
    if holding then
        paint(plate, threatPalettes[view.ThreatPalette] or threatPalettes.bright, view.AggroStripe)
    else
        paint(plate, idle and idleHostile or baseColor, false)
    end
    if observed then return high, holding, idle end
    return high, nil, idle
end

local function createPrediction(plate, color)
    if not plate.predictionClip then
        local clip = CreateFrame("Frame", nil, plate)
        if not clip.SetClipsChildren then return end
        clip:SetAllPoints(plate)
        clip:SetClipsChildren(true)
        clip:SetFrameLevel(plate:GetFrameLevel() + 1)
        plate.predictionClip = clip
    end
    local bar = CreateFrame("StatusBar", nil, plate.predictionClip)
    bar:EnableMouse(false)
    bar:SetStatusBarTexture(white)
    bar:SetStatusBarColor(unpack(color))
    local fill = bar:GetStatusBarTexture()
    fill:AddMaskTexture(plate.mask)
    allowSubpixelFill(fill)
    return bar
end

local function setPrediction(plate, key, getter, color, previous, maxHealth, enabled)
    local bar = plate[key]
    if not enabled or not getter then
        if bar then bar:Hide() end
        return previous
    end
    local ok, value = pcall(getter, plate.unit)
    if not ok or (not secret(value) and (type(value) ~= "number" or value <= 0)) then
        if bar then bar:Hide() end
        return previous
    end
    if not bar then
        bar = createPrediction(plate, color)
        if not bar then return previous end
        plate[key] = bar
    end
    if bar.previous ~= previous then
        bar:ClearAllPoints()
        bar:SetPoint("LEFT", previous, "RIGHT", 0, 0)
        bar.previous = previous
    end
    bar:SetSize(plate:GetSize())
    bar:SetMinMaxValues(0, maxHealth)
    bar:SetValue(value)
    bar:Show()
    return bar:GetStatusBarTexture()
end

local healColor = { .20, .84, .48, .75 }
local shieldColor = { .34, .69, .99, .85 }
local function updatePrediction(plate, maxHealth, alive)
    local view = plate.appearance
    local start = plate:GetStatusBarTexture()
    local healEnd = setPrediction(plate, "healPrediction", UnitGetIncomingHeals, healColor,
        start, maxHealth, alive and view.ShowHealPrediction)
    setPrediction(plate, "shieldPrediction", UnitGetTotalAbsorbs, shieldColor,
        healEnd, maxHealth, alive and view.ShowShieldPrediction)
end

local function updateHealth(plate, curve, change)
    local unit = plate.unit
    if not unit or not UnitExists(unit) then return end
    local view = plate.appearance
    local health, maxHealth = UnitHealth(unit), UnitHealthMax(unit)
    local alive = not UnitIsDeadOrGhost(unit)
    if change ~= "prediction" then
        -- Keep health values in Blizzard's renderer, including restricted values.
        local interpolation = Enum.StatusBarInterpolation
        local mode = change and alive and view.SmoothHealth and interpolation and interpolation.ExponentialEaseOut or 0
        if not change or change == "UNIT_MAXHEALTH" or change == "settings" then
            plate:SetMinMaxValues(0, maxHealth, mode)
        end
        plate:SetValue(health, mode)
    end
    if view.ShowHealth then plate.healthValue:SetFormattedText("%d / %d", health, maxHealth) end
    if view.ShowPercent and UnitHealthPercent and CurveConstants then
        plate.percent:SetFormattedText("%.0f%%", UnitHealthPercent(unit, true, CurveConstants.ScaleTo100))
    end
    if plate.alive ~= alive then
        plate.alive = alive
        setExecuteVisibility(plate)
    end
    local r, g, b, alpha = 1, 1, 1, 0
    if curve and alive then
        local result = UnitHealthPercent(unit, false, curve)
        if secret(result) or result ~= nil then r, g, b, alpha = result:GetRGBA() end
    end
    plate.percent:SetTextColor(r, g, b)
    plate.flare:SetAlpha(alpha)
    plate.executeCore:SetAlpha(alpha)
    plate.executeLabel:SetAlpha(alpha)
    updatePrediction(plate, maxHealth, alive)
end

local function updateNameText(plate)
    if addon.SetUnitDisplayName then addon.SetUnitDisplayName(plate.name, plate.unit)
    else plate.name:SetText(UnitName(plate.unit)) end
end

local function updateName(plate)
    local unit, view = plate.unit, plate.appearance
    updateNameText(plate)
    if view.ShowLevel and UnitLevel then
        local level = UnitLevel(unit)
        if secret(level) or type(level) == "number" and level > 0 then
            plate.level:SetFormattedText("%d", level)
        elseif level == -1 then
            plate.level:SetText("??")
        else
            plate.level:SetText("")
        end
    end
    plate.level:SetShown(view.ShowLevel)
end

-- Friendly players inherit the Blizzard bar's scale. Keep this light enough
-- for cities: no cast engine, aura buttons, threat watcher or execute effects.
local function createFriendlyPlate(parent)
    local plate, readout = createHealthBar(parent, true)
    plate.name = makeLabel(readout, 12, true)
    plate.name:SetJustifyH("LEFT")
    plate.percent = makeLabel(readout, 12, true)
    plate.outline = readout:CreateTexture(nil, "ARTWORK")
    plate.outline:SetTexture(media .. "NameplateOutline.tga")
    plate.outline:SetVertexColor(unpack(edgeDark))
    plate.glow = readout:CreateTexture(nil, "BACKGROUND")
    plate.glow:SetTexture(media .. "NameplateHalo.tga")
    plate.glow:SetBlendMode("ADD")
    plate.glow:SetVertexColor(1, .72, .25, .8)

    local badge = CreateFrame("Frame", nil, readout)
    badge:EnableMouse(false)
    badge:SetPoint("LEFT", plate, "RIGHT", 3, 0)
    local back = makeTexture(badge, "BACKGROUND", navy)
    back:SetAllPoints()
    local badgeMask = badge:CreateMaskTexture(nil, "ARTWORK")
    badgeMask:SetAllPoints()
    badgeMask:SetTexture(media .. "RoundMask.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    back:AddMaskTexture(badgeMask)
    plate.badge = badge
    plate.level = makeLabel(badge, 10, true)
    plate.level:SetPoint("CENTER")
    plate.level:SetTextColor(unpack(gold))
    return plate
end

local function selectFriendly(plate)
    if not plate.appearance.TargetGlow then plate.glow:Hide(); return end
    local selected = UnitIsUnit(plate.unit, "target")
    if secret(selected) then
        plate.glow:Show()
        plate.glow:SetAlphaFromBoolean(selected, 1, 0)
    else
        plate.glow:SetAlpha(1)
        plate.glow:SetShown(selected == true)
    end
end

local function friendlyHealth(plate, event)
    local unit = plate.unit
    local interpolation = Enum.StatusBarInterpolation
    local mode = event and plate.appearance.SmoothHealth and interpolation and interpolation.ExponentialEaseOut or 0
    if event ~= "UNIT_HEALTH" then plate:SetMinMaxValues(0, UnitHealthMax(unit), mode) end
    plate:SetValue(UnitHealth(unit), mode)
    if plate.hasPercent then
        plate.percent:SetFormattedText("%.0f%%", UnitHealthPercent(unit, true, CurveConstants.ScaleTo100))
    end
end

local friendlyRegions = { "name", "PlayerLevelDiffFrame", "LevelFrame", "selectionHighlight" }
local function styleFriendly(plate, native, bar, view, opacity)
    local nativeWidth, base = bar:GetSize()
    if secret(nativeWidth) or secret(base) or type(nativeWidth) ~= "number" or type(base) ~= "number"
        or nativeWidth < 40 or base <= 0 then return false end
    local width = nativeWidth * math.max(50, math.min(100, view.FriendlyWidth)) / 100
    local height = base * math.max(60, math.min(100, view.FriendlyHeight)) / 100
    local color = addon.GetUnitClassColor(plate.unit)
    if not secret(color) and not color then return false end
    local r, g, b = color:GetRGB()
    -- Leave the underlying slate visible on pale class fills, especially Priest.
    plate:SetStatusBarColor(r, g, b, .82)
    plate.appearance = view
    plate:SetAlpha(opacity or 1)
    plate:ClearAllPoints()
    plate:SetPoint("CENTER", bar, "CENTER", 0, 0)
    plate:SetSize(width, height)
    fitProfileArt(plate, width, height)
    local size = math.max(6, math.min(height - 1, math.floor(base * .6 + .5)))
    setFont(plate.level, math.max(6, size - 2), true)
    plate.badge:SetSize(math.max(16, math.floor(size * 1.9 + .5)), height)
    plate.badge:SetShown(view.FriendlyLevel)
    -- Fit short names and HP together without reading restricted text. Keep
    -- the badge independent so changing width never resizes the level.
    local compact = width < size * 7 + 15
    local inset, gap = compact and 2.5 or 5, compact and 3 or 5
    local textSize = math.max(6, math.min(size, math.floor((width - 2 * inset - gap) / 6)))
    plate.hasPercent = view.ShowPercent and UnitHealthPercent and CurveConstants and width >= textSize * 5 + 8 or false
    if not plate.hasPercent then textSize = size end
    setFont(plate.name, textSize, true)
    setFont(plate.percent, textSize, true)
    plate.percent:ClearAllPoints()
    plate.percent:SetPoint("RIGHT", plate, "RIGHT", -inset, 0)
    plate.percent:SetShown(plate.hasPercent)
    plate.name:ClearAllPoints()
    plate.name:SetPoint("LEFT", plate, "LEFT", inset, 0)
    -- Anchor to the native font string instead of measuring restricted text.
    if plate.hasPercent then plate.name:SetPoint("RIGHT", plate.percent, "LEFT", -gap, 0)
    else plate.name:SetPoint("RIGHT", plate, "RIGHT", -inset, 0) end
    updateNameText(plate)
    if view.FriendlyLevel then
        local level = UnitLevel(plate.unit)
        if secret(level) or type(level) == "number" and level > 0 then plate.level:SetFormattedText("%d", level)
        else plate.level:SetText("??") end
    end
    friendlyHealth(plate)
    selectFriendly(plate)

    -- Only hand off after the replacement rendered successfully. Any denied
    -- write rolls back the whole handoff. Native casts, auras and marks stay.
    if not maskNative(plate, bar) then return false end
    for _, key in ipairs(friendlyRegions) do
        if native[key] and not maskNative(plate, native[key]) then return false end
    end
    plate:Show()
    return true
end

local function nativeStatusBar(frame)
    return frame and ((frame.HealthBarsContainer and frame.HealthBarsContainer.healthBar) or frame.healthBar)
end

local function layoutValue(value, minimum, maximum)
    if type(value) == "number" and value == value then
        return math.floor(math.max(minimum, math.min(maximum, value)) + .5)
    end
end

local function layoutSettings()
    return DakUnitFramesDB and DakUnitFramesDB.nameplateLayout or nil
end

local function dangerList()
    local entries = {}
    local list = addon.OptionValue and addon.OptionValue("nameplateDangerSpells")
    if not plainString(list) then return entries end
    for token in list:gmatch("[^,\n;]+") do
        local name = token:match("^%s*(.-)%s*$")
        local id = tonumber(name)
        if id then
            entries[id] = true
            -- A localized spell name also catches other ranks and NPC variants.
            local ok, localized = pcall(C_Spell and C_Spell.GetSpellName, id)
            name = ok and localized
        end
        if plainString(name) and name ~= "" then entries[name:lower()] = true end
    end
    return entries
end

local function liveAppearance()
    local view = appearance()
    if view.DangerCasts then view.dangerList = dangerList() end
    return view
end

local function soundDanger(plate)
    local cast = plate.cast
    if not (cast and cast.dangerous and plate.target and plate.appearance.DangerSound)
        or cast.dangerAnnounced then return end
    cast.dangerAnnounced = true
    if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
        pcall(PlaySound, SOUNDKIT.RAID_WARNING, "SFX")
    end
end

local function clearDanger(cast)
    cast.dangerous = nil
    if cast.dangerMarker then cast.dangerMarker:Hide() end
end

local function markDanger(plate, name, spellID)
    local cast, entries = plate.cast, plate.appearance.dangerList
    if not entries or not ((not secret(spellID) and entries[spellID])
        or (plainString(name) and entries[name:lower()])) then
        clearDanger(cast)
        return
    end
    if not cast.dangerMarker then
        local marker = makeLabel(cast, 16, true)
        marker:SetPoint("RIGHT", cast, "LEFT", -2, 0)
        marker:SetText(">")
        marker:SetTextColor(1, .34, .19)
        cast.dangerMarker = marker
    end
    cast.dangerous = true
    cast.dangerMarker:Show()
    soundDanger(plate)
end

local function positionCast(plate)
    local cast = plate.cast
    if not cast then return end
    local view = plate.appearance
    local factor = plate.geometryScale or 1
    local width = plate:GetWidth()
    if secret(width) or type(width) ~= "number" or width <= 0 then return end
    cast:ClearAllPoints()
    local titleGap = plate.nativeAuraFallback and view.NameSize + 6 or 0
    cast:SetPoint("TOP", plate, "BOTTOM", 0, -(view.CastGap + titleGap) * factor)
    local height = view.CastHeight * factor
    cast:SetSize(width, height)
    local iconSize = math.min(height, width * .26)
    local textSize = math.min(14 * factor, math.max(6 * factor, height - 2 * factor))
    local right = view.ShowCastProgress and math.min(width * .36, textSize * 3 + 4 * factor) or 4 * factor
    cast.icon:SetSize(iconSize, iconSize)
    cast.name:ClearAllPoints()
    cast.name:SetPoint("LEFT", cast, "LEFT", iconSize + 3 * factor, 0)
    cast.name:SetPoint("RIGHT", cast, "RIGHT", -right, 0)
    setFont(cast.name, textSize, true)
    setFont(cast.progress, textSize, true)
    setFont(cast.resultText, math.max(textSize, math.min(height, 11 * factor)), true)
    cast.spark:SetSize(2 * factor, height)
end

local function positionPlate(plate, nativeBar, layout)
    local view = plate.appearance
    local x = layout and layoutValue(layout.x, -640, 640) or 0
    local y = layout and layoutValue(layout.y, -360, 360) or -4
    local width = layout and layoutValue(layout.width, 70, 340) or view.Width
    local height = layout and layoutValue(layout.height, 8, 56) or view.Height
    local classification = UnitClassification and UnitClassification(plate.unit)
    local pet = UnitIsOtherPlayersPet and UnitIsOtherPlayersPet(plate.unit)
    local minor = (not secret(pet) and pet) or (plainString(classification) and classification == "minus")
    if minor then
        width = width * .95
        -- Small native hit areas leave little tolerance for a visual offset.
        x, y = 0, 0
    end
    local auraWidthChanged = width ~= plate.auraLayoutWidth
    plate.auraLayoutWidth = width
    height = math.max(8, height)
    local scale = plate.idle and (layoutValue(view.IdleScale, 60, 100) or appearanceDefaults.IdleScale) / 100 or 1
    if plate.target then
        -- Both size controls uniformly enlarge the whole plate and its art.
        local selection = view.SelectedHeight > 0 and view.SelectedHeight / height or view.SelectedScale / 100
        scale = scale * selection
    end
    if plate.SetScale and UIParent and UIParent.GetEffectiveScale then
        local uiScale = UIParent:GetEffectiveScale()
        local parent = not plate.fixedUIScale and plate.GetParent and plate:GetParent()
        local parentScale = plate.fixedUIScale and 1 or (parent and parent.GetEffectiveScale and parent:GetEffectiveScale())
        -- Native nameplate scale can still be raised by a previous Plater
        -- setup. Cancel it before applying the chosen visual scale.
        if not secret(uiScale) and type(uiScale) == "number" and uiScale > 0
            and not secret(parentScale) and type(parentScale) == "number" and parentScale > 0 then
            if pcall(plate.SetScale, plate, uiScale * scale / parentScale) then scale = 1 end
        end
    end
    plate.geometryScale = scale
    plate:ClearAllPoints()
    plate:SetSize(width * scale, height * scale)
    -- A stock aura row can exist even when it has no icons. Never displace
    -- the health bar to clear it. Put the title between health and cast instead.
    local below = plate.nativeAuraFallback
    if below then x, y = 0, 0 end
    plate:SetPoint("CENTER", nativeBar, "CENTER", x, y)
    setFont(plate.name, view.NameSize * scale)
    local nameInset = view.ShowLevel and (view.NameSize * 1.8 + 3) * scale or 1
    local edge, relative, dy = "BOTTOM", "TOP", 2
    if below then edge, relative, dy = "TOP", "BOTTOM", -2 end
    plate.name:ClearAllPoints()
    plate.level:ClearAllPoints()
    plate.arrow:ClearAllPoints()
    plate.name:SetPoint(edge.."LEFT", plate, relative.."LEFT", 1, dy)
    plate.name:SetPoint(edge.."RIGHT", plate, relative.."RIGHT", -nameInset, dy)
    plate.level:SetPoint(edge.."RIGHT", plate, relative.."RIGHT", -1, dy)
    plate.arrow:SetPoint(edge.."RIGHT", plate, relative.."LEFT", -2, below and 1 or -1)
    setFont(plate.level, math.max(7, view.NameSize - 1) * scale)
    if auraWidthChanged then
        if available(plate.auras) then configureAuraGeometry(plate.auras, plate, false) end
        if available(plate.specialAuras) then configureAuraGeometry(plate.specialAuras, plate, true) end
    end
    positionCast(plate)
end

local function updateSelected(plate, layout, force)
    local selected = UnitIsUnit(plate.unit, "target")
    if secret(selected) then
        plate.selected:SetAlphaFromBoolean(selected, 1, 0)
        local ok, target = pcall(C_NamePlate.GetNamePlateForUnit, "target", false)
        selected = ok and available(target) and target.UnitFrame == plate.nativeFrame
    else
        plate.selected:SetAlpha(selected and 1 or 0)
    end
    selected = not not selected
    if plate.target ~= selected or force then
        plate.target = selected
        applyPlateBorder(plate, plate.goldBorder)
        local nativeBar = nativeStatusBar(plate.nativeFrame)
        if available(nativeBar) then positionPlate(plate, nativeBar, layout) end
        return true
    end
end

local castGold = CreateColor(1, .69, .2)
local castGray = CreateColor(.56, .58, .62)

local function hasInterruptSource(guid)
    return secret(guid) or plainString(guid) and guid ~= ""
end

local function validInterruptName(name)
    return secret(name) or plainString(name) and name ~= "" and name ~= UNKNOWNOBJECT
end

local function interruptName(guid)
    -- Pass the event GUID into Blizzard's identity APIs unchanged. Names
    -- returned under restrictions go directly into the font string.
    if UnitNameFromGUID then
        local ok, name = pcall(UnitNameFromGUID, guid)
        if ok and validInterruptName(name) then return name end
    end
    if UnitTokenFromGUID and UnitName then
        local ok, unit = pcall(UnitTokenFromGUID, guid)
        if ok and (secret(unit) or plainString(unit) and unit ~= "") then
            local named, name = pcall(UnitName, unit)
            if named and validInterruptName(name) then return name end
        end
    end
    if GetPlayerInfoByGUID then
        local ok, _, _, _, _, _, name = pcall(GetPlayerInfoByGUID, guid)
        if ok and validInterruptName(name) then return name end
    end
end

local function renderInterruptSource(cast, guid)
    if not hasInterruptSource(guid) then return false end
    local name = interruptName(guid)
    if not validInterruptName(name) then return false end
    -- Keep the name readable first when a narrow plate truncates the line.
    local rendered = pcall(cast.resultText.SetFormattedText, cast.resultText, "%s · " .. (INTERRUPTED or "Interrupted"), name)
    if not rendered then rendered = pcall(cast.resultText.SetText, cast.resultText, name) end
    return rendered
end

local function clearInterruptResult(cast)
    if cast.interruptUntil then cast.resultText:SetText("") end
    cast.interruptUntil, cast.interruptNamed = nil, nil
    cast.interruptSource, cast.interruptRetryAt, cast.interruptRetried = nil, nil, nil
    cast.interruptResult:Hide()
end

local function createCast(plate)
    local cast = CreateFrame("StatusBar", nil, plate)
    cast:EnableMouse(false)
    cast:SetStatusBarTexture(white)
    cast:SetFrameLevel(plate:GetFrameLevel() + 4)
    makeTexture(cast, "BACKGROUND", navy):SetAllPoints()
    cast.name = makeLabel(cast, 10, true)
    cast.name:SetJustifyH("LEFT")
    cast.progress = makeLabel(cast, 10, true)
    cast.progress:SetPoint("RIGHT", -4, 0)
    cast.icon = cast:CreateTexture(nil, "OVERLAY", nil, -1)
    cast.icon:SetPoint("LEFT", cast, "LEFT", 0, 0)
    cast.icon:SetTexCoord(.08, .92, .08, .92)
    cast.spark = makeTexture(cast, "ARTWORK", { 1, 1, 1, .3 })
    cast.spark:SetPoint("CENTER", cast:GetStatusBarTexture(), "RIGHT", 0, 0)
    cast.spark:SetBlendMode("ADD")
    local result = CreateFrame("Frame", nil, cast)
    result:EnableMouse(false)
    result:SetAllPoints(cast)
    result:SetFrameLevel(cast:GetFrameLevel() + 1)
    makeTexture(result, "BACKGROUND", { .31, .085, .11, 1 }):SetAllPoints()
    local edge = makeTexture(result, "ARTWORK", { 1, .27, .29, 1 })
    edge:SetPoint("TOPLEFT", result, "TOPLEFT")
    edge:SetPoint("BOTTOMLEFT", result, "BOTTOMLEFT")
    edge:SetWidth(2)
    cast.resultText = makeLabel(result, 10, true)
    cast.resultText:SetPoint("LEFT", result, "LEFT", 4, 0)
    cast.resultText:SetPoint("RIGHT", result, "RIGHT", -4, 0)
    cast.resultText:SetJustifyH("LEFT")
    cast.resultText:SetTextColor(1, .95, .96)
    result:Hide()
    cast.interruptResult = result
    cast.elapsed = 0
    cast:SetScript("OnUpdate", function(self, elapsed)
        if self.interruptUntil then
            local now = GetTime()
            if now >= self.interruptUntil then
                clearInterruptResult(self)
                self.castBarID, self.castGUID, self.finishedAt = nil, nil, nil
                self:Hide()
            elseif self.interruptRetryAt and now >= self.interruptRetryAt then
                self.interruptRetried = true
                self.interruptNamed = renderInterruptSource(self, self.interruptSource)
                self.interruptSource, self.interruptRetryAt = nil, nil
                if not self.interruptNamed then self.resultText:SetText(INTERRUPTED or "Interrupted") end
            end
            return
        end
        if not (secret(self.duration) or self.duration ~= nil) or not self.progress:IsShown() then return end
        self.elapsed = self.elapsed + elapsed
        if self.elapsed >= .1 then
            self.elapsed = 0
            self.progress:SetFormattedText("%.1f", self.duration:GetRemainingDuration())
        end
    end)
    plate.cast = cast
    positionCast(plate)
    return cast
end

local function hideCast(plate, remember)
    local cast = plate.cast
    if not cast then return end
    clearDanger(cast)
    if remember then
        if cast.active then cast.finishedAt = GetTime() end
    else
        cast.castBarID, cast.castGUID, cast.finishedAt, cast.pendingInterrupt = nil, nil, nil, nil
    end
    cast.active, cast.duration = false, nil
    clearInterruptResult(cast)
    cast:Hide()
end

local function readCast(unit)
    local name, _, icon, _, _, _, guid, noInterrupt, spellID, castBarID = UnitCastingInfo(unit)
    if secret(name) or name ~= nil then
        return name, icon, noInterrupt, UnitCastingDuration(unit), false, castBarID, guid, spellID
    end
    local channel, _, channelIcon, _, _, _, protected, channelID, empowered, _, channelBarID = UnitChannelInfo(unit)
    if secret(channel) or channel ~= nil then
        if not secret(empowered) and empowered and UnitEmpoweredChannelDuration then
            return channel, channelIcon, protected, UnitEmpoweredChannelDuration(unit, true), false, channelBarID, nil, channelID
        end
        return channel, channelIcon, protected, UnitChannelDuration(unit), true, channelBarID, nil, channelID
    end
end

local function matchesCast(cast, castBarID, castGUID)
    if not secret(castBarID) and type(castBarID) == "number" and cast.castBarID ~= nil then
        return cast.castBarID == castBarID
    end
    if plainString(castGUID) and cast.castGUID then return cast.castGUID == castGUID end
end

local function showInterruptResult(plate, castBarID, castGUID, interruptedBy)
    local cast, view = plate.cast, plate.appearance
    if not cast or not view.ShowCast or not view.ShowInterruptResult then return false end
    local now = GetTime()
    if cast.interruptUntil and now >= cast.interruptUntil then
        hideCast(plate)
        return false
    end
    if not cast.active and not cast.interruptUntil and not (cast.finishedAt and now - cast.finishedAt <= .25) then
        return false
    end
    local matches = matchesCast(cast, castBarID, castGUID)
    if matches == false then return false end
    if matches == nil then
        if cast.interruptUntil then return true end
        -- With no matching public cast ID, wait for the unit to have no active
        -- spell before attributing an interrupt to the last displayed bar.
        local ok, name = pcall(readCast, plate.unit)
        if not ok then return false end
        if secret(name) or name ~= nil then return nil end
    end

    if not cast.interruptNamed and hasInterruptSource(interruptedBy) then
        cast.interruptNamed = renderInterruptSource(cast, interruptedBy)
        if cast.interruptNamed then
            cast.interruptSource, cast.interruptRetryAt = nil, nil
        elseif not cast.interruptRetryAt and not cast.interruptRetried then
            cast.interruptSource, cast.interruptRetryAt = interruptedBy, now + .15
        end
    end
    if not cast.interruptNamed then cast.resultText:SetText(INTERRUPTED or "Interrupted") end
    if not cast.interruptUntil then
        local seconds = view.InterruptLinger
        if seconds ~= seconds then seconds = appearanceDefaults.InterruptLinger end
        cast.interruptUntil = now + math.max(.5, math.min(3, seconds))
    end
    cast.active, cast.duration = false, nil
    clearDanger(cast)
    cast.interruptResult:Show()
    cast:Show()
    return true
end

local function updateCast(plate, newCast)
    local native = nativeCastBar(plate.nativeFrame)
    local layer = nativeCastContainer(plate.nativeFrame, native)
    if not plate.appearance.ShowCast then
        hideCast(plate)
        plate.nativeCastFallback = nil
        pcall(maskNative, plate, layer or native)
        return
    end
    if plate.alive == false then
        hideCast(plate)
        return
    end
    if not layer and available(native) then
        -- Keep the Blizzard row on client layouts without a stable container.
        hideCast(plate)
        unmaskNative(plate, plate.nativeFrame.CastBarsContainer)
        unmaskNative(plate, native)
        return
    end

    local ok, name, icon, protected, duration, channel, castBarID, castGUID, spellID = pcall(readCast, plate.unit)
    local cast = plate.cast
    if cast and newCast then cast.pendingInterrupt = nil end
    if cast and cast.interruptUntil then
        if plate.appearance.ShowInterruptResult and GetTime() < cast.interruptUntil
            and not newCast and matchesCast(cast, castBarID, castGUID) ~= false then
            return
        end
        hideCast(plate)
    end
    local noCast = ok and not secret(name) and name == nil
    if not ok or not (secret(duration) or duration ~= nil)
        or not (Enum.StatusBarTimerDirection and Enum.StatusBarInterpolation)
    then
        hideCast(plate, noCast and not newCast)
        if noCast and not plate.nativeCastFallback then
            -- Keep Blizzard finish effects and event-order resets hidden
            -- while there is no cast for Dak to draw.
            pcall(maskNative, plate, layer)
        else
            plate.nativeCastFallback = true
            unmaskNative(plate, layer)
        end
        return
    end
    cast = cast or createCast(plate)
    local direction = channel and Enum.StatusBarTimerDirection.RemainingTime or Enum.StatusBarTimerDirection.ElapsedTime
    if not pcall(cast.SetTimerDuration, cast, duration, Enum.StatusBarInterpolation.Immediate, direction) then
        hideCast(plate)
        plate.nativeCastFallback = true
        unmaskNative(plate, layer)
        return
    end
    if layer then
        local hidden, masked = pcall(maskNative, plate, layer)
        if not (hidden and masked) then
            hideCast(plate)
            plate.nativeCastFallback = true
            return
        end
    end
    plate.nativeCastFallback = nil
    local fill = cast:GetStatusBarTexture()
    if secret(protected) and fill.SetVertexColorFromBoolean then
        fill:SetVertexColorFromBoolean(protected, castGray, castGold)
    else
        local color = not secret(protected) and protected and castGray or castGold
        fill:SetVertexColor(color:GetRGBA())
    end
    local same = matchesCast(cast, castBarID, castGUID)
    if not cast.active or same == false or (newCast and same == nil) then cast.dangerAnnounced = nil end
    cast.active, cast.duration, cast.finishedAt = true, duration, nil
    cast.castBarID = not secret(castBarID) and type(castBarID) == "number" and castBarID or nil
    cast.castGUID = plainString(castGUID) and castGUID or nil
    cast.name:SetText(name)
    cast.icon:SetTexture(icon)
    local progress = plate.appearance.ShowCastProgress
    cast.progress:SetShown(progress)
    if progress then cast.progress:SetFormattedText("%.1f", duration:GetRemainingDuration()) end
    cast:Show()
    markDanger(plate, name, spellID)
end

local preview, previewHandles
local layoutRefreshPending = false

local function previewReference()
    return 0, math.floor(UIParent:GetHeight() * .22)
end

local function updatePreview()
    local layout = layoutSettings()
    local x, y = previewReference()
    preview.appearance = appearance()
    preview:SetSize(layout and layoutValue(layout.width, 70, 340) or preview.appearance.Width,
        layout and layoutValue(layout.height, 8, 56) or preview.appearance.Height)
    setFont(preview.name, preview.appearance.NameSize)
    alignLayers(preview)
    preview:ClearAllPoints()
    preview:SetPoint("CENTER", UIParent, "CENTER",
        x + (layout and layoutValue(layout.x, -640, 640) or 0),
        y + (layout and layoutValue(layout.y, -360, 360) or -4))
end

local function updateLayout()
    if preview then updatePreview() end
    if layoutRefreshPending or not addon.ApplyNameplateLayout then return end
    layoutRefreshPending = true
    C_Timer.After(.08, function()
        layoutRefreshPending = false
        addon.ApplyNameplateLayout()
    end)
end

local function editLayout()
    local layout = layoutSettings() or {}
    DakUnitFramesDB.nameplateLayout = layout
    return layout
end

function addon.ResetNameplateLayout()
    if InCombatLockdown() or not DakUnitFramesDB then return end
    DakUnitFramesDB.nameplateLayout = nil
    if addon.SetOptionValue then
        addon.SetOptionValue("nameplateWidth", nil)
        addon.SetOptionValue("nameplateHeight", nil)
    end
    updateLayout()
end

function addon.ShowNameplateLayout()
    if InCombatLockdown() or not addon.AttachLayoutHandles then return end
    if not preview then
        preview = createPlate(UIParent)
        preview:SetFrameStrata("HIGH")
        if addon.BindLayoutLayer then addon.BindLayoutLayer("nameplates", preview) end
        preview:SetMinMaxValues(0, 100)
        preview:SetValue(72)
        preview:SetStatusBarColor(unpack(hostile))
        preview.name:SetText("Nameplate preview")
        preview.healthValue:SetText("720 / 1000")
        preview.percent:SetText("72%")
        previewHandles = addon.AttachLayoutHandles({
            region = preview,
            name = "Nameplate preview",
            layerKey = "nameplates",
            page = "Nameplates",
            note = "Position shifts the Dak bar relative to each native nameplate.",
            setPosition = function(x, y)
                if InCombatLockdown() then return end
                local referenceX, referenceY = previewReference()
                local layout = editLayout()
                layout.x = layoutValue(x + preview:GetWidth() / 2 - referenceX, -640, 640)
                layout.y = layoutValue(y - preview:GetHeight() / 2 - referenceY, -360, 360)
                updateLayout()
            end,
            setSize = function(width, height)
                if InCombatLockdown() then return end
                if addon.SetOptionValue then
                    if width ~= preview:GetWidth() then addon.SetOptionValue("nameplateWidth", layoutValue(width, 70, 340)) end
                    if height ~= preview:GetHeight() then addon.SetOptionValue("nameplateHeight", layoutValue(height, 8, 56)) end
                else
                    local layout = editLayout()
                    layout.width = layoutValue(width, 70, 340)
                    layout.height = layoutValue(height, 8, 56)
                end
                updateLayout()
            end,
            reset = addon.ResetNameplateLayout,
        })
    end
    applyPlateBorder(preview, addon.OptionEnabled and addon.OptionEnabled("nameplateGoldBorder"))
    updatePreview()
    preview:Show()
    if previewHandles then previewHandles:Show() end
end

function addon.HideNameplateLayout()
    if preview then
        if previewHandles then previewHandles:Hide() end
        if addon.ClearLayoutSelection then addon.ClearLayoutSelection(preview) end
        preview:Hide()
    end
end

local function isLoaded(name)
    return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(name)
end

local function nameplateConflict()
    for _, name in ipairs(rivalAddOns) do
        if isLoaded(name) then return name end
    end
    if addonName ~= "DakNameplates" and isLoaded("DakNameplates") then
        return "DakNameplates (standalone)"
    end
    if isLoaded("ElvUI") then
        local engine = ElvUI and ElvUI[1]
        if not (engine and engine.private and engine.private.nameplates
            and engine.private.nameplates.enable == false)
        then
            return "ElvUI NamePlates"
        end
    end
end

local abilityEvents = {
    "SPELLS_CHANGED", "PLAYER_TALENT_UPDATE", "PLAYER_SPECIALIZATION_CHANGED",
    "ACTIVE_TALENT_GROUP_CHANGED", "TRAIT_CONFIG_UPDATED", "LEARNED_SPELL_IN_SKILL_LINE",
}

local function migrateLayoutSize()
    local layout = layoutSettings()
    if not (layout and addon.SetOptionValue and not InCombatLockdown()) then return end
    local stored = DakUnitFramesDB.options or {}
    if stored.nameplateWidth == nil and layout.width then addon.SetOptionValue("nameplateWidth", layoutValue(layout.width, 70, 340)) end
    if stored.nameplateHeight == nil and layout.height then addon.SetOptionValue("nameplateHeight", layoutValue(layout.height, 8, 56)) end
    layout.width, layout.height = nil, nil
end

local castEvents = {
    UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_STOP = true,
    UNIT_SPELLCAST_FAILED = true, UNIT_SPELLCAST_INTERRUPTED = true, UNIT_SPELLCAST_DELAYED = true,
    UNIT_SPELLCAST_CHANNEL_START = true, UNIT_SPELLCAST_CHANNEL_UPDATE = true, UNIT_SPELLCAST_CHANNEL_STOP = true,
    UNIT_SPELLCAST_EMPOWER_START = true, UNIT_SPELLCAST_EMPOWER_UPDATE = true, UNIT_SPELLCAST_EMPOWER_STOP = true,
    UNIT_SPELLCAST_INTERRUPTIBLE = true, UNIT_SPELLCAST_NOT_INTERRUPTIBLE = true,
}

local castStartEvents = {
    UNIT_SPELLCAST_START = true,
    UNIT_SPELLCAST_CHANNEL_START = true,
    UNIT_SPELLCAST_EMPOWER_START = true,
}

local interruptEvents = {
    UNIT_SPELLCAST_INTERRUPTED = true, UNIT_SPELLCAST_CHANNEL_STOP = true,
    UNIT_SPELLCAST_EMPOWER_STOP = true,
}

local function handleCastEvent(plate, event, castGUID, _, detail, detail2, detail3)
    local dead = UnitIsDeadOrGhost(plate.unit)
    if not secret(dead) and dead then
        hideCast(plate)
        return
    end
    local interrupted, castBarID, source
    if event == "UNIT_SPELLCAST_INTERRUPTED" then
        interrupted, castBarID, source = true, detail2, detail
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        -- A normal channel stop supplies nil. A secret GUID still marks an
        -- interrupt without making its owner's identity readable.
        interrupted, castBarID, source = hasInterruptSource(detail), detail2, detail
    elseif event == "UNIT_SPELLCAST_EMPOWER_STOP" then
        local incomplete = not secret(detail) and detail == false
        interrupted, castBarID, source = incomplete or hasInterruptSource(detail2), detail3, detail2
    end
    if interrupted then
        local shown = showInterruptResult(plate, castBarID, castGUID, source)
        if shown then return end
        if shown == nil and C_Timer and C_Timer.After then
            -- The synchronous event can arrive before the older cast is
            -- cleared by the unit APIs. Never apply it to a new or recycled cast.
            local cast, ticket = plate.cast, {}
            cast.pendingInterrupt = ticket
            C_Timer.After(0, function()
                if cast.pendingInterrupt ~= ticket then return end
                cast.pendingInterrupt = nil
                if not showInterruptResult(plate, castBarID, castGUID, source) then updateCast(plate) end
            end)
            return
        end
    end
    updateCast(plate, castStartEvents[event])
end

function addon.CreateNameplateController(readOptions)
    local driver = CreateFrame("Frame")
    local active = {}
    local pool = setmetatable({}, { __mode = "k" })
    local friends, friendlyPool = {}, setmetatable({}, { __mode = "k" })
    local pending = {}
    local pendingEliteRestores = setmetatable({}, { __mode = "k" })
    local pendingEliteUpdates, eliteUpdateQueued, refreshEveryBadge = {}, false, false
    local pendingNativeRestores = setmetatable({}, { __mode = "k" })
    local settings, view, priority, threshold, curve
    local hotPlates, threatCues, threatTicking, threatElapsed = {}, {}, false, 0
    local running = false
    local conflict
    local abilityRefreshPending = false
    local controller = {}

    local function updateAbilities()
        if not settings.enabled then return end
        priority = playerAuraPriority()
        threshold = settings.execute ~= false and addon.GetExecuteRule and addon.GetExecuteRule() or nil
        curve = createExecuteCurve(threshold)
    end

    local function stopAuras(container)
        if available(container) then
            pcall(container.Hide, container)
            pcall(container.SetEnabled, container, false)
        end
    end

    local function restoreNativeAuras(plate, native)
        plate.nativeAuraRestorePending = not unmaskNative(plate, native) or nil
        if plate.nativeAuraRestorePending and InCombatLockdown() then
            driver:RegisterEvent("PLAYER_REGEN_ENABLED")
        end
    end

    local function positionAuraFallback(plate, enabled)
        if (plate.nativeAuraFallback == true) == enabled then return end
        plate.nativeAuraFallback = enabled or nil
        local nativeBar = nativeStatusBar(plate.nativeFrame)
        if available(nativeBar) then positionPlate(plate, nativeBar, layoutSettings()) end
    end

    local function useNativeAuras(plate, native)
        stopAuras(plate.auras)
        stopAuras(plate.specialAuras)
        restoreNativeAuras(plate, native)
        positionAuraFallback(plate, native ~= nil)
    end

    local function applyAuras(plate)
        local native = plate.nativeFrame.AurasFrame
        if settings.auras == false then
            useNativeAuras(plate, native)
            return
        end
        local player = view.ShowPersonalAuras
        local regular = player or view.ShowImportantBuffs or view.ShowPriorityBuffs
        local special = view.ShowSpecialAuras or view.ShowCrowdControl
        if regular and plate.auras == nil then plate.auras = createAuras(plate, false) or false end
        if special and plate.specialAuras == nil then plate.specialAuras = createAuras(plate, true) or false end
        local auras, specialContainer = plate.auras, plate.specialAuras
        if (regular and not available(auras)) or (special and not available(specialContainer))
            or (native and not maskNative(plate, native)) then
            useNativeAuras(plate, native)
            return
        end

        local applied = pcall(function()
            if regular and available(auras) then
                local hasPriority = player and next(priority) ~= nil
                local exclusion = {}
                if hasPriority then for id in pairs(priority) do exclusion[id] = true end end
                if view.ShowSpecialAuras then for id in pairs(specialAuras) do exclusion[id] = true end end
                restyleAura(auras, plate, false)
                updatePriorityBuffGroups(auras, view)
                auras:SetAuraGroupEnabled("priority", hasPriority)
                if hasPriority then
                    auras:SetAuraGroupCandidateFilters("priority", { includeSpellIDs = priority })
                end
                auras:SetAuraGroupCandidateFilters("personal", { excludeSpellIDs = exclusion })
                if auras.SetAuraGroupFilterString then
                    local filter = view.ShowCrowdControl and "HARMFUL|PLAYER|!CROWD_CONTROL|INCLUDE_NAME_PLATE_ONLY"
                        or auraGroups[2].filter
                    auras:SetAuraGroupFilterString("personal", filter)
                    auras:SetAuraGroupFilterString("priority", filter)
                end
                auras:SetAuraGroupEnabled("personal", player)
                auras:SetAuraGroupEnabled("important", view.ShowImportantBuffs)
                auras:SetAuraGroupMaxFrameCount("personal", view.AurasPerRow)
                auras:SetEnabled(true)
                auras:SetUnit(plate.unit)
                auras:Show()
            else
                stopAuras(auras)
            end

            if special and available(specialContainer) then
                restyleAura(specialContainer, plate, true)
                specialContainer:SetAuraGroupEnabled("special", view.ShowSpecialAuras)
                specialContainer:SetAuraGroupEnabled("cc", view.ShowCrowdControl)
                specialContainer:SetAuraGroupCandidateFilters("cc", { excludeSpellIDs = view.ShowSpecialAuras and specialAuras or {} })
                specialContainer:SetEnabled(true)
                specialContainer:SetUnit(plate.unit)
                specialContainer:Show()
            else
                stopAuras(specialContainer)
            end
        end)

        if applied then
            plate.nativeAuraRestorePending = nil
            positionAuraFallback(plate, false)
        else
            useNativeAuras(plate, native)
        end
    end

    local function clearThreatCue(plate)
        if not threatCues[plate] then return end
        threatCues[plate] = nil
        plate.threatEdge:Hide()
    end

    local function color(plate)
        local dead = UnitIsDeadOrGhost(plate.unit)
        local hot, holding, idle = setColor(plate, dead)
        idle = idle or false
        if (plate.idle == true) ~= idle then
            plate.idle = idle
            local nativeBar = nativeStatusBar(plate.nativeFrame)
            if available(nativeBar) then positionPlate(plate, nativeBar, layoutSettings()) end
        end
        hotPlates[plate] = hot or nil
        if not view.ThreatFlash or secret(dead) or dead then holding = nil end
        local previous = plate.holdingThreat
        plate.holdingThreat = holding
        if holding == nil then
            clearThreatCue(plate)
        elseif previous ~= nil and previous ~= holding then
            local opacity = holding and .95 or .36
            local fade = holding and .30 or .42
            threatCues[plate] = { opacity = opacity, fade = fade, endsAt = GetTime() + fade + (holding and .08 or 0) }
            plate.threatEdge:SetVertexColor(unpack(holding and threatGainEdge or threatLossEdge))
            plate.threatEdge:SetAlpha(opacity)
            plate.threatEdge:Show()
        end
    end

    local function watchThreats()
        local needed = next(hotPlates) ~= nil or next(threatCues) ~= nil
        if needed == threatTicking then return end
        threatTicking = needed
        if not needed then
            driver:SetScript("OnUpdate", nil)
            return
        end
        threatElapsed = 0
        driver:SetScript("OnUpdate", function(_, elapsed)
            if next(threatCues) then
                local now = GetTime()
                for plate, cue in pairs(threatCues) do
                    local remaining = cue.endsAt - now
                    if remaining <= 0 or plate.alive == false or not plate:IsShown() then clearThreatCue(plate)
                    else plate.threatEdge:SetAlpha(cue.opacity * math.min(1, remaining / cue.fade)) end
                end
            end
            threatElapsed = threatElapsed + elapsed
            if threatElapsed >= .12 then
                threatElapsed = 0
                for plate in pairs(hotPlates) do
                    local exists = plate.unit and UnitExists(plate.unit)
                    if not secret(exists) and exists then color(plate)
                    else hotPlates[plate] = nil end
                end
            end
            watchThreats()
        end)
    end

    local function stylePlate(plate)
        plate.appearance = view
        plate.arrow:SetShown(view.TargetArrow)
        plate.glow:SetShown(view.TargetGlow)
        plate:SetAlpha(settings.opacity or 1)
        applyPlateBorder(plate, settings.goldBorder)
        updateName(plate)
    end

    local function applyExecute(plate)
        plate.cutoff = curve and threshold.threshold or nil
        if plate.cutoff then plate.executeLabel:SetText(threshold.label or "") end
    end

    local function updateEliteIcon(plate)
        local ok, result = pcall(plate.unit and applyEliteIcon or restoreEliteIcon, plate)
        if not ok and plate.unit then ok, result = pcall(restoreEliteIcon, plate) end
        local pending = not ok or result == false
        pendingEliteRestores[plate] = pending or nil
        if pending and InCombatLockdown() then driver:RegisterEvent("PLAYER_REGEN_ENABLED") end
    end

    local function queueEliteUpdate(plate)
        if plate then pendingEliteUpdates[plate] = plate.unit
        else refreshEveryBadge = true end
        if eliteUpdateQueued then return end
        eliteUpdateQueued = true
        -- Let Blizzard refresh its displayed atlas before reading it.
        C_Timer.After(0, function()
            local updates, all = pendingEliteUpdates, refreshEveryBadge
            pendingEliteUpdates, eliteUpdateQueued, refreshEveryBadge = {}, false, false
            if not running then return end
            if all then
                for _, current in pairs(active) do updateEliteIcon(current) end
            else
                for current, unit in pairs(updates) do
                    if active[unit] == current then updateEliteIcon(current) end
                end
            end
        end)
    end

    local function updateEliteAuraEvent()
        local ok, inPvP = false, false
        if C_PvP and C_PvP.IsPVPMap then ok, inPvP = pcall(C_PvP.IsPVPMap) end
        -- Blizzard's PvP badge assignments can change with unit auras.
        if ok and not secret(inPvP) and inPvP then driver:RegisterEvent("UNIT_AURA")
        else driver:UnregisterEvent("UNIT_AURA") end
    end

    local function restoreNativeRegions(plate)
        local pending
        for region in pairs(plate.hiddenNative) do
            if not unmaskNative(plate, region) then pending = true end
        end
        pendingNativeRestores[plate] = pending
        if pending and InCombatLockdown() then driver:RegisterEvent("PLAYER_REGEN_ENABLED") end
    end

    local function unwatchInterrupts(plate)
        for event in pairs(plate.scopedInterrupts or {}) do plate:UnregisterEvent(event) end
        plate.scopedInterrupts = nil
    end

    local function watchInterrupts(plate)
        if plate.scopedInterrupts or not plate.RegisterUnitEvent then return end
        local registered = {}
        plate.scopedInterrupts = registered
        plate:SetScript("OnEvent", function(self, event, _, ...)
            if self.unit and active[self.unit] == self and self.scopedInterrupts and self.scopedInterrupts[event] then
                handleCastEvent(self, event, ...)
                color(self)
                watchThreats()
            end
        end)
        -- Native nameplates also scope cast events to their assigned unit.
        -- The dispatcher can route these even if the delivered token is opaque.
        for event in pairs(interruptEvents) do
            local ok, result = pcall(plate.RegisterUnitEvent, plate, event, plate.unit)
            if ok and result ~= false then registered[event] = true end
        end
    end

    local function detach(unit)
        pending[unit] = nil
        local friendly = friends[unit]
        if friendly then
            friends[unit], friendly.unit = nil, nil
            friendly:Hide()
            restoreNativeRegions(friendly)
        end
        local plate = active[unit]
        if not plate then return end

        active[unit] = nil
        hotPlates[plate] = nil
        clearThreatCue(plate)
        watchThreats()
        unwatchInterrupts(plate)
        plate.unit, plate.alive, plate.otherVictim, plate.holdingThreat, plate.idle = nil, nil, nil, nil, nil
        stopAuras(plate.auras)
        stopAuras(plate.specialAuras)
        plate.nativeAuraFallback, plate.nativeAuraRestorePending = nil, nil
        hideCast(plate)
        plate.nativeCastFallback = nil
        updateEliteIcon(plate)

        plate:Hide()
        restoreNativeRegions(plate)
    end

    local function getNativePlate(unit)
        local exists = UnitExists(unit)
        if secret(exists) or not exists then return end
        local enemy = UnitCanAttack("player", unit)
        if secret(enemy) then return end
        if enemy then
            if not settings.enabled then return end
        else
            if not settings.friendly then return end
            local player, friend = UnitIsPlayer(unit), UnitIsFriend("player", unit)
            if secret(player) or not player or secret(friend) or not friend then return end
            local self = UnitIsUnit(unit, "player")
            if secret(self) or self then return end
        end
        local nameplate = C_NamePlate.GetNamePlateForUnit(unit, false)
        if not available(nameplate) then return end
        local nativeFrame = nameplate.UnitFrame
        if not available(nativeFrame) then return end
        local nativeBar = nativeStatusBar(nativeFrame)
        if not available(nativeBar) then return end
        local shown = nativeBar:IsShown()
        if not secret(shown) and shown then return nativeFrame, nativeBar, not enemy end
    end

    local function showPlate(plate, nativeFrame, nativeBar)
        if not maskNative(plate, nativeBar) then return false end
        stylePlate(plate)
        updateSelected(plate, layoutSettings(), true)
        updateEliteIcon(plate)
        color(plate)
        watchThreats()
        applyAuras(plate)
        applyExecute(plate)
        alignLayers(plate)
        updateHealth(plate, curve)
        maskNative(plate, nativeFrame.name)
        maskNative(plate, nativeFrame.LevelFrame)
        maskNative(plate, nativeFrame.PlayerLevelDiffFrame)
        maskNative(plate, nativeFrame.selectionHighlight)
        maskNative(plate, nativeFrame.aggroHighlightBase)
        maskNative(plate, nativeFrame.aggroHighlightAdditive)
        updateCast(plate)

        plate:Show()
        return true
    end

    local function attach(unit)
        if not running or not plainString(unit) then return end
        local ok, nativeFrame, nativeBar, friendly = pcall(getNativePlate, unit)
        if not ok or not nativeFrame then
            if active[unit] or friends[unit] then detach(unit) end
            return
        end
        -- A faction transition or a recycled native frame can switch sides
        -- without a fresh unit token. Return the old skin before taking over.
        local opposite = (friendly and pool or friendlyPool)[nativeFrame]
        if opposite and opposite.unit then detach(opposite.unit) end
        if opposite and pendingNativeRestores[opposite] then return end
        if friendly then
            local plate = friendlyPool[nativeFrame]
            if active[unit] or (friends[unit] and friends[unit] ~= plate) then detach(unit) end
            if not plate then
                local created, result = pcall(createFriendlyPlate, nativeFrame)
                if not created then return end
                plate = result
                if addon.BindLayoutLayer then addon.BindLayoutLayer("nameplates", plate) end
                friendlyPool[nativeFrame] = plate
            elseif plate.unit and plate.unit ~= unit then
                detach(plate.unit)
            end
            friends[unit], plate.unit = plate, unit
            pendingNativeRestores[plate] = nil
            local applied, shown = pcall(styleFriendly, plate, nativeFrame, nativeBar, view, settings.opacity)
            if not (applied and shown) then
                detach(unit)
                if InCombatLockdown() then driver:RegisterEvent("PLAYER_REGEN_ENABLED") end
                return
            end
            return plate
        end
        if friends[unit] then detach(unit) end
        local plate = pool[nativeFrame]
        if not plate then
            local created, result = pcall(createPlate, nativeFrame)
            if not created then return end
            plate = result
            if addon.BindLayoutLayer then addon.BindLayoutLayer("nameplates", plate) end
            pool[nativeFrame] = plate
        elseif plate.unit and plate.unit ~= unit then
            detach(plate.unit)
        end
        if active[unit] and active[unit] ~= plate then detach(unit) end
        plate.unit, plate.nativeFrame = unit, nativeFrame
        pendingNativeRestores[plate] = nil
        active[unit] = plate
        local applied, shown = pcall(showPlate, plate, nativeFrame, nativeBar)
        if not (applied and shown) then
            detach(unit)
            return
        end
        watchInterrupts(plate)
        return plate
    end

    local function scanVisible(onlyMissing)
        local ok, frames = pcall(C_NamePlate.GetNamePlates)
        if not ok or secret(frames) or type(frames) ~= "table" then return end
        for _, frame in pairs(frames) do
            if available(frame) and frame.GetUnit then
                local read, unit = pcall(frame.GetUnit, frame)
                if read and plainString(unit) and (not onlyMissing or not (active[unit] or friends[unit])) then
                    attach(unit)
                end
            end
        end
    end

    local function refreshFriends()
        for unit in pairs(friends) do
            if settings.friendly then attach(unit) else detach(unit) end
        end
    end

    local function refreshAll(restyle)
        for _, plate in pairs(active) do
            local wasSmooth = plate.appearance.SmoothHealth
            if restyle then
                stylePlate(plate)
                updateSelected(plate, layoutSettings(), true)
                updateEliteIcon(plate)
                color(plate)
                updateCast(plate)
            end
            applyExecute(plate)
            applyAuras(plate)
            alignLayers(plate)
            -- A style or prediction refresh can arrive mid-animation.
            local change = wasSmooth and not plate.appearance.SmoothHealth and "settings" or "prediction"
            updateHealth(plate, curve, change)
        end
        if restyle then watchThreats() end
    end

    local function queue(unit)
        if not plainString(unit) then return end
        if attach(unit) then return end
        -- If our synchronous listener ran before Blizzard acquired the
        -- unit frame, retry once on the next frame and honor any removal.
        local ticket = {}
        pending[unit] = ticket
        C_Timer.After(0, function()
            if pending[unit] ~= ticket then return end
            pending[unit] = nil
            attach(unit)
        end)
    end

    local function stop()
        if not running then
            for plate in pairs(pendingEliteRestores) do updateEliteIcon(plate) end
            for plate in pairs(pendingNativeRestores) do restoreNativeRegions(plate) end
            return
        end
        running = false
        for unit in pairs(active) do detach(unit) end
        for unit in pairs(friends) do detach(unit) end
        pending = {}
        driver:UnregisterAllEvents()
        if (next(pendingEliteRestores) or next(pendingNativeRestores)) and InCombatLockdown() then
            driver:RegisterEvent("PLAYER_REGEN_ENABLED")
        end
    end

    local registerEvents = {
        "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "UNIT_HEALTH", "UNIT_MAXHEALTH",
        "UNIT_NAME_UPDATE", "UNIT_FACTION", "UNIT_LEVEL", "UNIT_CLASSIFICATION_CHANGED", "UNIT_TARGET", "UNIT_FLAGS",
        "UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE", "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED",
        "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD", "UI_SCALE_CHANGED", "ADDON_LOADED",
        "RAID_TARGET_UPDATE", "CVAR_UPDATE",
    }

    local function activePlateForUnit(unit)
        if not settings.enabled or not plainString(unit) or friends[unit] then return end
        if active[unit] then return active[unit] end
        -- Unit events can name the plate by an alias such as "target".
        local ok, native = pcall(C_NamePlate.GetNamePlateForUnit, unit, false)
        if not ok or not available(native) or not available(native.UnitFrame) then return end
        local plate = pool[native.UnitFrame]
        if plate and plate.unit and active[plate.unit] == plate then return plate end
    end

    function controller:Apply()
        local hadFriends, hadEnemies = settings and settings.friendly, settings and settings.enabled
        settings = readOptions() or {}
        view = liveAppearance()
        conflict = nameplateConflict()
        migrateLayoutSize()
        if preview then updatePreview() end
        if not (settings.enabled or settings.friendly) or conflict then stop(); return end
        if not C_NamePlate or not C_NamePlate.GetNamePlateForUnit or not C_NamePlate.GetNamePlates then
            stop()
            return
        end

        updateAbilities()
        if not running then
            running = true
            for _, event in ipairs(registerEvents) do driver:RegisterEvent(event) end
            updateEliteAuraEvent()
            for event in pairs(castEvents) do driver:RegisterEvent(event) end
            for _, event in ipairs(abilityEvents) do pcall(driver.RegisterEvent, driver, event) end
            scanVisible()
        else
            if not settings.enabled then
                for unit in pairs(active) do detach(unit) end
            end
            refreshAll(true)
            refreshFriends()
            if (settings.friendly and not hadFriends) or (settings.enabled and not hadEnemies) then
                scanVisible(true)
            end
        end
    end

    function controller:IsActive()
        return running, conflict
    end

    function controller:RefreshNames()
        for _, plate in pairs(active) do updateNameText(plate) end
        for _, plate in pairs(friends) do updateNameText(plate) end
    end

    function controller:ApplyLayout()
        if not running then return end
        if InCombatLockdown() then
            driver:RegisterEvent("PLAYER_REGEN_ENABLED")
            return
        end
        if not next(pendingEliteRestores) and not next(pendingNativeRestores) then
            driver:UnregisterEvent("PLAYER_REGEN_ENABLED")
        end
        view = liveAppearance()
        refreshFriends()
        local layout = layoutSettings()
        for _, plate in pairs(active) do
            if available(plate) then
                plate.appearance = view
                updateSelected(plate, layout, true)
                alignLayers(plate)
                updateHealth(plate, curve, "prediction")
            end
        end
    end

    local rescanQueued = false
    local function queueFriendlyRescan()
        if rescanQueued or not settings.friendly then return end
        rescanQueued = true
        C_Timer.After(0, function()
            rescanQueued = false
            if not running or not settings.friendly then return end
            refreshFriends()
            scanVisible(true)
        end)
    end

    driver:SetScript("OnEvent", function(_, event, unit, ...)
        if event == "NAME_PLATE_UNIT_ADDED" then queue(unit)
        elseif event == "NAME_PLATE_UNIT_REMOVED" then
            if plainString(unit) then detach(unit) end
        elseif event == "PLAYER_TARGET_CHANGED" then
            for token, plate in pairs(friends) do
                if not pcall(selectFriendly, plate) then detach(token) end
            end
            local layout = layoutSettings()
            for _, plate in pairs(active) do
                -- Only the old and new targets can change size here.
                if updateSelected(plate, layout) then
                    updateHealth(plate, curve, "prediction")
                    color(plate)
                    soundDanger(plate)
                end
            end
            watchThreats()
        elseif event == "PLAYER_ENTERING_WORLD" then
            for token in pairs(active) do detach(token) end
            for token in pairs(friends) do detach(token) end
            pending = {}
            updateEliteAuraEvent()
            updateAbilities()
            scanVisible()
        elseif event == "ADDON_LOADED" then
            conflict = nameplateConflict()
            if conflict then stop() end
        elseif event == "PLAYER_REGEN_ENABLED" then
            driver:UnregisterEvent(event)
            for plate in pairs(pendingEliteRestores) do updateEliteIcon(plate) end
            for plate in pairs(pendingNativeRestores) do restoreNativeRegions(plate) end
            for _, plate in pairs(active) do
                if plate.nativeAuraRestorePending then restoreNativeAuras(plate, plate.nativeFrame.AurasFrame) end
            end
            controller:ApplyLayout()
            if running then scanVisible(true) end
        elseif event == "UI_SCALE_CHANGED" then
            controller:ApplyLayout()
        elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
            local friendly = plainString(unit) and friends[unit]
            if friendly then
                if not pcall(friendlyHealth, friendly, event) then detach(unit) end
                return
            end
            local plate = plainString(unit) and active[unit]
            if plate then
                local alive = plate.alive
                updateHealth(plate, curve, event)
                if plate.alive == false then hideCast(plate) end
                if plate.alive ~= alive then color(plate); watchThreats() end
            end
        elseif event == "UNIT_HEAL_PREDICTION" or event == "UNIT_ABSORB_AMOUNT_CHANGED" then
            local plate = activePlateForUnit(unit)
            if plate then updateHealth(plate, curve, "prediction") end
        elseif event == "RAID_TARGET_UPDATE" then
            queueEliteUpdate()
        elseif event == "CVAR_UPDATE" then
            local key = plainString(unit) and unit:lower()
            if key == "nameplateinfodisplay" then queueEliteUpdate() end
            if key == "nameplateshowonlynameforfriendlyplayerunits" or key == "nameplatestyle"
                or key == "nameplatesize" or key == "nameplatesimplifiedtypes" then queueFriendlyRescan() end
        elseif event == "UNIT_CLASSIFICATION_CHANGED" or event == "UNIT_AURA" then
            local plate = activePlateForUnit(unit)
            if plate then
                if event == "UNIT_CLASSIFICATION_CHANGED" then
                    local bar = nativeStatusBar(plate.nativeFrame)
                    if available(bar) then positionPlate(plate, bar, layoutSettings()) end
                end
                queueEliteUpdate(plate)
            end
        elseif castEvents[event] then
            local plate = activePlateForUnit(unit)
            if plate and not (plate.scopedInterrupts and plate.scopedInterrupts[event]) then
                handleCastEvent(plate, event, ...)
                color(plate)
                watchThreats()
            end
        elseif event == "UNIT_TARGET" or event == "UNIT_FLAGS"
            or event == "UNIT_THREAT_LIST_UPDATE" or event == "UNIT_THREAT_SITUATION_UPDATE" then
            local plate = activePlateForUnit(unit)
            if plate then
                color(plate)
            elseif event == "UNIT_THREAT_SITUATION_UPDATE" and plainString(unit) and unit == "player" then
                for _, visible in pairs(active) do color(visible) end
            end
            watchThreats()
        elseif event == "UNIT_NAME_UPDATE" or event == "UNIT_FACTION" or event == "UNIT_LEVEL" then
            if not plainString(unit) then return end
            local attackable = active[unit] and UnitCanAttack("player", unit)
            if not secret(attackable) and attackable and event ~= "UNIT_FACTION" then
                local plate = active[unit]
                updateName(plate)
                color(plate)
                watchThreats()
            elseif friends[unit] or active[unit] or unit:match("^nameplate%d+$") then
                queue(unit)
            end
        elseif not abilityRefreshPending then
            abilityRefreshPending = true
            C_Timer.After(0, function()
                abilityRefreshPending = false
                if not running then return end
                updateAbilities()
                refreshAll()
            end)
        end
    end)

    return controller
end
