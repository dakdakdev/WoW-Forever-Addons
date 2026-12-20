"""Run the native map and optional OpenMap placement bridge in Lua 5.1."""

from pathlib import Path
from lupa.lua51 import LuaRuntime
from test_bank_mail_drag import SETUP, WINDOW_MOCK

MAP = r"""
enabled=true
function addon.OptionEnabled(key) return enabled and key=='worldMap' end
function C_AddOns.LoadAddOn() error('must not force-load a map') end
function addon.BindLayoutLayer(key,frame) assert(key=='map'); layer=frame end
function addon.UnbindLayoutLayer(frame) assert(frame==layer); layer=nil end
function hooksecurefunc(frame,method,callback)
 local original=frame[method]
 frame[method]=function(...) original(...); callback(...) end
end
function newMap(maximized)
 local map=widget(UIParent)
 WorldMapFrame=map
 map.maximized=maximized
 function map:IsMaximized() return self.maximized end
 function map:SynchronizeDisplayState() end
 map.scale=.8
 map:SetSize(702,534)
 nativePlace(map,32)
 map.BorderFrame=widget(map)
 map.BorderFrame.NineSlice=widget(map.BorderFrame)
 map.ScrollContainer=widget(map)
 map.ScrollContainer:SetScale(.63)
 map.pin=widget(map.ScrollContainer)
 map.pin:SetPoint('CENTER',map.ScrollContainer,'CENTER',12,30)
 return map
end
function provider()
 local api={major=1,version=6,claims=0,releases=0}
 function api.IsWindowHeld() return api.owner~=nil end
 function api.HoldWindow(owner,on)
  assert(not combat,'called OpenMap in combat')
  assert(owner=='Dak UI layout')
  if on then
   api.claims=api.claims+1
   api.owner=owner
  else
   api.releases=api.releases+1
   if api.owner==owner then api.owner=nil end
  end
 end
 return api
end
function saveMap()
 DakUnitFramesDB.nativeLayout.map={x=-490,y=330,width=561.6,height=427.2}
end
function checkHome()
 local map=WorldMapFrame
 local point,parent,side,x,y=map:GetPoint(1)
 assert(point=='TOPLEFT' and parent==UIParent and side=='CENTER','map did not reach saved position')
 assert(math.abs(map:GetScale()-.64)<.001)
 assert(math.abs(x*.8+490)<.001 and math.abs(y*.8-330)<.001)
 assert(layer==map)
 assert(map.BorderFrame.NineSlice:GetAlpha()==0)
 assert(map.ScrollContainer:GetScale()==.63 and map.pin:GetParent()==map.ScrollContainer)
 local _,parent,_,dx,dy=map.pin:GetPoint(1)
 assert(parent==map.ScrollContainer and dx==12 and dy==30)
end
function checkNative(left)
 local point,parent,side,x,y=WorldMapFrame:GetPoint(1)
 assert(point=='TOPLEFT' and parent==UIParent and side=='TOPLEFT' and x==left and y==-40,
  'Dak overrode a native or externally managed map position')
 assert(WorldMapFrame:GetScale()==.8)
end
function start()
 saveMap()
 addon.InitializeWorldMap()
 addon.InitializeNativeLayout()
 flush()
end
"""

