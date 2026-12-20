local _,addon=...
local recipe=18560
local refreshInterval=2
local maximumCooldown=14*24*60*60
local cooldownClockCycle=4294967.296

local function plain(value)
 return not (issecretvalue and issecretvalue(value))
end

local function number(value)
 return plain(value) and type(value)=='number' and value==value and math.abs(value)<math.huge
end

local function knowsRecipe()
 local book=C_SpellBook and C_SpellBook.IsSpellKnown
 local ok,known=pcall(book,recipe)
 if ok and plain(known) and known==true then return true end
 local playerOK,playerKnown=pcall(IsPlayerSpell,recipe)
 if playerOK and plain(playerKnown) and type(playerKnown)=='boolean' then return playerKnown end
 if ok and plain(known) and type(known)=='boolean' then return known end
end

local function readCooldown(now)
 if not C_Spell then return end
 local ready
 if C_Spell.GetSpellCooldownDuration then
  local ok,duration=pcall(C_Spell.GetSpellCooldownDuration,recipe,true)
  if ok and plain(duration) and (type(duration)=='table' or type(duration)=='userdata') then
   local read,seconds=pcall(duration.GetRemainingDuration,duration)
   if read and number(seconds) and seconds>=0 and seconds<=maximumCooldown then
    if seconds>0 then return seconds end
    ready=0
   end
  end
 end
 if not C_Spell.GetSpellCooldown then return ready end
 local ok,info=pcall(C_Spell.GetSpellCooldown,recipe)
 if not (ok and plain(info) and type(info)=='table' and number(info.duration)) then return ready end
 if not plain(info.isEnabled) or info.isEnabled==false then return end
 local duration=info.duration
 if duration==0 then return 0 end
 -- The native table can include the global cooldown. Its duration is short
 -- even when the real Mooncloth cooldown has only seconds left.
 if duration<60 or duration>maximumCooldown then return ready end
 local start,rate=info.startTime,info.modRate
 if not number(start) or not plain(rate) then return end
 if rate==nil then rate=1 end
 if not number(rate) or rate<=0 then return end
 if start-now>cooldownClockCycle/2 then start=start-cooldownClockCycle end
 local remaining=start+duration/rate-now
 if start<=now+1 and remaining<=maximumCooldown then return math.max(0,remaining) end
end

local function formatTime(seconds)
 seconds=math.ceil(seconds)
 local days=math.floor(seconds/86400)
 local hours=math.floor(seconds/3600)
 local minutes=math.floor(seconds/60)
 if days>0 then return ('%dd %dh'):format(days,hours%24) end
 if hours>0 then return ('%dh %dm'):format(hours,minutes%60) end
 if minutes>0 then return ('%dm %ds'):format(minutes,seconds%60) end
 return seconds..'s'
end

function addon.CreateMoonclothReminder(settings)
 settings=settings or {}
 local learned,deadline,charID,nextRead

 local function update(now)
  local known=knowsRecipe()
  if known~=nil then learned=known end
  if not learned then deadline=nil;return end

  local guid=UnitGUID and UnitGUID('player')
  if plain(guid) and type(guid)=='string' and guid~='' and guid~=charID then
   charID,deadline=guid,nil
  end
  local cache=type(settings.moonclothCooldowns)=='table' and settings.moonclothCooldowns
  local saved=cache and charID and cache[charID]
  local serverTime=GetServerTime and GetServerTime()
  local live=readCooldown(now)
  if live~=nil then
   deadline=now+live
   if charID and number(serverTime) and serverTime>0 then
    if live==0 then
     if cache then cache[charID]=nil end
    else
     local expires=serverTime+math.ceil(live)
     if not number(saved) or math.abs(expires-saved)>1 then
      if not cache then cache={};settings.moonclothCooldowns=cache end
      cache[charID]=expires
     end
    end
   end
  elseif not deadline and number(saved) and number(serverTime) and serverTime>0 then
   local remaining=saved-serverTime
   if remaining<=maximumCooldown then deadline=now+math.max(0,remaining) end
  end
 end

 return function(enabled)
  if not enabled then nextRead=nil;return end
  local now=GetTime()
  if not nextRead or now>=nextRead then
   nextRead=now+refreshInterval
   update(now)
  end
  if not learned then return end
  if not deadline then return 'Mooncloth —','—',false end
  local remaining=deadline-now
  if remaining<=0 then return 'Mooncloth ready','Ready',true end
  local full=formatTime(remaining)
  return 'Mooncloth '..full,(full:gsub(' ','')),false
 end
end
