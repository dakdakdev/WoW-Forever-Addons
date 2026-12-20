"""Replay Forever's desktop and gamepad LFG Browse footer transitions."""
from lupa.lua51 import LuaRuntime
from test_auction_drag import WINDOW_MOCK

def verify_ptr_lookup(source):
    lua=LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute('''
local m=getmetatable(UIParent).__index
function m:SetEnabled(v) self.enabled=v end
function m:SetText(text) self.text=text end
function InCombatLockdown() return combat==true end
addon={OptionEnabled=function() return true end,StyleUIButton=function(b) button=b end}
LFGBrowseFrame=widget(UIParent)
local frame=LFGBrowseFrame
frame.SendMessageButton=widget(frame)
frame.GroupInviteButton=widget(frame)
frame.selectionBehavior={HasSelection=function() return true end,
 GetSelectedElementData=function() return {{data={resultID=7}}} end}
C_LFGList={GetSearchResultInfo=true,GetSearchResultLeaderInfo=true,GetSearchResultPlayerInfo=true}
''')
    lua.execute(source,'DakUnitFrames',lua.globals().addon)
    lua.execute('''
addon.InitializeLFGMemberLookup()
local m=LFGBrowseFrame.SendMessageButton
local i=LFGBrowseFrame.GroupInviteButton
assert(button.enabled and #button.points==2 and button.points[1][2]==m)
m:Hide()
assert(#button.points==1 and button.points[1][2]==i and button.width==100)
combat=true
m:Show()
addon.RefreshLFGMemberLookup()
assert(#button.points==1 and not button.enabled)
combat=false
addon.RefreshLFGMemberLookup()
assert(#button.points==2 and button.enabled and button.points[2][2]==i)
assert(#i.points==0 and #m.points==0)
''')
    print('PASS: LFG Check group fits PTR controller layout and restores desktop anchors after combat')
