"""Exercise profile identity reads against live and restricted Forever APIs."""
from pathlib import Path

from lupa.lua51 import LuaRuntime


MOCK = r"""
addon={}
function InCombatLockdown() return false end
function ReloadUI() reloads=(reloads or 0)+1 end
function CreateFrame()
 local frame={}
 function frame:RegisterEvent(event) assert(event=='PLAYER_LOGOUT') end
 function frame:SetScript(event,fn) assert(event=='OnEvent');logout=fn end
 return frame
end
function print(message) warning=message end
-- A string sentinel behaves like a valid profile key if a guard is missed.
secret='Hidden'
function issecretvalue(value) return value==secret end
function UnitFullName() return 'Dak','Forever' end
function UnitName() calls=(calls or 0)+1;return 'Dak','Fi' end
function GetNormalizedRealmName() normalized=(normalized or 0)+1;return 'Forever' end
function GetRealmName() fallback=(fallback or 0)+1;return 'Forever' end
profiles={Shared={options={floatingCombatTextFont=false,alpha=35}},
          Priest={options={floatingCombatTextFont=true,alpha=75}}}
characters={['Dak-Forever']='Priest',['Hidden-Forever']='Priest',
            ['Dak-Hidden']='Priest',['Dak-']='Priest'}
DakUnitFramesDB={profileStore={profiles=profiles,characters=characters}}
"""

RESTRICTED = r"""
local choice,ready=addon.GetStartupProfileOption('floatingCombatTextFont',true)
assert(not ready and choice==nil, 'unresolved identity must defer conflicting startup settings')
choice,ready=addon.GetStartupProfileOption('nameplates',true)
assert(ready and choice==true, 'common default must still work')
addon.InitializeProfiles()
assert(addon.GetActiveProfileName()=='Shared' and DakUnitFramesDB.options.alpha==35)
assert(warning and warning:find('/reload',1,true))
assert(not addon.LoadProfile('Priest') and not reloads, 'unknown character reassigned')
assert(not addon.SelectInstallerProfile('New',{}))
assert(not profiles.New)
DakUnitFramesDB.options.alpha=100
logout()
assert(profiles.Shared.options.alpha==35 and profiles.Priest.options.alpha==75)
local count=0
for _,profile in pairs(characters) do count=count+1;assert(profile=='Priest') end
assert(count==4 and not fallback, 'invalid character key or restricted realm fallback')
"""

READABLE = r"""
local choice,ready=addon.GetStartupProfileOption('floatingCombatTextFont',false)
assert(ready and choice)
addon.InitializeProfiles()
assert(not warning and addon.GetActiveProfileName()=='Priest' and DakUnitFramesDB.options.alpha==75)
DakUnitFramesDB.options.alpha=95
logout()
assert(profiles.Priest.options.alpha==95 and profiles.Shared.options.alpha==35)
assert(addon.LoadProfile('Shared') and reloads==1 and not characters['Dak-Forever'])
"""


def verify_ptr_profiles(source):
    for setup, checks in [
        ("function UnitFullName() return secret,'Forever' end", RESTRICTED + "assert(not calls)"),
        ("function UnitFullName() return 'Dak',secret end", RESTRICTED + "assert(not normalized)"),
        ("function UnitFullName() error('denied') end", RESTRICTED + "assert(not calls)"),
        ("UnitFullName=nil;function UnitName() return secret end", RESTRICTED),
        ("UnitFullName=nil;function GetNormalizedRealmName() return secret end", RESTRICTED),
        ("UnitFullName=nil;GetNormalizedRealmName=nil;function GetRealmName() return secret end", RESTRICTED),
        ("UnitFullName=nil;GetNormalizedRealmName=nil;GetRealmName=nil", RESTRICTED),
        ("", READABLE),
        ("UnitFullName=nil;issecretvalue=nil", READABLE),
        ("function UnitFullName() return 'Dak','' end;GetNormalizedRealmName=nil", READABLE),
        ("""function UnitFullName() return secret,secret end
            local _,ready=addon.GetStartupProfileOption('floatingCombatTextFont',false)
            assert(not ready)
            function UnitFullName() return 'Dak','Forever' end""", READABLE),
        ("""function UnitFullName() return secret,secret end
            DakUnitFramesDB.profileStore.characters={}""",
         """addon.InitializeProfiles()
            assert(not warning and addon.GetActiveProfileName()=='Shared')
            DakUnitFramesDB.options.alpha=51
            logout()
            assert(profiles.Shared.options.alpha==51)"""),
    ]:
        lua = LuaRuntime()
        lua.execute(MOCK)
        lua.execute(source, "DakUnitFrames", lua.globals().addon)
        lua.execute(setup)
        lua.execute(checks)
    print("PASS: profile identity restrictions, startup recovery, assignment and logout safeguards")


if __name__ == "__main__":
    path = Path(__file__).resolve().parents[1] / "DakUnitFrames" / "Profiles.lua"
    verify_ptr_profiles(path.read_text(encoding="utf-8-sig"))
