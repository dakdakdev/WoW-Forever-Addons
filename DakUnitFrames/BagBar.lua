local _, addon = ...

local skin, events

local function usable(region)
    local kind = type(region)
    return (kind == "table" or kind == "userdata") and not (region.IsForbidden and region:IsForbidden())
end

local function publicNumber(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
end

local function option(key, fallback)
    local value = addon.OptionValue and addon.OptionValue(key)
    if value == nil then return fallback end
    return value
end

local function bagBarConflict(bar, backpack)
    if backpack:GetParent() ~= bar then return true end
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        if C_AddOns.IsAddOnLoaded("Dominos") then return true end
        if C_AddOns.IsAddOnLoaded("Bartender4") then
            local module = Bartender4 and Bartender4.GetModule and Bartender4:GetModule("BagBar", true)
            if not module or not module.IsEnabled or module:IsEnabled() then return true end
        end
    end

    local elv = type(ElvUI) == "table" and ElvUI[1]
    local bags = elv and elv.db and elv.db.bags
    return bags and bags.bagBar and bags.bagBar.enable == true
end

function addon.GetNativeBagBar()
    local bar, backpack = BagsBar, MainMenuBarBackpackButton
    if not usable(bar) or not usable(backpack) then return end
    if bagBarConflict(bar, backpack) then return end
    return bar, backpack
end

local function createBorder(bar, backdrop)
    local edges = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = bar:CreateTexture(nil, "BACKGROUND", nil, -1)
        edge:SetColorTexture(.81, .64, .31, .9)
        if side == "TOP" or side == "BOTTOM" then
            edge:SetPoint(side .. "LEFT", backdrop, side .. "LEFT")
            edge:SetPoint(side .. "RIGHT", backdrop, side .. "RIGHT")
            edge:SetHeight(1)
        else
            edge:SetPoint("TOP" .. side, backdrop, "TOP" .. side)
            edge:SetPoint("BOTTOM" .. side, backdrop, "BOTTOM" .. side)
            edge:SetWidth(1)
        end
        edges[#edges + 1] = edge
    end
    return edges
end

local function createSlotBadge(backpack)
    local badge = CreateFrame("Frame", nil, backpack)
    badge:EnableMouse(false)
    badge:SetSize(23, 13)
    badge:SetPoint("BOTTOMRIGHT", backpack, "BOTTOMRIGHT", -2, 2)
    badge:SetFrameLevel(backpack:GetFrameLevel() + 2)
    badge.ignoreInLayout = true

    local background = badge:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(.035, .046, .069, .94)

    badge.count = addon.NewUIFontString(badge, "OVERLAY", "GameFontNormalSmall")
    badge.count:SetPoint("CENTER", badge, "CENTER", 0, 0)
    badge.count:SetTextColor(.93, .90, .84)
    badge:Hide()
    return badge
end

local function updateSlots()
    if not (skin and skin.active and option("bagBarFreeSlots", false)) then return end
    local count = C_Container and C_Container.CalculateTotalNumberOfFreeBagSlots and
        C_Container.CalculateTotalNumberOfFreeBagSlots()
    if not publicNumber(count) then
        skin.badge:Hide()
        if skin.nativeCount then skin.nativeCount:SetAlpha(skin.countAlpha) end
        return
    end

    if skin.nativeCount then skin.nativeCount:SetAlpha(0) end
    local label = skin.badge.count
    label:SetText(count)
    if option("bagBarLowSpaceColor", false) and count <= 3 then
        label:SetTextColor(1, .59, .31)
    else
        label:SetTextColor(.93, .90, .84)
    end
    skin.badge:Show()
end

local function setSlotTracking(enabled)
    if enabled then
        events:RegisterEvent("BAG_UPDATE_DELAYED")
    else
        events:UnregisterEvent("BAG_UPDATE_DELAYED")
    end
end

local function mute(region)
    if not (usable(region) and region.GetAlpha and region.SetAlpha) then return end
    local alpha = region:GetAlpha()
    if not publicNumber(alpha) then return end
    if skin.muted[region] == nil or alpha ~= 0 then skin.muted[region] = alpha end
    if alpha ~= 0 then region:SetAlpha(0) end
end

local function tintHighlight(texture)
    if not (usable(texture) and texture.GetDesaturation and texture.SetDesaturation
        and texture.GetVertexColor and texture.SetVertexColor) then return end
    local r, g, b, a = texture:GetVertexColor()
    local saturation = texture:GetDesaturation()
    if not (publicNumber(r) and publicNumber(g) and publicNumber(b) and publicNumber(a)
        and publicNumber(saturation)) then return end
    if not skin.highlights[texture] then
        skin.highlights[texture] = {r, g, b, a, saturation}
    end
    -- Follow the native hover and open-bag states with the same cool palette.
    texture:SetDesaturation(1)
    texture:SetVertexColor(.65, .80, 1, a)
end

local function styleDividers(bar)
    for _, pool in pairs({bar.HorizontalDividersPool, bar.VerticalDividersPool}) do
        if pool.EnumerateActive then
            for divider in pool:EnumerateActive() do mute(divider) end
        end
    end
end

local function styleButtons(bar)
    local manager = MainMenuBarBagManager
    if not (manager and manager.EnumerateBagButtons) then return end
    local opacity = tonumber(option("buttonBarBorderOpacity", .82)) or .82
    local gold = option("buttonBarGoldBorder", false)
    for _, button in manager:EnumerateBagButtons() do
        if usable(button) and button.CreateTexture then
            local parent = button:GetParent()
            if parent == bar or (parent == BagSlotCluster and parent and parent:GetParent() == bar) then
                local chrome = skin.buttons[button] or addon.CreateSquareButtonChrome(button)
                skin.buttons[button] = chrome
                addon.ApplySquareButtonChrome(chrome, math.min(1, math.max(0, opacity)), gold)
                mute(button:GetNormalTexture())
                mute(button:GetPushedTexture())
                tintHighlight(button:GetHighlightTexture())
                tintHighlight(button.SlotHighlightTexture)
            end
        end
    end
end

local function restore()
    if not (skin and skin.active) then return end
    skin.active = false
    skin.backdrop:Hide()
    for _, edge in ipairs(skin.edges) do edge:Hide() end
    for _, chrome in pairs(skin.buttons) do addon.ApplySquareButtonChrome(chrome) end
    for region, alpha in pairs(skin.muted) do
        if usable(region) then
            local current = region:GetAlpha()
            if publicNumber(current) and current == 0 then region:SetAlpha(alpha) end
        end
    end
    for texture, original in pairs(skin.highlights) do
        if usable(texture) then
            local r, g, b, a = texture:GetVertexColor()
            if publicNumber(r) and publicNumber(g) and publicNumber(b) and publicNumber(a)
                and math.abs(r - .65) < .01 and math.abs(g - .80) < .01 and b == 1 then
                texture:SetVertexColor(original[1], original[2], original[3], a)
            end
            local saturation = texture:GetDesaturation()
            if publicNumber(saturation) and saturation == 1 then texture:SetDesaturation(original[5]) end
        end
    end
    skin.muted, skin.highlights = {}, {}
    setSlotTracking(false)
    skin.badge:Hide()
    if skin.nativeCount then skin.nativeCount:SetAlpha(skin.countAlpha) end
end

local function createSkin(bar, backpack)
    local backdrop = bar:CreateTexture(nil, "BACKGROUND", nil, -2)
    backdrop:SetAllPoints(bar)
    local count = backpack.FreeSlots
    if hooksecurefunc and bar.UpdateDividers then
        hooksecurefunc(bar, "UpdateDividers", function(owner)
            if not (skin and skin.active and skin.bar == owner) then return end
            if InCombatLockdown() then events:RegisterEvent("PLAYER_REGEN_ENABLED")
            else styleDividers(owner) end
        end)
    end
    return {
        bar = bar,
        backdrop = backdrop,
        edges = createBorder(bar, backdrop),
        nativeCount = count,
        countAlpha = count and count:GetAlpha(),
        badge = createSlotBadge(backpack),
        buttons = {},
        muted = {},
        highlights = {},
    }
end

function addon.RefreshBagBar()
    local requested = addon.OptionEnabled("bagBar")
    if not events then
        if not requested then return end
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", function(_, event, name)
            if event == "BAG_UPDATE_DELAYED" then
                updateSlots()
            elseif event ~= "ADDON_LOADED" or name == "Blizzard_MainMenuBarBagButtons"
                or name == "ElvUI" or name == "Bartender4" or name == "Dominos" then
                addon.RefreshBagBar()
            end
        end)
    end
    if InCombatLockdown() then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    events:UnregisterEvent("PLAYER_REGEN_ENABLED")
    if requested then
        events:RegisterEvent("ADDON_LOADED")
        events:RegisterEvent("PLAYER_ENTERING_WORLD")
    else
        events:UnregisterEvent("ADDON_LOADED")
        events:UnregisterEvent("PLAYER_ENTERING_WORLD")
    end
    local bar, backpack
    if requested then bar, backpack = addon.GetNativeBagBar() end
    if skin and skin.bar ~= bar then restore() end
    if not bar then return end
    if not skin or skin.bar ~= bar then skin = createSkin(bar, backpack) end

    -- Keep the buttons and their state scripts in the native bags system.
    skin.active = true
    local opacity = tonumber(option("bagBarPanelOpacity", 92)) or 92
    opacity = math.max(0, math.min(100, opacity)) / 100
    skin.backdrop:SetColorTexture(.066667, .094118, .133333, opacity)
    skin.backdrop:Show()
    local showEdge = option("bagBarBorder", false)
    for _, edge in ipairs(skin.edges) do edge:SetShown(showEdge) end
    mute(bar.BorderArt)
    styleDividers(bar)
    styleButtons(bar)
    local showSlots = option("bagBarFreeSlots", false)
    setSlotTracking(showSlots)
    if showSlots then
        updateSlots()
    else
        skin.badge:Hide()
        if skin.nativeCount then skin.nativeCount:SetAlpha(skin.countAlpha) end
    end
end

function addon.InitializeBagBar()
    addon.RefreshBagBar()
    return skin and skin.active or false
end
