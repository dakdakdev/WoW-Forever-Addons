"""Select installer components in the real window and re-open the resulting profiles."""

from pathlib import Path

from lupa.lua51 import LuaRuntime

if __package__:
    from .test_installer import RUNTIME_MOCK
else:
    from test_installer import RUNTIME_MOCK

MODULES = ('InstallerLayouts','Installer','InstallerWindow','Options','Profiles','Core','FloatingCombatText')

SCENARIOS = r"""
function frameMethods:GetVerticalScrollRange() return 0 end
local function click(button)
 assert(button:IsVisible() and button:IsEnabled())
 button.scripts.OnClick(button)
end
local function scopeButton(w,scope)
 assert(#w.scopeButtons==4)
 for _,b in ipairs(w.scopeButtons) do
  if b.scope==scope then return b end
 end
 error('Missing scope: '..scope)
end
local function checkPlan(plan,scope)
 local units,plates,all=scope~='plates',scope~='units',scope=='all'
 local seen={}
 for _,rect in ipairs(plan.preview) do seen[rect.id]=true end
 assert((seen.player==true)==units and (seen.cast==true)==units)
 assert((seen.party==true)==units and (seen.raid==true)==units)
 assert((seen.minimap==true)==all and (seen.chat==true)==all)
 assert((seen.nameplates==true)==plates)
 if not units then assert(#plan.preview==1 and not plan.profile.positions) end
 local p=plan.profile
 assert((p.installerScope or 'all')==scope)
 assert((p.nativeLayout~=nil)==all and (p.minimapPosition~=nil)==all)
 assert((p.options.unitFrames==true)==units and (p.options.nameplates==true)==plates)
 assert((p.options.nameplateWidth~=nil)==plates and (p.options.partyCellWidth~=nil)==units)
end
local function nav(text)
 for _,frame in ipairs(frames) do
  if frame.kind=='Button' and frame:GetText()==text and frame:IsVisible() then return true end
 end
 return false
end
local function has(key)
 for _,frame in ipairs(frames) do
  if frame.entry and frame.entry.key==key and frame:IsVisible() then return true end
 end
 return false
end

-- Do not take over an untouched UI while a new user is still choosing.
displayed,reloads,currentMotion,writes=0,0,'0',{}
character,combat='Dak',false
setup({1366,768})
addon={NewUIFontString=function(parent) return parent:CreateFontString() end, StyleUIButton=noop,
 InitializeGameMenu=function() error('initialized before choosing') end,
 InitializeMinimap=function() error('minimap changed before choosing') end}
for _,key in ipairs({'Profiles','FloatingCombatText','InstallerLayouts','Installer','InstallerWindow','Options','Core'}) do
 assert(loadstring(sources[key],key))('DakUnitFrames',addon)
end
Dispatch('ADDON_LOADED','DakUnitFrames')
Dispatch('VARIABLES_LOADED')
Dispatch('PLAYER_LOGIN')
flush()
local w=DakUIInstallerWindow
assert(w:IsShown() and w.scope=='all' and addon.UsesBlizzardLayout())
assert(not DakUF_player and not DakUFMoveButton and #writes==0 and reloads==0)
addon.HideInstaller()
assert(addon.UsesBlizzardLayout() and not w:IsShown())
SlashCmdList.DAKUNITFRAMES('install')
click(scopeButton(w,'plates'))
click(w.apply)
assert(reloads==1 and not DakUnitFramesDB.installerPending)
newSession('Dak',DakUnitFramesDB,false)
assert(not addon.UsesBlizzardLayout() and addon.GetInstallScope()=='plates')

for _,scope in ipairs({'units','both','plates','all'}) do
 local units,plates,all=scope~='plates',scope~='units',scope=='all'
 local db={installerSeen=true,options={tooltipOpacity=77},positions={player={-131,41}}}
 newSession('Dak',db,false,{800,450},true)
 assert(addon.ShowInstaller())
 local w=DakUIInstallerWindow
 assert(w.scope=='all' and scopeButton(w,'all').selected)
 local before,initial=copy(db),reloads
 assert(not addon.ApplyInstallerPlan(w.plan,'class','invalid'))
 assert(not addon.GetInstallerPreviewPlan('dak',1,'invalid'))
 click(scopeButton(w,scope))
 assert(w.scope==scope and scopeButton(w,scope).selected)
 assert(w.healthChoices[1]:IsVisible()==units and w.sampleLabel:IsVisible()==(not units))
 checkPlan(w.plan,scope)
 click(w.ai)
 for _,preset in ipairs(w.presetButtons) do
  click(preset)
  checkPlan(w.plan,scope)
 end
 click(w.shuffle)
 local preset,seed=w.plan.id,w.plan.seed
 UIParent:SetSize(1920,1080)
 Dispatch('UI_SCALE_CHANGED')
 assert(w.scope==scope and w.plan.id==preset and w.plan.seed==seed)
 checkPlan(w.plan,scope)
 if units then click(w.healthChoices[2]) end
 click(w.reset)
 for _,b in ipairs(w.scopeButtons) do assert(not b:IsEnabled()) end
 assert(equal(db,before) and reloads==initial)
 addon.HideInstaller()
 assert(addon.ShowInstaller() and w.scope=='all' and w.plan.id=='dak')
 click(scopeButton(w,scope))
 click(w.ai)
 preset,seed=w.plan.id,w.plan.seed
 if units then click(w.healthChoices[2]) end
 combat=true
 Dispatch('PLAYER_REGEN_DISABLED')
 assert(not w.apply:IsEnabled())
 w.apply.scripts.OnClick()
 assert(equal(db,before) and reloads==initial)
 combat=false
 Dispatch('PLAYER_REGEN_ENABLED')
 click(w.apply)
 assert(reloads==initial+1 and not w:IsShown())
 assert(db.profileStore.profiles.Shared.options.tooltipOpacity==77)
 assert(db.profileStore.profiles.Shared.positions.player[1]==-131)
 newSession('Dak',db,false,{2560,1440},true)
 assert(addon.GetInstallScope()==scope and db.installerLayout.seed==seed)
 assert(addon.OptionEnabled('unitFrames')==units and addon.OptionEnabled('raidFrames')==units)
 assert(addon.OptionEnabled('nameplates')==plates and addon.OptionEnabled('nameplateFriendly')==plates)
 assert(addon.OptionEnabled('showPlayerSurnames'))
 for _,key in ipairs({'chat','minimap','buttonBar','tooltips','floatingCombatTextFont','itemAdvice'}) do
  assert(addon.OptionEnabled(key)==all,key..' in '..scope)
 end
 if not all then
  assert(not db.nativeLayout and not db.minimapPosition and not db.tooltipLayout and not db.goldTrackerLayout)
  assert(not db.options.minimapSize)
 end
 if units then
  local target=addon.GetInstallerPreviewPlan(preset,seed,scope).profile.positions.target
  assert(equal(target,db.positions.target) and db.options.unitFrameHealthStyle=='class')
 else
  assert(not next(db.positions) and not db.options.unitFrameHealthStyle and not next(db.castPositions))
 end
 local active=addon.GetActiveProfileName()
 local imported=assert(addon.ImportProfile(assert(addon.ExportProfile()),'Imported layout'))
 local copied=assert(addon.CreateProfileCopy('Copied layout'))
 for _,name in ipairs({active,imported,copied}) do assert((db.profileStore.profiles[name].installerScope or 'all')==scope) end
 assert(addon.ShowInstaller() and DakUIInstallerWindow.scope==scope)
 assert(DakUIInstallerWindow.plan.id==preset and DakUIInstallerWindow.plan.seed==seed)
 addon.SetUIFont=noop
 addon.OpenOptions()
 assert(DakUIOptionsWindow.page:GetText()==(units and 'Unit Frames' or 'Nameplates'))
 assert(nav('Nameplates')==plates and nav('Unit Frames')==units and nav('Party & Raid')==units)
 assert(nav('Minimap')==all and nav('Tooltips')==all and nav('Gold Tracker')==all)
 assert(nav('Installer') and nav('Profiles') and nav('Spell Cues'))
 addon.OpenOptions('Spell Cues')
 assert(has('nameplateDangerCasts')==plates and has('priestPurgeCue')==units)
 addon.OpenOptions(plates and 'Nameplates' or 'Unit Frames')
 assert(has('showPlayerSurnames'))
 if not all then
  addon.OpenOptions('Chat')
  assert(DakUIOptionsWindow.page:GetText()~='Chat')
  local query=DakUIOptionsWindow.search
  query:SetText('minimap')
  query.scripts.OnTextChanged(query)
  assert(not nav('Minimap'))
 end
 addon.ClearInstallerLayout()
 Dispatch('PLAYER_LOGOUT')
 newSession('Dak',db,false)
 assert(addon.GetInstallScope()==scope and not db.installerLayout)
 assert(addon.LoadProfile('Shared'))
 newSession('Dak',db,false)
 assert(addon.GetInstallScope()=='all' and addon.OptionEnabled('minimap') and db.options.tooltipOpacity==77)
 assert(addon.LoadProfile(imported))
 newSession('Dak',db,false)
 assert(addon.GetInstallScope()==scope)
 assert(addon.ResetInstallerLayout())
 newSession('Dak',db,false)
 assert(addon.UsesBlizzardLayout() and not addon.OptionEnabled('nameplates') and not addon.OptionEnabled('unitFrames'))
end
"""


def verify_install_choices(sources):
    lua = LuaRuntime()
    lua.globals().sources = lua.table_from({key:sources.get(key) or sources[key+'.lua'] for key in MODULES})
    lua.execute(RUNTIME_MOCK + SCENARIOS)
    print('PASS: first installation waits for confirmation and reopens through /dakui install')
    print('PASS: four installer choices across Dak Mode and five presets, resize, combat and cancellation')
    print('PASS: filtered settings and search, profile copy, import/export, resets and switching back to full')


if __name__ == '__main__':
    root = Path(__file__).resolve().parents[1] / 'DakUnitFrames'
    verify_install_choices({key:(root / (key+'.lua')).read_text(encoding='utf-8-sig') for key in MODULES})
