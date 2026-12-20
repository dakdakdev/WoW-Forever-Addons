"""Exercise Mailbox and Bank dragging through their real skin entry points."""

from pathlib import Path

from lupa.lua51 import LuaRuntime
from test_auction_drag import WINDOW_MOCK


SETUP = r'''
local disabled, replacements={},{}
function disable(key) disabled[key]=true end
function replacement(key,loaded) replacements[key]=loaded end
C_AddOns={IsAddOnLoaded=function(name) return replacements[name] end}
addon={
 OptionEnabled=function(key)
  return (key=='mailbox' or key=='bankWindow') and not disabled[key]
 end,
 OptionValue=function() return nil end,
}
DakUnitFramesDB={nativeLayout={}}
shift,left,combat,cursorX,cursorY=false,false,false,0,0
function IsShiftKeyDown() return shift end
function IsMouseButtonDown(button) return button=='LeftButton' and left end
function InCombatLockdown() return combat end
function GetCursorPosition() return cursorX,cursorY end
function geterrorhandler() return function(message) error(message) end end
function Fire(event,...)
 for _,frame in ipairs(all) do
  if frame.events[event] then frame.scripts.OnEvent(frame,event,...) end
 end
end
local timers={}
C_Timer={After=function(_,callback) timers[#timers+1]=callback end}
function flush()
 for _=1,12 do
  if #timers==0 then return end
  local pending=timers
  timers={}
  for _,callback in ipairs(pending) do callback() end
 end
 assert(#timers==0,'native window anchors kept requeueing')
end

function nativePlace(host,x)
 host:ClearAllPoints()
 host:SetPoint('TOPLEFT',UIParent,'TOPLEFT',x,-40)
end
local function makeHost(width,scale,x)
 local host=widget(UIParent)
 host.width,host.height,host.scale,host.left,host.top=width,400,scale,500,550
 host.TitleContainer=widget(host)
 host.TitleContainer.TitleText=widget(host.TitleContainer)
 host.CloseButton=widget(host)
 nativePlace(host,x)
 host:Hide()
 return host
end
function makeMailbox()
 MailFrame=makeHost(335,.8,16)
 MailFrame.Inbox=widget(MailFrame)
 OpenMailFrame=makeHost(313,.8,220)
 OpenMailFrame.CancelButton=widget(OpenMailFrame)
 OpenMailFrame:ClearAllPoints()
 OpenMailFrame:SetPoint('TOPLEFT',MailFrame,'TOPRIGHT',46,0)
end
function makeBank()
 BankFrame=makeHost(425,.64,20)
 BankFrame.BankPanel=widget(BankFrame)
 BankFrame.BankPanel.Item=widget(BankFrame.BankPanel)
end

specByLayer={}
function addon.AttachLayoutHandles(spec)
 specByLayer[spec.layerKey]=spec
 return widget(UIParent)
end
'''


