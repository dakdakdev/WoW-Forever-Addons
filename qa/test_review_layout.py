"""Exercise the options, profile dialogs and group layout refresh without a client."""
from pathlib import Path

from lupa.lua51 import LuaRuntime
from test_auction_drag import WINDOW_MOCK


def verify_review_layout(options_source, profiles_source, core_source):
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(r"""
local Frame=getmetatable(UIParent).__index
local noop=function() end
for _,method in ipairs({'SetFrameStrata','SetClampedToScreen','SetMovable','RegisterForDrag',
 'SetBackdrop','SetBackdropColor','SetBackdropBorderColor','SetAutoFocus','SetMaxLetters',
 'SetScrollChild','SetMinMaxValues','SetValueStep','SetObeyStepOnDrag','SetJustifyH',
 'SetMultiLine','SetFontObject','ClearFocus','SetChecked','SetValue'}) do Frame[method]=noop end
function Frame:SetText(value)
 self.caption=value
 if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function Frame:GetText() return self.caption end
function Frame:GetFontString() return nil end
function Frame:SetEnabled(value) self.enabled=value end
function Frame:SetVerticalScroll(value) self.scroll=value end
function Frame:GetVerticalScrollRange() return 1200 end
function CreateFrame(kind,name,parent,template)
 local frame=widget(parent)
 if name then _G[name]=frame end
 frame.kind=kind
 return frame
end
function InCombatLockdown() return false end
function UnitFullName() return 'Dak','Fi' end
DakUnitFramesDB={options={unitFrameHealthStyle='green'}}
addon={StyleUIButton=noop,SetUIFont=noop,NewUIFontString=function(parent) return widget(parent) end}
""")
    for source in (profiles_source, options_source, core_source):
        lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r"""
local previews,updates=0,0
function addon.RefreshGroupLayoutPreview() previews=previews+1 end
function addon.ApplyGroupLayout() updates=updates+1 end
for _,key in ipairs({'partyCellHeight','raid10CellWidth','raid20CellHeight','raid40CellWidth'}) do
 addon.ApplyOption(key)
end
assert(updates==4 and previews==4,'group sizing must refresh both live and preview frames')
UIParent:SetSize(480,340)
addon.OpenProfiles()
addon.OpenOptions()
local options,profiles=DakUIOptionsWindow,DakUIProfilesWindow
for _,window in ipairs({options,profiles}) do
 assert(window:GetWidth()*window:GetScale()<480 and window:GetHeight()*window:GetScale()<340)
end
assert(profiles:GetWidth()>=539 and options:GetWidth()>=620,'fixed-offset controls overflow compact dialogs')
local tab,area
for _,widget in ipairs(all) do
 if widget.kind=='Button' and widget.caption=='Unit Frames' then tab=widget end
 if widget.entry and widget.entry.key=='targettargetDimension2' then area=widget.parent.parent end
end
assert(tab and area and not tab.enabled)
options.search:SetText('target of target height')
assert(tab.enabled and tab:IsShown(),'current settings page must be selectable in search')
tab.scripts.OnClick(tab)
assert(area.scroll>0,'search result below fold was not scrolled into view')
options.search:SetText('')
assert(not tab.enabled)
UIParent:SetSize(1920,1080)
addon.OpenProfiles()
addon.OpenOptions()
assert(profiles:GetScale()==1 and options:GetScale()==1)
local payload=assert(addon.ExportProfile())
assert(addon.ImportProfile('  \t'..payload..'\r\n  '))
assert(not addon.ImportProfile((' '):rep(65536)))
assert(not addon.ImportProfile(payload..(' '):rep(60000)..'x'))
""")
    print("PASS: group preview refresh, active-page search, compact dialogs and profile paste")


if __name__ == '__main__':
    root = Path(__file__).resolve().parents[1] / 'DakUnitFrames'
    verify_review_layout(*[(root / name).read_text() for name in ('Options.lua','Profiles.lua','Core.lua')])
