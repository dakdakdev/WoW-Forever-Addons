"""Check that option buttons keep their full labels inside the button art."""

from pathlib import Path

from lupa.lua51 import LuaRuntime

from test_auction_drag import WINDOW_MOCK


def verify_options_button_fit(source):
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(r'''
local Frame=getmetatable(UIParent).__index
local noop=function() end
for _,method in ipairs({'SetFrameStrata','SetClampedToScreen','SetMovable','RegisterForDrag',
 'SetBackdrop','SetBackdropColor','SetBackdropBorderColor','SetAutoFocus','SetMaxLetters',
 'SetScrollChild','SetMinMaxValues','SetValueStep','SetObeyStepOnDrag','SetJustifyH',
 'SetVerticalScroll','ClearFocus','SetEnabled','SetChecked','SetValue'}) do Frame[method]=noop end
function Frame:SetText(value)
 self.caption=value
 if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function Frame:GetText() return self.caption end
function Frame:SetTextScale(scale) self.textScale=scale end
function Frame:GetUnboundedStringWidth() return #(self.parent.caption or '')*7.5*(self.textScale or 1) end
function Frame:GetFontString()
 if not self.fontString then self.fontString=widget(self) end
 return self.fontString
end
function Frame:SetWidth(width)
 self.width=width
 if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self,width,self.height) end
end
function CreateFrame(kind,name,parent,template)
 local frame=widget(parent)
 frame.kind,frame.name,frame.template=kind,name,template
 return frame
end
function InCombatLockdown() return false end
DakUnitFramesDB={options={unitFrameHealthStyle='green'}}
addon={StyleUIButton=noop,SetUIFont=noop,NewUIFontString=function(parent) return widget(parent) end}
function findButton(text)
 for _,frame in ipairs(all) do
  if frame.kind=='Button' and frame.caption==text then return frame end
 end
end
''')
    lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r'''
addon.OpenOptions()
local lfg=findButton('Looking For Group')
local talents=findButton('Talents & Spellbook')
local move=findButton('Move / Resize')
local function fits(button)
 return button:GetFontString():GetUnboundedStringWidth()<=button:GetWidth()-12+.001
end
assert(lfg and fits(lfg) and lfg.fontString.textScale<1)
assert(talents and fits(talents))
assert(move and fits(move) and move.fontString.textScale==1)
move:SetWidth(82);assert(fits(move) and move.fontString.textScale<1)
move:SetWidth(114);assert(fits(move) and move.fontString.textScale==1)
local style=findButton('Blizzard Green Gradient')
assert(style and fits(style))
style.scripts.OnClick(style)
assert(style.caption=='Class Colors' and fits(style))
assert(style.fontString.textScale>0.9)
local search
for _,frame in ipairs(all) do if frame.kind=='EditBox' then search=frame end end
search:SetText('guild')
assert(findButton('Social & Guild'):IsShown() and not lfg:IsShown())
search:SetText('flight map')
assert(findButton('Other Windows'):IsShown())
search:SetText('looking for group')
assert(lfg:IsShown() and fits(lfg))
''')
    print("PASS: full options button captions fit when opening, cycling, resizing, and searching")


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_options_button_fit((root / "Options.lua").read_text())
