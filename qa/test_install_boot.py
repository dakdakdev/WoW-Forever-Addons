"""Boot the packaged login and layout code under each installer choice."""

from pathlib import Path

from lupa.lua51 import LuaRuntime

if __package__:
    from .test_installer import RUNTIME_MOCK
else:
    from test_installer import RUNTIME_MOCK


MODULES = ("Profiles", "InstallerLayouts", "Installer", "Options", "FloatingCombatText", "LayoutTools", "Core")

CHECKS = r"""
local units,plates,all=scope~='plates',scope~='units',scope=='all'
character,combat,displayed,reloads='Dak',false,0,0
print=noop
setup({1920,1080})
currentMotion,writes='0',{}
DakUnitFramesDB={installerSeen=true}
if not all then DakUnitFramesDB.installerScope=scope end
if ownership then
 DakUnitFramesDB.nameplateMotion={original='0',applied='1'}
 currentMotion=ownership=='external' and '2' or '1'
 combat=ownership=='combat'
 -- Old or imported values must not start a module excluded by the install.
 DakUnitFramesDB.options={nameplates=true,nameplateFriendly=true,gameMenuSkin=true,
                         chat=true,minimap=true,floatingCombatTextFont=true}
end

function frameMethods:CreateMaskTexture() return self:CreateTexture() end
function frameMethods:GetStatusBarTexture() return self:CreateTexture() end
function frameMethods:SetFont(path) self.path=path;return true end
function frameMethods:GetFont() return self.path end
function UnitExists() return false end
function RegisterUnitWatch(frame) frame.watched=true end
function UnregisterUnitWatch(frame) frame.watched=false end
AnchorUtil={FlowLayoutAxis={Horizontal=0},FlowDirection={Right=1,Up=1}}
for _,name in ipairs({'PlayerFrame','TargetFrame','Minimap','PlayerCastingBarFrame'}) do
 CreateFrame('Frame',name,UIParent)
end
local calls={}
local function spy(name,allowed)
 return function()
  assert(allowed,scope..' called excluded module '..name)
  calls[name]=(calls[name] or 0)+1
 end
end
addon={
 NewUIFontString=function(parent) return parent:CreateFontString() end,
 StyleUIButton=noop, ShowAlignmentGrid=noop, HideAlignmentGrid=noop,
 GetDefaultLayout=function() return {190,42,12},{0,0} end,
 GetExecuteRule=noop, CreateCastBar=function(parent) return CreateFrame('Frame',nil,parent) end,
 InGroupRaid=function() return false end,
 GetGroupLayout=function() return 175,45,20,200,1,5,5 end,
 CreateGroupBars=function(cell) return CreateFrame('StatusBar',nil,cell), CreateFrame('StatusBar',nil,cell) end,
 SetRoundedBarOutline=noop,
}
for _,key in ipairs({'Profiles','InstallerLayouts','Installer','Options','FloatingCombatText','LayoutTools'}) do
 assert(loadstring(sources[key],key))('DakUnitFrames',addon)
end
assert((DAMAGE_TEXT_FONT~=stockFont)==all,scope..' initial combat font')
for _,name in ipairs({
 'InitializeGameMenu','InitializeGoldTracker','InitializeMinimap','ApplyInstalledMinimapLayout',
 'InitializeBagBar','InitializeBagWindow','InitializeButtonBar','InitializeDamageMeter',
 'InitializeChat','InitializeObjectives','InitializeWorldMap','InitializeCrafting','InitializeTooltips',
 'InitializeAuction','InitializeMailbox','InitializePlayerAuras','InitializeBankWindow',
 'InitializeQuestTimers','InitializeQuestTurnIn','InitializeItemAdvice','InitializeCharacterWindows',
 'InitializeTalents','InitializeTrainer','InitializeCollections','InitializeUtilityWindows',
 'InitializeSocialWindows','InitializeLFGWindow','InitializeLFGMemberLookup','InitializeLootWindows',
 'InitializeNativeLayout','InitializeDungeonGoals','InitializeContextViews',
 'ShowNativeLayout','ShowTooltipLayout','ShowGoldTrackerLayout','ShowDungeonGoalsLayout',
 'HideNativeLayout','HideTooltipLayout','HideGoldTrackerLayout','HideDungeonGoalsLayout',
 'SetMinimapEditing','SetLootRollLayoutEditing','SetContextViewsEditing','SetNativeWindowPreviews',
 'ResetMinimapPosition','ResetNativeLayout','ResetLootRollLayout','ResetTooltipLayout',
 'ResetGoldTrackerLayout','ResetDungeonGoalsLayout','OpenLootHistory','OpenDungeonGoals',
 'RefreshMinimap','RefreshChat','RefreshButtonBar','RepriceGoldTracker',
}) do addon[name]=spy(name,all) end
for _,name in ipairs({'InitializeGroupRaid','SetGroupLayoutPreview','ApplyGroupLayout',
 'SetStandalonePlayerCastPreview','ResetCastBarLayout','RefreshCastBars'}) do
 addon[name]=spy(name,units)
end
addon.InitializeStandalonePlayerCastBar=function(_,_,owner)
 assert(units and owner and owner==DakUF_player,'standalone cast started without a unit frame')
 PlayerCastingBarFrame:SetParent(owner)
end
addon.CreateNameplateController=function(options)
 assert(plates,scope..' created a nameplate controller')
 calls.createPlate=(calls.createPlate or 0)+1
 return {
  Apply=function()
   local settings=options()
   assert(settings.enabled and settings.friendly,'missing enemy or friendly plate controller')
  end,
  IsActive=function() return true,false end,
 }
end
addon.ShowNameplateLayout=spy('platePreview',plates)
addon.HideNameplateLayout=spy('plateHide',plates)
addon.ResetNameplateLayout=spy('plateReset',plates)
assert(loadstring(sources.Core,'Core'))('DakUnitFrames',addon)
Dispatch('ADDON_LOADED','DakUnitFrames')
Dispatch('VARIABLES_LOADED')
Dispatch('PLAYER_LOGIN')
Dispatch('PLAYER_ENTERING_WORLD',true,false)
flush()
assert(addon.GetInstallScope()==scope)
assert((DAMAGE_TEXT_FONT~=stockFont)==all,scope..' world combat font')
assert((PlayerFrame.parent~=UIParent)==units and (TargetFrame.parent~=UIParent)==units,
       scope..' Blizzard player and target visibility')
assert((PlayerCastingBarFrame.parent~=UIParent)==units,scope..' native casting bar')
for _,unit in ipairs({'player','target','targettarget'}) do
 local f=_G['DakUF_'..unit]
 assert((f~=nil)==units and (not f or f.watched),scope..' player and target unit watchers')
end
assert((calls.InitializeGroupRaid==1)==units,scope..' group frames')
assert((calls.createPlate==1)==plates,scope..' nameplate controller')
assert((calls.InitializeMinimap==1)==all and (DakUFMoveButton~=nil)==all,scope..' minimap fallback button')
assert((calls.InitializeNativeLayout==1)==all and (calls.InitializeChat==1)==all,scope..' native layout and chat')
assert((calls.InitializeItemAdvice==1)==all and (calls.InitializeButtonBar==1)==all,scope..' tooltips and action bars')
if ownership=='combat' then
 assert(#writes==0 and currentMotion=='1','changed motion in combat')
 combat=false
 Dispatch('PLAYER_REGEN_ENABLED')
end
if plates then
 assert(currentMotion=='1' and #writes==1 and DakUnitFramesDB.nameplateMotion.original=='0')
elseif ownership=='ours' or ownership=='combat' then
 assert(currentMotion=='0' and #writes==1 and not DakUnitFramesDB.nameplateMotion,'restore owned CVar')
elseif ownership=='external' then
 assert(currentMotion=='2' and #writes==0 and not DakUnitFramesDB.nameplateMotion,'respect external CVar')
else
 assert(currentMotion=='0' and #writes==0, 'units-only changed a native plate CVar')
end

local command=assert(SlashCmdList.DAKUNITFRAMES)
-- A previously registered callback must not restart an excluded module.
if UIParent.scripts.OnSizeChanged then UIParent.scripts.OnSizeChanged(UIParent) end
for _,key in ipairs({'minimap','chat','buttonBar','itemAdvice','itemAdviceCut','hideCastBars','nameplates'}) do
 addon.ApplyOption(key)
end
command('move')
assert(DakUILayoutWindow and DakUILayoutWindow:IsShown())
local function visibleButton(text)
 for _,frame in ipairs(frames) do
  if frame.kind=='Button' and frame:GetText()==text and frame:IsVisible() and frame:IsEnabled() then return frame end
 end
end
assert((visibleButton('Party 5')~=nil)==units,scope..' group preview button')
assert((visibleButton('Show window previews')~=nil)==all,scope..' native preview button')
assert((calls.platePreview==1)==plates,scope..' plate preview')
if all then
 local button=visibleButton('Show window previews')
 button.scripts.OnClick(button)
 assert(calls.SetNativeWindowPreviews and calls.ShowTooltipLayout)
end
combat=true
Dispatch('PLAYER_REGEN_DISABLED')
combat=false
Dispatch('PLAYER_REGEN_ENABLED')
assert(not DakUILayoutWindow:IsShown())
command('unlock')
command('lock')
command('reset')
assert((calls.plateReset~=nil)==plates,scope..' plate reset')
assert((calls.ResetCastBarLayout~=nil)==units,scope..' cast reset')
assert(addon.GetInstallScope()==scope,scope..' reset lost the selection')
command('loot')
command('goals')
if not units then
 local original=DakUnitFramesDB.showBlizzard
 command('blizzard')
 assert(DakUnitFramesDB.showBlizzard==original,'disabled unit frame command changed visibility')
end
assert((calls.OpenLootHistory~=nil)==all and (calls.OpenDungeonGoals~=nil)==all)
Dispatch('PLAYER_LOGOUT')
local profile=assert(DakUnitFramesDB.profileStore.profiles.Shared)
assert((profile.installerScope or 'all')==scope and reloads==0)
"""


def verify_install_boot(sources):
    scripts = {mod: sources[mod] if mod in sources else sources[mod + ".lua"] for mod in MODULES}
    for scope, ownership in (("units", None), ("plates", None), ("both", None), ("all", None),
                             ("units", "ours"), ("units", "external"), ("units", "combat")):
        lua = LuaRuntime()
        lua.globals().sources = lua.table_from(scripts)
        lua.globals().scope = scope
        lua.globals().ownership = ownership
        lua.execute(RUNTIME_MOCK + CHECKS)
    print("PASS: each installer choice isolates login, native frames, combat font, layout editing, reset and commands")
    print("PASS: unit frames alone restore only the nameplate setting still owned by Dak")


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_install_boot({key: (root / f"{key}.lua").read_text(encoding="utf-8-sig") for key in MODULES})
