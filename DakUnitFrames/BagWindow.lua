local _, addon = ...

local frames, skins = {}, {}
local styledFonts = setmetatable({}, { __mode = "k" })
local bankFonts = setmetatable({}, { __mode = "k" })
local bankHost, bankEvents
local watchedBanks = setmetatable({}, { __mode = "k" })
local bankDrags = setmetatable({}, { __mode = "k" })
local replacements = { "Bagnon", "Baganator", "BetterBags", "AdiBags", "ArkInventory", "Combuctor", "Sorted" }
local edge, bagGap, columnGap = 6, 8, 11
local anchorEvents, anchorQueued, anchorPending, anchorApplied, applyingAnchor

local function nativeBagsAvailable()
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        for _, name in ipairs(replacements) do
            if C_AddOns.IsAddOnLoaded(name) then return false end
        end
    end

    local elv = ElvUI and ElvUI[1]
    local bags = elv and elv.db and elv.db.bags
    local private = elv and elv.private and elv.private.bags
    return not (bags and bags.enable == true or private and private.enable == true)
end

local function snapBar()
    if not (addon.OptionEnabled("bagWindow") and nativeBagsAvailable() and addon.GetNativeBagBar) then return end
    local bar = addon.GetNativeBagBar()
    if bar and bar:GetParent() == UIParent then return bar end
end

function addon.IsBagWindowSnapped()
    return addon.OptionEnabled("bagWindowSnapToBar") and snapBar() ~= nil
end

local function barPosition(bar)
    if not bar then return end
    local right, top = bar:GetRight(), bar:GetTop()
    if not (right and top) then return end
    local scale = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return right * scale, top * scale
end

local function clamp(value, low, high)
    return math.max(low, math.min(value, high))
end

local function firstBagPosition(barRight, barTop, width, height)
    local screenWidth, screenHeight = UIParent:GetSize()
    local right = clamp(barRight, math.min(width + edge, screenWidth - edge), screenWidth - edge)
    local bottom = clamp(barTop + edge, edge, screenHeight - height - edge)
    return right, bottom
end

function addon.GetSnappedBagWindowGeometry(width, height)
    if not addon.OptionEnabled("bagWindowSnapToBar") then return end
    local right, top = barPosition(snapBar())
    if not right then return end
    local x, y = firstBagPosition(right, top, width, height)
    local centerX, centerY = UIParent:GetCenter()
    return x - width - centerX, y + height - centerY
end

local function placeBag(frame, bar, right, bottom, ratio)
    local x, y = right / ratio, bottom / ratio
    local point, relative, relativePoint, priorX, priorY = frame:GetPoint(1)
    if point == "BOTTOMRIGHT" and relative == bar and relativePoint == "TOPRIGHT"
        and math.abs(x - (priorX or 0)) < .1 and math.abs(y - (priorY or 0)) < .1 then return end
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", x, y)
end

local function bagsAreAttached(bags, bar)
    if anchorApplied then return true end
    for _, frame in ipairs(bags) do
        if frames[frame] and frame:IsShown() and not frame:IsForbidden() then
            local point, relative, relativePoint = frame:GetPoint(1)
            if point == "BOTTOMRIGHT" and relative == bar and relativePoint == "TOPRIGHT" then return true end
        end
    end
    return false
end

function addon.ApplyBagWindowAnchor()
    if applyingAnchor then return end
    local bar = snapBar()
    if not bar then
        anchorApplied = false
        return
    end
    if InCombatLockdown() then
        anchorPending = true
        return
    end
    anchorPending = false
    local manager = ContainerFrameSettingsManager
    if not manager or not manager.GetBagsShown then return end
    local bags = manager:GetBagsShown()
    if not addon.OptionEnabled("bagWindowSnapToBar") then
        if UpdateContainerFrameAnchors and bagsAreAttached(bags, bar) then
            anchorApplied = false
            UpdateContainerFrameAnchors()
        end
        return
    end

    local right, top = barPosition(bar)
    if not right then return end
    local screenWidth, screenHeight = UIParent:GetSize()
    local baseScale = UIParent:GetEffectiveScale()
    local columnRight, columnBottom, nextBottom, leftmost, rightmost, previous
    applyingAnchor = true
    for _, frame in ipairs(bags) do
        if frames[frame] and frame:IsShown() and not frame:IsForbidden() then
            local ratio = frame:GetEffectiveScale() / baseScale
            local width, height = frame:GetWidth() * ratio, frame:GetHeight() * ratio
            if not previous then
                columnRight, columnBottom = firstBagPosition(right, top, width, height)
                nextBottom = columnBottom
                leftmost, rightmost = columnRight - width, columnRight
            elseif previous:IsCombinedBagContainer() or nextBottom + height > screenHeight - edge then
                local left = leftmost - columnGap - width
                local rightOfGroup = rightmost + columnGap + width
                if left >= edge or rightOfGroup > screenWidth - edge then
                    columnRight = math.max(edge + width, leftmost - columnGap)
                else
                    columnRight = rightOfGroup
                end
                nextBottom = math.min(columnBottom, math.max(edge, screenHeight - height - edge))
            end
            leftmost, rightmost = math.min(leftmost, columnRight - width), math.max(rightmost, columnRight)
            placeBag(frame, bar, columnRight - right, nextBottom - top, ratio)
            nextBottom, previous = nextBottom + height + bagGap, frame
        end
    end
    anchorApplied = previous ~= nil
    applyingAnchor = false
