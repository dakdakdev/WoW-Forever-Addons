"""Exercise Dak UI's launcher, installer profiles and responsive layout planning."""

from lupa.lua51 import LuaRuntime


LAYOUT_CHECKS = r'''
local presets=addon.GetInstallerPresets()
assert(type(presets)=='table' and #presets==5, 'AI Configure must show five presets')
local ids={'dak'}
local named={dak=true}
for _,preset in ipairs(presets) do
 assert(type(preset.name)=='string' and #preset.name>0 and not named[preset.id], 'distinct named AI presets required')
 named[preset.id]=true
 ids[#ids+1]=preset.id
end
assert(not addon.BuildInstallerLayout('not-an-installer-preset',1920,1080,'PRIEST',42))

local function near(one,two,tolerance,message)
 assert(math.abs(one-two)<=tolerance,(message or 'geometry mismatch')..': '..one..' vs '..two)
end

local function equal(one,two)
 if type(one)~=type(two) then return false end
 if type(one)~='table' then return one==two end
 for key,value in pairs(one) do if not equal(value,two[key]) then return false end end
 for key in pairs(two) do if one[key]==nil then return false end end
 return true
end

local function validRect(rect,width,height)
 assert(type(rect.label)=='string' and type(rect.id)=='string')
 assert(rect.w>0 and rect.h>0,rect.id..' must have a visible rectangle')
 assert(rect.x>=-.05 and rect.y>=-.05 and rect.x+rect.w<=width+.05 and rect.y+rect.h<=height+.05,
     rect.id..' leaves viewport '..width..'x'..height)
end

local function separated(a,b)
 return a.x+a.w<=b.x+.05 or b.x+b.w<=a.x+.05 or a.y+a.h<=b.y+.05 or b.y+b.h<=a.y+.05
end

local signatures={}
local variants={}
local widths={
 {640,360},{800,450},{800,600},{1024,768},{1280,720},{1366,768},{1920,1080},{2047,1151},
 {2560,1080},{3440,1440},{3840,2160},
}
for _,dimensions in ipairs(widths) do
 local width,height=unpack(dimensions)
 for _,id in ipairs(ids) do
  local plan=assert(addon.BuildInstallerLayout(id,width,height,'PRIEST',42))
  assert(plan.id==id)
  near(plan.width,width,.05)
  near(plan.height,height,.05)
  local rects={}
  for _,rect in ipairs(plan.preview) do
   validRect(rect,width,height)
   assert(not rects[rect.id], 'duplicate preview for '..rect.id)
   rects[rect.id]=rect
  end
  local player,target=assert(rects.player),assert(rects.target)
  local bars,hotbars=plan.bars,rects.hotbars
  assert(separated(player,target),id..' overlaps player and target frames')
  if nativeActionBars then
   assert(not bars and not hotbars and not rects.sideBar,id..' includes native bars in the applied layout')
   for _,key in ipairs({'MainActionBar','MultiBarBottomLeft','MultiBarBottomRight','MultiBarRight',
       'MultiBarLeft','MultiBar5','MultiBar6','MultiBar7','PetActionBar','StanceBar'}) do
    assert(not plan.profile.nativeLayout[key],id..' preset moved native '..key)
   end
  else
   assert(bars and hotbars and separated(player,hotbars) and separated(target,hotbars),
       id..' overlaps health and action controls')
  end
  if width>=800 then
   for _,rect in ipairs(plan.preview) do
    if rect.id~='raid' and rect.id~='lootRolls' then
     for _,peer in ipairs(plan.preview) do
      if peer.id>rect.id and peer.id~='raid' and peer.id~='lootRolls' then
       assert(separated(rect,peer),id..' overlaps '..rect.id..' and '..peer.id)
      end
     end
    end
   end
  end
  local appearance=assert(plan.profile.options)
  local positions=assert(plan.profile.positions)
  if nativeMeter then
   assert(not rects.meter and not plan.profile.nativeLayout.meter,
          id..' must leave the damage meter layout to Blizzard')
  end
  if checkDakRaidAboveChat then
   assert(not plan.profile.nativeLayout.auction and not plan.profile.nativeLayout.crafting,
          id..' must leave Auction House and professions at their Blizzard anchors')
  end
  assert(positions.player and positions.target)
  near(positions.player[1]+width/2,player.x,1,'player preview and saved anchor differ')
  near(height/2-positions.player[2],player.y,1,'player preview and saved anchor differ')
  near(positions.target[1]+width/2,target.x,1,'target preview and saved anchor differ')
  near(height/2-positions.target[2],target.y,1,'target preview and saved anchor differ')
  if bars then
   near(bars.centerX,hotbars.x+hotbars.w/2,1,'hotbar preview center differs from actual bar plan')
   near(height-bars.bottom,hotbars.y+hotbars.h,1,'hotbar preview bottom differs from actual bar plan')
   assert(#bars.rows>=1 and bars.buttonSize>=12 and bars.gap>0)
   assert(bars.centerX>=0 and bars.centerX<=width and bars.bottom>=0)
   local unique={}
   for _,row in ipairs(bars.rows) do assert(not unique[row]);unique[row]=true end
   if bars.side then assert(not unique[bars.side]) end
  end
  if id=='dak' then
   near(player.w,target.w,.05,'Dak health bars must match widths')
   near(player.y,target.y,.05,'Dak health bars must share a baseline')
   near(player.h,target.h,.05,'Dak health bars must match heights')
   near((player.x+target.x+target.w)/2,width/2,.5,'Dak health pair must center on screen')
   if bars then
    near(bars.centerX,width/2,.5,'Dak action rows must center on screen')
    assert(#bars.rows==4 and bars.rows[1]=='MainActionBar' and bars.side, 'Dak reference uses four rows and a side column')
   end
   if checkDakRaidAboveChat then
    local raid,chat=assert(rects.raid),assert(rects.chat)
    local saved=assert(plan.profile.groupPositions.raid)
    local display=width..'x'..height
    near(raid.x,chat.x,.5,'Dak raid must align with the left edge of chat at '..display)
    assert(raid.y+raid.h<chat.y,'Dak raid must clear the top of chat at '..display)
    near(saved[1],raid.x,.05,'Dak raid preview and saved X anchor differ')
    near(saved[2],raid.y,.05,'Dak raid preview and saved Y anchor differ')
    -- The live secure raid header packs five members per column with 4px
    -- column gaps, 3px row gaps, and clamps anchors to an 8px screen inset.
    near(raid.w,8*appearance.raidCellWidth+7*4,.05,'Dak raid preview must fit all eight columns')
    near(raid.h,5*appearance.raidCellHeight+4*3,.05,'Dak raid preview must fit all five rows')
    assert(raid.x>=8 and raid.y>=8 and raid.x+raid.w<=width-8 and raid.y+raid.h<=height-8,
        'A full Dak raid must fit without the live header shifting its anchor at '..display)
    for _,peer in ipairs(plan.preview) do
     if peer.id~='raid' and peer.id~='party' and peer.id~='lootRolls' then
      assert(separated(raid,peer),'Dak raid overlaps '..peer.id..' at '..display)
     end
    end
   end
   if width==2047 then
    near(player.x/width,813/2047,.035,'Dak player left edge relative to screenshot')
    near(player.y/height,853/1151,.04,'Dak player height on screen relative to screenshot')
    near(player.w/width,194/2047,.025,'Dak player width relative to screenshot')
    if hotbars then
     near(hotbars.w/width,485/2047,.055,'Dak hotbar width relative to screenshot')
     near(hotbars.h/height,157/1151,.035,'Dak hotbar height relative to screenshot')
     near(hotbars.y/height,989/1151,.05,'Dak hotbar height on screen relative to screenshot')
    end
    local minimap,chat=assert(rects.minimap),assert(rects.chat)
    assert(minimap.x>width*.75 and minimap.y<height*.15)
    assert(chat.x<width*.15 and chat.y>height*.58)
    if not nativeMeter then
     local meter=assert(rects.meter)
     assert(meter.x<width*.15 and meter.y<height*.15)
    end
   end
  elseif width==1920 and height==1080 then
   signatures[#signatures+1]=plan.profile
   variants[#variants+1]=not equal(plan.profile,addon.BuildInstallerLayout(id,width,height,'PRIEST',775).profile)
   assert(type(appearance)=='table')
  end
  assert(equal(plan,addon.BuildInstallerLayout(id,width,height,'PRIEST',42)),id..' did not replay seed')
 end
end
for i,profile in ipairs(signatures) do
 for j=i+1,#signatures do assert(not equal(profile,signatures[j]),'duplicate AI layout') end
end
local shuffled=false
for _,changed in ipairs(variants) do shuffled=shuffled or changed end
assert(shuffled,'AI shuffle seed never changes the configuration')
local priest=addon.BuildInstallerLayout(presets[1].id,1920,1080,'PRIEST',42)
local warrior=addon.BuildInstallerLayout(presets[1].id,1920,1080,'WARRIOR',42)
assert(priest.profile.options.standalonePlayerCastWidth>warrior.profile.options.standalonePlayerCastWidth,
       'class-aware presets must distinguish caster presentation')
assert(not next(DakUnitFramesDB), 'preview generation must not write SavedVariables')
'''


