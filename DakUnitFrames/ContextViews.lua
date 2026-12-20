local _, addon = ...

-- Views change presentation only. The gold driver keeps recording while its
-- panel is hidden. Objectives owns native module visibility and bag overlap.
local prefixes={town='contextTown',dungeon='contextDungeon',bg='contextBG'}
local events, editing
local hideGold, hideQuests=false,false

local function public(value)
 return not (issecretvalue and issecretvalue(value))
end

local function activity()
 local mode=addon.OptionValue('contextViewMode')
 if mode~='auto' then return mode end
 if C_PvP and C_PvP.IsBattleground then
  local bg=C_PvP.IsBattleground()
  if public(bg) and bg then return 'bg' end
 end
 if not IsInInstance then return end
 local _,kind=IsInInstance()
 if not public(kind) then return end
 if kind=='pvp' then return 'bg' end
 if kind=='party' then return 'dungeon' end
 if kind=='none' and IsResting then
  local resting=IsResting()
  if public(resting) and resting then return 'town' end
 end
end

function addon.ContextHidesGold()
 return hideGold
end

function addon.ContextHidesQuests()
 return hideQuests
end

function addon.RefreshContextViews()
 if not events then return end
 local enabled=addon.OptionEnabled('contextViews')
 if enabled~=events.watching then
  events.watching=enabled
  for _,event in ipairs({'PLAYER_ENTERING_WORLD','LOADING_SCREEN_DISABLED','ZONE_CHANGED_NEW_AREA','PLAYER_UPDATE_RESTING'}) do
   if enabled then events:RegisterEvent(event) else events:UnregisterEvent(event) end
  end
 end
 local prefix=enabled and not editing and prefixes[activity()]
 local gold=prefix and addon.OptionEnabled(prefix..'HideGold') or false
 local quests=prefix and addon.OptionEnabled(prefix..'HideQuests') or false
 -- The tracker can mask quest rows even on a mid-match combat reload.
 if quests~=hideQuests then
  hideQuests=quests
  if addon.RefreshObjectiveVisibility then addon.RefreshObjectiveVisibility() end
 end
 if InCombatLockdown() then
  events:RegisterEvent('PLAYER_REGEN_ENABLED')
  return
 end
 events:UnregisterEvent('PLAYER_REGEN_ENABLED')
 if gold~=hideGold then
  hideGold=gold
  if DakUIGoldTracker and addon.OptionEnabled('goldTracker') then
   DakUIGoldTracker:SetShown(not hideGold)
  end
 end
end

function addon.SetContextViewsEditing(value)
 editing=value
 addon.RefreshContextViews()
end

function addon.InitializeContextViews()
 if not events then
  events=CreateFrame('Frame')
  events:SetScript('OnEvent',addon.RefreshContextViews)
 end
 addon.RefreshContextViews()
end
