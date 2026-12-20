local _, addon = ...

-- Forever uses the Vanilla-style group finder even though its XML lives in
-- the Mainline family. Work on its named surfaces and leave other finders alone.
local views = {'LFGListingFrame', 'LFGBrowseFrame', 'LFGWhoListFrame'}
local watched, boxes, controls = {}, {}, {}
local art, originals, fonts = {}, {}, {}
local driver, active
local navy = {.066667, .094118, .133333}
local raised = {.101, .141, .190}
local slate = {.38, .49, .62}
local gold = {.80, .64, .34}
local buttonColor = {.12, .17, .235}
local hoverColor = {.18, .25, .34}
local disabledColor = {.085, .11, .15}
local pressedColor = {.08, .12, .17}
local rowColor = {.085, .117, .165}

local function available(region)
 local kind=type(region)
 return (kind=='table' or kind=='userdata') and not (region.IsForbidden and region:IsForbidden())
end

local function competingSkin()
 local engine=type(ElvUI)=='table' and ElvUI[1]
 local skins=engine and engine.private and engine.private.skins
 local blizzard=skins and skins.blizzard
 if blizzard and blizzard.enable and (blizzard.lfg or blizzard.lfglist) then return true end
 return C_AddOns and C_AddOns.IsAddOnLoaded and
  (C_AddOns.IsAddOnLoaded('Aurora') or C_AddOns.IsAddOnLoaded('Skinner'))
end

local function getAlpha(region)
 if not (available(region) and region.GetAlpha and region.SetAlpha) then return end
 local alpha=region:GetAlpha()
 if (issecretvalue and issecretvalue(alpha)) or type(alpha)~='number' then return end
 return alpha
end

local function mute(region)
 local alpha=getAlpha(region)
 if alpha==nil then return end
 if originals[region]==nil or alpha~=0 then originals[region]=alpha end
 if alpha~=0 then region:SetAlpha(0) end
end

local function font(region)
 if not (available(region) and region.GetFont and region.SetFont and addon.ApplyNativeUIFont) then return end
 addon.ApplyNativeUIFont(region,true)
 fonts[region]=true
end

local function fontForButton(button)
 if not available(button) then return end
 font(button.Text or button.Label or (button.GetFontString and button:GetFontString()))
end

local function makeFill(owner, anchor, inset)
 local texture=owner:CreateTexture(nil,'BACKGROUND',nil,-3)
 texture:SetPoint('TOPLEFT',anchor,'TOPLEFT',inset,-inset)
 texture:SetPoint('BOTTOMRIGHT',anchor,'BOTTOMRIGHT',-inset,inset)
 return texture
end