def verify_installer_layouts(source, *, dak_raid_above_chat=False, native_meter=False, native_action_bars=False):
    lua = LuaRuntime()
    lua.execute("addon, DakUnitFramesDB = {}, {}")
    lua.globals().checkDakRaidAboveChat = dak_raid_above_chat
    lua.globals().nativeMeter = native_meter
    lua.globals().nativeActionBars = native_action_bars
    lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(LAYOUT_CHECKS)
    print("PASS: Dak screenshot proportions, centered health frames, five responsive AI layouts and repeatable seeds")
    if dak_raid_above_chat:
        print("PASS: Dak raid preview and saved anchor align above chat and fit 40 players across tested viewports")


RUNTIME_MOCK = r'''
local stockFont='Fonts\\FRIZQT__.TTF'
local frameMethods={}
local function noop() end
local frameType={__index=function(_,key)
 return frameMethods[key] or type(key)=='string' and key:match('^[A-Z]') and noop or nil
end}
function frameMethods:RegisterEvent(name) self.events[name]=true end
function frameMethods:UnregisterEvent(name) self.events[name]=nil end
function frameMethods:SetScript(event,fn) self.scripts[event]=fn end
function frameMethods:HookScript(event,fn)
 local initial=self.scripts[event]
 self.scripts[event]=function(...) if initial then initial(...) end;fn(...) end
end
function frameMethods:SetSize(width,height) self.width,self.height=width,height end
function frameMethods:GetSize() return self.width or 90,self.height or 24 end
function frameMethods:GetWidth() return self.width or 90 end
function frameMethods:GetHeight() return self.height or 24 end
function frameMethods:GetName() return self.name end
function frameMethods:GetFrameLevel() return 10 end
function frameMethods:GetEffectiveScale() return 1 end
function frameMethods:SetParent(parent) self.parent=parent end
function frameMethods:SetScale(scale) self.scale=scale end
function frameMethods:GetScale() return rawget(self,'scale') or 1 end
function frameMethods:SetText(text) self.text=text end
function frameMethods:GetText() return rawget(self,'text') end
function frameMethods:GetStringWidth() return #(self:GetText() or '')*6 end
function frameMethods:SetEnabled(enabled) self.disabled=not enabled end
function frameMethods:IsEnabled() return not rawget(self,'disabled') end
function frameMethods:Disable() self.disabled=true end
function frameMethods:Enable() self.disabled=false end
function frameMethods:SetShown(visible) self.shown=visible end
function frameMethods:Show()
 local changed=not self.shown
 self.shown=true
 if changed and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function frameMethods:Hide()
 local changed=self.shown
 self.shown=false
 if changed and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function frameMethods:IsShown() return self.shown end
function frameMethods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function frameMethods:CreateFontString() return CreateFrame('FontString',nil,self) end
function frameMethods:CreateTexture() return CreateFrame('Texture',nil,self) end
function frameMethods:SetFont() return true end
function CreateFrame(kind,name,parent)
 local frame=setmetatable({kind=kind,name=name,parent=parent or false,events={},scripts={},shown=true},frameType)
 if name then _G[name]=frame end
 frames[#frames+1]=frame
 return frame
end
function Dispatch(event,...)
 local count=#frames
 for index=1,count do
  local frame=frames[index]
  local callback=frame.scripts.OnEvent
  if frame.events[event] and callback then callback(frame,event,...) end
 end
end

local function forbidden() error('installer tried to alter Blizzard Edit Mode, keybindings or a client setting') end
SetCVar,SetBinding,SaveBindings,ResetBindings=forbidden,forbidden,forbidden,forbidden
C_EditMode={SetActiveLayout=forbidden,SaveLayouts=forbidden,SetAccountSettings=forbidden}
C_CVar={
 GetCVar=function(key) if key=='nameplateMotion' then return currentMotion end end,
 SetCVar=function(key,value)
  assert(key=='nameplateMotion' and (value=='0' or value=='1' or value=='2'))
  writes[#writes+1]={key,value}
  currentMotion=value
  return true
 end,
}
function UnitFullName() return character,'Forever' end
function UnitName() return character end
function GetNormalizedRealmName() return 'Forever' end
function UnitClass() return 'Priest','PRIEST' end
function InCombatLockdown() return combat end
function IsLoggedIn() return true end
function GetTime() return 123 end
function GetServerTime() return 123456 end
function ReloadUI()
 reloads=reloads+1
 Dispatch('PLAYER_LOGOUT')
end
function geterrorhandler() return function(reason) error(reason) end end

local function setup(size)
 frames,timers,UISpecialFrames={},{},{}
 UIParent=CreateFrame('Frame','UIParent')
 UIParent:SetSize(size[1],size[2])
 C_Timer={After=function(_,callback) timers[#timers+1]=callback end}
 SlashCmdList={}
 Settings={
  RegisterCanvasLayoutCategory=function(frame,name) return {frame=frame,name=name} end,
  RegisterAddOnCategory=function(category) Settings.registered=category end,
 }
 DAMAGE_TEXT_FONT=stockFont
end

function flush()
 local rounds=0
 while #timers>0 do
  local pending=timers
  timers={}
  rounds=rounds+1
  assert(rounds<15,'installer timers did not stop')
  for _,callback in ipairs(pending) do callback() end
 end
end

function newSession(who,database,state,size,actualWindow)
 character,DakUnitFramesDB,combat=who,database,state or false
 setup(size or {2047,1151})
 addon={}
 addon.NewUIFontString=function(parent) return parent:CreateFontString() end
 addon.StyleUIButton=noop
 addon.HideProfiles=noop
 addon.OpenInstaller=function()
  if combat then return false end
  displayed=displayed+1
  return true
 end
 for _,key in ipairs({'InstallerLayouts','Profiles','Options','Installer','FloatingCombatText'}) do
  assert(loadstring(sources[key]))('DakUnitFrames',addon)
 end
 if actualWindow then assert(loadstring(sources.InstallerWindow))('DakUnitFrames',addon) end
 Dispatch('ADDON_LOADED','DakUnitFrames')
 Dispatch('VARIABLES_LOADED')
 addon.InitializeProfiles()
 addon.InitializeOptions()
 addon.InitializeInstaller()
 Dispatch('PLAYER_ENTERING_WORLD',true,false)
 flush()
end

function near(one,two,tolerance,message)
 assert(math.abs(one-two)<=tolerance,(message or 'geometry difference')..': '..one..' vs '..two)
end

function copy(value)
 if type(value)~='table' then return value end
 local result={}
 for key,field in pairs(value) do result[key]=copy(field) end
 return result
end

function equal(one,two)
 if type(one)~=type(two) then return false end
 if type(one)~='table' then return one==two end
 for key,value in pairs(one) do if not equal(value,two[key]) then return false end end
 for key in pairs(two) do if one[key]==nil then return false end end
 return true
end
'''


