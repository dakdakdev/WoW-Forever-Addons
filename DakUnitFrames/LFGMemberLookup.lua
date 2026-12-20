local _, addon = ...

local browse, button, popup, events
local rowHeight, maxMembers = 26, 40
local baseURL = 'https://worldofwarcraft.blizzard.com/en-us/forever/'
local regionIDs = {[1]='us',[41]='us',[81]='us',[3]='eu',[43]='eu',[83]='eu'}

local function plain(value)
 return not (issecretvalue and issecretvalue(value))
end

local function record(value)
 return plain(value) and type(value)=='table'
  and not (issecrettable and issecrettable(value))
  and (not canaccesstable or canaccesstable(value))
end

local function restricted()
 if InCombatLockdown() then return true end
 if not (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown) then return false end
 local locked=C_ChatInfo.InChatMessagingLockdown()
 return not plain(locked) or locked==true
end

local function selectedResult()
 local selection=browse and browse.selectionBehavior
 if not (selection and selection.HasSelection and selection.GetSelectedElementData) then return end
 local selected=selection:HasSelection()
 if not plain(selected) or not selected then return end
 local elements=selection:GetSelectedElementData()
 if not record(elements) then return end
 local element=elements[1]
 if not record(element) or not record(element.data) then return end
 local id=element.data.resultID
 if plain(id) and type(id)=='number' then return id end
end

local function publicName(text)
 if plain(text) and type(text)=='string' and #text<=120 and not text:find('[%c|]') then
  local trimmed=text:match('^%s*(.-)%s*$')
  if trimmed~='' then return trimmed end
 end
end

