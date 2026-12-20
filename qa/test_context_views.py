"""Exercise F8 with the actual Gold Tracker and native quest skin under Lua 5.1."""
from pathlib import Path
from lupa.lua51 import LuaRuntime
from test_auction_drag import WINDOW_MOCK
from test_gold_tracker import SETUP


COMMON = r"""
function addon.OptionEnabled(key) return options[key]==true end
function addon.OptionValue(key) return options[key] end
function IsInInstance() return kind~='none',kind end
function IsResting() return resting end
function InCombatLockdown() return combat end
local opaque={}
function issecretvalue(v) return v==opaque end
secret=opaque
options.contextViewMode='auto'
options.contextBGHideGold=true
options.contextBGHideQuests=true
kind='pvp'
"""


def verify_context_views(views, gold, objectives):
    runtime = LuaRuntime()
    runtime.execute(SETUP + COMMON)
    for source in (views, gold):
        runtime.execute(source, 'DakUnitFrames', runtime.globals().addon)
    runtime.execute(r"""
options.goldTracker=true
options.goldTrackerShowDetails=false
addon.InitializeGoldTracker()
addon.InitializeContextViews()
local panel=DakUIGoldTracker
assert(panel:IsShown(), 'activity views must be opt-in')
local original=panel.point
options.contextViews=true
addon.RefreshContextViews()
assert(not panel:IsShown() and addon.ContextHidesQuests())
assert(panel.point==original)
money=money+100
fire('PLAYER_MONEY')
advance(1)
addon.RefreshGoldTracker()
assert(not panel:IsShown(), 'an ordinary gold refresh reopened the hidden panel')
combat=true
kind='party'
fire('PLAYER_ENTERING_WORLD')
assert(not panel:IsShown())
combat=false
fire('PLAYER_REGEN_ENABLED')
assert(panel:IsShown() and not addon.ContextHidesQuests())
assert(panel.session.text=='+100c' and options.goldTrackerShowDetails==false, tostring(panel.session.text))
options.contextDungeonHideQuests=true
addon.RefreshContextViews()
assert(addon.ContextHidesQuests())
kind='raid'
fire('ZONE_CHANGED_NEW_AREA')
assert(not addon.ContextHidesQuests())
kind='none'
resting=true
options.contextTownHideGold=true
fire('PLAYER_UPDATE_RESTING')
assert(not panel:IsShown())
resting=secret
fire('PLAYER_UPDATE_RESTING')
assert(panel:IsShown())
kind=secret
fire('PLAYER_ENTERING_WORLD')
assert(panel:IsShown())
options.contextViewMode='bg'
addon.RefreshContextViews()
assert(not panel:IsShown())
addon.SetContextViewsEditing(true)
assert(panel:IsShown())
addon.SetContextViewsEditing(false)
assert(not panel:IsShown())
options.contextViewMode='normal'
addon.RefreshContextViews()
assert(panel:IsShown())
options.contextViewMode='bg'
addon.RefreshContextViews()
options.goldTracker=false
addon.RefreshGoldTracker()
options.contextViews=false
addon.RefreshContextViews()
assert(not panel:IsShown(), 'restoring an activity must respect the disabled module')
""")
    runtime = LuaRuntime()
    runtime.execute(WINDOW_MOCK + r"""
addon={}
options={contextViews=true,objectives=true,objectivesHeaders=false,objectivesCompactWithBags=false}
local F=getmetatable(UIParent).__index
function F:GetFrameLevel() return 1 end
function F:SetFrameLevel() end
function F:SetBackdrop() end
function F:SetBackdropColor() end
function F:SetBackdropBorderColor() end
function F:IsVisible() return self.shown end
function F:GetRect() return 1,2,35,50 end
ObjectiveTrackerFrame=widget(UIParent)
local t=ObjectiveTrackerFrame
t.Header=widget(t)
t.NineSlice=widget(t)
t.NineSlice.scale=1
function t:IsCollapsed() return self.collapsed end
function t:Update() error('called native Update') end
function t:SetCollapsed() error('called native SetCollapsed') end
QuestObjectiveTracker=widget(t)
scenario=widget(t)
t.modules={QuestObjectiveTracker,scenario}
C_Timer={NewTicker=function(_,f)
 tick=f
 return {Cancel=function() tick=nil end}
end}
ContainerFrameCombinedBags=widget(UIParent)
ContainerFrameCombinedBags.scale=1
ContainerFrameCombinedBags:Hide()
""" + COMMON)
    for source in (views, objectives):
        runtime.execute(source, 'DakUnitFrames', runtime.globals().addon)
    runtime.execute(r"""
local q,t,bag=QuestObjectiveTracker,ObjectiveTrackerFrame,ContainerFrameCombinedBags
addon.InitializeObjectives()
addon.InitializeContextViews()
assert(not q:IsShown() and scenario:IsShown() and t.Header:IsShown())
q:Show()
tick()
assert(not q:IsShown())
options.objectivesCompactWithBags=true
bag:Show()
addon.RefreshObjectives()
assert(not scenario:IsShown() and not q:IsShown())
bag:Hide()
tick()
assert(scenario:IsShown() and not q:IsShown())
bag:Show()
tick()
options.contextViews=false
addon.RefreshContextViews()
assert(not q:IsShown() and not scenario:IsShown())
bag:Hide()
tick()
assert(q:IsShown() and scenario:IsShown())
options.contextViews=true
addon.RefreshContextViews()
t.collapsed=true
tick()
options.contextViews=false
addon.RefreshContextViews()
assert(not q:IsShown(), 'manual collapse must survive restoration')
""")
    print('PASS: activity overrides, combat deferral, saved gold session, quest and bag visibility')


if __name__ == '__main__':
    root = Path(__file__).resolve().parents[1] / 'DakUnitFrames'
    verify_context_views(*[(root / (name+'.lua')).read_text() for name in ('ContextViews','GoldTracker','Objectives')])