RUNTIME_CHECKS = r'''
displayed,reloads,currentMotion,writes=0,0,'1',{}
local existing={
 options={tooltipOpacity=77},
 positions={player={-130,80}},
 nativeLayout={chat={x=-450,y=0,width=360,height=130}},
 nameplateMotion={original='0',applied='1'},
 profileStore={
  profiles={
   Shared={options={tooltipOpacity=77},positions={player={-130,80}}},
   Alternate={options={tooltipOpacity=42}},
   ['Dak Mode']={options={tooltipOpacity=33}},
   ['Blizzard layout']={options={tooltipOpacity=37}},
  },
  characters={['Other-Forever']='Alternate'},
 },
}
newSession('Dak',existing,false)
assert(displayed==1 and reloads==0,'first login must offer setup without applying anything')
assert(addon.GetActiveProfileName()=='Shared')
assert(addon.OptionValue('tooltipOpacity')==77 and existing.positions.player[1]==-130)
local before=copy(existing)
local dakPlan=assert(addon.GetInstallerPreviewPlan('dak',42))
assert(dakPlan.id=='dak')
assert(equal(before,existing) and #writes==0,'preview changed active settings or native CVars')

combat=true
assert(not addon.ApplyInstallerPlan(dakPlan) and not addon.ResetInstallerLayout())
assert(reloads==0 and equal(before,existing),'installer wrote settings during combat')
combat=false
assert(addon.ApplyInstallerPlan(dakPlan))
assert(reloads==1,'installer must reload exactly once after applying')
assert(existing.profileStore.characters['Other-Forever']=='Alternate')
assert(existing.profileStore.profiles.Shared.options.tooltipOpacity==77)
assert(existing.profileStore.profiles['Dak Mode'].options.tooltipOpacity==33,'existing profile was replaced')

newSession('Dak',existing,false,{1280,720})
assert(displayed==1,'installer opened a second time')
local installed=addon.GetActiveProfileName()
assert(installed~='Shared' and installed~='Alternate','installer overwrote a previous profile')
local resized=assert(addon.GetInstallerPreviewPlan('dak',42))
near(existing.positions.player[1],resized.profile.positions.player[1],1,'saved layout did not adapt on login')
near(existing.positions.target[2],resized.profile.positions.target[2],1,'saved layout did not adapt on login')
if checkDakRaidAboveChat then
 assert(existing.installerLayout.revision==expectedInstallerRevision,'Dak setup lost the installer revision after reload')
 assert(equal(existing.groupPositions.raid,resized.profile.groupPositions.raid),
        'Dak raid placement did not track the resized chat layout')
 assert(not existing.nativeLayout.auction and not existing.nativeLayout.crafting,
        'new Dak setup saved an Auction House or professions position')
 local shared=assert(addon.ImportProfile(assert(addon.ExportProfile()),'Shared Dak layout'))
 assert(existing.profileStore.profiles[shared].installerLayout.revision==expectedInstallerRevision,
        'Sharing a Dak profile lost its installer revision')
end
assert(addon.OptionValue('unitFrameHealthStyle')=='green','installer default health appearance is not green')
local actionPlan,minimapAnchor
addon.ApplyInstallerActionBars=function(bars) actionPlan=bars end
addon.PositionInstallerMinimap=function(x,y) minimapAnchor={x,y} end
if nativeActionBars then
 assert(not addon.ApplyInstalledActionLayout and not resized.bars,'saved installer layout still controls action bars')
else
 addon.ApplyInstalledActionLayout()
 assert(actionPlan and equal(actionPlan,resized.bars),'native action order did not adopt the responsive plan')
end
addon.ApplyInstalledMinimapLayout()
near(minimapAnchor[1],resized.minimap.x-resized.width/2,.01,'installer minimap runtime x differs from preview')
near(minimapAnchor[2],resized.height/2-resized.minimap.y,.01,'installer minimap runtime y differs from preview')
local originalMinimapPosition=existing.minimapPosition
existing.minimapPosition={originalMinimapPosition[1]-13,originalMinimapPosition[2],growLeft=originalMinimapPosition.growLeft}
minimapAnchor=nil
addon.ApplyInstalledMinimapLayout()
assert(not minimapAnchor,'installer must respect a minimap adjustment')
existing.minimapPosition=originalMinimapPosition
local movedPlayer=existing.positions.player[1]-29
existing.positions.player[1]=movedPlayer
Dispatch('PLAYER_LOGOUT')
newSession('Dak',existing,false,{1600,900})
near(existing.positions.player[1],movedPlayer,.01,'screen adaptation overwrote a player adjustment')
near(existing.positions.target[2],addon.GetInstallerPreviewPlan('dak',42).profile.positions.target[2],1,
    'untouched position no longer tracks current screen')
local sourceProfile=copy(existing.profileStore.profiles[installed])

-- Another addon or change in native settings owns the current CVar.
currentMotion='2'
local count=#writes
local restoredBars=0
addon.RestoreInstallerActionBars=function() restoredBars=restoredBars+1 end
assert(addon.ResetInstallerLayout())
assert(reloads==2 and #writes==count and currentMotion=='2','reset clobbered a native setting')
assert(restoredBars==(nativeActionBars and 0 or 1),'reset changed native action bar ownership')
assert(existing.profileStore.profiles['Blizzard layout'].options.tooltipOpacity==37)
assert(existing.profileStore.profiles.Shared.options.tooltipOpacity==77)
assert(existing.profileStore.profiles[installed].options.unitFrames==sourceProfile.options.unitFrames)

newSession('Dak',existing,false)
assert(displayed==1,'stock layout must keep the once-per-account setup marker')
assert(existing.installerStock==true,'stock layout marker did not survive reload')
assert(addon.UsesBlizzardLayout(),'stock layout selection did not survive reload')
assert(not addon.OptionEnabled('unitFrames') and not addon.OptionEnabled('buttonBar'))
assert(DAMAGE_TEXT_FONT:lower()=='fonts\\frizqt__.ttf','reset left the Dak world combat font active')
assert(existing.profileStore.characters['Other-Forever']=='Alternate')

PlayerFrame=CreateFrame('Frame','PlayerFrame',UIParent)
TargetFrame=CreateFrame('Frame','TargetFrame',UIParent)
local function failStart() error('Dak display modules started on a Blizzard-only layout') end
addon.InitializeGameMenu,addon.InitializeButtonBar=failStart,failStart
addon.InitializeNativeLayout,addon.InitializeGroupRaid=failStart,failStart
addon.InitializeMinimap,addon.InitializeStandalonePlayerCastBar=failStart,failStart
assert(loadstring(sources.Core))('DakUnitFrames',addon)
Dispatch('PLAYER_LOGIN')
flush()
assert(PlayerFrame.parent==UIParent and TargetFrame.parent==UIParent and not DakUF_player)
assert(not existing.nameplateMotion and #writes==count,'stock login must not overwrite an externally changed CVar')
existing.nameplateMotion={original='2',applied='1'}
currentMotion='1'
combat=true
Dispatch('PLAYER_REGEN_ENABLED')
assert(currentMotion=='1' and existing.nameplateMotion)
combat=false
Dispatch('PLAYER_REGEN_ENABLED')
assert(currentMotion=='2' and not existing.nameplateMotion and #writes==count+1,
       'stock login did not restore the previous setting still owned by Dak')
local openedOptions=0
addon.OpenOptions=function() openedOptions=openedOptions+1 end
SlashCmdList.DAKUNITFRAMES('options')
assert(openedOptions==1 and displayed==1,'stock profile must retain access to Dak options')

newSession('Other',existing,false)
assert(addon.GetActiveProfileName()=='Alternate' and addon.OptionValue('tooltipOpacity')==42)
assert(displayed==1,'installer is per-account, not per-character')

-- A party pull on an initial login defers the launcher without consuming setup.
local fresh={}
newSession('Fresh',fresh,true)
assert(displayed==1 and not fresh.installerSeen)
combat=false
Dispatch('PLAYER_REGEN_ENABLED')
flush()
assert(displayed==2 and fresh.installerSeen)
local previousAddon=addon
newSession('Fresh',fresh,false)
assert(displayed==2 and addon~=previousAddon)
'''


