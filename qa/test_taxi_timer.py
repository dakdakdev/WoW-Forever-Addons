"""Exercise current-flight timing independently of the minimap layout."""

from pathlib import Path

from lupa.lua51 import LuaRuntime


def verify_taxi_timer(source, *, remaining=False):
    if remaining:
        _verify_remaining(source)
    else:
        _verify_elapsed(source)


def _verify_elapsed(source):
    lua = LuaRuntime()
    lua.execute(r'''
addon={}
frames={}
now=100
onTaxi=false
secretTaxi={}
function issecretvalue(value) return value==secretTaxi end
function GetTime() return now end
function UnitOnTaxi(unit)
 assert(unit=='player')
 return onTaxi
end
function CreateFrame()
 local frame={events={},scripts={}}
 function frame:RegisterEvent(event) self.events[event]=true end
 function frame:SetScript(name,handler) self.scripts[name]=handler end
 frames[#frames+1]=frame
 return frame
end
function dispatch(event)
 for _,frame in ipairs(frames) do
  if frame.events[event] then frame.scripts.OnEvent(frame,event) end
 end
end
''')
    lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r'''
local flightText=addon.CreateTaxiTimer()
assert(not flightText())
dispatch('PLAYER_CONTROL_LOST')
assert(not flightText(),'loss of control alone is not a taxi ride')

-- Start on the takeoff event even while the footer is hidden.
now=127.25
onTaxi=true
dispatch('PLAYER_CONTROL_LOST')
now=132.90
assert(flightText()=='Flight 0:05','timer missed the takeoff event or rounded up')

-- The world can unload briefly during a ride; screen updates stop but time continues.
dispatch('PLAYER_LEAVING_WORLD')
onTaxi=false
now=187.3
assert(not flightText())
onTaxi=true
dispatch('PLAYER_ENTERING_WORLD')
assert(flightText()=='Flight 1:00','world transition restarted a continuing taxi ride')
now=194.8
onTaxi=secretTaxi
assert(not flightText())
onTaxi=true
assert(flightText()=='Flight 1:07','unreadable taxi status erased a continuing ride')

onTaxi=false
dispatch('PLAYER_CONTROL_GAINED')
assert(not flightText(),'timer stayed visible after landing')
now=500
onTaxi=true
assert(flightText()=='Flight 0:00','fallback takeoff should start a fresh timer')
now=625.8
assert(flightText()=='Flight 2:05')
local afterReload=addon.CreateTaxiTimer()
assert(afterReload()=='Flight 0:00','new session should start from its first observation')
assert(flightText()=='Flight 2:05')
onTaxi=false
assert(not flightText() and not afterReload(),'footer sampling missed an unreported landing')

local nativeTaxi=UnitOnTaxi
UnitOnTaxi=nil
assert(not flightText(),'unsupported client should keep the timer hidden')
UnitOnTaxi=nativeTaxi
''')
    print("PASS: taxi takeoff, elapsed display, zoning, landing, reload, and optional native API")