local function makeChrome(owner, anchor, inset)
 local shape={fill=makeFill(owner,anchor,inset),edges={}}
 for _,side in ipairs({'TOP','BOTTOM','LEFT','RIGHT'}) do
  local edge=owner:CreateTexture(nil,'BORDER',nil,-2)
  if side=='TOP' or side=='BOTTOM' then
   edge:SetPoint(side..'LEFT',anchor,side..'LEFT',inset,0)
   edge:SetPoint(side..'RIGHT',anchor,side..'RIGHT',-inset,0)
   edge:SetHeight(1)
  else
   edge:SetPoint('TOP'..side,anchor,'TOP'..side,0,-inset)
   edge:SetPoint('BOTTOM'..side,anchor,'BOTTOM'..side,0,inset)
   edge:SetWidth(1)
  end
  shape.edges[#shape.edges+1]=edge
 end
 return shape
end

local function paint(texture,color,opacity)
 texture:SetColorTexture(color[1],color[2],color[3],opacity)
 texture:Show()
end

local function paintChrome(shape,color,accent,opacity)
 paint(shape.fill,color,opacity)
 for _,edge in ipairs(shape.edges) do paint(edge,accent,opacity) end
end

local function hideChrome(shape)
 shape.fill:Hide()
 for _,edge in ipairs(shape.edges or {}) do edge:Hide() end
 if shape.header then shape.header:Hide() end
end

local function restore()
 active=false
 for region,alpha in pairs(originals) do
  if getAlpha(region)==0 then region:SetAlpha(alpha) end
 end
 for region in pairs(fonts) do addon.ApplyNativeUIFont(region,false) end
 for _,shape in pairs(art) do hideChrome(shape) end
 wipe(originals)
 wipe(fonts)
end

local function updateControl(control,shape,buttonState)
 if not active or InCombatLockdown() then return end
 local color=control.IsEnabled and not control:IsEnabled() and disabledColor
  or (buttonState=='PUSHED' or buttonState==nil and control.GetButtonState and control:GetButtonState()=='PUSHED') and pressedColor
  or control.IsMouseOver and control:IsMouseOver() and hoverColor or buttonColor
 fontForButton(control)
 paintChrome(shape,color,slate,1)
end

local function styleControl(control,backgroundOnly)
 if not (available(control) and control.CreateTexture and control.HookScript) then return end
 local shape=art[control]
 if not shape then
  shape=makeChrome(control,control,2)
  art[control]=shape
 end
 if not controls[control] then
  controls[control]=true
  -- All these controls are Blizzard buttons or intrinsic dropdown buttons.
  for _,script in ipairs({'OnEnter','OnLeave','OnEnable','OnDisable'}) do
   control:HookScript(script,function() updateControl(control,shape) end)
  end
  control:HookScript('OnMouseDown',function() updateControl(control,shape,'PUSHED') end)
  control:HookScript('OnMouseUp',function() updateControl(control,shape,'NORMAL') end)
 end
 if backgroundOnly then
  mute(control.Background)
 else
  for _,key in ipairs({'Left','Right','Center','Middle','LeftDisabled','RightDisabled','MiddleDisabled'}) do mute(control[key]) end
  for _,key in ipairs({'GetNormalTexture','GetPushedTexture','GetDisabledTexture'}) do
   if control[key] then mute(control[key](control)) end
  end
 end
 updateControl(control,shape)
end

local function styleSideTab(tab)
 if not available(tab) then return end
 local shape=art[tab]
 if not shape then
  shape=makeChrome(tab,tab,2)
  art[tab]=shape
 end
 -- Keep the game's own active, hover, and flashing overlays and tab hitbox.
 mute(tab.Background)
 paintChrome(shape,raised,slate,1)
end

local function styleRow(row,kind)
 if not (active and available(row)) or InCombatLockdown() then return end
 for _,key in ipairs({'Name','Level','ActivityName','CategoryLabel','PlaystyleLabel','Race','Class','Variable','GuildName'}) do font(row[key]) end
 if row.NameButton then font(row.NameButton.Name) end
 local display=row.DataDisplay
 if display then
  font(display.Comment)
  font(display.Solo and display.Solo.RolesText)
  font(display.PlayerCount and display.PlayerCount.Count)
 end
 local background=row.ResultBG or kind=='who' and row.Background
 if background and not row.CategoryLabel then
  local shape=art[row]
  if not shape then
   shape={fill=makeFill(row,background,1)}
   art[row]=shape
  end
  -- Native selected/disabled/hover art and row content keep their state.
  mute(background)
  paint(shape.fill,rowColor,.98)
 end
end

local function styleList(box,kind)
 if not (available(box) and box.ForEachFrame) then return end
 if not boxes[box] and ScrollUtil and ScrollUtil.AddInitializedFrameCallback then
  boxes[box]=true
  local function skinRow(_,row) styleRow(row,kind) end
  -- Apply fonts before stock row sizing when a frame leaves the pool.
  if ScrollUtil.AddAcquiredFrameCallback then ScrollUtil.AddAcquiredFrameCallback(box,skinRow,box) end
  ScrollUtil.AddInitializedFrameCallback(box,skinRow,box)
 end
 if not box.GetView or box:GetView() then box:ForEachFrame(function(row) styleRow(row,kind) end) end
end

local function styleListingContent(frame)
 local category, activity, locked=frame.CategoryView,frame.ActivityView,frame.LockedView
 if category then
  for _,button in ipairs(category.CategoryButtons or {}) do fontForButton(button) end
 end
 if activity then
  font(activity.VoiceChatLabel)
  font(activity.LevelRangesCheckbox and activity.LevelRangesCheckbox.Text)
  if activity.Comment then
   font(activity.Comment.EditBox)
   font(activity.Comment.EditBox and activity.Comment.EditBox.Instructions)
  end
  mute(activity.BarTop)
  mute(activity.BarMiddle)
  for _,key in ipairs({'PlayStyleDropdown','VoiceChatDropdown'}) do styleControl(activity[key],true) end
  styleList(activity.ScrollBox,'activity')
 end
 if locked then
  font(locked.ActivityText)
  font(locked.ErrorText)
  local pool=locked.framePool
  if pool and pool.EnumerateActive then
   for row in pool:EnumerateActive() do font(row.Text) end
  end
 end
end

local function styleView(frame,index,accent,opacity)
 local shape=art[frame]
 if not shape then
  shape=makeChrome(frame,frame,1)
  shape.header=frame:CreateTexture(nil,'BACKGROUND',nil,-2)
  shape.header:SetPoint('TOPLEFT',frame,'TOPLEFT',1,-1)
  shape.header:SetPoint('TOPRIGHT',frame,'TOPRIGHT',-1,-1)
  shape.header:SetHeight(22)
  art[frame]=shape
 end
 for _,key in ipairs({'Bg','NineSlice','TopTileStreaks','BackgroundArt','BarTop','BarMiddle','headerBackground','insideFrame'}) do mute(frame[key]) end
 if frame.Inset then
  for _,key in ipairs({'Bg','CustomBG','Border','NineSlice'}) do mute(frame.Inset[key]) end
 end
 if frame.RolesSection then mute(frame.RolesSection.RoleBackground or LFGListingFrameRolesSectionRoleBackground) end
 if frame.DividerFrame then mute(frame.DividerFrame.Divider) end
 font(frame.TitleContainer and frame.TitleContainer.TitleText)
 paintChrome(shape,navy,accent,opacity)
 paint(shape.header,raised,opacity)

 if index==1 then
  styleControl(frame.BackButton)
  styleControl(frame.PostButton)
  if frame.GroupRoleButtons then
   styleControl(frame.GroupRoleButtons.RolePollButton)
   styleControl(frame.GroupRoleButtons.RoleDropdown,true)
  end
  styleListingContent(frame)
 elseif index==2 then
  styleControl(frame.CategoryDropdown,true)
  styleControl(frame.ActivityDropdown,true)
  styleControl(frame.RefreshButton)
  styleControl(frame.SendMessageButton)
  styleControl(frame.GroupInviteButton)
  font(frame.NoResultsFound)
  font(frame.SearchingSpinner and frame.SearchingSpinner.Label)
  styleList(frame.ScrollBox,'browse')
 else
  styleControl(frame.FilterDropdown,true)
  styleControl(frame.WhoSearch)
  font(frame.WhoFrameTotals)
  font(frame.EditBox)
  font(frame.EditBox and frame.EditBox.Instructions)
  styleList(frame.ScrollBox,'who')
 end
end

local function styleTooltip(tooltip,accent,opacity)
 local shape=art[tooltip]
 if not shape then
  shape=makeChrome(tooltip,tooltip,0)
  art[tooltip]=shape
 end
 mute(tooltip.NineSlice)
 mute(tooltip.Center)
 mute(tooltip.Bg)
 -- The stock tooltip measures its pooled member/activity text before showing.
 -- Keep its fonts and sizing while matching the chrome.
 paintChrome(shape,navy,accent,opacity)
end

function addon.RefreshLFGWindow()
 if InCombatLockdown() then
  if driver then driver:RegisterEvent('PLAYER_REGEN_ENABLED') end
  return
 end
 if driver then driver:UnregisterEvent('PLAYER_REGEN_ENABLED') end
 if not addon.OptionEnabled('lfgWindow') or competingSkin() then
  if active then restore() end
  return
 end

 local host=LFGParentFrame
 if not available(host) then return end
 if not watched[host] then
  watched[host]=true
  host:HookScript('OnShow',addon.RefreshLFGWindow)
  if hooksecurefunc then
   for _,method in ipairs({'LFGListingCategorySelection_UpdateCategoryButtons','LFGListingLockedView_RefreshContent'}) do
    if type(_G[method])=='function' then
     hooksecurefunc(method,function()
      if active and available(LFGListingFrame) and LFGListingFrame:IsVisible() and not InCombatLockdown() then
       styleListingContent(LFGListingFrame)
      end
     end)
    end
   end
  end
 end
 active=true
 local accent=addon.OptionEnabled('lfgWindowGoldBorder') and gold or slate
 local opacity=math.max(0,math.min(100,addon.OptionValue('lfgWindowOpacity') or 92))/100
 for index,name in ipairs(views) do
  local view=_G[name]
  if available(view) then
   if not watched[view] then
    watched[view]=true
    view:HookScript('OnShow',addon.RefreshLFGWindow)
   end
   if view:IsVisible() then styleView(view,index,accent,opacity) end
  end
 end
 if host:IsShown() then
  for _,key in ipairs({'ListingTab','BrowsingTab','WhoListingTab'}) do styleSideTab(host[key]) end
  for _,key in ipairs({'Tab1','Tab2','Tab3'}) do fontForButton(host[key]) end
 end
 local tooltip=LFGBrowseSearchEntryTooltip
 if available(tooltip) then
  if not watched[tooltip] then
   watched[tooltip]=true
   tooltip:HookScript('OnShow',addon.RefreshLFGWindow)
  end
  if tooltip:IsShown() then styleTooltip(tooltip,accent,math.max(.92,opacity)) end
 end
end

function addon.InitializeLFGWindow()
 if not driver then
  driver=CreateFrame('Frame')
  driver:RegisterEvent('ADDON_LOADED')
  driver:SetScript('OnEvent',function(_,event,name)
   if event=='PLAYER_REGEN_ENABLED' or name=='Blizzard_GroupFinder_VanillaStyle' or name=='ElvUI'
     or name=='Aurora' or name=='Skinner' then addon.RefreshLFGWindow() end
  end)
 end
 addon.RefreshLFGWindow()
end