RAID_MIGRATION_CHECKS = r'''
local function legacyDatabase(preset)
 local profile=assert(addon.BuildInstallerLayout(preset,2047,1151,'PRIEST',42,true)).profile
 profile.installerLayout={preset=preset,seed=42,width=2047,height=1151,class='PRIEST'}
 profile.options.unitFrameHealthStyle='class'
 profile.options.tooltipOpacity=73
 return {installerSeen=true,profileStore={profiles={Shared=profile}}}
end

local saved=legacyDatabase('dak')
local before=copy(saved.profileStore.profiles.Shared)
local intended=addon.BuildInstallerLayout('dak',2047,1151,'PRIEST',42).profile
assert(not equal(before.groupPositions.raid,intended.groupPositions.raid),'migration fixture must use the old raid anchor')
assert(before.nativeLayout.auction and before.nativeLayout.crafting,'migration fixture must include seeded Blizzard window positions')
before.nativeLayout.auction,before.nativeLayout.crafting=nil,nil
if checkNativeMailbox then before.nativeLayout.mailbox,before.nativeLayout.mailMessage=nil,nil end
if checkSquareMinimap then
 for _,key in ipairs({'objectives','playerBuffs','playerDebuffs'}) do before.nativeLayout[key]=intended.nativeLayout[key] end
end
newSession('Dak',saved,false)
assert(saved.installerLayout.revision==expectedInstallerRevision,'an existing Dak profile was not marked migrated')
assert(equal(saved.groupPositions.raid,intended.groupPositions.raid),'default raid did not move above chat')
assert(equal(saved.groupPositions.party,before.groupPositions.party),'migration moved the party frames')
assert(not saved.nativeLayout.auction and not saved.nativeLayout.crafting,'migration retained the installer-seeded Blizzard window positions')
assert(equal(saved.nativeLayout,before.nativeLayout),'migration moved another window')
assert(equal(saved.positions,before.positions),'migration changed unit frame anchors')
assert(saved.options.tooltipOpacity==73 and saved.options.unitFrameHealthStyle=='class','migration overwrote saved styling')
Dispatch('PLAYER_LOGOUT')
assert(saved.profileStore.profiles.Shared.installerLayout.revision==expectedInstallerRevision,'migration revision did not persist')
newSession('Dak',saved,false,{1280,720})
assert(equal(saved.groupPositions.raid,addon.GetInstallerPreviewPlan('dak',42).profile.groupPositions.raid),
       'migrated raid did not follow chat after a further resolution change')

local resized=legacyDatabase('dak')
newSession('Dak',resized,false,{640,360})
assert(resized.installerLayout.revision==expectedInstallerRevision,'resolution change skipped migrating a legacy Dak profile')
assert(equal(resized.groupPositions.raid,addon.GetInstallerPreviewPlan('dak',42).profile.groupPositions.raid),
       'resolution change did not migrate the raid anchor to the new compact layout')

local adjusted=legacyDatabase('dak')
local playerRaidPosition={63,257}
local auctionPosition={x=-62,y=175}
local craftingPosition={x=-65,y=237}
local adjustedProfile=adjusted.profileStore.profiles.Shared
adjustedProfile.groupPositions.raid=playerRaidPosition
adjustedProfile.nativeLayout.auction=auctionPosition
adjustedProfile.nativeLayout.crafting=craftingPosition
newSession('Dak',adjusted,false,{1280,720})
assert(equal(adjusted.groupPositions.raid,playerRaidPosition),'migration overwrote a customized raid anchor')
assert(equal(adjusted.nativeLayout.auction,auctionPosition),'migration overwrote a customized Auction House anchor')
assert(equal(adjusted.nativeLayout.crafting,craftingPosition),'migration overwrote a customized professions anchor')
assert(adjusted.installerLayout.revision==expectedInstallerRevision,'custom Dak profile migration did not finish')
Dispatch('PLAYER_LOGOUT')
newSession('Dak',adjusted,false,{1280,720})
assert(equal(adjusted.groupPositions.raid,playerRaidPosition),'reloading moved the customized raid anchor')

local ai=legacyDatabase(addon.GetInstallerPresets()[1].id)
local existingAI=copy(ai.profileStore.profiles.Shared)
existingAI.installerLayout.revision=expectedInstallerRevision
newSession('Dak',ai,false)
assert(equal(ai.groupPositions,existingAI.groupPositions),'Dak migration changed an AI preset anchor')
assert(equal(ai.installerLayout,existingAI.installerLayout),'Dak migration changed AI preset metadata')
assert(not ai.nativeLayout.auction and not ai.nativeLayout.crafting,'AI migration left installer-seeded Blizzard window positions')
'''


