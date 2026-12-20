"""Integration checks for reversible display settings and per-spell range."""
from lupa.lua51 import LuaRuntime
from test_aura_cooldown import ROOT, MOCK, GROUP_UI
from test_target_range import TARGET_UI, SPELLBOOK
from test_auction_drag import WINDOW_MOCK

def verify_optional_layers(sources):
    lua=LuaRuntime()
    lua.execute(MOCK+GROUP_UI+TARGET_UI+SPELLBOOK)
    for name in ('Options','TargetRange','Core'):
        lua.execute(sources[name+'.lua'],'DakUnitFrames',lua.globals().addon)
    lua.execute(r"""
local m=getmetatable(UIParent).__index
function m:IsShown() return self.shown end
function m:SetText(t) self.caption=t end
function m:SetStatusBarColor(r,g,b) self.rgb={r,g,b} end
function addon.SetUIFont(region,size) region.fontSize=size end
function addon.InitializeOptions() end
for key in string.gmatch([[largerUnitHealth softerUnitMana alignSmallTarget chatReadableTabs chatQuietNPC
 objectivesReadable objectivesCompactTitles spellReach spellReachAlways priestDispelShapes priestWeakenedSoul
 priestPurgeCue nameplateDangerCasts nameplateDangerSound castBarMindFlayTick castBarMindFlayLatency
 dungeonGoals goldTrackerDungeonReceipts contextViews]],'%S+') do
 assert(addon.OptionValue(key)==false,key..' must start off')
end
local function set(k,v) addon.SetOptionValue(k,v);addon.ApplyOption(k) end
local a,b,c=MakeSpell(15407,20,{canExtend=true}),MakeSpell(589,30),MakeSpell(15487,30,{unknown='secret'})
a.iconID,b.iconID,c.iconID=111,222,333
SetSpellBook({a,b,c})
distance=25
DakUnitFramesDB.positions={targettarget={320,73}}
TargetEvent('PLAYER_LOGIN')
local t,small=DakUF_target,DakUF_targettarget
assert(not t.reach and t.hp.fontSize==11 and t.power.rgb[3]==1)
set('largerUnitHealth',true)
assert(t.hp.fontSize==12 and t.percent.fontSize==12)
set('softerUnitMana',true)
assert(t.power.rgb[1]==36/255 and DakUF_player.power.rgb[3]==221/255)
set('alignSmallTarget',true)
assert(small.point[4]==320 and small.point[5]==100-t:GetHeight()+small:GetHeight())
set('alignSmallTarget',false)
assert(small.point[5]==73 and DakUnitFramesDB.positions.targettarget[2]==73)
set('largerUnitHealth',false);set('softerUnitMana',false)
assert(t.hp.fontSize==11 and t.power.rgb[3]==1)
set('dimOutOfRangeTarget',false)
set('spellReach',true)
local icons=t.reach
assert(#icons==1 and icons[1].state=='X' and icons[1].icon.texturePath==111)
talentBonus=6;Tick(.25)
assert(not icons[1]:IsShown())
set('spellReachAlways',true)
assert(#icons==3 and icons[1].state=='' and icons[3].state=='?')
set('spellReachList','Spell 589,589,999999')
assert(icons[1].spellID==589 and not icons[2]:IsShown())
friendly=true;Tick(.25);assert(not icons[1]:IsShown())
friendly=false
local ranked=MakeSpell(18807,20);ranked.name=a.name;ranked.iconID=444
SetSpellBook({ranked})
TargetEvent('SPELLS_CHANGED')
set('spellReachList','15407')
assert(icons[1].spellID==18807 and icons[1].icon.texturePath==444)
set('spellReach',false)
local n=rangeChecks;Tick(.25)
assert(not icons[1]:IsShown() and rangeChecks==n)
""")
    print('PASS: optional defaults, reversible unit styling and alignment, learned rank, talents and unknown spell range')
    lua=LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(r"""
local m=getmetatable(UIParent).__index
local noop=function() end
for name in string.gmatch([[SetFrameStrata SetClampedToScreen SetMovable RegisterForDrag SetBackdrop
 SetBackdropColor SetBackdropBorderColor SetAutoFocus SetMaxLetters SetMaxBytes SetCursorPosition
 SetScrollChild SetMinMaxValues SetValueStep SetObeyStepOnDrag SetJustifyH SetChecked SetValue
 SetEnabled SetVerticalScroll]],'%S+') do m[name]=noop end
function m:SetText(t) self.caption=t end
function m:GetText() return self.caption end
function m:GetFontString() end
function m:HasFocus() return false end
function m:ClearFocus() self.scripts.OnEditFocusLost(self) end
function CreateFrame(kind,name,parent)
 local f=widget(parent);if name then _G[name]=f end;return f
end
function InCombatLockdown() return false end
function UnitFullName() return 'Dak','Fi' end
DakUnitFramesDB={options={},dungeonGoalsLayout={x=123,y=42}}
addon={StyleUIButton=noop,SetUIFont=noop,NewUIFontString=function(parent) return widget(parent) end}
""")
    for name in ('Options','Profiles'):
        lua.execute(sources[name+'.lua'],'DakUnitFrames',lua.globals().addon)
    lua.execute(r"""
addon.InitializeProfiles()
for _,page in ipairs({'Readability','Activity Views','Dungeon Goals','Spell Cues'}) do addon.OpenOptions(page) end
for _,key in ipairs({'spellReachList','nameplateDangerSpells'}) do
 local edit
 for _,f in ipairs(all) do if f.entry and f.entry.key==key then edit=f end end
 local before=addon.OptionValue(key)
 edit:SetText('589,Silence');edit.scripts.OnEnterPressed(edit)
 assert(addon.OptionValue(key)=='589,Silence')
 edit:SetText('discard');edit.scripts.OnEscapePressed(edit)
 assert(addon.OptionValue(key)=='589,Silence')
 edit.restore.scripts.OnClick()
 assert(addon.OptionValue(key)==before)
end
assert(DakUnitFramesDB.dungeonGoalsLayout.x==123)
""")
    print('PASS: optional settings pages, editable spell lists, cancellation, defaults and saved goal anchor')

if __name__=='__main__':
    verify_optional_layers({p.name:p.read_text() for p in (ROOT/'DakUnitFrames').glob('*.lua')})
