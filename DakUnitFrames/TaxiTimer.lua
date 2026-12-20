local _,addon=...
local selectionTimeout=12
local maxDuration=7200

local function public(value)
 return not (issecretvalue and issecretvalue(value))
end

local function number(value)
 return public(value) and type(value)=='number' and value==value and math.abs(value)<math.huge
end

local function id(value)
 return number(value) and value>0 and value==math.floor(value)
end

local function duration(value)
 return number(value) and value>=1 and value<=maxDuration
end

local function taxiNodes(mapID)
 if not id(mapID) or not (C_TaxiMap and C_TaxiMap.GetAllTaxiNodes) then return end
 local ok,nodes=pcall(C_TaxiMap.GetAllTaxiNodes,mapID)
 if not ok or not public(nodes) or type(nodes)~='table' then return end
 local slots,origin={}
 local current=Enum and Enum.FlightPathState and Enum.FlightPathState.Current or 0
 for _,node in pairs(nodes) do
  if public(node) and type(node)=='table' and id(node.slotIndex) and id(node.nodeID) then
   slots[node.slotIndex]=node.nodeID
   if public(node.state) and node.state==current then origin=node.nodeID end
  end
 end
 if origin then return slots,origin end
end

local function flightSpeed()
 local legacy=Constants and Constants.LegacyConsts
 local tree=legacy and legacy.LEGACY_TREE_ADVENTURE_ID
 if id(tree) and C_Traits and C_Traits.GetConfigIDByTreeID and C_Traits.GetNodeInfo then
  local config=C_Traits.GetConfigIDByTreeID(tree)
  local node=id(config) and C_Traits.GetNodeInfo(config,110300)
  if public(node) and type(node)=='table' and number(node.activeRank) and node.activeRank>0 then return 1.2 end
 end
 return 1
end