NATIVE_MAIL_MIGRATION_CHECKS = r'''
local presets={'dak'}
for _,preset in ipairs(addon.GetInstallerPresets()) do presets[#presets+1]=preset.id end
local function revisionOne(preset)
 local profile=assert(addon.BuildInstallerLayout(preset,2047,1151,'PRIEST',42,1)).profile
 assert(profile.nativeLayout.mailbox and profile.nativeLayout.mailMessage,
        'revision 1 must retain the old mailbox defaults for recognition')
 assert(not profile.nativeLayout.auction and not profile.nativeLayout.crafting)
 profile.installerLayout={preset=preset,seed=42,width=2047,height=1151,class='PRIEST',revision=1}
 return {installerSeen=true,profileStore={profiles={Shared=profile}}}
end
for _,preset in ipairs(presets) do
 local fresh=addon.BuildInstallerLayout(preset,2047,1151,'PRIEST',42).profile.nativeLayout
 assert(not fresh.bank and not fresh.mailbox and not fresh.mailMessage,
        'the installer should let Blizzard place Bank, Mailbox, and the mail reader')
 local db=revisionOne(preset)
 local previous=copy(db.profileStore.profiles.Shared.nativeLayout)
 previous.mailbox,previous.mailMessage=nil,nil
 if checkSquareMinimap then
  for _,key in ipairs({'objectives','playerBuffs','playerDebuffs'}) do previous[key]=fresh[key] end
 end
 newSession('Dak',db,false)
 assert(db.installerLayout.revision==expectedInstallerRevision and equal(db.nativeLayout,previous),
        'revision 1 migration must remove only untouched mailbox and mail reader defaults')
 Dispatch('PLAYER_LOGOUT')
 assert(db.profileStore.profiles.Shared.installerLayout.revision==expectedInstallerRevision)
end

local custom=revisionOne('dak')
local profile=custom.profileStore.profiles.Shared
local savedBank={x=-300,y=280}
local savedMailbox={x=-290,y=300,width=340,height=420}
local savedMessage={x=32,y=300}
profile.nativeLayout.bank,profile.nativeLayout.mailbox,profile.nativeLayout.mailMessage=
 savedBank,savedMailbox,savedMessage
newSession('Dak',custom,false,{1280,720})
assert(custom.installerLayout.revision==expectedInstallerRevision)
assert(equal(custom.nativeLayout.bank,savedBank) and equal(custom.nativeLayout.mailbox,savedMailbox)
 and equal(custom.nativeLayout.mailMessage,savedMessage),'migration lost explicitly saved positions')
Dispatch('PLAYER_LOGOUT')
newSession('Dak',custom,false)
assert(equal(custom.nativeLayout.bank,savedBank) and equal(custom.nativeLayout.mailbox,savedMailbox)
 and equal(custom.nativeLayout.mailMessage,savedMessage),'later login moved explicitly saved positions')
'''


