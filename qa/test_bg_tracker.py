"""Check battleground quest masking and recovery with the actual view and tracker code."""
from pathlib import Path

from lupa.lua51 import LuaRuntime
from test_auction_drag import WINDOW_MOCK
from test_context_views import COMMON


FIXTURE = WINDOW_MOCK + r"""
addon={}
options={contextViews=true,objectives=skin,objectivesHeaders=false,objectivesCompactWithBags=false}
local F=getmetatable(UIParent).__index
function F:GetFrameLevel() return 1 end
function F:SetFrameLevel() end
function F:SetBackdrop() panel=self end
function F:SetBackdropColor() end
function F:SetBackdropBorderColor() end
function hooksecurefunc(f,key,hook)
 local before=f[key]
 f[key]=function(...) before(...);hook(...) end
end
function fire(event,...)
 for _,frame in ipairs(all) do
  if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame,event,...) end
 end
end
C_Timer={NewTicker=function(_,f)
 assert(not tick)
 tick=f
 return {Cancel=function() tick=nil end}
end}
local function trackerChild(parent)
 local child=widget(parent)
 function child:Show() assert(native or not combat,'protected Show');F.Show(self) end
 function child:Hide() assert(native or not combat,'protected Hide');F.Hide(self) end
 return child
end
function loadTracker()
 t=widget(UIParent)
 ObjectiveTrackerFrame=t
 t.Header=trackerChild(t)
 t.Header:SetAlpha(.75)
 t.NineSlice=widget(t)
 t.NineSlice:SetAlpha(.6)
 function t:IsCollapsed() return self.collapsed end
 function t:SetCollapsed() error('touched native collapse') end
 function t:SetBackgroundAlpha(a) self.NineSlice:SetAlpha(a) end
 function t:Update()
  assert(native,'tainted native update')
  self.Header:Show()
  for _,m in ipairs(self.modules) do m:SetShown(not self.collapsed and m:IsDisplayable()) end
 end
 function stockUpdate()
  native=true
  t:Update()
  native=false
 end
 q=trackerChild(t)
 QuestObjectiveTracker=q
 q:SetAlpha(.8)
 alt=trackerChild(t)
 alt.tag='quest'
 scenario=trackerChild(t)
 F.Hide(scenario)
 t.modules={q,alt,scenario}
 function q:IsDisplayable() return true end
 function alt:IsDisplayable() return true end
 function scenario:IsDisplayable() return self.active or false end
end
""" + COMMON


def verify_bg_tracker(context, objectives):
    for skin in [True, False]:
        lua=LuaRuntime()
        lua.globals().skin=skin
        lua.execute(FIXTURE)
        for source in (context,objectives):
            lua.execute(source,'DakUnitFrames',lua.globals().addon)
        lua.execute(r"""
kind='none'
loadTracker()
if skin then addon.InitializeObjectives() end
addon.InitializeContextViews()
assert(q:IsShown() and t.Header:IsShown())
kind='pvp'
fire('LOADING_SCREEN_DISABLED')
assert(tick and not q:IsShown() and not alt:IsShown() and not t.Header:IsShown())
assert(t.NineSlice:GetAlpha()==0 and (not panel or not panel:IsShown()))
stockUpdate()
assert(not q:IsShown() and not t.Header:IsShown(),'native update brought back quests or empty header')
scenario.active=true
stockUpdate()
assert(not q:IsShown() and scenario:IsShown() and t.Header:IsShown(),'scenario lost')
scenario.active=false
combat=true
stockUpdate()
assert(q:GetAlpha()==0 and alt:GetAlpha()==0 and t.Header:GetAlpha()==0,'combat redraw exposed quests')
q:SetAlpha(.9)
tick()
assert(q:GetAlpha()==0)
scenario.active=true
stockUpdate()
assert(scenario:GetAlpha()==1 and t.Header:GetAlpha()==.75 and q:GetAlpha()==0)
kind='none'
fire('PLAYER_ENTERING_WORLD')
assert(q:GetAlpha()==.9 and alt:GetAlpha()==1 and t.Header:GetAlpha()==.75,'original opacity lost')
combat=false
fire('PLAYER_REGEN_ENABLED')
assert(not tick and q:IsShown() and t.Header:IsShown() and scenario:IsShown())
if skin then assert(panel:IsShown()) else assert(not panel and t.NineSlice:GetAlpha()==.6) end

C_PvP={IsBattleground=function() return true end}
scenario.active=false
stockUpdate()
q.slideInfo={}
fire('ZONE_CHANGED_NEW_AREA')
assert(q:IsShown() and q:GetAlpha()==0 and not t.Header:IsShown(),'interrupted slide')
q.slideInfo=nil
tick()
assert(not q:IsShown() and q:GetAlpha()==.9)
addon.SetContextViewsEditing(true)
assert(q:IsShown() and t.Header:IsShown())
addon.SetContextViewsEditing(false)
assert(not q:IsShown() and not t.Header:IsShown())
options.contextBGHideQuests=false
addon.RefreshContextViews()
assert(q:IsShown() and t.Header:IsShown())
options.contextBGHideQuests=true
addon.RefreshContextViews()
t.collapsed=true
stockUpdate()
C_PvP.IsBattleground=function() return false end
fire('LOADING_SCREEN_DISABLED')
assert(t.collapsed and t.Header:IsShown() and not q:IsShown())
""")
        lua=LuaRuntime()
        lua.globals().skin=skin
        lua.execute(FIXTURE)
        for source in (context,objectives):
            lua.execute(source,'DakUnitFrames',lua.globals().addon)
        lua.execute(r"""
combat=true
if skin then addon.InitializeObjectives() end
addon.InitializeContextViews()
loadTracker()
fire('ADDON_LOADED','Blizzard_ObjectiveTracker')
assert(q:GetAlpha()==0 and t.Header:GetAlpha()==0 and t.NineSlice:GetAlpha()==0)
assert(not panel and q:IsShown() and t.Header:IsShown())
combat=false
fire('PLAYER_REGEN_ENABLED')
assert(not q:IsShown() and not t.Header:IsShown())
options.contextViews=false
addon.RefreshContextViews()
assert(q:IsShown() and q:GetAlpha()==.8 and t.Header:IsShown() and t.Header:GetAlpha()==.75)
options.objectives=false
addon.RefreshObjectives()
assert(t.NineSlice:GetAlpha()==.6 and not tick)
""")
    print('PASS: BG quests and empty header stay hidden through native redraw, combat and reload with either tracker style')


if __name__=='__main__':
    root=Path(__file__).resolve().parents[1]/'DakUnitFrames'
    verify_bg_tracker(*((root/(name+'.lua')).read_text() for name in ('ContextViews','Objectives')))
