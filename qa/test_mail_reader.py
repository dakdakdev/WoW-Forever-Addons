"""Reopen a message at native, legacy and explicitly selected scales."""
from pathlib import Path
from lupa.lua51 import LuaRuntime
from test_bank_mail_drag import SETUP, WINDOW_MOCK

CHECKS = r"""
local function near(actual, expected, label)
 assert(math.abs(actual-expected)<.003,label..': '..actual..' vs '..expected)
end
local function relativeScale()
 return OpenMailFrame:GetEffectiveScale()/MailFrame:GetEffectiveScale()
end
local function nativePoint()
 local point,relative,side,x,y=OpenMailFrame:GetPoint(1)
 assert(point=='TOPLEFT' and relative==MailFrame and side=='TOPRIGHT' and x==46 and y==0)
end
addon.InitializeMailbox()
addon.InitializeNativeLayout()
makeMailbox()
MailFrame:SetSize(338,424)
OpenMailFrame:SetSize(338,424)
UIParent:SetSize(3840,2160)
-- Local scale 1 inherits the UI scale on both Blizzard panels.
for _,panel in ipairs({MailFrame,OpenMailFrame}) do
 panel:SetScale(1)
 function panel:GetEffectiveScale() return self:GetScale()*UIParent:GetEffectiveScale() end
end
Fire('ADDON_LOADED','Blizzard_MailFrame')
flush()
MailFrame:Show()
flush()
local data=DakUnitFramesDB.nativeLayout
local legacy={x=120,y=400,width=.42*3840,height=.63*2160}
data.mailMessage=legacy
addon.ApplyNativeLayout()
for i=1,4 do
 OpenMailFrame:Show()
 flush()
 near(relativeScale(),1,'old preset, reader/inbox')
 near(MailFrame:GetEffectiveScale(),.8,'inbox')
 local point,relative,side,x,y=OpenMailFrame:GetPoint(1)
 assert(point=='TOPLEFT' and relative==UIParent and side=='CENTER')
 near(x,120,'reader x')
 near(y,400,'reader y')
 assert(data.mailMessage==legacy and legacy.width==.42*3840 and not legacy.scale)
 OpenMailFrame:Hide()
end
addon.ResetNativeLayout()
nativePoint()
OpenMailFrame:SetScale(2)
OpenMailFrame:Show()
near(relativeScale(),1,'first paint')
flush()
nativePoint()
assert(not data.mailbox and not data.mailMessage)
OpenMailFrame:Hide()
data.mailMessage={x=120,y=400,width=338*.85,height=424*.85}
addon.ApplyNativeLayout()
OpenMailFrame:Show()
flush()
near(relativeScale(),.85,'smaller legacy reader')
addon.ShowNativeLayout()
addon.SetNativeWindowPreviews(true)
local reader=assert(specByLayer.mailMessage)
local box=assert(specByLayer.mailbox)
reader.reset()
nativePoint()
near(relativeScale(),1,'reader reset')
box.setSize(338*.8,424*.8)
near(relativeScale(),1,'resized inbox')
near(MailFrame:GetEffectiveScale()/.8,.8,'inbox resize')
near(reader.region:GetWidth(),338*.8,'reader preview')
reader.setSize(338*1.25,424*1.25)
near(data.mailMessage.scale,1.25,'explicit size saved')
reader.setPosition(100,300)
box.reset()
near(relativeScale(),1.25,'explicit size survives inbox reset')
OpenMailFrame:Hide()
OpenMailFrame:Show()
flush()
near(relativeScale(),1.25,'explicit reader size on reopen')
reader.reset()
near(relativeScale(),1,'clear explicit override')
nativePoint()
addon.HideNativeLayout()
OpenMailFrame:Hide()
OpenMailFrame:SetScale(2)
combat=true
OpenMailFrame:Show()
flush()
near(relativeScale(),2,'do not resize in combat')
combat=false
Fire('PLAYER_REGEN_ENABLED')
flush()
near(relativeScale(),1,'out of combat')
OpenMailFrame:Hide()
disable('mailbox')
OpenMailFrame:SetScale(2)
OpenMailFrame:Show()
flush()
near(relativeScale(),2,'leave disabled module alone')
"""

def verify_mail_reader(chrome_source, layout_source):
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(SETUP)
    for source in (chrome_source, layout_source):
        lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(CHECKS)
    print("PASS: Mail reader opening scale, saved position, 4K legacy layout, explicit resizing, reset and combat")

if __name__ == "__main__":
    folder = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_mail_reader(*(folder.joinpath(name).read_text() for name in
                         ("WindowChrome.lua", "NativeLayout.lua")))