SQUARE_MINIMAP_MIGRATION_CHECKS = r'''
local modes={'dak'}
for _,preset in ipairs(addon.GetInstallerPresets()) do modes[#modes+1]=preset.id end

local function revisionTwo(preset)
 local previous=assert(addon.BuildInstallerLayout(preset,2047,1151,'PRIEST',42,2))
 assert(previous.minimap.width~=previous.minimap.height,'revision 2 fixture must retain its rectangular viewport')
 local profile=previous.profile
 profile.installerLayout={preset=preset,seed=42,width=2047,height=1151,class='PRIEST',revision=2}
 return {installerSeen=true,profileStore={profiles={Shared=profile}}}
end

for _,preset in ipairs(modes) do
 local db=revisionTwo(preset)
 local intended=addon.BuildInstallerLayout(preset,2047,1151,'PRIEST',42)
 newSession('Dak',db,false)
 assert(db.installerLayout.revision==expectedInstallerRevision,'saved installer revision was not upgraded')
 assert(db.options.minimapSize==intended.minimap.width and db.options.minimapSize==intended.minimap.height,
        preset..' did not migrate to the new square viewport')
 assert(not db.options.minimapWidth and not db.options.minimapHeight,
        preset..' retained its replaced preset geometry')
 assert(equal(db.minimapPosition,intended.profile.minimapPosition),
        preset..' minimap migration failed to align its new viewport to its dock')
 Dispatch('PLAYER_LOGOUT')
 newSession('Dak',db,false,{1280,720})
 local resized=addon.GetInstallerPreviewPlan(preset,42)
 assert(db.options.minimapSize==resized.minimap.width and db.options.minimapSize==resized.minimap.height,
        preset..' new square minimap no longer responds to resolution changes')
end

local custom=revisionTwo('dak')
local profile=custom.profileStore.profiles.Shared
profile.options.minimapWidth,profile.options.minimapHeight=260,151
profile.minimapPosition={205,310,growLeft=false}
local customPosition=copy(profile.minimapPosition)
newSession('Dak',custom,false,{1280,720})
assert(equal(custom.minimapPosition,customPosition),'upgrade moved a manually placed minimap')
assert(custom.options.minimapSize==151 or
       (not custom.options.minimapSize and custom.options.minimapWidth==260 and custom.options.minimapHeight==151),
       'upgrade lost the smaller side of the custom legacy minimap')
'''