local function routeTime(data,faction,nodes)
 local flights=data and data[faction]
 if not flights then return end
 local departures=flights[nodes[1]]
 local direct=departures and departures[nodes[#nodes]]
 if duration(direct) then return direct end
 local sum=0
 for index=2,#nodes do
  departures=flights[nodes[index-1]]
  local leg=departures and departures[nodes[index]]
  if not duration(leg) then return end
  sum=sum+leg
 end
 if duration(sum) then return sum end
end

function addon.CreateTaxiTimer(settings)
 settings=settings or {}
 if type(settings.taxiRoutes)~='table' then settings.taxiRoutes={} end
 if type(settings.activeTaxi)~='table' then settings.activeTaxi={} end
 local routes,activeTaxi=settings.taxiRoutes,settings.activeTaxi
 local slots,origin,pending,active,rxpRegistered
 local events=CreateFrame('Frame')
 local inWorld=true
 local resumeAt=GetTime and GetTime()+1 or 0
 local character=UnitGUID and UnitGUID('player')
 if not public(character) or type(character)~='string' or character=='' then character=nil end

 local function saveActive()
  if character then activeTaxi[character]=active end
 end

 local function captureNodes()
  local mapID=GetTaxiMapID and GetTaxiMapID()
  slots,origin=taxiNodes(mapID)
  if not origin and C_Map and C_Map.GetBestMapForUnit then
   slots,origin=taxiNodes(C_Map.GetBestMapForUnit('player'))
  end
 end

 local function selectFlight(slot)
  pending=nil
  if not id(slot) then return end
  if not slots then captureNodes() end
  local destination=slots and slots[slot]
  if not destination or destination==origin then return end
  local nodes={origin}
  local count=GetNumRoutes and GetNumRoutes(slot)
  local complete=not number(count) or count<=64
  if number(count) and count>1 and complete then
   for leg=1,count-1 do
    local via=TaxiGetNodeSlot and TaxiGetNodeSlot(slot,leg,false)
    local node=id(via) and slots[via]
    if not node then complete=false;break end
    nodes[#nodes+1]=node
   end
  end
  if not complete then nodes={origin} end
  nodes[#nodes+1]=destination
  local faction=UnitFactionGroup and UnitFactionGroup('player')
  if not public(faction) or type(faction)~='string' then faction='' end
  local speed=flightSpeed()
  local key=complete and (faction..':'..speed..':'..table.concat(nodes,'>')) or nil
  local learned=key and routes[key]
  local estimate=routeTime(addon.ForeverTaxiRouteTimes,faction,nodes)
  local classic=not estimate and routeTime(addon.ClassicTaxiRouteTimes,faction,nodes)
  pending={from=origin,to=destination,key=key,selectedAt=GetTime()}
  if duration(learned) then
   pending.seconds,pending.learned=learned,true
  elseif estimate or classic then
   pending.seconds=(estimate or classic)/speed
   pending.approximate=not not classic
  end
 end

 local function receiveRXP(_,source,destination,seconds)
  if not (id(source) and id(destination) and source~=destination and duration(seconds)) then return end
  local now=GetTime()
  local flight=active or pending
  if flight then
   local seenAt=flight.startedAt or flight.selectedAt
   if now<seenAt or now-seenAt>selectionTimeout then return end
   if flight.from and (flight.from~=source or flight.to~=destination) then return end
  else
   pending={selectedAt=now}
   flight=pending
  end
  if not flight.learned and (not flight.seconds or flight.approximate) then
   flight.seconds,flight.approximate=seconds,false
  end
  if active then saveActive() end
 end

 local function registerRXP()
  local ace=LibStub('AceEvent-3.0',true)
  if type(ace)=='table' and type(ace.RegisterMessage)=='function' then
   ace.RegisterMessage(addon,'RXP_FLIGHT_START',receiveRXP)
   rxpRegistered=true
  end
 end

 local function listenForRXP()
  -- A missing or half-loaded optional library must not stop the minimap.
  if not rxpRegistered and LibStub then pcall(registerRXP) end
 end

 local function update()
  if not (inWorld and UnitOnTaxi and GetTime) then return end
  local riding=UnitOnTaxi('player')
  if not public(riding) then return end
  local now=GetTime()
  if riding==true then
   if not active then
    local saved=character and activeTaxi[character]
    if pending and now>=pending.selectedAt and now-pending.selectedAt<=selectionTimeout then
     active=pending
     active.startedAt=now
    elseif type(saved)=='table' and number(saved.startedAt) and now>=saved.startedAt
      and now-saved.startedAt<=maxDuration then
     active=saved
    else
     active={startedAt=now}
    end
    pending=nil
    saveActive()
   end
   return active,now
  elseif riding==false and now>=resumeAt then
   if active then
    local elapsed=now-active.startedAt
    if active.key and not active.interrupted and duration(elapsed) then
     routes[active.key]=math.floor(elapsed+.5)
    end
    active=nil
   end
   saveActive()
   if pending and now-pending.selectedAt>selectionTimeout then pending=nil end
  end
 end

 if type(hooksecurefunc)=='function' then
  if type(TakeTaxiNode)=='function' then hooksecurefunc('TakeTaxiNode',selectFlight) end
  if type(TaxiRequestEarlyLanding)=='function' then
   hooksecurefunc('TaxiRequestEarlyLanding',function()
    if active then active.interrupted=true;saveActive() end
   end)
  end
 end
 for _,event in ipairs({'ADDON_LOADED','TAXIMAP_OPENED','PLAYER_CONTROL_LOST','PLAYER_CONTROL_GAINED',
   'PLAYER_LEAVING_WORLD','PLAYER_ENTERING_WORLD'}) do
  events:RegisterEvent(event)
 end
 events:SetScript('OnEvent',function(_,event)
  if event=='ADDON_LOADED' then
   listenForRXP()
  elseif event=='TAXIMAP_OPENED' then
   pending=nil
   captureNodes()
  elseif event=='PLAYER_LEAVING_WORLD' then
   inWorld=false
  else
   if event=='PLAYER_ENTERING_WORLD' then
    inWorld=true
    resumeAt=GetTime()+1
   elseif event=='PLAYER_CONTROL_GAINED' then
    resumeAt=0
   end
   update()
  end
 end)
 listenForRXP()

 return function()
  local flight,now=update()
  if not flight then return end
  if duration(flight.seconds) then
   local remaining=math.ceil(flight.seconds-(now-flight.startedAt))
   if remaining>=0 then
    local prefix=flight.approximate and 'Flight ~' or 'Flight '
    return ('%s%d:%02d'):format(prefix,math.floor(remaining/60),remaining%60)
   end
  end
  return 'Flight --:--'
 end
end
