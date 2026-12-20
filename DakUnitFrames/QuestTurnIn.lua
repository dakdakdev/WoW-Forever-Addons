local _,addon=...

-- These turn-ins appear as available (!) quests even with a full stack.
-- Quest IDs are shared across locales, in Pureheart, Garush, Zverenhoff order.
local minion={item=12840,count=20}
local invader={item=12841,count=10}
local corruptor={item=12843,count=1}
local exchanges={
 [5402]=minion,[5403]=invader,[5404]=corruptor,
 [5408]=minion,[5407]=invader,[5406]=corruptor,
 [5510]=minion,[5509]=invader,[5508]=corruptor,
}
local events={'GOSSIP_SHOW','GOSSIP_CLOSED','QUEST_GREETING','QUEST_DETAIL',
 'QUEST_PROGRESS','QUEST_COMPLETE','QUEST_FINISHED','PLAYER_LEAVING_WORLD'}
local selected,accepted,advanced,finished=1,2,3,4
local driver,quest,step

local function plain(v)
 return not (issecretvalue and issecretvalue(v))
end

local function positive(v)
 return plain(v) and type(v)=='number' and v>0
end

local function yes(v)
 return plain(v) and (v==true or v==1)
end

local function stocked(id)
 local recipe=exchanges[id]
 local count=C_Item and C_Item.GetItemCount or GetItemCount
 if not recipe or not count then return false end
 local owned=count(recipe.item,false)
 return positive(owned) and owned>=recipe.count
end

local function allowed(id)
 if exchanges[id] then return stocked(id) end
 -- Unrelated offers, including unlogged repeatables, stay manual.
 return C_QuestLog and C_QuestLog.IsOnQuest and yes(C_QuestLog.IsOnQuest(id))
end

local function noCost()
 local money=GetQuestMoneyToGet and GetQuestMoneyToGet()
 if not plain(money) or money~=0 then return false end
 local currencies=GetNumQuestCurrencies and GetNumQuestCurrencies()
 return plain(currencies) and currencies==0
end

local function selectOne(id,selectQuest,key)
 if not selectQuest then return end
 quest,step=id,selected
 selectQuest(key)
end

local function gossip()
 -- Gossip selectors take quest IDs. The greeting selectors below take indices.
 local api=C_GossipInfo
 if not api then return end
 local active=api.GetActiveQuests and api.GetActiveQuests()
 if plain(active) and type(active)=='table' then
  for _,entry in ipairs(active) do
   if plain(entry) and positive(entry.questID) and yes(entry.isComplete) and allowed(entry.questID) then
    return selectOne(entry.questID,api.SelectActiveQuest,entry.questID)
   end
  end
 end
 local available=api.GetAvailableQuests and api.GetAvailableQuests()
 if plain(available) and type(available)=='table' then
  for _,entry in ipairs(available) do
   if plain(entry) and positive(entry.questID) and stocked(entry.questID) then
    return selectOne(entry.questID,api.SelectAvailableQuest,entry.questID)
   end
  end
 end
end

local function greeting()
 local active=GetNumActiveQuests and GetNumActiveQuests()
 if positive(active) and GetActiveTitle and GetActiveQuestID then
  for i=1,active do
   local _,complete=GetActiveTitle(i)
   local id=GetActiveQuestID(i)
   if yes(complete) and positive(id) and allowed(id) then
    return selectOne(id,SelectActiveQuest,i)
   end
  end
 end
 local available=GetNumAvailableQuests and GetNumAvailableQuests()
 if positive(available) and GetAvailableQuestInfo then
  for i=1,available do
   local _,_,_,_,id=GetAvailableQuestInfo(i)
   if positive(id) and stocked(id) then return selectOne(id,SelectAvailableQuest,i) end
  end
 end
end

local function reset()
 quest,step=nil,nil
end

local function handle(_,event)
 if event=='QUEST_FINISHED' or event=='PLAYER_LEAVING_WORLD' then return reset() end
 if event=='GOSSIP_CLOSED' then
  if step==selected then reset() end
  return
 end
 if not addon.OptionEnabled('questAutoTurnIn') or IsShiftKeyDown() or InCombatLockdown() then return end
 if event=='GOSSIP_SHOW' or event=='QUEST_GREETING' then
  if step then return end
  if event=='GOSSIP_SHOW' then return gossip() end
  return greeting()
 end

 -- The NPC can skip the menu or send the same event twice. Recheck the
 -- actual dialog before each action and advance before any nested event.
 local id=GetQuestID and GetQuestID()
 if not positive(id) or (quest and quest~=id) or step==finished or not allowed(id) then return end
 if not noCost() then
  -- Costs can disappear from the API on the reward pane. Leave this
  -- entire dialog manual once a payment is required or unknown.
  quest,step=id,finished
  return
 end
 if event=='QUEST_DETAIL' then
  if exchanges[id] and (step or 0)<accepted and AcceptQuest then
   quest,step=id,accepted
   AcceptQuest()
  end
 elseif event=='QUEST_PROGRESS' then
  if (step or 0)<advanced and IsQuestCompletable and yes(IsQuestCompletable()) and CompleteQuest then
   quest,step=id,advanced
   CompleteQuest()
  end
 elseif event=='QUEST_COMPLETE' and GetQuestReward then
  local choices=GetNumQuestChoices and GetNumQuestChoices()
  if plain(choices) and (choices==0 or choices==1) then
   quest,step=id,finished
   GetQuestReward(choices)
  end
 end
end

function addon.RefreshQuestTurnIn()
 reset()
 if driver then driver:UnregisterAllEvents() end
 if not addon.OptionEnabled('questAutoTurnIn') then return end
 if not driver then
  driver=CreateFrame('Frame')
  driver:SetScript('OnEvent',handle)
 end
 for _,event in ipairs(events) do driver:RegisterEvent(event) end
end

addon.InitializeQuestTurnIn=addon.RefreshQuestTurnIn