CHECKS = r'''
local function near(value,expected)
 assert(math.abs(value-expected)<.01,tostring(value)..' vs '..tostring(expected))
end
local function leftSlot(host,x)
 local point,relative,side,actualX,y=host:GetPoint(1)
 assert(point=='TOPLEFT' and relative==UIParent and side=='TOPLEFT')
 near(actualX,x)
 near(y,-40)
end
local function messageAnchor()
 local point,relative,side,x,y=OpenMailFrame:GetPoint(1)
 assert(point=='TOPLEFT' and relative==MailFrame and side=='TOPRIGHT' and x==46 and y==0,
        'mail reader should follow the mailbox by default')
end
local function findHandle(host)
 local handle
 for _,frame in ipairs(all) do
  if frame.parent==host.TitleContainer and frame.scripts.OnMouseDown then
   assert(not handle,'reused window created another title mover')
   handle=frame
  end
 end
 return handle
end
local function start(handle,button)
 cursorX,cursorY,left=0,0,true
 handle.scripts.OnMouseDown(handle,button or 'LeftButton')
end
local function sample(handle,x,y)
 cursorX,cursorY=x,y
 if handle.scripts.OnUpdate then handle.scripts.OnUpdate(handle) end
end
local function release(handle)
 left=false
 handle.scripts.OnMouseUp(handle,'LeftButton')
end
local function useShift(enabled)
 shift=enabled
 Fire('MODIFIER_STATE_CHANGED','LSHIFT',enabled and 1 or 0)
end
local function savedPoint(host,home)
 local point,relative,side,x,y=host:GetPoint(1)
 assert(point=='TOPLEFT' and relative==UIParent and side=='CENTER')
 local ratio=host:GetEffectiveScale()/UIParent:GetEffectiveScale()
 near(x*ratio,home.x)
 near(y*ratio,home.y)
end

-- Both native windows can load after the addon.
addon.InitializeMailbox()
addon.InitializeBankWindow()
addon.InitializeNativeLayout()
makeMailbox()
makeBank()
Fire('ADDON_LOADED','Blizzard_MailFrame')
Fire('ADDON_LOADED','Blizzard_UIPanels_Game')
flush()
addon.ShowNativeLayout()
assert(not specByLayer.bank and not specByLayer.mailbox,'closed panels need explicit window previews')
addon.SetNativeWindowPreviews(true)
assert(specByLayer.bank and specByLayer.mailbox and specByLayer.mailMessage,
       'Move / Resize should expose Bank and Mailbox when window previews are enabled')
assert(not BankFrame:IsShown() and not MailFrame:IsShown() and not OpenMailFrame:IsShown(),
       'previewing closed panels opened a stock window')
addon.HideNativeLayout()

local cases={
 {key='mailbox', host=MailFrame, originalX=16, content=MailFrame.Inbox},
 {key='bank', host=BankFrame, originalX=20, content=BankFrame.BankPanel.Item},
}
for _,case in ipairs(cases) do
 local host,key=case.host,case.key
 host:Show()
 flush()
 leftSlot(host,case.originalX)
 local handle=assert(findHandle(host),key..' missing Shift + left title drag')
 assert(handle.attached==host.TitleContainer and not handle:IsShown())
 assert(not host.CloseButton.scripts.OnMouseDown and not case.content.scripts.OnMouseDown,
        'native controls outside the title kept their own input')

 nativePlace(host,case.originalX+170)
 Fire('DISPLAY_SIZE_CHANGED')
 flush()
 leftSlot(host,case.originalX+170)
 nativePlace(host,case.originalX)
 addon.ApplyNativeLayout()
 leftSlot(host,case.originalX)
 assert(not DakUnitFramesDB.nativeLayout[key],key..' seeded a custom position')

 start(handle)
 assert(not handle.scripts.OnUpdate)
 useShift(true)
 assert(handle:IsShown())
 start(handle,'RightButton')
 assert(not handle.scripts.OnUpdate)
 start(handle)
 sample(handle,1,1)
 release(handle)
 assert(not DakUnitFramesDB.nativeLayout[key])
 leftSlot(host,case.originalX)
 local ratio=host:GetEffectiveScale()/UIParent:GetEffectiveScale()
 local startX=host:GetLeft()*ratio-UIParent:GetWidth()/2
 local startY=host:GetTop()*ratio-UIParent:GetHeight()/2
 start(handle)
 sample(handle,80,-40)
 release(handle)
 local home=assert(DakUnitFramesDB.nativeLayout[key],key..' did not save drag')
 near(home.x,startX+100)
 near(home.y,startY-50)
 savedPoint(host,home)
 assert(not home.width and not home.height,'title dragging saved a resize')
 if key=='mailbox' then
  OpenMailFrame:Show()
  messageAnchor()
  assert(not findHandle(OpenMailFrame),'the child reader should use the mailbox title drag')
 end

 -- Reopening restores the saved home once. Blizzard can reflow it
 -- afterward without either manager changing the stored home.
 host:Hide()
 flush()
 leftSlot(host,case.originalX)
 host:Show()
 nativePlace(host,case.originalX+20)
 flush()
 savedPoint(host,home)
 nativePlace(host,case.originalX+170)
 Fire('DISPLAY_SIZE_CHANGED')
 flush()
 leftSlot(host,case.originalX+170)
 nativePlace(host,case.originalX)
 addon.ApplyNativeLayout()
 leftSlot(host,case.originalX)
 assert(DakUnitFramesDB.nativeLayout[key]==home)
 if key=='mailbox' then messageAnchor() end

 combat=true
 Fire('PLAYER_REGEN_DISABLED')
 start(handle)
 assert(not handle:IsShown() and not handle.scripts.OnUpdate)
 assert(DakUnitFramesDB.nativeLayout[key]==home)
 combat=false
 Fire('PLAYER_REGEN_ENABLED')
 flush()
 useShift(false)

 addon.ResetNativeLayout()
 assert(not DakUnitFramesDB.nativeLayout[key])
 leftSlot(host,case.originalX)
end

-- Explicit edit-mode placement of the message reader remains supported.
local messageSpec=specByLayer.mailMessage
messageSpec.setPosition(120,200)
local messageHome=assert(DakUnitFramesDB.nativeLayout.mailMessage)
savedPoint(OpenMailFrame,messageHome)
OpenMailFrame:ClearAllPoints()
OpenMailFrame:SetPoint('TOPLEFT',MailFrame,'TOPRIGHT',46,0)
addon.ApplyNativeLayout()
messageAnchor()
OpenMailFrame:Hide()
OpenMailFrame:Show()
flush()
savedPoint(OpenMailFrame,messageHome)
addon.ResetNativeLayout()
messageAnchor()

useShift(true)
local bankHandle=assert(findHandle(BankFrame))
assert(bankHandle:IsShown())
replacement('Bagnon',true)
Fire('ADDON_LOADED','Bagnon')
assert(not bankHandle:IsShown(),'a replacement bags addon should retain ownership')
assert(not addon.GetNativeBankWindow())
replacement('Bagnon',false)
addon.RefreshBankWindow()
assert(findHandle(BankFrame)==bankHandle and bankHandle:IsShown())
disable('bankWindow')
addon.RefreshBankWindow()
assert(not bankHandle:IsShown())
local mailboxHandle=assert(findHandle(MailFrame))
ElvUI={{private={skins={blizzard={enable=true,mail=true}}}}}
Fire('ADDON_LOADED','ElvUI')
assert(not mailboxHandle:IsShown(),'ElvUI Mail skin should retain ownership')
ElvUI=nil
addon.RefreshMailbox()
assert(findHandle(MailFrame)==mailboxHandle and mailboxHandle:IsShown())
disable('mailbox')
addon.RefreshMailbox()
assert(not mailboxHandle:IsShown())
'''


def verify_bank_mail_drag(chrome_source, layout_source, bag_source):
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(SETUP)
    for source in (chrome_source, layout_source, bag_source):
        lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(CHECKS)
    print("PASS: Bank and Mailbox native placement, Shift-left saved home, panel reflow, reset, and ownership")


if __name__ == "__main__":
    addon = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_bank_mail_drag(*(addon.joinpath(name).read_text() for name in
                           ("WindowChrome.lua", "NativeLayout.lua", "BagWindow.lua")))