GROUP_ROLE_MIGRATION_CHECKS = r'''
local modes={'dak'}
for _,preset in ipairs(addon.GetInstallerPresets()) do modes[#modes+1]=preset.id end

local function previousLayout(preset)
 local profile=assert(addon.BuildInstallerLayout(preset,2047,1151,'PRIEST',42,3)).profile
 profile.installerLayout={preset=preset,seed=42,width=2047,height=1151,class='PRIEST',revision=3}
 return {installerSeen=true,profileStore={profiles={Shared=profile}}},profile
end

for _,preset in ipairs(modes) do
 assert(addon.BuildInstallerLayout(preset,2047,1151,'PRIEST',42).profile.options.showGroupRoles==true)
 local db,profile=previousLayout(preset)
 local groups,native=copy(profile.groupPositions),copy(profile.nativeLayout)
 newSession('Dak',db,false)
 assert(db.installerLayout.revision==4 and addon.OptionEnabled('showGroupRoles'),
        'preset roles did not become visible on the first login after upgrade')
 assert(equal(db.groupPositions,groups) and equal(db.nativeLayout,native),'role migration moved a window')
end

local db,profile=previousLayout('field-medic')
assert(profile.options.showGroupRoles==true)
profile.options.showGroupRoles=false
newSession('Dak',db,false)
assert(addon.OptionValue('showGroupRoles')==false,'migration overwrote an explicit role opt-out')
'''


def verify_installer_runtime(sources, *, dak_raid_above_chat=False, native_mailbox=False, square_minimap=False,
                             group_roles=False, native_action_bars=False):
    lua = LuaRuntime()
    lua.globals().sources = lua.table_from(sources)
    lua.globals().checkDakRaidAboveChat = dak_raid_above_chat
    lua.globals().checkNativeMailbox = native_mailbox
    lua.globals().checkSquareMinimap = square_minimap
    lua.globals().nativeActionBars = native_action_bars
    lua.globals().expectedInstallerRevision = 4 if group_roles else 3 if square_minimap else 2 if native_mailbox else 1
    lua.execute(RUNTIME_MOCK)
    lua.execute(RUNTIME_CHECKS)
    print("PASS: first-login setup, profile preservation, resolution adaptation, combat guard and stock reset")
    if dak_raid_above_chat:
        lua.execute(RAID_MIGRATION_CHECKS)
        print("PASS: installer migration updates the Dak raid and restores Blizzard window defaults while preserving player changes")
    if native_mailbox:
        lua.execute(NATIVE_MAIL_MIGRATION_CHECKS)
        print("PASS: installer leaves Bank and Mailbox native and migrates only preset mail positions")
    if square_minimap:
        lua.execute(SQUARE_MINIMAP_MIGRATION_CHECKS)
        print("PASS: installer upgrades square minimap presets while preserving manual positions and sizes")
    if group_roles:
        lua.execute(GROUP_ROLE_MIGRATION_CHECKS)
        print("PASS: installer enables assigned group role icons and preserves customized positions and explicit opt-outs")