CASES = (r"""
-- No optional addon or native frame at startup. Both modules bind later.
start()
assert(not WorldMapFrame and not OpenMapAPI)
local map=newMap(true)
Fire('ADDON_LOADED','Blizzard_WorldMap')
flush()
checkNative(32)
map.maximized=false
map:SynchronizeDisplayState()
flush()
checkHome()
map.maximized=true
nativePlace(map,100)
map:SynchronizeDisplayState()
flush()
checkNative(100)
map.maximized=false
map:SynchronizeDisplayState()
flush()
checkHome()
addon.ResetNativeLayout()
checkNative(32)
enabled=false
addon.RefreshWorldMap()
assert(map.BorderFrame.NineSlice:GetAlpha()==1)
""",r"""
-- The documented API reports another holder. Reset cannot steal its window.
local map=newMap(false)
local api=provider()
OpenMapAPI=api
api.owner='Another addon'
start()
assert(api.claims==0 and layer==nil)
checkNative(32)
nativePlace(map,72)
addon.ResetNativeLayout()
assert(api.owner=='Another addon' and api.claims==0 and api.releases==0)
checkNative(72)
saveMap()
api.owner=nil
addon.ApplyNativeLayout()
checkHome()
addon.ApplyNativeLayout()
assert(api.claims==1 and api.releases==0)
map.maximized=true
nativePlace(map,95)
map:SynchronizeDisplayState()
flush()
checkNative(95)
assert(api.claims==1 and api.releases==1 and not api.owner)
map.maximized=false
map:SynchronizeDisplayState()
flush()
checkHome()
assert(api.claims==2)
addon.ResetNativeLayout()
assert(api.releases==2 and not api.owner)
""",r"""
-- Missing APIs must not crash, claim, or resize an externally managed map.
local map=newMap(false)
replacement('OpenMap',true)
start()
checkNative(32)
local function broken() error('optional provider failed') end
local function idle() return false end
local function rejected() return false end
for _,api in ipairs({
  true,42,{},setmetatable({},{__index=broken}),
  {major=1,HoldWindow=broken},
  {major=1,HoldWindow=true,IsWindowHeld=idle},
  {major=1,HoldWindow=broken,IsWindowHeld=broken},
  {major=1,HoldWindow=broken,IsWindowHeld=idle},
  {major=1,HoldWindow=rejected,IsWindowHeld=idle},
  {major=2,HoldWindow=function() end,IsWindowHeld=idle},
 }) do
 OpenMapAPI=api
 addon.ApplyNativeLayout()
 assert(layer==nil)
 checkNative(32)
end
OpenMapAPI=provider()
Fire('ADDON_LOADED','OpenMap')
flush()
checkHome()
addon.ResetNativeLayout()
assert(OpenMapAPI.releases==1)
""",r"""
-- OpenMap appears in combat, swaps APIs, then disappears.
local map=newMap(false)
start()
checkHome()
local first=provider()
OpenMapAPI=first
combat=true
Fire('ADDON_LOADED','OpenMap')
flush()
assert(first.claims==0 and first.releases==0)
combat=false
Fire('PLAYER_REGEN_ENABLED')
flush()
assert(first.claims==1)
checkHome()
local second=provider()
OpenMapAPI=second
addon.ApplyNativeLayout()
assert(first.releases==1 and second.claims==1)
enabled=false
addon.ApplyNativeLayout()
assert(second.releases==1 and not second.owner)
enabled=true
addon.ApplyNativeLayout()
assert(second.claims==2)
second.HoldWindow=nil
nativePlace(map,60)
map:SetScale(.8)
addon.ApplyNativeLayout()
assert(second.releases==2 and not second.owner)
checkNative(60)
OpenMapAPI=nil
addon.ApplyNativeLayout()
assert(second.releases==2)
checkHome()
""",r"""
-- Optional callbacks can fail during reset or just after taking ownership.
local map=newMap(false)
local api=provider()
OpenMapAPI=api
local hold=api.HoldWindow
function api.HoldWindow(owner,on)
 hold(owner,on)
 error('provider threw after write')
end
start()
assert(not api.owner and api.claims==1 and api.releases==1)
checkNative(32)
function api.HoldWindow(owner,on)
 hold(owner,on)
 if not on then error('release failed') end
end
addon.ApplyNativeLayout()
checkHome()
addon.ResetNativeLayout()
assert(not api.owner and api.releases==2)
checkNative(32)
saveMap()
addon.ApplyNativeLayout()
checkHome()
DakUnitFramesDB.nativeLayout={}
addon.ApplyNativeLayout()
assert(api.releases==3)
""",r"""
-- A native quest log may refresh independently of the top-level map.
local map=newMap(false)
QuestMapFrame=widget(map)
map.QuestLog=QuestMapFrame
local pane=widget(QuestMapFrame)
QuestMapFrame.QuestsFrame=pane
local scroll=widget(pane)
pane.ScrollFrame=scroll
scroll.EmptyText=widget(scroll)
function scroll.EmptyText:GetFont() end
function scroll.EmptyText:SetFont() end
local writes=0
function addon.ApplyNativeUIFont()
 assert(not combat,'quest log font changed during combat')
 writes=writes+1
end
start()
assert(writes==1)
combat=true
QuestMapFrame:Hide()
QuestMapFrame:Show()
assert(writes==1)
combat=false
Fire('PLAYER_REGEN_ENABLED')
flush()
assert(writes==2)
""")


def verify_optional_map(sources):
    for case in CASES:
        lua = LuaRuntime()
        lua.execute(WINDOW_MOCK)
        lua.execute(SETUP)
        lua.execute(MAP)
        for name in ("WorldMap.lua", "NativeLayout.lua"):
            lua.execute(sources[name], "DakUnitFrames", lua.globals().addon)
        lua.execute(case)
    print("PASS: Blizzard map without OpenMap, late activation, window ownership, failed APIs, combat and reset")


if __name__ == "__main__":
    folder = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_optional_map({name: (folder / name).read_text() for name in ("WorldMap.lua", "NativeLayout.lua")})