TAXI_NATIVE_MOCK = r'''
local callbacks={}
local speedPerkKnown=false
local currentSlot=1
local hopsByDestination={}
taxiNodes={
 [1]={slotIndex=1,nodeID=501,name='Origin',position={x=.1,y=.2}},
 [3]={slotIndex=3,nodeID=507,name='Hub',position={x=.3,y=.4}},
 [7]={slotIndex=7,nodeID=512,name='Destination',position={x=.5,y=.6}},
 [9]={slotIndex=9,nodeID=519,name='Other Destination',position={x=.7,y=.8}},
}
Enum={FlightPathState={Current=0,Reachable=1,Unreachable=2}}
function GetTaxiMapID() return 1414 end
C_Map={GetBestMapForUnit=function() return 1414 end}
C_TaxiMap={GetAllTaxiNodes=function(map)
 assert(map==1414)
 local all={}
 for slot,node in pairs(taxiNodes) do
  node.state=slot==currentSlot and Enum.FlightPathState.Current or Enum.FlightPathState.Reachable
  all[#all+1]=node
 end
 return all
end}
function selectFlightsAt(slot) currentSlot=slot end
function setFlightLegs(slot,legs) hopsByDestination[slot]=legs end
local function route(index) return hopsByDestination[index] or {index} end
function GetNumRoutes(index) return #route(index) end
function TaxiGetNodeSlot(index,leg,source)
 local hops=route(index)
 if source then return leg==1 and currentSlot or hops[leg-1] end
 return hops[leg]
end
function TaxiNodePosition(index) local p=taxiNodes[index].position;return p.x,p.y end
function TaxiGetSrcX(index,leg) local x=TaxiNodePosition(TaxiGetNodeSlot(index,leg,true));return x end
function TaxiGetSrcY(index,leg) local _,y=TaxiNodePosition(TaxiGetNodeSlot(index,leg,true));return y end
function TaxiGetDestX(index,leg) local x=TaxiNodePosition(TaxiGetNodeSlot(index,leg,false));return x end
function TaxiGetDestY(index,leg) local _,y=TaxiNodePosition(TaxiGetNodeSlot(index,leg,false));return y end
function TaxiNodeGetType(index) return index==currentSlot and 'CURRENT' or 'REACHABLE' end
function TaxiNodeName(index) return taxiNodes[index].name end
function UnitFactionGroup() return 'Alliance','Alliance' end
function UnitGUID() return 'Player-1000-000001' end
function GetServerTime() return 1700000000+math.floor(GetTime()) end
Constants={LegacyConsts={LEGACY_TREE_ADVENTURE_ID=77}}
C_Traits={
 GetConfigIDByTreeID=function(tree) assert(tree==77);return 78 end,
 GetNodeInfo=function(config,node)
  assert(config==78 and node==110300)
  return {activeRank=speedPerkKnown and 1 or 0}
 end,
}
function setFlightSpeedPerk(known) speedPerkKnown=known end
function hooksecurefunc(name,callback,hook)
 if type(name)=='table' then
  local frame,key=name,callback
  local previous=frame[key]
  frame[key]=function(...) previous(...);hook(...) end
  return
 end
 assert(type(name)=='string' and type(_G[name])=='function' and type(callback)=='function')
 callbacks[name]=callbacks[name] or {}
 callbacks[name][#callbacks[name]+1]=callback
end
local function runHooks(name,...)
 for _,callback in ipairs(callbacks[name] or {}) do callback(...) end
end
function TakeTaxiNode(index) runHooks('TakeTaxiNode',index) end
function TaxiRequestEarlyLanding() runHooks('TaxiRequestEarlyLanding') end
local rxpReady=false
local receivers={}
local bus={RegisterMessage=function(observer,name,callback)
 assert(type(observer)=='table' and name=='RXP_FLIGHT_START' and type(callback)=='function')
 receivers[observer]=callback
end}
LibStub=setmetatable({GetLibrary=function(_,name,silent)
 if name=='AceEvent-3.0' and rxpReady then return bus end
 if not silent then error('missing library '..name) end
end},{
 __call=function(self,name,silent) return self:GetLibrary(name,silent) end,
})
C_AddOns={IsAddOnLoaded=function(name) return name=='RXPGuides' and rxpReady end}
function loadRestedXP() rxpReady=true;dispatch('ADDON_LOADED','RXPGuides') end
function restedXPForecast(origin,destination,seconds)
 for _,receive in pairs(receivers) do receive('RXP_FLIGHT_START',origin,destination,seconds) end
end
function clearTaxiObservers() callbacks={};receivers={} end
'''