WINDOW_CHECKS = r'''
displayed,reloads,currentMotion,writes=0,0,'0',{}
local random=math.random
function math.random(lower,upper)
 return upper==1000000000 and 732123456 or random(lower,upper)
end
local existing={installerSeen=true,options={tooltipOpacity=74}}
newSession('Dak',existing,false,{800,450},true)
assert(not DakUIInstallerWindow,'installer window should be created lazily')
assert(Settings.registered and Settings.registered.name=='Dak UI')
local install
for _,widget in ipairs(frames) do
 if widget.kind=='Button' and widget:GetText()=='Installer' and widget.parent==Settings.registered.frame then
  install=widget
 end
end
assert(install and install.scripts.OnClick,'installer is not available in Blizzard addon options')
install.scripts.OnClick(install)
local window=assert(DakUIInstallerWindow)
assert(window:IsShown() and window.plan.id=='dak')
if nativeActionBars then
 local editModeHint
 for _,widget in ipairs(frames) do
  if widget.kind=='FontString' and string.find(widget:GetText() or '','Blizzard Edit Mode for action bars',1,true) then
   editModeHint=widget
  end
 end
 assert(editModeHint and editModeHint:IsVisible(),'installer should indicate where to adjust action bars')
end
assert(UISpecialFrames[1]=='DakUIInstallerWindow','Escape must dismiss setup')
assert(window:GetScale()*window:GetHeight()<=450 and window:GetScale()*window:GetWidth()<=800)
assert(window.healthStyle=='green' and #window.healthChoices==2)
local before=copy(existing)

function click(button)
 assert(button:IsVisible() and button:IsEnabled())
 assert(button.scripts.OnClick)(button)
end

click(window.ai)
assert(window.plan.id~='dak' and #window.presetButtons==5)
for _,button in ipairs(window.presetButtons) do
 click(button)
 assert(window.plan.id==button.preset.id,'AI preview must follow the selected preset')
end
local function button(label)
 for _,widget in ipairs(frames) do
  if widget.kind=='Button' and widget:GetText()==label then return widget end
 end
 error('missing installer action: '..label)
end
local selected=window.plan.id
click(button('Shuffle'))
assert(window.plan.id~=selected,'shuffle immediately repeated the current preset')
local targetOfTargetHealth
if checkTargetOfTargetHealth then
 for index,rect in ipairs(window.plan.preview) do
  if rect.id=='targettarget' then targetOfTargetHealth=window.markers[index].healthGradient end
 end
 assert(targetOfTargetHealth and targetOfTargetHealth:IsShown(),
        'Blizzard Green preview omitted target-of-target health')
end
local beforeHealthChoice=copy(window.plan)
click(window.healthChoices[2])
assert(window.healthStyle=='class' and equal(beforeHealthChoice,window.plan),
       'health choice must repaint without changing layout geometry')
if checkTargetOfTargetHealth then
 assert(not targetOfTargetHealth:IsShown(),'Class Colors left the target-of-target gradient visible')
end
assert(reloads==0 and equal(before,existing),'preview controls changed account/profile')

click(window.reset)
assert(window.confirmation:IsShown() and not window.apply:IsEnabled())
assert(reloads==0 and equal(before,existing),'reset started without confirmation')
click(button('Cancel'))
assert(not window.confirmation:IsShown() and window.apply:IsEnabled())

combat=true
Dispatch('PLAYER_REGEN_DISABLED')
assert(not window.apply:IsEnabled() and not window.reset:IsEnabled())
window.apply.scripts.OnClick(window.apply)
window.confirm.scripts.OnClick(window.confirm)
assert(reloads==0 and equal(before,existing),'installer changed settings while combat-locked')
combat=false
Dispatch('PLAYER_REGEN_ENABLED')
assert(window.apply:IsEnabled() and window.reset:IsEnabled())

UIParent:SetSize(2560,1080)
Dispatch('DISPLAY_SIZE_CHANGED')
assert(window.plan.width==2560 and window.plan.height==1080)
local preset,seed=window.plan.id,window.plan.seed
click(window.apply)
assert(reloads==1 and not window:IsShown())
newSession('Dak',existing,false,{2560,1080})
assert(existing.installerLayout and existing.installerLayout.preset==preset
       and existing.installerLayout.seed==seed,'an actual AI selection lost its seed or installer metadata after reload')
assert(addon.OptionValue('unitFrameHealthStyle')=='class','health appearance choice was not installed')
local original=addon.GetActiveProfileName()
local payload=assert(addon.ExportProfile())
local copyName=assert(addon.ImportProfile(payload,'Shared AI layout'))
assert(existing.profileStore.profiles[copyName].installerLayout.seed==seed,'AI layout sharing lost its seed')
assert(addon.GetActiveProfileName()==original)

newSession('Dak',existing,false,{2560,1080},true)
assert(addon.ShowInstaller())
window=DakUIInstallerWindow
click(window.reset)
assert(reloads==1 and window.confirmation:IsShown())
click(window.confirm)
assert(reloads==2 and not window:IsShown())
newSession('Dak',existing,false)
assert(addon.UsesBlizzardLayout())
'''


def verify_installer_window(sources, *, target_of_target_health=False, native_action_bars=False):
    lua = LuaRuntime()
    lua.globals().sources = lua.table_from(sources)
    lua.globals().checkTargetOfTargetHealth = target_of_target_health
    lua.globals().nativeActionBars = native_action_bars
    lua.execute(RUNTIME_MOCK)
    lua.execute(WINDOW_CHECKS)
    print("PASS: first-run window, five selectable AI modes, shuffle, geometry preview, confirmed reset and shared AI seeds")
    if target_of_target_health:
        print("PASS: installer previews target-of-target health in Blizzard Green and Class Colors")
