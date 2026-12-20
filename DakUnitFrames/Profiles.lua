local _, addon = ...
local shared = 'Shared'
local marker = 'DAKUI1:'
local maximumProfiles = 24
local maximumPayload = 65536
local maximumItems = 4096
local active, character, account, window, selected
local rows, names = {}, {}

local units = {player=true,target=true,targettarget=true}
local castUnits = {player=true,target=true,targettarget=true,standalonePlayer=true}
local groups = {party=true,raid=true,raid10=true,raid20=true,raid40=true}
local profileFields = {
 options=true, positions=true, sizes=true, groupPositions=true, castPositions=true,
 minimapPosition=true, minimapAngle=true, collectMinimapButtons=true, showBlizzard=true,
 nativeLayout=true, nameplateLayout=true, tooltipLayout=true, goldTrackerLayout=true, dungeonGoalsLayout=true, layoutLayers=true,
 installerLayout=true, installerStock=true, installerScope=true,
}
-- A scope belongs to the profile, independently of its responsive layout.
-- Older profiles and the standard full installation omit this field.
local scopeNames={units='Unit Frames',plates='Nameplates',both='Unit Frames + Nameplates',all='Everything'}
function addon.GetInstallScopeLabel(scope)
 return scopeNames[scope]
end
function addon.GetInstallScope()
 local scope=type(DakUnitFramesDB)=='table' and DakUnitFramesDB.installerScope
 return scopeNames[scope] and scope or 'all'
end
function addon.IncludesComponent(component,scope)
 scope=scope or addon.GetInstallScope()
 return scope=='all' or component==scope or scope=='both' and (component=='units' or component=='plates')
end
local layoutFields = {
 x=true,y=true,width=true,height=true,scale=true,offsetX=true,offsetY=true,
 point=true,anchor=true,attach=true,
 actionScale=true,actionRows=true,actionButtons=true,
}
local function finite(value)
 return type(value)=='number' and value==value and math.abs(value)<=32768
end
local function shortString(value,maximum)
 return type(value)=='string' and #value<=maximum and not value:find('[%z%c|]')
end
local function safeName(value)
 if not shortString(value,120) then return end
 value=value:match('^%s*(.-)%s*$')
 if value~='' and #value<=48 then return value end
end
local function safeKey(key)
 return type(key)=='string' and #key<=64 and key:match('^[%w_.:-]+$')~=nil
end

local function clonePoint(point,allowSide)
 if type(point)~='table' or not finite(point[1]) or not finite(point[2]) then return end
 local result={point[1],point[2]}
 if allowSide and type(point.growLeft)=='boolean' then result.growLeft=point.growLeft end
 return result
end
local function clonePoints(points,keys)
 local result={}
 if type(points)~='table' then return result end
 for name in pairs(keys) do result[name]=clonePoint(points[name]) end
 return result
end
local function cloneLayout(layout)
 if type(layout)~='table' then return end
 local result={}
 for key in pairs(layoutFields) do
  local value=layout[key]
  if finite(value) then
   if key~='width' and key~='height' and key~='scale' or value>0 then result[key]=value end
  elseif type(value)=='boolean' or shortString(value,64) then
   if key=='point' or key=='anchor' or key=='attach' then result[key]=value end
  end
 end
 return next(result) and result or nil
end
local function cloneInstallerLayout(layout)
 if type(layout)~='table' or not safeKey(layout.preset) or not finite(layout.seed)
  or not finite(layout.width) or layout.width<=0 or not finite(layout.height) or layout.height<=0 then return end
 local class=shortString(layout.class,24) and layout.class or nil
 local revision=finite(layout.revision) and layout.revision or nil
 return {preset=layout.preset,seed=layout.seed,width=layout.width,height=layout.height,
  class=class,revision=revision}