def _verify_remaining(source):
    lua = LuaRuntime()
    lua.execute(r'''
addon={}
frames={}
now=100
onTaxi=false
secretTaxi={}
function issecretvalue(value) return value==secretTaxi end
function GetTime() return now end
function UnitOnTaxi(unit) assert(unit=='player');return onTaxi end
function UnitIsDeadOrGhost() return false end
function CreateFrame()
 local frame={events={},scripts={}}
 function frame:RegisterEvent(event) self.events[event]=true end
 function frame:UnregisterEvent(event) self.events[event]=nil end
 function frame:SetScript(name,handler) self.scripts[name]=handler end
 frames[#frames+1]=frame
 return frame
end
function dispatch(event,...)
 for _,frame in ipairs(frames) do
  if frame.events[event] then frame.scripts.OnEvent(frame,event,...) end
 end
end
''')
    lua.execute(TAXI_NATIVE_MOCK)
    lua.execute(r'''
addon.ForeverTaxiRouteTimes={Alliance={[501]={[507]=125,[512]=180},[507]={[512]=70}}}
addon.ClassicTaxiRouteTimes={Alliance={[501]={[507]=198,[512]=240},[507]={[519]=120}}}
''')
    lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r'''
local settings={}
local flightText=addon.CreateTaxiTimer(settings)
local function choose(origin,slot)
 selectFlightsAt(origin)
 dispatch('TAXIMAP_OPENED')
 TakeTaxiNode(slot)
end
local function depart(at)
 now=at
 onTaxi=true
 dispatch('PLAYER_CONTROL_LOST')
end
local function land(at)
 now=at
 onTaxi=false
 dispatch('PLAYER_CONTROL_GAINED')
 assert(not flightText(),'timer stayed visible after landing')
end
assert(not flightText())
dispatch('PLAYER_CONTROL_LOST')
assert(not flightText(),'unrelated control loss started a flight')

-- A directional Forever seed provides an ETA for the first ride.
choose(1,3)
depart(100)
assert(flightText()=='Flight 2:05','known route should start at its total time')
now=100.01
assert(flightText()=='Flight 2:05','a fraction of a second must not be rounded down')
now=105.26
assert(flightText()=='Flight 2:00','countdown must show remaining seconds rounded up')

-- Remember a ride across zoning and temporarily inaccessible native status.
dispatch('PLAYER_LEAVING_WORLD')
now=145
onTaxi=false
assert(not flightText())
onTaxi=true
dispatch('PLAYER_ENTERING_WORLD')
assert(flightText()=='Flight 1:20','zoning restarted a continuing countdown')
onTaxi=secretTaxi
assert(not flightText(),'restricted flight status must not be read')
onTaxi=true
assert(flightText()=='Flight 1:20','restricted status erased a continuing countdown')

-- A new UI session can resume a ride confirmed before the reload.
frames={}
clearTaxiObservers()
flightText=addon.CreateTaxiTimer(settings)
assert(flightText()=='Flight 1:20','reload lost the remaining time of an active flight')
now=230
assert(flightText()=='Flight --:--','an overrun must not count up or show a negative time')
land(231)

-- Reverse rides have independent timings. Record the first completed ride and use it next time.
now=300
choose(3,1)
depart(300)
assert(flightText()=='Flight --:--','a route with no timing should show unknown')
land(371)
now=400
choose(3,1)
depart(400)
assert(flightText()=='Flight 1:11','completed ride did not provide one-way data')
land(471)

-- Early landing on a long route must not replace its measured duration.
now=500
choose(3,1)
depart(500)
now=535
TaxiRequestEarlyLanding()
land(544)
now=600
choose(3,1)
depart(600)
assert(flightText()=='Flight 1:11','an interrupted ride overwrote the completed route')
land(671)

-- Learning one path must not label a route with different intermediate stops.
now=700
choose(9,1)
depart(700)
assert(flightText()=='Flight --:--')
land(760)
setFlightLegs(1,{3,1})
now=800
choose(9,1)
depart(800)
assert(flightText()=='Flight --:--','a different path used the old route duration')
land(883)
now=900
choose(9,1)
depart(900)
assert(flightText()=='Flight 1:23','multi-leg duration was not learned separately')
land(983)
setFlightLegs(1,nil)

-- Classic seeds show the estimate marker when no more specific timing is available.
now=1000
choose(3,9)
depart(1000)
assert(flightText()=='Flight ~2:00','Classic fallback should be visibly approximate')
now=1050.1
assert(flightText()=='Flight ~1:10','Classic estimate did not count down')
land(1120)

-- The Adventure Legacy rank applies to seed times without sharing learned timings across speeds.
setFlightSpeedPerk(true)
now=1200
choose(1,7)
depart(1200)
assert(flightText()=='Flight 2:30','Forever measurement should take priority and use the speed bonus')
land(1350)
setFlightSpeedPerk(false)
now=1400
choose(1,7)
depart(1400)
assert(flightText()=='Flight 3:00','learned timings must distinguish the Adventure Legacy rank')
land(1580)

-- An optional provider can attach after Dak UI and give an ETA on a previously unmeasured route.
loadRestedXP()
now=1600
choose(1,9)
restedXPForecast(501,512,30)
depart(1600)
assert(flightText()=='Flight --:--','a forecast for a different destination must be ignored')
restedXPForecast(501,519,102)
assert(flightText()=='Flight 1:42','RestedXP forecast did not reach the active trip')
now=1635.15
assert(flightText()=='Flight 1:07','provider countdown did not advance')
land(1702)

-- RestedXP can emit while the client is still reporting the player on the ground.
now=1800
choose(9,7)
restedXPForecast(519,512,60)
assert(not flightText(),'a forecast itself must not start a countdown on the ground')
depart(1800)
assert(flightText()=='Flight 1:00','the timer lost a forecast sent just before takeoff')
land(1860)

-- A ride already in progress without a confirmed route must never fall back to elapsed time.
now=1900
onTaxi=true
dispatch('PLAYER_ENTERING_WORLD')
assert(flightText()=='Flight --:--','an unobserved ride was given a stale ETA')
land(1940)

local nativeTaxi=UnitOnTaxi
UnitOnTaxi=nil
assert(not flightText(),'unsupported client should keep the timer hidden')
UnitOnTaxi=nativeTaxi
''')
    print("PASS: taxi countdown, seed precedence, Classic estimates, speed perks, route learning, reload, and RestedXP")


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_taxi_timer((root / "TaxiTimer.lua").read_text(), remaining=True)