local function getRoster(id)
 if restricted() then return end
 local info=C_LFGList.GetSearchResultInfo(id)
 if not record(info) or not plain(info.isDelisted) or info.isDelisted then return end
 local result,seen={},{}
 local function append(member,isLeader)
  if not record(member) then return end
  local name=publicName(member.name)
  if not name or seen[name] then return end
  seen[name]=true
  local level,role=member.level,member.assignedRole
  local detail={}
  if plain(level) and type(level)=='number' then detail[#detail+1]=('Lvl %d'):format(level) end
  if plain(role) then
   if role=='TANK' then detail[#detail+1]=TANK or 'Tank'
   elseif role=='HEALER' then detail[#detail+1]=HEALER or 'Healer'
   elseif role=='DAMAGER' then detail[#detail+1]=DAMAGER or 'Damage' end
  end
  if isLeader or (plain(member.isLeader) and member.isLeader) then detail[#detail+1]=PARTY_LEADER or 'Leader' end
  result[#result+1]={name=name,detail=table.concat(detail,'  ·  ')}
 end
 append(C_LFGList.GetSearchResultLeaderInfo(id),true)
 local count=info.numMembers
 if plain(count) and type(count)=='number' then
  for index=1,math.min(maxMembers,count) do
   append(C_LFGList.GetSearchResultPlayerInfo(id,index))
  end
 end
 return result
end

local function currentRegion()
 local region=GetCurrentRegionName and GetCurrentRegionName()
 if plain(region) and type(region)=='string' then
  region=region:lower()
  if region=='us' or region=='eu' then return region end
 end
 local portal=C_CVar and C_CVar.GetCVar and C_CVar.GetCVar('portal')
 if plain(portal) and type(portal)=='string' then
  portal=portal:lower()
  if portal=='us' or portal=='eu' then return portal end
 end
 local id=GetCurrentRegion and GetCurrentRegion()
 if plain(id) then return regionIDs[id] end
end

local function urlEncode(text)
 return (text:gsub('[^A-Za-z0-9_.~-]',function(byte) return ('%%%02X'):format(byte:byte()) end))
end

local function armoryURL(region,name)
 local first,last=name:match('^([^%s%-]+)[%s%-]+([^%s%-]+)$')
 local path=baseURL..region..'/armory/character'
 if first and last then
  local slug=first..'-'..last
  if C_Intl and C_Intl.ToLower then
   slug=C_Intl.ToLower(slug)
  else
   slug=not slug:find('[\128-\255]') and slug:lower()
  end
  if plain(slug) and type(slug)=='string' and slug~='' then return path..'/'..urlEncode(slug) end
 end
end

local function hidePopup()
 if popup then popup:Hide() end
end

local function showCopy(member)
 if restricted() then hidePopup();return end
 popup.member=member
 local text
 local link=member and popup.region and armoryURL(popup.region,member.name)
 if link then
  popup.copyLabel:SetText(('Armory link · %s · %s'):format(popup.region:upper(),member.name))
  text=link
 elseif member then
  popup.copyLabel:SetText(popup.region and 'Character name' or 'Character name · select US or EU for a link')
  text=member.name
 else
  popup.copyLabel:SetText('Group names')
  local names={}
  for index,entry in ipairs(popup.roster) do names[index]=entry.name end
  text=table.concat(names,', ')
 end
 popup.copy:SetText(text)
 popup.copy:SetFocus()
 popup.copy:HighlightText()
end

local function action(parent,caption,width,callback)
 local control=CreateFrame('Button',nil,parent,'UIPanelButtonTemplate')
 control:SetSize(width,22)
 control:SetText(caption)
 control:SetScript('OnClick',callback)
 addon.StyleUIButton(control)
 return control
end

local function caption(parent,font,value)
 local label=addon.NewUIFontString(parent,'OVERLAY',font)
 label:SetText(value)
 return label
end

local function createPopup()
 local frame=CreateFrame('Frame','DakUILFGGroupCheck',UIParent,'BackdropTemplate')
 local white='Interface\\Buttons\\WHITE8X8'
 frame:SetBackdrop({bgFile=white,edgeFile=white,edgeSize=1})
 frame:SetBackdropColor(.066667,.094118,.133333,.98)
 frame:SetBackdropBorderColor(.82,.65,.36,.95)
 frame:SetSize(490,345)
 frame:SetPoint('CENTER')
 frame:SetFrameStrata('FULLSCREEN_DIALOG')
 frame:SetClampedToScreen(true)
 frame:SetMovable(true)
 frame:EnableMouse(true)
 frame:RegisterForDrag('LeftButton')
 frame:SetScript('OnDragStart',frame.StartMoving)
 frame:SetScript('OnDragStop',frame.StopMovingOrSizing)

 caption(frame,'GameFontNormal','Check group'):SetPoint('TOPLEFT',13,-13)
 caption(frame,'GameFontHighlightSmall','Select a member and press Ctrl+C to copy their link or name.')
  :SetPoint('TOPLEFT',13,-41)
 frame.status=caption(frame,'GameFontDisableSmall','')
 frame.status:SetPoint('TOPLEFT',13,-59)
 local close=CreateFrame('Button',nil,frame,'UIPanelCloseButton')
 close:SetPoint('TOPRIGHT',-1,-1)
 close:SetScript('OnClick',hidePopup)

 local scroll=CreateFrame('ScrollFrame',nil,frame,'UIPanelScrollFrameTemplate')
 scroll:SetPoint('TOPLEFT',12,-80)
 scroll:SetPoint('BOTTOMRIGHT',-31,91)
 local child=CreateFrame('Frame',nil,scroll)
 child:SetSize(442,1)
 scroll:SetScrollChild(child)
 frame.scroll,frame.child,frame.rows=scroll,child,{}
 local names=action(frame,'Select group names',140,function() showCopy(nil) end)
 names:SetPoint('BOTTOMLEFT',12,55)
 local europe=action(frame,'EU',43,function() frame.region='eu';showCopy(frame.member or frame.roster[1]) end)
 europe:SetPoint('BOTTOMRIGHT',-12,55)
 local americas=action(frame,'US',43,function() frame.region='us';showCopy(frame.member or frame.roster[1]) end)
 americas:SetPoint('RIGHT',europe,'LEFT',-4,0)

 frame.copyLabel=caption(frame,'GameFontHighlightSmall','')
 frame.copyLabel:SetPoint('BOTTOMLEFT',12,33)
 local copy=CreateFrame('EditBox',nil,frame,'InputBoxTemplate')
 copy:SetHeight(20)
 copy:SetPoint('BOTTOMLEFT',16,8)
 copy:SetPoint('BOTTOMRIGHT',-12,8)
 copy:SetAutoFocus(false)
 addon.SetUIFont(copy)
 copy:SetScript('OnEscapePressed',function(self) self:ClearFocus() end)
 copy:SetScript('OnEnterPressed',function(self) self:ClearFocus() end)
 frame.copy=copy
 frame:SetScript('OnHide',function(self)
  self:StopMovingOrSizing()
  self.copy:ClearFocus()
  self.copy:SetText('')
  self.copyLabel:SetText('')
  self.status:SetText('')
  self.result,self.roster,self.member=nil,nil,nil
  for _,row in ipairs(self.rows) do row.member=nil;row:SetText('');row:Hide() end
 end)
 frame:Hide()
 if UISpecialFrames then UISpecialFrames[#UISpecialFrames+1]=frame:GetName() end
 return frame
end

local function openPopup()
 local id=selectedResult()
 local roster=id and getRoster(id)
 if not roster then hidePopup();return end
 if not popup then popup=createPopup() end
 popup.result,popup.roster=id,roster
 popup.region=popup.region or currentRegion()
 popup.status:SetText(#roster>0 and ('Names available · %d'):format(#roster) or 'Member names are unavailable.')
 for index,member in ipairs(roster) do
  local row=popup.rows[index]
  if not row then
   row=action(popup.child,'',435,function(self) showCopy(self.member) end)
   row:SetPoint('TOPLEFT',0,-(index-1)*rowHeight)
   popup.rows[index]=row
  end
  row.member=member
  row:SetText(member.detail~='' and member.name..'  ·  '..member.detail or member.name)
  row:Show()
 end
 for index=#roster+1,#popup.rows do
  local row=popup.rows[index]
  row.member=nil
  row:SetText('')
  row:Hide()
 end
 popup.child:SetHeight(math.max(1,#roster*rowHeight))
 popup.scroll:SetVerticalScroll(0)
 popup:Show()
 showCopy(roster[1])
end

local function positionLookup()
 -- On 1.60.2 the gamepad layout hides Send Message and centers Invite.
 -- Keeping the desktop left anchor there would collapse our button.
 if InCombatLockdown() then return end
 local message=browse.SendMessageButton
 local compact=message.IsShown and not message:IsShown() or false
 if button.compact==compact then return end
 button.compact=compact
 button:ClearAllPoints()
 if compact then button:SetWidth(100)
 else button:SetPoint('LEFT',message,'RIGHT',7,0) end
 button:SetPoint('RIGHT',browse.GroupInviteButton,'LEFT',-7,0)
end

local function updateButton()
 positionLookup()
 local enabled=addon.OptionEnabled('lfgMemberLookup')
 local selection=enabled and not restricted() and selectedResult()
 button:SetShown(enabled)
 button:SetEnabled(selection~=nil and selection~=false)
 if popup and popup:IsShown() and popup.result~=selection then hidePopup() end
end

function addon.RefreshLFGMemberLookup()
 if not button and not InCombatLockdown() then
  local frame=LFGBrowseFrame
  if frame and frame.SendMessageButton and frame.GroupInviteButton
    and C_LFGList and C_LFGList.GetSearchResultInfo and C_LFGList.GetSearchResultLeaderInfo
    and C_LFGList.GetSearchResultPlayerInfo then
   browse=frame
   button=action(browse,'Check group',100,openPopup)
   if browse.SendMessageButton.HookScript then
    browse.SendMessageButton:HookScript('OnShow',positionLookup)
    browse.SendMessageButton:HookScript('OnHide',positionLookup)
   end
   if hooksecurefunc and browse.UpdateButtonState then hooksecurefunc(browse,'UpdateButtonState',updateButton) end
   browse:HookScript('OnShow',updateButton)
   browse:HookScript('OnHide',hidePopup)
  end
 end
 if button then updateButton() end
end

function addon.InitializeLFGMemberLookup()
 if not events then
  events=CreateFrame('Frame')
  events:RegisterEvent('ADDON_LOADED')
  events:RegisterEvent('PLAYER_ENTERING_WORLD')
  events:RegisterEvent('PLAYER_REGEN_ENABLED')
  events:RegisterEvent('PLAYER_REGEN_DISABLED')
  events:SetScript('OnEvent',function(_,event,name)
   if event=='PLAYER_ENTERING_WORLD' then hidePopup() end
   if event~='ADDON_LOADED' or name=='Blizzard_GroupFinder_VanillaStyle' then addon.RefreshLFGMemberLookup() end
  end)
 end
 addon.RefreshLFGMemberLookup()
end
