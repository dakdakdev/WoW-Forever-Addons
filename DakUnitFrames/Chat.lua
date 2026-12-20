local _, addon = ...
local navy = { .066667, .094118, .133333 }
local inset = { .036, .052, .074 }
local slate = { .32, .40, .50 }
local gold = { 1, .81, .26 }
local selectedTabFill = { .14, .19, .26 }
local selectedTabAccent = { .58, .73, .91 }
local inactiveTabText = { .80, .86, .93 }
local trayPadding, buttonGap, maximumButtonSize = 3, 2, 24
local edgePadding, sideGap, minimumOutsideButtonSize = 2, 3, 14
local skins = setmetatable({}, { __mode = 'k' })
local events, hooked, queued, combatPending, conflictNotified
local strip, stripHost, alertOwner
local changed = setmetatable({}, { __mode = 'k' })
local looseFonts = setmetatable({}, { __mode = 'k' })
local watchedButtons = setmetatable({}, { __mode = 'k' })
local watchedHosts = setmetatable({}, { __mode = 'k' })
local refresh, requestRefresh
local noticeFilterOwner, noticePatterns
local routineNotices = {
 'ERR_JOINED_GROUP_S', 'ERR_LEFT_GROUP_S', 'ERR_RAID_MEMBER_ADDED_S', 'ERR_RAID_MEMBER_REMOVED_S',
 'ERR_FRIEND_ONLINE_SS', 'ERR_FRIEND_OFFLINE_S',
}

local dockButtons = {
 { 'ChatFrameMenuButton', true }, { 'ChatFrameChannelButton', true },
 { 'ChatFrameToggleVoiceMuteButton', true }, { 'ChatFrameToggleVoiceDeafenButton', true },
 { 'TextToSpeechButtonFrame', false, 'Button' }, { 'QuickJoinToastButton', false },
}
local trimParts = { 'Background', 'TopLeftTexture', 'BottomLeftTexture', 'TopRightTexture',
 'BottomRightTexture', 'LeftTexture', 'RightTexture', 'BottomTexture', 'TopTexture' }

local function enabled()
 return addon.OptionEnabled and addon.OptionEnabled('chat')
end

local function option(key, fallback)
 if addon.OptionValue then
  local value = addon.OptionValue(key)
  if value ~= nil then return value end
 end
 return fallback
end

local function accessible(widget)
 return widget and not (widget.IsForbidden and widget:IsForbidden())
end

local function number(value)
 return not (issecretvalue and issecretvalue(value)) and type(value) == 'number'
end

local function buttonShown(button, childKey)
 if not (accessible(button) and button.IsShown and button:IsShown()) then return false end
 -- The speech container can stay shown while its actual control is hidden.
 local child = childKey and button[childKey]
 return not child or (accessible(child) and child.IsShown and child:IsShown())
end

local function foreignChatActive()
 local elv = ElvUI and ElvUI[1]
 local chat = elv and elv.private and elv.private.chat
 return type(chat) == 'table' and chat.enable == true
end

local function withoutNoticeColors(text)
 return (text:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''))
end

