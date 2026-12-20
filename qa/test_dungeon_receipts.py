"""Drive dungeon transitions through the real Gold Tracker event and panel code."""
from pathlib import Path
from lupa.lua51 import LuaRuntime
from test_gold_tracker import SETUP

MOCK = r'''
function GetServerTime() return math.floor(clock) end
function date(fmt,epoch) return os.date(fmt,epoch) end
function UnitGUID(unit) assert(unit=='player');return guid end
function GetInstanceInfo() return zone,kind,nil,nil,nil,nil,nil,id end
function addon.ContextHidesGold() return hideGold end
guid='Priest'
options.goldTracker=true
options.goldTrackerShowDetails=true
vendor['|Hitem:2|h']=25
function enter(name,typeID,map)
 zone,kind,id=name,typeID,map
 fire('PLAYER_ENTERING_WORLD')
 advance(.3)
end
function leave() fire('PLAYER_LEAVING_WORLD') end
function sample()
 fire('PLAYER_MONEY')
 fire('BAG_UPDATE_DELAYED')
 advance(.3)
end
'''

CHECKS = r'''
addon.InitializeGoldTracker()
local panel=DakUIGoldTracker
enter('BRD','party',230)
assert(not panel.runs and not DakUnitFramesDB.dungeonReceipts,'must be opt-in')
options.goldTrackerDungeonReceipts=true
addon.RefreshGoldTracker()
local data=DakUnitFramesDB.dungeonReceipts.Priest
assert(data.current.name=='BRD' and panel.runs:IsShown())
panel.runs.OnClick()
local view=DakUIDungeonRuns
assert(view:IsShown() and view.toggle.text=='Pause')
advance(60)
bags[0][1].stackCount=3
money=money+80
sample()
assert(view.values[2].text=='+80c' and view.values[3].text=='+100c' and view.values[4].text=='+180c')
local seconds=GetServerTime()-data.current.started
assert(view.values[5].text=='+'..math.floor(180*3600/seconds+.5)..'c')
assert(view.values[1].text:match('^0:01:'))
addon.ResetGoldTrackerSession()
assert(panel.session.text=='0c' and view.values[4].text=='+180c')
bags[0][1].stackCount=2
money=money+100
sample()
assert(view.values[4].text=='+180c' and panel.session.text=='0c','vendor sale counted twice')
fire('TRADE_SHOW')
assert(view.note.text:find('trade'))
-- Corpse run, including money changes outside, must not affect receipt.
leave()
enter('Searing Gorge','none',0)
assert(not data.current.segment)
local before=data.current.seconds
advance(125)
money=money+5000
sample()
leave()
enter('BRD','party',230)
assert(data.current.seconds==before and data.current.segment and view.values[4].text=='+180c')
money=money-10
sample()
assert(view.values[4].text=='+170c' and panel.session.text=='+4990c')
view.toggle.OnClick()
assert(view.toggle.text=='Resume')
leave()
enter('BRD','party',230)
assert(not data.current.segment,'manual pause must persist')
view.toggle.OnClick()
assert(data.current.segment)
view.finish.OnClick()
assert(not data.current and data.recent[1].cash==170 and not data.recent[1].segment)
assert(view.toggle.text=='Start')
enter('BRD','party',230)
assert(not data.current,'finishing must stick until a new run or instance change')
view.toggle.OnClick()
assert(data.current and view.values[4].text=='0c')
options.goldTrackerShowRate=false
options.goldTrackerShowBagValues=false
hideGold=true
addon.RefreshGoldTracker()
assert(not panel:IsShown())
money=money+22
sample()
assert(data.current.segment.cash==22,'context hiding or rate options stopped tracking')
hideGold=false
addon.RefreshGoldTracker()
leave()
enter('Alterac Valley','pvp',30)
assert(not data.current.segment,'BG must not start a dungeon receipt')
leave()
enter('Molten Core','raid',409)
assert(not data.current.segment)
leave()
enter('Scholomance','party',289)
assert(data.current.name=='Scholomance' and data.recent[1].cash==22)
view.older.OnClick()
assert(view.name.text=='BRD' and view.values[4].text=='+22c')
view.newer.OnClick()
assert(view.name.text=='Scholomance')
-- Missing prices are provisional, then resolve even if session rates are off.
bags[0][2]=stack(4,'|Hitem:4|h',1)
sample()
assert(view.values[4].text:find('≈'))
vendor['|Hitem:4|h']=50
fire('GET_ITEM_INFO_RECEIVED',4,true)
advance(.3)
assert(view.values[4].text=='+50c')
-- Interrupted session recovered from the last saved timestamp.
local s=data.current.segment
local saved=s.last-s.start
advance(600)
options.goldTrackerDungeonReceipts=false
addon.RefreshGoldTracker()
assert(not panel.runs:IsShown() and not view:IsShown())
data.current.segment=s
data.current.seconds,data.current.vendor=0,0
options.goldTrackerDungeonReceipts=true
addon.RefreshGoldTracker()
panel.runs.OnClick()
assert(data.current.recovered and data.current.seconds==saved and view.values[4].text=='+50c')
fire('PLAYER_LOGOUT')
assert(not data.current.segment)
advance(300)
enter('Scholomance','party',289)
assert(data.current.segment and data.current.seconds<10)
for i=1,12 do
 view.finish.OnClick()
 view.toggle.OnClick()
end
assert(#data.recent==10)
leave()
guid='Other'
enter('Ironforge','none',0)
assert(not DakUnitFramesDB.dungeonReceipts.Other.current and #DakUnitFramesDB.dungeonReceipts.Other.recent==0)
assert(view.page.text=='No saved runs')
'''

def verify_dungeon_receipts(receipts_source,gold_source):
    lua=LuaRuntime()
    lua.execute(SETUP+MOCK)
    for source in (receipts_source,gold_source):
        lua.execute(source,'DakUnitFrames',lua.globals().addon)
    lua.execute(CHECKS)
    print('PASS: opt-in dungeon receipts, sales, pauses, recovery, recent runs, context hiding and character isolation')


if __name__=='__main__':
    addon=Path(__file__).resolve().parents[1]/'DakUnitFrames'
    verify_dungeon_receipts(*[(addon/f'{name}.lua').read_text() for name in ('DungeonReceipts','GoldTracker')])