end
local function copyProfile(source)
 source=type(source)=='table' and source or {}
 local output={
  options={},
  positions=clonePoints(source.positions,units),
  sizes={},
  groupPositions=clonePoints(source.groupPositions,groups),
  castPositions=clonePoints(source.castPositions,castUnits),
 }
 if type(source.options)=='table' then
  local count=0
  for key,value in pairs(source.options) do
   if safeKey(key) and (type(value)=='boolean' or finite(value) or shortString(value,128)) then
    if count>=512 then break end
    output.options[key]=value
    count=count+1
   end
  end
 end
 if type(source.sizes)=='table' then
  for unit in pairs(units) do
   local size=source.sizes[unit]
   if type(size)=='table' then
    local dimensions={}
    for i=1,3 do
     if finite(size[i]) and size[i]>0 then dimensions[i]=size[i] end
    end
    if next(dimensions) then output.sizes[unit]=dimensions end
   end
  end
 end
 output.minimapPosition=clonePoint(source.minimapPosition,true)
 if finite(source.minimapAngle) then output.minimapAngle=source.minimapAngle end
 if type(source.showBlizzard)=='boolean' then output.showBlizzard=source.showBlizzard end
 if type(source.collectMinimapButtons)=='boolean' then output.collectMinimapButtons=source.collectMinimapButtons end
 output.nameplateLayout=cloneLayout(source.nameplateLayout)
 output.tooltipLayout=cloneLayout(source.tooltipLayout)
 output.goldTrackerLayout=cloneLayout(source.goldTrackerLayout)
 output.dungeonGoalsLayout=cloneLayout(source.dungeonGoalsLayout)
 output.installerStock=source.installerStock==true or nil
 if not output.installerStock then
  output.installerLayout=cloneInstallerLayout(source.installerLayout)
  if scopeNames[source.installerScope] and source.installerScope~='all' then
   output.installerScope=source.installerScope
  end
 end
 if type(source.nativeLayout)=='table' then
  local native={}
  local count=0
  for key,layout in pairs(source.nativeLayout) do
   local copy=safeKey(key) and cloneLayout(layout)
   local isPositioned=copy and finite(copy.x) and finite(copy.y)
   local actionSettings=copy and (copy.actionScale or copy.actionRows or copy.actionButtons)
    and addon.IsSavedActionBarLayoutKey and addon.IsSavedActionBarLayoutKey(key)
   if isPositioned or actionSettings then
    if not isPositioned then copy.x,copy.y=nil,nil end
    if count>=64 then break end
    native[key]=copy
    count=count+1
   end
  end
  if next(native) then output.nativeLayout=native end
 end
 if type(source.layoutLayers)=='table' then
  local layers,count={},0
  for key,value in pairs(source.layoutLayers) do
   if safeKey(key) and type(value)=='table' then
    local order=finite(value.order) and math.max(-24,math.min(24,math.floor(value.order))) or 0
    local pinned=value.pinned==true
    if order~=0 or pinned then
     if count>=96 then break end
     layers[key]={order=order,pinned=pinned}
     count=count+1
    end
   end
  end
  if next(layers) then output.layoutLayers=layers end
 end
 return output
end

