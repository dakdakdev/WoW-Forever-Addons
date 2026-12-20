"""Exercise Forever quest events using both dialog systems, including nested events."""

from pathlib import Path
from lupa.lua51 import LuaRuntime


MOCK = r'''
enabled,shift,combat=false,false,false
addon={OptionEnabled=function(key) assert(key=='questAutoTurnIn');return enabled end}
function IsShiftKeyDown() return shift end
function InCombatLockdown() return combat end
secret={}
function issecretvalue(value) return value==secret end
function CreateFrame(kind)
 assert(kind=='Frame' and not frame)
 frame={events={}}
 function frame:RegisterEvent(e) self.events[e]=true end
 function frame:UnregisterAllEvents() self.events={} end
 function frame:SetScript(script,fn) assert(script=='OnEvent'); self.handler=fn end
 return frame
end
function fire(name)
 if frame and frame.events[name] then frame.handler(frame,name) end
end
actions={}
function record(str) table.insert(actions,str) end
function expect(str)
 local result=table.concat(actions,',')
 assert(result==str,'got ['..result..'] instead of ['..str..']')
 actions={}
end
active,offers,logged,bag={},{},{},{}
money,currencies,choices,ready=0,0,0,true
C_Item={GetItemCount=function(id,bank) assert(bank==false);return bag[id] or 0 end}
C_QuestLog={IsOnQuest=function(id) return logged[id] or false end}
C_GossipInfo={
 GetActiveQuests=function() return active end,
 GetAvailableQuests=function() return offers end,
 SelectActiveQuest=function(id) record('active '..id) end,
 SelectAvailableQuest=function(id) record('offer '..id) end,
}
function GetNumActiveQuests() return #active end
function GetActiveTitle(i) return 'localized',active[i].isComplete end
function GetActiveQuestID(i) return active[i].questID end
function SelectActiveQuest(i) record('log index '..i) end
function GetNumAvailableQuests() return #offers end
function GetAvailableQuestInfo(i) return false,nil,nil,false,offers[i].questID end
function SelectAvailableQuest(i) record('index '..i) end
function GetQuestID() return questID end
function GetQuestMoneyToGet() return money end
function GetNumQuestCurrencies() return currencies end
function GetNumQuestChoices() return choices end
function IsQuestCompletable() return ready end
function AcceptQuest() record('accept') end
function CompleteQuest()
 record('advance')
 if nested then fire('QUEST_COMPLETE') end
end
function GetQuestReward(i) record('claim '..i) end
'''


def verify_quest_turnin(source):
    lua = LuaRuntime()
    lua.execute(MOCK)
    lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r'''
addon.InitializeQuestTurnIn()
assert(not frame)
enabled=true
addon.RefreshQuestTurnIn()
assert(frame and frame.events.QUEST_GREETING)
offers={{questID=5401},{questID=5404},{questID=5403},{questID=5402}}
bag={[12843]=0,[12841]=9,[12840]=19}
fire('QUEST_GREETING');fire('GOSSIP_SHOW')
expect('')
bag[12840]=20
fire('QUEST_GREETING');fire('QUEST_GREETING')
questID=5402
fire('QUEST_PROGRESS');fire('QUEST_PROGRESS')
fire('QUEST_COMPLETE');fire('QUEST_COMPLETE')
expect('index 4,advance,claim 0')
fire('QUEST_FINISHED')

-- Every locale shares the same three sets of exchange IDs.
for _,exchange in ipairs({{12840,20,5402,5408,5510},{12841,10,5403,5407,5509},{12843,1,5404,5406,5508}}) do
 local item,count=exchange[1],exchange[2]
 for i=3,5 do
  questID=exchange[i]
  offers={{questID=5401},{questID=questID}}
  bag[item]=count-1
  fire('GOSSIP_SHOW');fire('QUEST_DETAIL');fire('QUEST_PROGRESS');fire('QUEST_COMPLETE')
  expect('')
  bag[item]=count
  fire('GOSSIP_SHOW');fire('GOSSIP_SHOW')
  fire('GOSSIP_CLOSED')
  fire('QUEST_DETAIL');fire('QUEST_DETAIL')
  fire('QUEST_PROGRESS')
  bag[item]=0 -- stock changed since opening the progress pane
  fire('QUEST_COMPLETE')
  expect('offer '..questID..',accept,advance')
  fire('QUEST_FINISHED')
 end
end
logged={[51]=true,[52]=true}
active={{questID=51,isComplete=false},{questID=52,isComplete=true}}
questID=52
fire('GOSSIP_SHOW');fire('GOSSIP_SHOW')
fire('QUEST_DETAIL') -- never accept a normal quest
choices,nested=1,true
fire('QUEST_PROGRESS');fire('QUEST_COMPLETE')
expect('active 52,advance,claim 1')
fire('QUEST_FINISHED')
fire('QUEST_GREETING')
questID=51
fire('QUEST_PROGRESS');fire('QUEST_COMPLETE') -- mismatched dialog
expect('log index 2')
fire('QUEST_FINISHED')

questID,nested,choices=52,false,2
fire('QUEST_PROGRESS');fire('QUEST_COMPLETE')
expect('advance')
fire('QUEST_FINISHED')
choices=0
for _,flag in ipairs({'shift','combat'}) do
 _G[flag]=true
 fire('QUEST_GREETING');fire('GOSSIP_SHOW');fire('QUEST_PROGRESS');fire('QUEST_COMPLETE')
 _G[flag]=false
end
for _,field in ipairs({'currencies','money'}) do
 _G[field]=1
 fire('QUEST_PROGRESS')
 _G[field]=0 -- cost can disappear after manually advancing
 fire('QUEST_COMPLETE');fire('QUEST_FINISHED')
 _G[field]=secret
 fire('QUEST_PROGRESS');fire('QUEST_COMPLETE');fire('QUEST_FINISHED')
 _G[field]=0
end
local getCurrencies=GetNumQuestCurrencies
GetNumQuestCurrencies=nil
fire('QUEST_PROGRESS');fire('QUEST_COMPLETE');fire('QUEST_FINISHED')
GetNumQuestCurrencies=getCurrencies
ready=false
fire('QUEST_PROGRESS')
questID=secret
fire('QUEST_PROGRESS');fire('QUEST_COMPLETE')
questID=5401
fire('QUEST_DETAIL');fire('QUEST_PROGRESS');fire('QUEST_COMPLETE')
active,offers,bag[12843]={{questID=secret,isComplete=true}},{{questID=5404}},secret
fire('GOSSIP_SHOW');fire('QUEST_GREETING')
questID,choices=52,secret
fire('QUEST_COMPLETE')
expect('')
choices=0
fire('QUEST_COMPLETE') -- direct reward dialog
expect('claim 0')
fire('QUEST_FINISHED')
enabled=false
addon.RefreshQuestTurnIn()
assert(not next(frame.events))
fire('QUEST_COMPLETE')
expect('')
''')
    print("PASS: opt-in quest turn-ins, nine Scourgestone exchanges, cost/choice guards and Shift override")


if __name__ == "__main__":
    verify_quest_turnin((Path(__file__).resolve().parents[1] / "DakUnitFrames/QuestTurnIn.lua").read_text())