local function noticePattern(template)
 template = withoutNoticeColors(template)
 local parts = { '^' }
 local offset = 1
 while true do
  local first, last = template:find('%%[%d$]*s', offset)
  local literal = template:sub(offset, first and first - 1 or #template)
  parts[#parts+1] = literal:gsub('(%p)', '%%%1')
  if not first then break end
  parts[#parts+1] = '.-'
  offset = last + 1
 end
 parts[#parts+1] = '$'
 return table.concat(parts)
end

local function softenNotice(frame, _, message, ...)
 if not enabled() or not accessible(frame) or frame.privateMessageList
    or (issecretvalue and issecretvalue(message)) or type(message) ~= 'string' then return end
 -- Blizzard matches the original roster text when it groups battleground notices.
 if IsInInstance then
  local _, instanceType = IsInInstance()
  if instanceType == 'pvp' then return end
 end
 -- Keep player links intact, while replacing any inline colors on the notice.
 local content = withoutNoticeColors(message)
 for _,pattern in ipairs(noticePatterns) do
  if content:match(pattern) then return false, '|cff9ba8b8' .. content .. '|r', ... end
 end
end

local function updateRoutineNotices(active)
 local owner = active and ChatFrameUtil or nil
 if owner == noticeFilterOwner then return end
 if noticeFilterOwner then
  noticeFilterOwner.RemoveMessageEventFilter('CHAT_MSG_SYSTEM', softenNotice)
  noticeFilterOwner = nil
 end
 if not (owner and owner.AddMessageEventFilter and owner.RemoveMessageEventFilter) then return end
 noticePatterns = {}
 for _,key in ipairs(routineNotices) do
  local template = _G[key]
  if type(template) == 'string' and template ~= '' then
   noticePatterns[#noticePatterns+1] = noticePattern(template)
  end
 end
 owner.AddMessageEventFilter('CHAT_MSG_SYSTEM', softenNotice)
 noticeFilterOwner = owner
end

local speechOwner
local speechEvents = { 'CHAT_MSG_MONSTER_SAY', 'CHAT_MSG_MONSTER_YELL' }
local function softenSpeech(frame, _, message, ...)
 -- Keep dungeon, battleground and combat calls at their original emphasis.
 if not enabled() or not option('chatQuietNPC', false) or not accessible(frame) or frame.privateMessageList
    or InCombatLockdown() or (IsInInstance and IsInInstance())
    or (issecretvalue and issecretvalue(message)) or type(message) ~= 'string' then return end
 return false, '|cffb4bfcd' .. withoutNoticeColors(message) .. '|r', ...
end

local function updateSpeech(active)
 local owner = active and option('chatQuietNPC', false) and ChatFrameUtil or nil
 if owner == speechOwner then return end
 if speechOwner then
  for _,event in ipairs(speechEvents) do speechOwner.RemoveMessageEventFilter(event, softenSpeech) end
  speechOwner = nil
 end
 if not (owner and owner.AddMessageEventFilter and owner.RemoveMessageEventFilter) then return end
 for _,event in ipairs(speechEvents) do owner.AddMessageEventFilter(event, softenSpeech) end
 speechOwner = owner
end

local function paint(texture, color, alpha)
 texture:SetColorTexture(color[1], color[2], color[3], alpha)
end

local function makeEdge(parent, anchor, point)
 local line = parent:CreateTexture(nil, 'BORDER', nil, 4)
 if point == 'TOP' or point == 'BOTTOM' then
  line:SetPoint(point .. 'LEFT', anchor, point .. 'LEFT', 0, 0)
  line:SetPoint(point .. 'RIGHT', anchor, point .. 'RIGHT', 0, 0)
  line:SetHeight(1)
 else
  line:SetPoint('TOP' .. point, anchor, 'TOP' .. point, 0, 0)
  line:SetPoint('BOTTOM' .. point, anchor, 'BOTTOM' .. point, 0, 0)
  line:SetWidth(1)
 end
 return line
end

local function readPoints(widget)
 local points = {}
 for index = 1, widget:GetNumPoints() do points[index] = { widget:GetPoint(index) } end
 return points
end

local function remember(widget)
 if not accessible(widget) or not (widget.GetNumPoints and widget.GetPoint and widget.ClearAllPoints and widget.GetParent) then return end
 local original = changed[widget]
 if not original then
  original = { points = readPoints(widget), parent = widget:GetParent() }
  changed[widget] = original
 end
 return original
end

local function anchor(widget, original, point, relative, relativePoint, x, y)
 local side, frame, relativeSide, offsetX, offsetY = widget:GetPoint(1)
 if widget:GetNumPoints() == 1 and side == point and frame == relative and relativeSide == relativePoint
    and offsetX == x and offsetY == y then return end
 widget:ClearAllPoints()
 widget:SetPoint(point, relative, relativePoint, x, y)
 original.lastAnchor = relative
end

local function restore(widget, original)
 if not accessible(widget) then return end
 if original.reparented and widget:GetParent() == strip then widget:SetParent(original.parent) end
 if original.scale and widget:GetScale() == original.lastScale then widget:SetScale(original.scale) end
 if original.strata and widget:GetFrameStrata() == original.lastStrata then widget:SetFrameStrata(original.strata) end
 if original.level and widget:GetFrameLevel() == original.lastLevel then widget:SetFrameLevel(original.level) end
 if original.alpha and widget:GetAlpha() == original.lastAlpha then widget:SetAlpha(original.alpha) end
 local _, relative = widget:GetPoint(1)
 if relative == original.lastAnchor then
  widget:ClearAllPoints()
  for _,point in ipairs(original.points) do widget:SetPoint(unpack(point)) end
 end
end

local function releaseStrip()
 if not strip then return end
 local wasPlaced = stripHost ~= nil
 for widget,original in pairs(changed) do
  restore(widget, original)
  changed[widget] = nil
 end
 if addon.UnbindLayoutLayer then addon.UnbindLayoutLayer(strip) end
 strip:Hide()
 stripHost = nil
 if wasPlaced and ChatAlertFrame and ChatAlertFrame.UpdateAnchors then ChatAlertFrame:UpdateAnchors() end
end

local function createStrip()
 local frame = CreateFrame('Frame', nil, UIParent)
 local background = frame:CreateTexture(nil, 'BACKGROUND')
 background:SetAllPoints(frame)
 paint(background, inset, .92)
 for _,point in ipairs({ 'TOP', 'BOTTOM', 'LEFT', 'RIGHT' }) do
  local edge = makeEdge(frame, background, point)
  paint(edge, slate, .75)
 end
 return frame
end

local function placeButton(button, takeParent, y, size)
 if not accessible(button) or not (button.GetSize and button.GetScale and button.SetScale and button.GetEffectiveScale) then return false end
 local primary = DEFAULT_CHAT_FRAME or ChatFrame1
 local parent = button:GetParent()
 if parent ~= strip and parent ~= UIParent and not (primary and parent == primary.buttonFrame) then return false end
 local width, height = button:GetSize()
 if not (number(width) and number(height) and width > 0 and height > 0) then return false end
 local original = remember(button)
 if not original then return false end
 original.scale = original.scale or button:GetScale()
 if takeParent and parent ~= strip then
  button:SetParent(strip)
  original.reparented = true
 end
 if button.GetFrameStrata and button.SetFrameStrata then
  original.strata = original.strata or button:GetFrameStrata()
  local strata = strip:GetFrameStrata()
  if button:GetFrameStrata() ~= strata then button:SetFrameStrata(strata) end
  original.lastStrata = button:GetFrameStrata()
 end
 if button.GetFrameLevel and button.SetFrameLevel then
  original.level = original.level or button:GetFrameLevel()
  local level = strip:GetFrameLevel() + 2
  if button:GetFrameLevel() ~= level then button:SetFrameLevel(level) end
  original.lastLevel = button:GetFrameLevel()
 end
 local scale = size / math.max(width, height)
 if button:GetScale() ~= scale then button:SetScale(scale) end
 original.lastScale = button:GetScale()
 if button.GetAlpha and button.SetAlpha then
  original.alpha = original.alpha or button:GetAlpha()
  if button:GetAlpha() ~= 1 then button:SetAlpha(1) end
  original.lastAlpha = 1
 end
 local ratio = button:GetEffectiveScale() / strip:GetEffectiveScale()
 if ratio <= 0 then return false end
 anchor(button, original, 'CENTER', strip, 'TOP', 0, -(y + size / 2) / ratio)
 return true
end

local function watchHost(frame)
 if watchedHosts[frame] then return end
 watchedHosts[frame] = true
 if frame.HookScript then frame:HookScript('OnSizeChanged', requestRefresh) end
 if hooksecurefunc then
  for _,method in ipairs({ 'SetPoint', 'SetScale' }) do
   if type(frame[method]) == 'function' then hooksecurefunc(frame, method, requestRefresh) end
  end
 end
end

local function updateStrip()
 local gamepad = InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
 local dock = GENERAL_CHAT_DOCK
 local primary = dock and dock.primary or DEFAULT_CHAT_FRAME or ChatFrame1
 local selected = dock and FCFDock_GetSelectedWindow and FCFDock_GetSelectedWindow(dock) or primary
 if not (option('chatCompactControls', true) and not gamepad and accessible(selected) and selected.IsVisible
    and selected:IsVisible() and selected.GetParent and selected:GetParent() == UIParent) then
  releaseStrip()
  return
 end
 watchHost(selected)
 local visual = accessible(selected.Background) and selected.Background
 local left, top
 if visual and visual.GetLeft and visual.GetTop then left, top = visual:GetLeft(), visual:GetTop() end
 if not (number(left) and number(top)) then
  visual = selected
  left, top = selected:GetLeft(), selected:GetTop()
 end
 local parentScale = UIParent:GetEffectiveScale()
 local visualScale = visual.GetEffectiveScale and visual:GetEffectiveScale() or selected:GetEffectiveScale()
 if not (number(left) and number(top) and number(visualScale) and visualScale > 0 and parentScale > 0) then
  releaseStrip()
  return
 end
 local ratio = visualScale / parentScale
 left, top = left * ratio, top * ratio

 local shownButtons = {}
 for _,row in ipairs(dockButtons) do
  local button = _G[row[1]]
  if buttonShown(button, row[3]) then
   shownButtons[#shownButtons+1] = row
  elseif button and changed[button] then
   restore(button, changed[button])
   changed[button] = nil
  end
 end
 if #shownButtons == 0 then releaseStrip(); return end

 local padding, gap = trayPadding, sideGap
 local widthOutside = math.floor(left - edgePadding - gap - 2 * padding)
 if widthOutside < minimumOutsideButtonSize then
  padding, gap = 1, 1
  widthOutside = math.floor(left - edgePadding - gap - 2 * padding)
 end
 local outside = widthOutside >= minimumOutsideButtonSize
 if not outside then padding = trayPadding end
 local topInset = 4
 local availableHeight = top - edgePadding - topInset - 2 * padding + buttonGap
 local size = math.min(maximumButtonSize, math.floor(availableHeight / #shownButtons) - buttonGap)
 if outside then size = math.min(size, widthOutside) end
 if size <= 0 then releaseStrip(); return end

 if not strip then strip = createStrip() end
 if addon.BindLayoutLayer then addon.BindLayoutLayer('chat', strip) end
 local y = padding
 for _,row in ipairs(shownButtons) do
  local button = _G[row[1]]
  if placeButton(button, row[2], y, size) then y = y + size + buttonGap end
 end
 if y == padding then releaseStrip(); return end
 local width = 2 * padding + size
 local height = y - buttonGap + padding
 if strip:GetWidth() ~= width or strip:GetHeight() ~= height then strip:SetSize(width, height) end
 -- At the screen edge, keep the vertical rail visible without moving the saved chat window.
 local x = outside and -gap or edgePadding + width - left
 local _, relative, _, oldX, oldY = strip:GetPoint(1)
 if relative ~= visual or oldX ~= x or oldY ~= -topInset then
  strip:ClearAllPoints()
  strip:SetPoint('TOPRIGHT', visual, 'TOPLEFT', x, -topInset)
 end
 stripHost = selected
 strip:Show()
end

local function buildSkin(frame)
 local anchor = frame.Background or frame
 local fill = frame:CreateTexture(nil, 'BACKGROUND', nil, 1)
 fill:SetAllPoints(anchor)
 local state = { fill = fill, edges = {}, fonts = {frame}, nativeTrim = {}, hiddenTrim = {} }
 for _,point in ipairs({ 'TOP', 'BOTTOM', 'LEFT', 'RIGHT' }) do
  state.edges[#state.edges+1] = makeEdge(frame, anchor, point)
 end

 local name = frame:GetName()
 if name then
  for _,part in ipairs(trimParts) do
   local body, rail = _G[name .. part], _G[name .. 'ButtonFrame' .. part]
   if accessible(body) then state.nativeTrim[#state.nativeTrim+1] = body end
   if accessible(rail) then state.nativeTrim[#state.nativeTrim+1] = rail end
  end
 end
 local tab = name and _G[name .. 'Tab']
 if accessible(tab) and tab.CreateTexture then
  local tabFace = tab:CreateTexture(nil, 'BACKGROUND', nil, 4)
  tabFace:SetPoint('TOPLEFT', 3, -7)
  tabFace:SetPoint('BOTTOMRIGHT', -3, 2)
  state.tabFace = tabFace
  local marker = tab:CreateTexture(nil, 'OVERLAY', nil, 1)
  marker:SetPoint('BOTTOMLEFT', 5, 2)
  marker:SetPoint('BOTTOMRIGHT', -5, 2)
  marker:SetHeight(2)
  state.marker = marker
  state.tab, state.tabText = tab, tab.Text or (tab.GetFontString and tab:GetFontString())
  state.fonts[#state.fonts+1] = state.tabText
  for _,part in ipairs({ 'Left', 'Middle', 'Right' }) do
   if accessible(tab[part]) then state.nativeTrim[#state.nativeTrim+1] = tab[part] end
  end
 end

 local input = frame.editBox or (name and _G[name .. 'EditBox'])
 if accessible(input) and input.CreateTexture then
  local shade = input:CreateTexture(nil, 'BACKGROUND', nil, 2)
  shade:SetPoint('TOPLEFT', 2, -2)
  shade:SetPoint('BOTTOMRIGHT', -2, 1)
  state.input = shade
  state.fonts[#state.fonts+1] = input
 end

 skins[frame] = state
 return state
end

local function hideNativeTrim(state, hide)
 for _,region in ipairs(state.nativeTrim) do
  if accessible(region) and region.IsShown then
   if hide and region:IsShown() then
    state.hiddenTrim[region] = true
    region:Hide()
   elseif not hide and state.hiddenTrim[region] then
    region:Show()
    state.hiddenTrim[region] = nil
   end
  end
 end
end

local tabsChanged
local function styleFonts(state, active)
 if not addon.ApplyNativeUIFont then return end
 local tab, label = state.tab, state.tabText
 local before = label and label.GetFont and label:GetFont()
 for _,region in ipairs(state.fonts) do addon.ApplyNativeUIFont(region, active) end
 if before and label:GetFont() ~= before and label.GetWidth then
  local width = label:GetWidth()
  if not (issecretvalue and issecretvalue(width)) and type(width) == 'number' and width > 0 then
   tab.textWidth = width
   tabsChanged = true
  end
 end
end

local function styleExtraFonts(active)
 if not addon.ApplyNativeUIFont then return end
 if not active then
  for region in pairs(looseFonts) do
   addon.ApplyNativeUIFont(region, false)
   looseFonts[region] = nil
  end
  return
 end
 local function font(region)
  if accessible(region) then addon.ApplyNativeUIFont(region, true); looseFonts[region] = true end
 end
 local quickJoin = QuickJoinToastButton
 if quickJoin then font(quickJoin.FriendCount); font(quickJoin.QueueCount) end
 local dock = GENERAL_CHAT_DOCK
 local list = dock and dock.overflowButton and dock.overflowButton.list
 if not list then return end
 font(list.numTabs)
 if list.buttons then
  for _,button in ipairs(list.buttons) do
   if accessible(button) and button.GetFontString then font(button:GetFontString()) end
  end
 end
end

local function keepLabelVisible(state, visible)
 local label = state.tabText
 if not (accessible(label) and label.SetIgnoreParentAlpha and label.IsIgnoringParentAlpha) then return end
 if visible and state.originalLabelIgnoreAlpha == nil then
  state.originalLabelIgnoreAlpha = label:IsIgnoringParentAlpha()
  label:SetIgnoreParentAlpha(true)
 elseif not visible and state.originalLabelIgnoreAlpha ~= nil then
  if label:IsIgnoringParentAlpha() then label:SetIgnoreParentAlpha(state.originalLabelIgnoreAlpha) end
  state.originalLabelIgnoreAlpha = nil
 end
end

local function tabColor(label)
 local r,g,b,a=label:GetTextColor()
 if number(r) and number(g) and number(b) and number(a) then return {r,g,b,a} end
end

local function tintLabel(state, wanted)
 local label=state.tabText
 if not accessible(label) or not label.GetTextColor or not label.SetTextColor then return end
 if not wanted and not state.appliedColor then return end
 local current=tabColor(label)
 if not current then return end
 local last=state.appliedColor
 local ours=last and current[1]==last[1] and current[2]==last[2]
     and current[3]==last[3] and current[4]==last[4]
 if wanted then
  if not ours then state.originalColor=current end
  label:SetTextColor(wanted[1], wanted[2], wanted[3], 1)
  state.appliedColor=tabColor(label)
 else
  if ours then label:SetTextColor(unpack(state.originalColor)) end
  state.originalColor,state.appliedColor=nil,nil
 end
end

local function hideSkin(state)
 state.fill:Hide()
 for _,line in ipairs(state.edges) do line:Hide() end
 if state.marker then state.marker:Hide() end
 if state.tabFace then state.tabFace:Hide() end
 if state.input then state.input:Hide() end
 keepLabelVisible(state, false)
 tintLabel(state, nil)
 hideNativeTrim(state, false)
 styleFonts(state, false)
end

local function updateSkin(frame)
 if not accessible(frame) or not frame.CreateTexture then return end
 local state = skins[frame] or buildSkin(frame)
 styleFonts(state, true)
 local opacity = tonumber(option('chatPanelOpacity', 60)) or 60
 if opacity ~= opacity then opacity = 60 end
 opacity = math.min(100, math.max(0, opacity)) / 100
 local showBorder = option('chatGoldBorder', true) == true
 local compact = option('chatCompactControls', true)
 hideNativeTrim(state, compact)
 paint(state.fill, navy, opacity)
 state.fill:SetShown(opacity > 0)
 for _,line in ipairs(state.edges) do
  paint(line, showBorder and gold or slate, showBorder and .65 or .64)
  line:SetShown(showBorder or compact)
 end
 if state.marker then
  local dock = frame.dock or GENERAL_CHAT_DOCK
  local selected = (not frame.isDocked or (dock and FCFDock_GetSelectedWindow
     and FCFDock_GetSelectedWindow(dock) == frame)) == true
  local readable = option('chatReadableTabs', false)
  local visible = selected or readable
  paint(state.marker, (showBorder or readable) and gold or selectedTabAccent, .95)
  paint(state.tabFace, selected and selectedTabFill or readable and navy or inset, visible and .96 or .72)
  if state.marker.SetIgnoreParentAlpha then state.marker:SetIgnoreParentAlpha(selected) end
  if state.tabFace.SetIgnoreParentAlpha then state.tabFace:SetIgnoreParentAlpha(visible) end
  state.tabFace:SetShown(visible or compact == true)
  state.marker:SetShown(selected)
  keepLabelVisible(state, visible)
  tintLabel(state, readable and (selected and gold or inactiveTabText))
 end
 if state.input then
  paint(state.input, navy, .78)
  state.input:SetShown(option('chatInputSkin', false) == true)
 end
end

refresh = function()
 if InCombatLockdown() then
  combatPending = true
  return
 end
 combatPending = false
 tabsChanged = false
 local active = enabled() and not foreignChatActive()
 updateRoutineNotices(active)
 updateSpeech(active)
 if not active then
  releaseStrip()
  for _,state in pairs(skins) do hideSkin(state) end
 elseif type(CHAT_FRAMES) == 'table' then
  -- Forever registers temporary chat windows in the same list as default tabs.
  for _,name in ipairs(CHAT_FRAMES) do updateSkin(_G[name]) end
 elseif DEFAULT_CHAT_FRAME then
  updateSkin(DEFAULT_CHAT_FRAME)
 end
 styleExtraFonts(active)
 -- Native bubble strings inherit this dedicated font object.
 if addon.ApplyNativeUIFont then addon.ApplyNativeUIFont(ChatBubbleFont, active, nil, true) end
 if tabsChanged and GENERAL_CHAT_DOCK and FCFDock_UpdateTabs then FCFDock_UpdateTabs(GENERAL_CHAT_DOCK, true) end
 if active then updateStrip() end
end

requestRefresh = function()
 if queued or not enabled() then return end
 if InCombatLockdown() then
  combatPending = true
  return
 end
 if C_Timer and C_Timer.After then
  queued = true
  C_Timer.After(0, function()
   queued = false
   refresh()
  end)
 else
  refresh()
 end
end

local function watchAlerts()
 if ChatAlertFrame and ChatAlertFrame ~= alertOwner and ChatAlertFrame.UpdateAnchors and hooksecurefunc then
  alertOwner = ChatAlertFrame
  hooksecurefunc(alertOwner, 'UpdateAnchors', requestRefresh)
 end
end

local function watchButton(button)
 if not (accessible(button) and button.HookScript) or watchedButtons[button] then return end
 watchedButtons[button] = true
 button:HookScript('OnShow', requestRefresh)
 button:HookScript('OnHide', requestRefresh)
end

local function watchButtons()
 for _,row in ipairs(dockButtons) do
  local button = _G[row[1]]
  if accessible(button) then
   watchButton(button)
   if row[3] then watchButton(button[row[3]]) end
  end
 end
end

local function watchChat()
 if not events then
  events = CreateFrame('Frame')
  events:SetScript('OnEvent', function(_, event, name)
   if event == 'ADDON_LOADED' then
    if name ~= 'Blizzard_ChatFrame' and name ~= 'Blizzard_ChatFrameBase' and name ~= 'Blizzard_QuickJoin' and name ~= 'ElvUI'
      and name ~= 'Blizzard_ChatBubble' and name ~= 'Blizzard_Fonts_Shared' then return end
    watchAlerts()
    watchButtons()
   end
   -- A disable requested during combat still needs to restore the native controls.
   if event == 'PLAYER_REGEN_ENABLED' then
    if combatPending then refresh() end
   else
    requestRefresh()
   end
  end)
  events:RegisterEvent('UPDATE_CHAT_WINDOWS')
  events:RegisterEvent('UPDATE_FLOATING_CHAT_WINDOWS')
  events:RegisterEvent('PLAYER_ENTERING_WORLD')
  events:RegisterEvent('PLAYER_REGEN_ENABLED')
  events:RegisterEvent('ADDON_LOADED')
  events:RegisterEvent('DISPLAY_SIZE_CHANGED')
  events:RegisterEvent('UI_SCALE_CHANGED')
  events:RegisterEvent('GAME_PAD_ACTIVE_CHANGED')
 end
 if not hooked and hooksecurefunc then
  hooked = true
  for _,name in ipairs({ 'FCF_OpenNewWindow', 'FCF_OpenTemporaryWindow', 'FCFDock_SelectWindow', 'FCFDock_UpdateTabs',
     'FCF_UnDockFrame', 'FCF_SetChatWindowFontSize', 'FCF_SetFullScreenFrame', 'FCF_ClearFullScreenFrame',
     'FCFDockOverflowList_Update' }) do
   if type(_G[name]) == 'function' then hooksecurefunc(name, requestRefresh) end
  end
 end
 watchAlerts()
 watchButtons()
end

function addon.RefreshChat()
 if enabled() then
  watchChat()
  if foreignChatActive() and not conflictNotified then
   conflictNotified = true
   print('Dak UI: ElvUI Chat is active. Disable its chat module to use the Dak skin.')
  end
 end
 refresh()
end

function addon.InitializeChat()
 if not enabled() then return false end
 addon.RefreshChat()
 return not foreignChatActive()
end
