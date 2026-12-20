"""Check clean installs, profile recovery, imported choices and the first alt."""
from pathlib import Path
from lupa.lua51 import LuaRuntime
if __package__:
    from .test_installer import RUNTIME_MOCK
else:
    from test_installer import RUNTIME_MOCK

MODULES = ('InstallerLayouts', 'Installer', 'Options', 'Profiles', 'Core', 'FloatingCombatText')

FRESH = r"""
displayed,reloads,currentMotion,writes=0,0,'0',{}
character,combat='Main',false
setup({1920,1080})
addon={NewUIFontString=function(parent) return parent:CreateFontString() end, StyleUIButton=noop,
 OpenInstaller=function() displayed=displayed+1;return true end}
for _,key in ipairs({'Profiles','FloatingCombatText','InstallerLayouts','Installer','Options','Core'}) do
 assert(loadstring(sources[key],key))('DakUnitFrames',addon)
end
Dispatch('ADDON_LOADED','DakUnitFrames')
Dispatch('VARIABLES_LOADED')
Dispatch('PLAYER_LOGIN')
flush()
local db=DakUnitFramesDB
assert(type(db)=='table' and addon.UsesBlizzardLayout() and db.installerPending==true)
assert(displayed==1 and not DakUF_player and not DakUFMoveButton and #writes==0 and reloads==0)
if choice=='reset' then
 assert(addon.ResetInstallerLayout())
elseif choice=='paste' then
 local code='DAKUI1:t2:s4:names7:Privates8:settingst1:s14:installerScopes6:plates'
 local profile=assert(addon.ImportProfile(code))
 assert(addon.LoadProfile(profile))
 choice='plates'
else
 if choice=='both' then
  Dispatch('PLAYER_LOGOUT')
  newSession('Main',db,false)
  assert(db.installerPending and displayed==1)
 end
 local preset=addon.GetInstallerPreviewPlan('dak',11,choice)
 assert(addon.ApplyInstallerPlan(preset,'class',choice))
end
assert(reloads==1 and not db.installerPending)
local personal=db.profileStore.characters['Main-Forever']
assert(personal and personal~='Shared')
newSession('Alt',db,false)
assert(addon.GetActiveProfileName()=='Shared' and not db.installerLayout)
if choice=='reset' then
 assert(addon.UsesBlizzardLayout() and not addon.OptionEnabled('nameplates'))
else
 assert(addon.GetInstallScope()==choice,'first alt enabled modules outside '..choice)
 assert(addon.OptionEnabled('unitFrames')==(choice~='plates'))
 assert(addon.OptionEnabled('nameplates')==(choice~='units'))
 assert(addon.OptionEnabled('minimap')==(choice=='all'))
 assert(addon.OptionEnabled('floatingCombatTextFont')==(choice=='all'))
end
db.options.tooltipOpacity=57
Dispatch('PLAYER_LOGOUT')
assert(db.profileStore.profiles[personal].options.tooltipOpacity~=57)
newSession('Main',db,false)
assert(addon.GetActiveProfileName()==personal)
assert(db.options.tooltipOpacity~=57)
"""

OLD = r"""
displayed,reloads,currentMotion,writes=0,0,'0',{}
local db={installerSeen=true,options={tooltipOpacity=76,questAutoTurnIn=true},sizes=17,
          positions={target='damaged',player={101,91}},profileStore={characters=4,profiles='old'}}
newSession('Main',db,false)
assert(type(db.profileStore.characters)=='table' and db.positions.player[2]==91 and not db.positions.target)
assert(type(db.sizes)=='table' and db.options.tooltipOpacity==76 and db.options.questAutoTurnIn)
local copied=assert(addon.CreateProfileCopy('Local'))
local imported=assert(addon.ImportProfile(assert(addon.ExportProfile()),'Imported'))
local saved=db.profileStore.profiles
assert(saved[copied].options.questAutoTurnIn and db.options.questAutoTurnIn)
assert(not saved[imported].options.questAutoTurnIn,'pasted profile enabled automatic turn-in')
assert(saved[imported].options.tooltipOpacity==76 and saved[imported].positions.player[1]==101)
assert(addon.ApplyInstallerPlan(addon.GetInstallerPreviewPlan('dak',7,'plates'),'green','plates'))
newSession('Alt',db,false)
assert(addon.GetInstallScope()=='all' and db.options.questAutoTurnIn and db.options.tooltipOpacity==76)
assert(addon.LoadProfile(imported))
newSession('Alt',db,false)
assert(not addon.OptionEnabled('questAutoTurnIn') and addon.OptionValue('tooltipOpacity')==76)
"""

DAMAGED = r"""
displayed,reloads,currentMotion,writes=0,0,'0',{}
local saved={Shared={options={tooltipOpacity=77}},[3]={installerStock=true}}
for i=1,24 do saved['Old '..i]=42 end
local db={installerSeen=true,profileStore={characters={['Main-Forever']='Old 5'},profiles=saved}}
newSession('Main',db,false)
assert(addon.GetActiveProfileName()=='Shared' and db.options.tooltipOpacity==77)
assert(addon.CreateProfileCopy('Recovered'),'unusable rows exhausted the profile list')
assert(addon.ResetInstallerLayout())
assert(type(db.profileStore.characters['Main-Forever'])=='string','reused a malformed stock profile')
newSession('Main',db,false)
assert(addon.UsesBlizzardLayout())
assert(saved.Shared.options.tooltipOpacity==77 and saved.Recovered.options.tooltipOpacity==77)

-- A custom Shared profile or an existing assignment always wins over a
-- leftover pending flag. Do not reset these users to a narrow scope.
for _,db in ipairs({
 {installerPending=true,options={tooltipOpacity=67}},
 {installerPending=true,profileStore={profiles={Other={options={}}},characters={['Old-Forever']='Other'}}},
}) do
 newSession('Main',db,false)
 local before=copy(db.profileStore.profiles.Shared)
 local preset=addon.GetInstallerPreviewPlan('dak',11,'units')
 assert(addon.ApplyInstallerPlan(preset,'green','units'))
 assert(equal(before,db.profileStore.profiles.Shared))
end
"""

def verify_profile_resilience(sources):
    scripts = {m: sources[m + '.lua'] for m in MODULES}
    for block, value, scope in [(FRESH, None, s) for s in ('units','plates','both','all','reset','paste')] + [
            (FRESH, 7, 'units'), (FRESH, 'broken', 'both'), (OLD, None, None), (DAMAGED, None, None)]:
        lua = LuaRuntime()
        lua.globals().sources = lua.table_from(scripts)
        lua.globals().choice = scope
        lua.globals().DakUnitFramesDB = value
        lua.execute(RUNTIME_MOCK + block)
    print("PASS: fresh profile scope across characters, Blizzard reset, legacy recovery and manual quest turn-in on import")

if __name__ == '__main__':
    root = Path(__file__).resolve().parents[1] / 'DakUnitFrames'
    verify_profile_resilience({m + '.lua': (root / (m + '.lua')).read_text(encoding='utf-8-sig') for m in MODULES})