end

local function requestAnchor()
    if applyingAnchor or anchorQueued then return end
    if not (anchorApplied or addon.OptionEnabled("bagWindowSnapToBar")) then return end
    if not C_Timer or not C_Timer.After then addon.ApplyBagWindowAnchor(); return end
    anchorQueued = true
    C_Timer.After(0, function()
        anchorQueued = false
        addon.ApplyBagWindowAnchor()
    end)
end

local function watchAnchors()
    local bar = snapBar()
    if not bar or anchorEvents then return end
    anchorEvents = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_REGEN_ENABLED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
        anchorEvents:RegisterEvent(event)
    end
    anchorEvents:SetScript("OnEvent", function(_, event)
        if event ~= "PLAYER_REGEN_ENABLED" or anchorPending then requestAnchor() end
    end)
    bar:HookScript("OnSizeChanged", requestAnchor)
    if hooksecurefunc then
        hooksecurefunc(bar, "SetPoint", requestAnchor)
        if UpdateContainerFrameAnchors then hooksecurefunc("UpdateContainerFrameAnchors", requestAnchor) end
    end
end

local function addChrome(frame, parts, title)
    local background = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
    background:SetPoint("TOPLEFT", frame)
    background:SetPoint("BOTTOMRIGHT", frame)

    local header = frame:CreateTexture(nil, "BACKGROUND", nil, -5)
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
    header:SetHeight(22)

    local divider = frame:CreateTexture(nil, "BACKGROUND", nil, -4)
    divider:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 3, 0)
    divider:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", -3, 0)
    divider:SetHeight(1)
    divider:SetColorTexture(1, .81, .26, .73)

    local art = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = frame:CreateTexture(nil, "BACKGROUND", nil, -4)
        if side == "TOP" or side == "BOTTOM" then
            edge:SetPoint(side .. "LEFT", background, side .. "LEFT")
            edge:SetPoint(side .. "RIGHT", background, side .. "RIGHT")
            edge:SetHeight(1)
        else
            edge:SetPoint("TOP" .. side, background, "TOP" .. side)
            edge:SetPoint("BOTTOM" .. side, background, "BOTTOM" .. side)
            edge:SetWidth(1)
        end
        art[#art + 1] = edge
    end

    -- Only replace window chrome. Item slots, controls and tooltips stay native.
    local original = {}
    for _, part in pairs(parts or { frame.Bg, frame.NineSlice }) do
        if part.GetAlpha and part.SetAlpha and not (part.IsForbidden and part:IsForbidden()) then
            local alpha = part:GetAlpha()
            if type(alpha) == "number" and not (issecretvalue and issecretvalue(alpha)) then
                original[part] = alpha
            end
        end
    end

    title = title or (frame.TitleContainer and frame.TitleContainer.TitleText)
    return {
        background = background,
        header = header,
        divider = divider,
        art = art,
        original = original,
        title = title,
        titleColor = title and { title:GetTextColor() },
    }
end

local function restoreFonts(regions)
    if not addon.ApplyNativeUIFont then return end
    for region in pairs(regions) do
        addon.ApplyNativeUIFont(region, false)
        regions[region] = nil
    end
end

local function styleBagFonts(frame)
    local apply = addon.ApplyNativeUIFont
    if not apply then return end
    local function style(region)
        if not region then return end
        apply(region, true)
        styledFonts[region] = true
    end
    style(frame.TitleContainer and frame.TitleContainer.TitleText)
    local search = BagItemSearchBox
    if search and search.GetParent and search:GetParent() == frame then
        style(search)
        style(search.Instructions)
    end
    if type(frame.Items) == "table" then
        for _, button in ipairs(frame.Items) do style(button.Count) end
    end
end

local function applySkin(frame, enabled, parts, title)
    if frame.IsForbidden and frame:IsForbidden() then return end
    local skin = skins[frame]
    if not skin then
        if not enabled then return end
        skin = addChrome(frame, parts, title)
        skins[frame] = skin
    end

    local opacity = addon.OptionValue and tonumber(addon.OptionValue("bagWindowOpacity")) or 96
    opacity = math.max(0, math.min(100, opacity)) / 100
    local goldTitle = enabled and addon.OptionEnabled("bagWindowGoldTitle")
    skin.background:SetColorTexture(.066667, .094118, .133333, opacity)
    skin.header:SetColorTexture(.101, .141, .190, opacity)
    skin.background:SetShown(enabled)
    skin.header:SetShown(enabled)
    skin.divider:SetShown(goldTitle)
    local r, g, b = .37, .49, .63
    if addon.OptionEnabled("bagWindowGoldBorder") then r, g, b = .74, .57, .29 end
    for _, edge in ipairs(skin.art) do
        edge:SetColorTexture(r, g, b, .92)
        edge:SetShown(enabled)
    end
    for part, alpha in pairs(skin.original) do part:SetAlpha(enabled and 0 or alpha) end

    if skin.title then
        if goldTitle then
            skin.title:SetTextColor(1, .81, .26)
        else
            skin.title:SetTextColor(unpack(skin.titleColor))
        end
    end
end

local function available(region)
    return region and not (region.IsForbidden and region:IsForbidden())
end

local function styleBankFonts(frame)
    local apply = addon.ApplyNativeUIFont
    if not apply then return end
    local function style(region)
        if available(region) and not bankFonts[region] then
            apply(region, true)
            bankFonts[region] = true
        end
    end
    local function button(control)
        if control and control.GetFontString then style(control:GetFontString()) end
    end
    local function money(display)
        if not display then return end
        button(display.GoldButton)
        button(display.SilverButton)
        button(display.CopperButton)
    end

    style(frame.TitleContainer and frame.TitleContainer.TitleText)
    style(BankFrameTitleText)
    style(frame.BagCost)
    style(frame.BagText)
    local panel = available(frame.BankPanel) and frame.BankPanel
    local search = (panel and panel.BankItemSearchBox) or frame.BankItemSearchBox or BankItemSearchBox
    style(search)
    style(search and search.Instructions)
    if frame.TabSystem and frame.GetTabSet and frame.GetTabButton then
        for _, tabID in ipairs(frame:GetTabSet()) do button(frame:GetTabButton(tabID)) end
    end
    if panel then
        -- 1.60.2 moved the labels inside the panel and added page controls.
        style(panel.BagCost)
        style(panel.BagText)
        style(panel.PageText)
        local grid = panel.PaginatedContainerGrid
        if available(grid) then style(grid.PagingControls and grid.PagingControls.PageText) end
        style(panel.Header and panel.Header.Text)
        button(panel.PurchaseButton)
        money(panel.MoneyDisplay)
        if panel.MoneyFrame then
            button(panel.MoneyFrame.DepositButton)
            button(panel.MoneyFrame.WithdrawButton)
            money(panel.MoneyFrame.MoneyDisplay)
        end
        for _, prompt in pairs(panel.Prompts or {}) do
            style(prompt.Title)
            style(prompt.PromptText)
            if prompt.TabCostFrame then
                style(prompt.TabCostFrame.TabCost)
                button(prompt.TabCostFrame.PurchaseButton)
                money(prompt.TabCostFrame.MoneyDisplay)
            end
        end
        if (panel.itemButtonPool or available(grid)) and panel.EnumerateValidItems then
            for itemButton in panel:EnumerateValidItems() do
                if available(itemButton) then style(itemButton.Count) end
            end
        end
    end
end

local function watchBankItems(frame, panel)
    if not (hooksecurefunc and panel) then return end
    local grid = panel.PaginatedContainerGrid
    local host, method
    if available(grid) then
        -- Grid_OnShow caches OnPagedFramesUpdate. Hook the actual page rebuild
        -- so enabling the skin while the bank is already open works too.
        if grid.DisplayViewsForCurrentPage then host, method = grid, "DisplayViewsForCurrentPage"
        elseif grid.OnPagedFramesUpdate then host, method = grid, "OnPagedFramesUpdate" end
    elseif panel.GenerateItemSlotsForSelectedTab then
        host, method = panel, "GenerateItemSlotsForSelectedTab"
    end
    if not host or watchedBanks[host] then return end
    watchedBanks[host] = true
    hooksecurefunc(host, method, function()
        if bankHost ~= frame or not available(frame) or not frame:IsShown() then return end
        if InCombatLockdown() then
            bankEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
            return
        end
        if frame.BankPanel == panel and available(panel) and panel.PaginatedContainerGrid == grid then
            styleBankFonts(frame)
        end
    end)
end

function addon.OwnsNativeBankWindow()
    return addon.OptionEnabled("bankWindow") and nativeBagsAvailable()
end

function addon.GetNativeBankWindow()
    local frame = addon.OwnsNativeBankWindow() and BankFrame
    if frame and not (frame.IsForbidden and frame:IsForbidden()) then return frame end
end

function addon.RefreshBankWindow()
    local active = addon.OptionEnabled("bankWindow")
    if not bankEvents then
        if not active then return end
        -- A reload during combat still needs a listener to finish setup afterwards.
        bankEvents = CreateFrame("Frame")
        bankEvents:SetScript("OnEvent", addon.RefreshBankWindow)
    end
    if InCombatLockdown() then
        bankEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    bankEvents:UnregisterEvent("PLAYER_REGEN_ENABLED")
    if active then bankEvents:RegisterEvent("ADDON_LOADED")
    else bankEvents:UnregisterEvent("ADDON_LOADED") end

    local frame = addon.GetNativeBankWindow()
    if bankHost and bankHost ~= frame then
        local drag = bankDrags[bankHost]
        if drag then drag(false) end
        applySkin(bankHost, false)
        restoreFonts(bankFonts)
        bankHost = nil
    end
    if not frame then return end
    local drag = bankDrags[frame]
    if not drag and addon.CreateNativeWindowTitleDrag then
        drag = addon.CreateNativeWindowTitleDrag(frame, "bank")
        bankDrags[frame] = drag
        if drag then drag(true) end
    elseif drag and bankHost ~= frame then
        drag(true)
    end
    bankHost = frame
    if not watchedBanks[frame] then
        watchedBanks[frame] = true
        frame:HookScript("OnShow", addon.RefreshBankWindow)
    end
    local panel = available(frame.BankPanel) and frame.BankPanel
    watchBankItems(frame, panel)
    if frame:IsShown() then
        applySkin(frame, true, {
            frame.Bg, frame.Background, frame.NineSlice, frame.TopTileStreaks, frame.PortraitContainer,
            panel and panel.NineSlice, panel and panel.EdgeShadows,
        }, frame.TitleContainer and frame.TitleContainer.TitleText or BankFrameTitleText)
        styleBankFonts(frame)
    end
end

addon.InitializeBankWindow = addon.RefreshBankWindow

local function onShow(frame)
    local enabled = addon.OptionEnabled("bagWindow") and nativeBagsAvailable()
    applySkin(frame, enabled)
    if enabled then styleBagFonts(frame) end
    if anchorEvents then requestAnchor() end
end

local function watchBag(frame)
    if not frame or frames[frame] or frame:IsForbidden() then return end
    frames[frame] = true
    frame:HookScript("OnShow", onShow)
    frame:HookScript("OnHide", function() if anchorEvents then requestAnchor() end end)
    frame:HookScript("OnSizeChanged", function() if anchorEvents then requestAnchor() end end)
    if hooksecurefunc and frame.UpdateItemSlots then
        hooksecurefunc(frame, "UpdateItemSlots", function(host)
            if not InCombatLockdown() and addon.OptionEnabled("bagWindow") and nativeBagsAvailable() then
                styleBagFonts(host)
            end
        end)
    end
end

function addon.RefreshBagWindow()
    local enabled = addon.OptionEnabled("bagWindow") and nativeBagsAvailable()
    if enabled then
        watchBag(ContainerFrameCombinedBags)
        -- All individual frames are listed in Forever's ContainerFrame.xml.
        for index = 1, math.max(7, NUM_CONTAINER_FRAMES or 0) do
            watchBag(_G["ContainerFrame" .. index])
        end
        watchAnchors()
    end
    for frame in pairs(frames) do
        if skins[frame] or frame:IsShown() then
            applySkin(frame, enabled)
            if enabled then styleBagFonts(frame) end
        end
    end
    if not enabled then restoreFonts(styledFonts) end
    if anchorEvents then addon.ApplyBagWindowAnchor() end
    if addon.OptionEnabled("bankWindow") or bankHost then addon.RefreshBankWindow() end
    return enabled and next(frames) ~= nil or false
end

addon.InitializeBagWindow = addon.RefreshBagWindow