local function writeValue(value,output)
 local kind=type(value)
 if kind=='boolean' then output[#output+1]=value and 'b1' or 'b0'
 elseif kind=='number' or kind=='string' then
  local bytes=kind=='number' and string.format('%.17g',value) or value
  output[#output+1]=(kind=='number' and 'n' or 's')..#bytes..':'..bytes
 elseif kind=='table' then
  local keys={}
  for key in pairs(value) do keys[#keys+1]=key end
  table.sort(keys,function(a,b)
   if type(a)==type(b) then return a<b end
   return type(a)<type(b)
  end)
  output[#output+1]='t'..#keys..':'
  for _,key in ipairs(keys) do
   writeValue(key,output)
   writeValue(value[key],output)
  end
 end
end

-- Parse a bounded data grammar. Import never evaluates text as Lua.
local function decode(payload)
 if type(payload)~='string' or #payload>maximumPayload then return end
 -- Skip outer whitespace in linear time even for a malformed 64 KiB paste.
 local first=payload:find('%S')
 if not first then return end
 payload=payload:sub(first):match('^(.*%S)')
 if payload:sub(1,#marker)~=marker then return end
 local offset,items=#marker+1,0
 local function read(depth)
  items=items+1
  if items>maximumItems or depth>6 then return nil,false end
  local token=payload:sub(offset,offset)
  offset=offset+1
  if token=='b' then
   local code=payload:sub(offset,offset)
   offset=offset+1
   return code=='1',code=='1' or code=='0'
  end
  if token~='n' and token~='s' and token~='t' then return nil,false end
  local digits=payload:match('^(%d%d?%d?%d?%d?):',offset)
  if not digits then return nil,false end
  local count=tonumber(digits)
  offset=offset+#digits+1
  if token=='t' then
   if count>512 then return nil,false end
   local record={}
   for _=1,count do
    local key,validKey=read(depth+1)
    if not validKey or not (safeKey(key) or type(key)=='number' and key>=1 and key<=8 and key%1==0) then
     return nil,false
    end
    local value,validValue=read(depth+1)
    if not validValue or record[key]~=nil then return nil,false end
    record[key]=value
   end
   return record,true
  end
  if count==0 and token=='n' or count>128 or offset+count-1>#payload then return nil,false end
  local value=payload:sub(offset,offset+count-1)
  offset=offset+count
  if token=='n' then
   local number=tonumber(value)
   return number,finite(number)
  end
  return value,shortString(value,128)
 end
 local value,valid=read(1)
 if not valid or offset~=#payload+1 or type(value)~='table' or not safeName(value.name) or type(value.settings)~='table' then return end
 for key in pairs(value) do if key~='name' and key~='settings' then return end end
 for key in pairs(value.settings) do if not profileFields[key] then return end end
 if value.settings.installerScope~=nil and not scopeNames[value.settings.installerScope] then return end
 return value
end

local function profileCount()
 local count=0
 -- Invalid rows are hidden by the profiles window and cannot be deleted there.
 for name,profile in pairs(account.profiles) do
  if safeName(name) and type(profile)=='table' then count=count+1 end
 end
 return count
end
local function findName(value)
 if not value then return end
 local search=value:lower()
 for name in pairs(account.profiles) do
  if type(name)=='string' and name:lower()==search then return name end
 end
end
-- Forever 1.60.2 can restrict either return. Never compare, concatenate or
-- use those values as keys. A denied read is different from an absent name.
local function readIdentity(fn,...)
 local ok,first,second=pcall(fn,...)
 if not ok or (issecretvalue and (issecretvalue(first) or issecretvalue(second))) then return false end
 return true,first,second
end
local function activeCharacter()
 local ok,name,realm
 if UnitFullName then
  ok,name,realm=readIdentity(UnitFullName,'player')
  if not ok then return end
 end
 if not name and UnitName then
  ok,name=readIdentity(UnitName,'player')
  if not ok then return end
 end
 if not shortString(name,96) or name=='' or name==UNKNOWNOBJECT then return end
 if (not realm or realm=='') and GetNormalizedRealmName then
  ok,realm=readIdentity(GetNormalizedRealmName)
  if not ok then return end
 end
 if (not realm or realm=='') and GetRealmName then
  ok,realm=readIdentity(GetRealmName)
  if not ok then return end
 end
 if not shortString(realm,96) or realm=='' then return end
 return name..'-'..realm
end
local function assignedProfile(profiles,characters,identity)
 local assignment=identity and characters[identity]
 return safeName(assignment) and type(profiles[assignment])=='table' and assignment or shared
end

local function readProfileOption(profile,key,default)
 if type(profile)=='table' and profile.installerStock==true and type(default)=='boolean' then return false end
 if key=='floatingCombatTextFont' and profile and scopeNames[profile.installerScope]
  and profile.installerScope~='all' then return false end
 local options=profile and profile.options
 local value
 if type(options)=='table' then value=options[key] end
 if value==nil or (default~=nil and type(value)~=type(default)) then return default end
 return value
end

-- Provides the saved choice before the regular login profile is applied.
function addon.GetStartupProfileOption(key,default)
 local config=type(DakUnitFramesDB)=='table' and DakUnitFramesDB
 if key=='floatingCombatTextFont' and (not config or not next(config) or config.installerPending) then
  return false,true
 end
 local store=config and config.profileStore
 if type(store)=='table' and type(store.profiles)=='table' then
  local profiles=store.profiles
  local profileName=shared
  local characters=store.characters
  if type(characters)=='table' and next(characters) then
   local identity=activeCharacter()
   if not identity then
    local sharedChoice=readProfileOption(type(profiles[shared])=='table' and profiles[shared] or config,key,default)
    for byCharacter in pairs(characters) do
     local assignment=assignedProfile(profiles,characters,byCharacter)
     if assignment~=shared and readProfileOption(profiles[assignment],key,default)~=sharedChoice then
      return nil,false
     end
    end
    return sharedChoice,true
   end
   profileName=assignedProfile(profiles,characters,identity)
  end
  if type(profiles[profileName])=='table' then config=profiles[profileName] end
 end
 return readProfileOption(config,key,default),true
end

local function saveActive()
 -- A transient Shared layout must not overwrite the account's saved layout
 -- if the character might actually be assigned to a named profile.
 if account and not character and next(account.characters) then return end
 if account and active then account.profiles[active]=copyProfile(DakUnitFramesDB) end
end

function addon.InitializeProfiles()
 if account then return end
 if type(DakUnitFramesDB)~='table' then DakUnitFramesDB={} end
 local existing=DakUnitFramesDB.profileStore
 if type(existing)~='table' then existing={} end
 if type(existing.profiles)~='table' then existing.profiles={} end
 if type(existing.characters)~='table' then existing.characters={} end
 account=existing
 DakUnitFramesDB.profileStore=account
 if type(account.profiles[shared])~='table' then account.profiles[shared]=copyProfile(DakUnitFramesDB) end
 character=activeCharacter()
 active=assignedProfile(account.profiles,account.characters,character)
 if not character and next(account.characters) then
  print('Dak UI: Using a temporary copy of Shared. Type /reload when your character name is available.')
 end
 local settings=copyProfile(account.profiles[active])
 for name in pairs(profileFields) do DakUnitFramesDB[name]=settings[name] end
 local events=CreateFrame('Frame')
 events:RegisterEvent('PLAYER_LOGOUT')
 events:SetScript('OnEvent',saveActive)
end

function addon.GetActiveProfileName()
 return active or shared
end

-- The first choice clears the account-wide pending flag. Unassigned alts
-- would otherwise load Everything. Give a pristine Shared profile only
-- the module choice, never the first character's layout or preferences.
local function seedSharedChoice(profile)
 if not DakUnitFramesDB.installerPending or active~=shared or next(account.characters) then return end
 for _,value in pairs(copyProfile(DakUnitFramesDB)) do
  if type(value)~='table' or next(value) then return end
 end
 if profile.installerStock==true then
  DakUnitFramesDB.installerStock=true
 elseif scopeNames[profile.installerScope] and profile.installerScope~='all' then
  DakUnitFramesDB.installerScope=profile.installerScope
 end
end

function addon.SelectInstallerProfile(label,settings)
 if InCombatLockdown() then return nil,'Wait until combat ends.' end
 addon.InitializeProfiles()
 if not character then return nil,'Dak UI could not identify this character.' end
 local profile=copyProfile(settings)
 local name
 if profile.installerStock then
  for savedName,savedProfile in pairs(account.profiles) do
   if savedName~=shared and safeName(savedName) and type(savedProfile)=='table' and savedProfile.installerStock==true then
    if savedName==active then return active end
    name=savedName
    break
   end
  end
 end
 if not name then
  if profileCount()>=maximumProfiles then return nil,'Profile limit reached. Delete an unused profile first.' end
  local base=safeName(label)
  if not base then return nil,'The installer could not name this profile.' end
  name=base
  local suffix=2
  while findName(name) do
   local ending=' ('..suffix..')'
   name=base:sub(1,48-#ending)..ending
   suffix=suffix+1
  end
 end
 seedSharedChoice(profile)
 saveActive()
 account.profiles[name]=profile
 account.characters[character]=name
 DakUnitFramesDB.installerPending=nil
 return name
end
function addon.ExportProfile(name)
 addon.InitializeProfiles()
 name=name or active
 local content=name==active and copyProfile(DakUnitFramesDB) or account.profiles[name]
 if type(content)~='table' then return nil,'Select a profile to export.' end
 local output={marker}
 writeValue({name=name,settings=copyProfile(content)},output)
 local payload=table.concat(output)
 if #payload>maximumPayload then return nil,'This profile is too large to share.' end
 return payload
end
function addon.ImportProfile(payload,requestedName)
 if InCombatLockdown() then return nil,'Wait until combat ends.' end
 addon.InitializeProfiles()
 if profileCount()>=maximumProfiles then return nil,'Profile limit reached. Delete an unused profile first.' end
 local decoded=decode(payload)
 if not decoded then return nil,'Invalid Dak UI profile code.' end
 local name=safeName(requestedName)
 if not name and requestedName and requestedName:match('%S') then return nil,'Enter a valid profile name.' end
 if not name then
  name=safeName(decoded.name)
  local base=name
  local suffix=1
  while findName(name) do
   suffix=suffix+1
   local ending=' ('..suffix..')'
   -- An import collision gets a new name even when the original was reserved.
   name=#base+#ending<=48 and base..ending or 'Imported profile'..ending
  end
 end
 if findName(name) then return nil,'A profile with that name already exists.' end
 local profile=copyProfile(decoded.settings)
 -- Turning in quests can spend the player's Scourgestones. A pasted
 -- layout cannot opt them in. Local copies retain their own choice.
 profile.options.questAutoTurnIn=false
 account.profiles[name]=profile
 return name
end
function addon.CreateProfileCopy(value)
 if InCombatLockdown() then return nil,'Wait until combat ends.' end
 addon.InitializeProfiles()
 local name=safeName(value)
 if not name then return nil,'Enter a profile name from 1 to 48 bytes.' end
 if findName(name) then return nil,'A profile with that name already exists.' end
 if profileCount()>=maximumProfiles then return nil,'Profile limit reached. Delete an unused profile first.' end
 account.profiles[name]=copyProfile(DakUnitFramesDB)
 return name
end
function addon.LoadProfile(name)
 if InCombatLockdown() then return nil,'Wait until combat ends.' end
 addon.InitializeProfiles()
 if not character then return nil,'Dak UI could not identify this character.' end
 if type(account.profiles[name])~='table' then return nil,'Select a saved profile.' end
 if name==active then return nil,'This profile is already active.' end
 seedSharedChoice(account.profiles[name])
 saveActive()
 account.characters[character]=name~=shared and name or nil
 DakUnitFramesDB.installerPending=nil
 ReloadUI()
 return true
end

local function renameProfile(old,value)
 local name=safeName(value)
 if not name then return nil,'Enter a profile name from 1 to 48 bytes.' end
 if old==shared or not account.profiles[old] then return nil,'Shared cannot be renamed.' end
 local match=findName(name)
 if match and match~=old then return nil,'A profile with that name already exists.' end
 if name==old then return name end
 account.profiles[name]=account.profiles[old]
 account.profiles[old]=nil
 for key,assigned in pairs(account.characters) do
  if assigned==old then account.characters[key]=name end
 end
 if active==old then active=name end
 return name
end
local function removeProfile(name)
 if name==shared or name==active or not account.profiles[name] then return false end
 account.profiles[name]=nil
 for key,assigned in pairs(account.characters) do
  if assigned==name then account.characters[key]=nil end
 end
 return true
end

local white='Interface\\Buttons\\WHITE8X8'
local function label(parent,font,value)
 local region=addon.NewUIFontString(parent,'OVERLAY',font)
 region:SetText(value)
 return region
end
local function button(parent,value,width,callback)
 local control=CreateFrame('Button',nil,parent,'UIPanelButtonTemplate')
 addon.StyleUIButton(control)
 control:SetSize(width,23)
 control:SetText(value)
 control:SetScript('OnClick',callback)
 return control
end
local function note(value)
 window.status:SetText(value or '')
end
local refresh
local function makeWindow()
 local frame=CreateFrame('Frame','DakUIProfilesWindow',UIParent,'BackdropTemplate')
 frame:SetSize(584,440)
 frame:SetPoint('CENTER')
 frame:SetFrameStrata('FULLSCREEN_DIALOG')
 frame:SetClampedToScreen(true)
 frame:SetMovable(true)
 frame:EnableMouse(true)
 frame:RegisterForDrag('LeftButton')
 frame:SetScript('OnDragStart',function(self) self:StartMoving() end)
 frame:SetScript('OnDragStop',function(self) self:StopMovingOrSizing() end)
 frame:SetBackdrop({bgFile=white,edgeFile=white,edgeSize=1})
 frame:SetBackdropColor(.067,.094,.13,.99)
 frame:SetBackdropBorderColor(.82,.65,.36,.95)
 frame:Hide()
 if UISpecialFrames then UISpecialFrames[#UISpecialFrames+1]='DakUIProfilesWindow' end
 local close=CreateFrame('Button',nil,frame,'UIPanelCloseButton')
 close:SetPoint('TOPRIGHT',-1,0)
 close:SetScript('OnClick',function() frame:Hide() end)
 label(frame,'GameFontNormalLarge','Profiles'):SetPoint('TOPLEFT',14,-12)
 local scope=label(frame,'GameFontHighlightSmall','Shared follows this account. Named profiles can be assigned per character.')
 scope:SetPoint('TOPLEFT',14,-36)
 frame.active=label(frame,'GameFontNormal','')
 frame.active:SetPoint('TOPLEFT',14,-59)
 frame.status=label(frame,'GameFontHighlightSmall','')
 frame.status:SetPoint('BOTTOMLEFT',14,10)
 frame.status:SetPoint('BOTTOMRIGHT',-14,10)
 frame.status:SetJustifyH('LEFT')
 local list=CreateFrame('ScrollFrame',nil,frame,'UIPanelScrollFrameTemplate')
 list:SetPoint('TOPLEFT',14,-82)
 list:SetPoint('BOTTOMLEFT',14,75)
 list:SetWidth(160)
 frame.list=CreateFrame('Frame',nil,list)
 frame.list:SetWidth(160)
 list:SetScrollChild(frame.list)

 label(frame,'GameFontHighlight','Profile name'):SetPoint('TOPLEFT',205,-82)
 local name=CreateFrame('EditBox',nil,frame,'InputBoxTemplate')
 addon.SetUIFont(name)
 name:SetPoint('TOPLEFT',209,-101)
 name:SetSize(235,22)
 name:SetAutoFocus(false)
 name:SetMaxLetters(48)
 name:SetScript('OnEscapePressed',function(self) self:ClearFocus() end)
 frame.name=name
 frame.create=button(frame,'Save as new',108,function()
  local created,err=addon.CreateProfileCopy(name:GetText())
  if created then selected=created;frame.deletePending=nil;refresh() end
  note(err or ('Saved settings in '..created..'.'))
 end)
 frame.create:SetPoint('TOPLEFT',205,-131)
 frame.rename=button(frame,'Rename',83,function()
  if InCombatLockdown() then return end
  local renamed,err=renameProfile(selected,name:GetText())
  if renamed then selected=renamed;frame.deletePending=nil;refresh() end
  note(err or ('Profile renamed to '..renamed..'.'))
 end)
 frame.rename:SetPoint('LEFT',frame.create,'RIGHT',6,0)
 frame.load=button(frame,'Load & Reload',114,function()
  local _,err=addon.LoadProfile(selected)
  if err then note(err) end
 end)
 frame.load:SetPoint('LEFT',frame.rename,'RIGHT',6,0)

 label(frame,'GameFontHighlight','Share code'):SetPoint('TOPLEFT',205,-163)
 local scroll=CreateFrame('ScrollFrame',nil,frame,'UIPanelScrollFrameTemplate')
 scroll:SetPoint('TOPLEFT',208,-184)
 scroll:SetPoint('BOTTOMRIGHT',-35,70)
 local share=CreateFrame('EditBox',nil,scroll)
 share:SetSize(330,120)
 share:SetMultiLine(true)
 share:SetAutoFocus(false)
 share:SetMaxLetters(maximumPayload)
 share:SetFontObject('GameFontHighlightSmall')
 addon.SetUIFont(share)
 share:SetScript('OnEscapePressed',function(self) self:ClearFocus() end)
 scroll:SetScrollChild(share)
 frame.share=share

 frame.export=button(frame,'Export selected',109,function()
  local content,err=addon.ExportProfile(selected)
  if not content then note(err);return end
  share:SetText(content)
  share:SetFocus()
  share:HighlightText()
  note('Copy the selected code and share it with another Dak UI user.')
 end)
 frame.export:SetPoint('BOTTOMLEFT',205,39)
 frame.import=button(frame,'Import code',102,function()
  local imported,err=addon.ImportProfile(share:GetText())
  if imported then selected=imported;frame.deletePending=nil;refresh() end
  note(err or 'Imported. Auto turn-in is off. Select Load & Reload to use it.')
 end)
 frame.import:SetPoint('LEFT',frame.export,'RIGHT',6,0)
 frame.delete=button(frame,'Delete inactive',111,function()
  if InCombatLockdown() then return end
  if frame.deletePending~=selected then
   frame.deletePending=selected
   note('Click Delete inactive again to remove this saved profile.')
   return
  end
  if removeProfile(selected) then selected=active;note('Inactive profile removed.') end
  frame.deletePending=nil
  refresh()
 end)
 frame.delete:SetPoint('LEFT',frame.import,'RIGHT',6,0)
 frame:RegisterEvent('PLAYER_REGEN_ENABLED')
 frame:RegisterEvent('PLAYER_REGEN_DISABLED')
 frame:SetScript('OnEvent',function(self) if self:IsShown() then refresh() end end)
 return frame
end

refresh=function()
 local combat=InCombatLockdown()
 if not account.profiles[selected] then selected=active end
 for i=#names,1,-1 do names[i]=nil end
 for name,profile in pairs(account.profiles) do
  if safeName(name) and type(profile)=='table' then names[#names+1]=name end
 end
 table.sort(names,function(a,b)
  if a==shared or b==shared then return a==shared and b~=shared end
  return a:lower()<b:lower()
 end)
 window.list:SetHeight(math.max(24,#names*25))
 for index,name in ipairs(names) do
  local control=rows[index]
  if not control then
   control=button(window.list,'',154,function(self)
    selected=self.profile
    window.deletePending=nil
    note()
    refresh()
   end)
   control:SetPoint('TOPLEFT',0,-(index-1)*25)
   rows[index]=control
  end
  control.profile=name
  control:SetText((name==active and '* ' or '')..name)
  control:SetEnabled(name~=selected)
  control:Show()
 end
 for index=#names+1,#rows do rows[index]:Hide() end
 window.active:SetText('Active: '..active..'     Selected: '..selected)
 window.name:SetText(selected==shared and '' or selected)
 window.create:SetEnabled(not combat)
 window.load:SetEnabled(not combat and character~=nil and selected~=active)
 window.rename:SetEnabled(not combat and selected~=shared)
 window.import:SetEnabled(not combat)
 window.export:SetEnabled(not combat)
 window.delete:SetEnabled(not combat and selected~=shared and selected~=active)
end
function addon.OpenProfiles()
 if InCombatLockdown() then print('Dak UI: open profiles after combat.');return end
 addon.InitializeProfiles()
 if not window then window=makeWindow() end
 local width,height=UIParent:GetSize()
 -- The buttons use fixed offsets. Shrinking just the backdrop clips the
 -- share editor and pushes the action buttons outside the window.
 window:SetScale(math.max(.1,math.min(1,(width-26)/window:GetWidth(),(height-24)/window:GetHeight())))
 selected=active
 window.deletePending=nil
 window.share:SetText('')
 note()
 window:Show()
 refresh()
end
function addon.HideProfiles()
 if window then window:Hide() end
end
