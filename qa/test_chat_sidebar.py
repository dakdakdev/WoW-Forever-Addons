"""Exercise chat controls against the native dock, buttons, and window geometry."""

from pathlib import Path

from lupa.lua51 import LuaRuntime

from test_auction_drag import WINDOW_MOCK


SETUP = r'''
local Frame=getmetatable(UIParent).__index
local anchorX={TOPLEFT=0,LEFT=0,BOTTOMLEFT=0,TOP=.5,CENTER=.5,BOTTOM=.5,TOPRIGHT=1,RIGHT=1,BOTTOMRIGHT=1}
local anchorY={TOPLEFT=1,TOP=1,TOPRIGHT=1,LEFT=.5,CENTER=.5,RIGHT=.5,BOTTOMLEFT=0,BOTTOM=0,BOTTOMRIGHT=0}
function Frame:GetName() return self.name end
function Frame:SetParent(parent) self.parent=parent end
function Frame:IsVisible() return self:IsShown() and (not self.parent or self.parent:IsVisible()) end
function Frame:GetEffectiveScale() return (self.scale or 1)*(self.parent and self.parent:GetEffectiveScale() or 1) end
function Frame:GetScale() return self.scale or 1 end
function Frame:GetFrameStrata() return self.strata or 'MEDIUM' end
function Frame:SetFrameStrata(strata) self.strata=strata end
function Frame:GetFrameLevel() return self.level or 1 end
function Frame:SetFrameLevel(level) self.level=level end
function Frame:SetClampedToScreen(clamped) self.clamped=clamped end
function Frame:Click() if self.scripts.OnClick then self.scripts.OnClick(self) end end
function Frame:SetPoint(point,relative,relativePoint,x,y)
 if type(relative)=='number' then x,y,relative,relativePoint=relative,relativePoint,self.parent,point end
 if type(relativePoint)=='number' then x,y,relativePoint=relativePoint,x,point end
 self.points[#self.points+1]={point,relative or self.parent,relativePoint or point,x or 0,y or 0}
end
local function solve(position,extent)
 local base,ratio
 for index=1,#position do
  local anchor=position[index]
  if not base then base,ratio=anchor[1],anchor[2]
  elseif anchor[2]~=ratio then extent=(anchor[1]-base)/(anchor[2]-ratio);break end
 end
 return (base or 0)-(ratio or 0)*extent,extent
end
function rect(frame)
 local scale=frame:GetEffectiveScale()
 local width,height=(frame.width or 0)*scale,(frame.height or 0)*scale
 if frame==UIParent then return 0,0,width,height end
 if frame.attached then return rect(frame.attached) end
 local xs,ys={},{}
 for _,point in ipairs(frame.points) do
  local side,relative,relativeSide,x,y=unpack(point)
  local left,bottom,right,top=rect(relative)
  xs[#xs+1]={left+(right-left)*anchorX[relativeSide]+x*scale,anchorX[side]}
  ys[#ys+1]={bottom+(top-bottom)*anchorY[relativeSide]+y*scale,anchorY[side]}
 end
 local left,bottom
 left,width=solve(xs,width)
 bottom,height=solve(ys,height)
 if frame.clamped then
  local _,_,screenWidth,screenHeight=rect(UIParent)
  left=math.max(0,math.min(left,screenWidth-width))
  bottom=math.max(0,math.min(bottom,screenHeight-height))
 end
 return left,bottom,left+width,bottom+height
end
function Frame:GetLeft() return rect(self)/self:GetEffectiveScale() end
function Frame:GetBottom() local _,bottom=rect(self);return bottom/self:GetEffectiveScale() end
function Frame:GetRight() local _,_,right=rect(self);return right/self:GetEffectiveScale() end
function Frame:GetTop() local _,_,_,top=rect(self);return top/self:GetEffectiveScale() end
function Frame:GetWidth() return self:GetRight()-self:GetLeft() end
function Frame:GetHeight() return self:GetTop()-self:GetBottom() end
function Frame:GetCenter() return (self:GetLeft()+self:GetRight())/2,(self:GetBottom()+self:GetTop())/2 end
function Frame:GetSize() return self:GetWidth(),self:GetHeight() end

local timers={}
C_Timer={After=function(_,action) timers[#timers+1]=action end}
function flush()
 for _=1,12 do
  if #timers==0 then return end
  local batch=timers;timers={}
  for _,action in ipairs(batch) do action() end
 end
 error('chat sidebar entered a refresh loop')
end
function fire(event,...)
 for _,frame in ipairs(all) do
  if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame,event,...) end
 end
 flush()
end
function hooksecurefunc(owner,method,after)
 if type(owner)=='string' then owner,method,after=_G,owner,method end
 local original=owner[method]
 owner[method]=function(...) original(...);after(...) end
end

local dock={}
local function chat(name,x,y,width,height)
 local frame=widget(UIParent)
 frame.name,frame.isDocked,frame.dock=name,true,dock
 frame:SetSize(width,height)
 frame:SetPoint('BOTTOMLEFT',UIParent,'BOTTOMLEFT',x,y)
 local background=widget(frame)
 background:SetAllPoints(frame)
 frame.Background=background
 local tab=widget(UIParent)
 tab:SetSize(74,24)
 tab:SetPoint('BOTTOMLEFT',frame,'TOPLEFT',0,0)
 _G[name..'Tab']=tab
 local rail=widget(frame)
 rail:SetSize(32,height)
 rail:SetPoint('TOPRIGHT',frame,'TOPLEFT',-3,0)
 frame.buttonFrame=rail
 local editBox=widget(UIParent)
 editBox:SetSize(width,22)
 editBox:SetPoint('TOPLEFT',frame,'BOTTOMLEFT',0,-4)
 frame.editBox=editBox
 _G[name]=frame
 return frame
end
local function button(name,parent,width,height)
 local frame=widget(parent)
 frame.name=name
 frame:SetSize(width,height)
 frame:SetPoint('TOPRIGHT',parent,'TOPRIGHT',-1,-3)
 frame:SetScript('OnClick',function(self) self.clicks=(self.clicks or 0)+1 end)
 _G[name]=frame
 return frame
end
DEFAULT_CHAT_FRAME=chat('ChatFrame1',64,24,400,200)
local second=chat('ChatFrame2',100,28,480,230)
second:Hide()
local quickFilters=widget(ChatFrame2Tab)
quickFilters:SetHeight(24)
quickFilters:SetPoint('BOTTOMLEFT',second,'TOPLEFT',0,3)
quickFilters:SetPoint('BOTTOMRIGHT',second,'TOPRIGHT',0,3)
second.CombatLogQuickButtonFrame=quickFilters
dock.primary,dock.selected=DEFAULT_CHAT_FRAME,DEFAULT_CHAT_FRAME
CHAT_FRAMES={'ChatFrame1','ChatFrame2'}
GENERAL_CHAT_DOCK=dock
function FCFDock_GetSelectedWindow(target) return target.selected end
function FCFDock_SelectWindow(target,frame)
 target.selected:Hide()
 target.selected=frame
 frame:Show()
end

local rail=DEFAULT_CHAT_FRAME.buttonFrame
button('ChatFrameMenuButton',rail,30,29):SetScale(.9)
button('ChatFrameChannelButton',rail,28,30):Hide()
button('ChatFrameToggleVoiceMuteButton',rail,32,32)
button('ChatFrameToggleVoiceDeafenButton',rail,32,32):Hide()
local speech=button('TextToSpeechButtonFrame',UIParent,29,29)
speech.Button=button('TextToSpeechFixture',speech,26,26)
speech.Button:Hide()
button('QuickJoinToastButton',UIParent,28,34)

local options={chat=true,chatCompactControls=true}
addon={
 OptionEnabled=function(key) return options[key] end,
 OptionValue=function(key) return options[key] end,
 BindLayoutLayer=function(key,frame) assert(key=='chat');sidebar=frame end,
 UnbindLayoutLayer=function(frame) assert(not sidebar or sidebar==frame);sidebar=nil end,
}
function setOption(key,value) options[key]=value;addon.RefreshChat();flush() end
combat=false
function InCombatLockdown() return combat end
gamepad=false
InputUtil={IsGamepadUIEnabled=function() return gamepad end}
'''


QUIET_CHAT_SETUP = r'''
local Frame=getmetatable(UIParent).__index
function Frame:SetIgnoreParentAlpha(value) self.ignoreParentAlpha=value end
function Frame:IsIgnoringParentAlpha() return self.ignoreParentAlpha==true end
function Frame:SetColorTexture(...) self.color={...} end
ChatFrame1Tab.Text=widget(ChatFrame1Tab)
ChatFrame2Tab.Text=widget(ChatFrame2Tab)
ChatFrame2Tab.Text:SetIgnoreParentAlpha(true)
ChatFrame1Tab:SetAlpha(.3)
ChatFrame2Tab:SetAlpha(.3)
for _,key in ipairs({'OnClick','OnDragStart'}) do
 ChatFrame1Tab:SetScript(key,function() end)
 ChatFrame2Tab:SetScript(key,function() end)
end

ERR_JOINED_GROUP_S='%s joins the party.'
ERR_LEFT_GROUP_S='%s leaves the party.'
ERR_RAID_MEMBER_ADDED_S='%s has joined the raid group.'
ERR_RAID_MEMBER_REMOVED_S='%s has left the raid group.'
ERR_FRIEND_ONLINE_SS='En ligne : |cff00ff00|Hplayer:%2$s|h[%1$s]|h|r !'
ERR_FRIEND_OFFLINE_S='%s has gone offline.'
local inaccessible={}
function issecretvalue(value) return value==inaccessible end
secretNotice=inaccessible
instanceKind='none'
function IsInInstance() return instanceKind~='none',instanceKind end
local filters={}
filterRegistrations,filterRemovals=0,0
ChatFrameUtil={
 AddMessageEventFilter=function(event,filter)
  assert(event=='CHAT_MSG_SYSTEM' and not filters[event], 'unexpected chat filter registration')
  filters[event]=filter
  filterRegistrations=filterRegistrations+1
 end,
 RemoveMessageEventFilter=function(event,filter)
  assert(filters[event]==filter, 'chat shutdown removed another add-on’s filter')
  filters[event]=nil
  filterRemovals=filterRemovals+1
 end,
}
function filterChat(frame,event,message,...)
 local filter=filters[event]
 if filter then
  local discard,text,author,language,channel=filter(frame,event,message,...)
  assert(not discard,'quiet chat discarded a message')
  if text then return text,author,language,channel end
 end
 return message,...
end
function tabMarker(tab)
 for _,frame in ipairs(all) do
  if frame:GetParent()==tab and frame.height==2 and frame.points[1]
      and frame.points[1][1]=='BOTTOMLEFT' then return frame end
 end
end
'''


QUIET_CHAT_CHECKS = r'''
local join='Tamsin has joined the raid group.'
local linked='En ligne : |Hplayer:Name-Realm|h[Name]|h !'
local notices={join,'Tamsin has left the raid group.','Tamsin joins the party.',
 'Tamsin leaves the party.','Tamsin has gone offline.',linked}
local function quiet(text) return '|cff9ba8b8'..text..'|r' end
assert(filterRegistrations==1 and filterRemovals==0)
for _,text in ipairs(notices) do
 local formatted,author,language,channel=filterChat(ChatFrame1,'CHAT_MSG_SYSTEM',text,'author',nil,'channel')
 assert(formatted==quiet(text) and author=='author' and language==nil and channel=='channel')
end
assert(filterChat(ChatFrame1,'CHAT_MSG_SYSTEM',linked:gsub('%[Name%]','|cff00ff00[Name]|r'))==quiet(linked))
assert(filterChat(ChatFrame1,'CHAT_MSG_SYSTEM','Your group has been disbanded.')=='Your group has been disbanded.')
assert(filterChat(ChatFrame1,'CHAT_MSG_SYSTEM','You are now the group leader.')=='You are now the group leader.')
assert(filterChat(ChatFrame1,'CHAT_MSG_SYSTEM',join..' Upcoming alert!')==join..' Upcoming alert!')
assert(filterChat(ChatFrame1,'CHAT_MSG_RAID_LEADER',join)==join)
assert(filterChat(ChatFrame1,'CHAT_MSG_WHISPER',join)==join)
assert(filterChat(ChatFrame1,'CHAT_MSG_SYSTEM',secretNotice)==secretNotice)
ChatFrame1.privateMessageList={name=true}
assert(filterChat(ChatFrame1,'CHAT_MSG_SYSTEM',linked)==linked)
ChatFrame1.privateMessageList=nil
instanceKind='pvp'
assert(filterChat(ChatFrame1,'CHAT_MSG_SYSTEM',join)==join)
instanceKind='raid'
assert(filterChat(ChatFrame1,'CHAT_MSG_SYSTEM',join)==quiet(join))

local first,second=tabMarker(ChatFrame1Tab),tabMarker(ChatFrame2Tab)
assert(first and second and not first:IsShown() and second:IsShown() and second:IsIgnoringParentAlpha())
assert(not ChatFrame1Tab.Text:IsIgnoringParentAlpha() and ChatFrame2Tab.Text:IsIgnoringParentAlpha())
local onClick=ChatFrame1Tab.scripts.OnClick
FCFDock_SelectWindow(GENERAL_CHAT_DOCK,ChatFrame1);flush()
assert(first:IsShown() and first:IsIgnoringParentAlpha() and not second:IsShown())
assert(ChatFrame1Tab.Text:IsIgnoringParentAlpha() and ChatFrame2Tab.Text:IsIgnoringParentAlpha())
assert(ChatFrame1Tab:GetAlpha()==.3 and ChatFrame1Tab.scripts.OnClick==onClick)
setOption('chatCompactControls',false)
assert(first:IsShown() and ChatFrame1Tab.Text:IsIgnoringParentAlpha())
setOption('chat',false)
assert(filterRemovals==1 and filterChat(ChatFrame1,'CHAT_MSG_SYSTEM',join)==join)
assert(not first:IsShown() and not ChatFrame1Tab.Text:IsIgnoringParentAlpha())
setOption('chat',true)
assert(filterRegistrations==2 and first:IsShown() and ChatFrame1Tab.Text:IsIgnoringParentAlpha())
'''


def verify_chat_sidebar(source, *, quiet_chat=False):
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(SETUP)
    if quiet_chat:
        lua.execute(QUIET_CHAT_SETUP)
    lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r'''
local function near(a,b) return math.abs(a-b)<.01 end
local function centerX(frame) local left,_,right=rect(frame);return (left+right)/2 end
local function assertTray(frame,buttons,screenEdge)
 assert(sidebar and sidebar:IsVisible(),'expected chat control tray')
 local left,bottom,right,top=rect(sidebar)
 local chatLeft,chatBottom,_,chatTop=rect(frame)
 assert(left>=-.01 and bottom>=chatBottom-.01,'tray escapes the layout')
 if screenEdge then assert(left<chatLeft,'tray must remain at the left screen edge')
 else assert(right<chatLeft,'tray overlaps chat') end
 assert(top<=chatTop+.01,'tray overlaps the tab row')
 if frame.CombatLogQuickButtonFrame then
  local _,filterBottom=rect(frame.CombatLogQuickButtonFrame)
  assert(top<filterBottom,'tray overlaps the native Combat Log filters')
 end
 local previous=top
 for _,button in ipairs(buttons) do
  local buttonLeft,buttonBottom,buttonRight,buttonTop=rect(button)
  assert(buttonTop<previous and buttonBottom>bottom,'buttons must stack vertically inside the tray')
  assert(buttonLeft>left and buttonRight<right and near(centerX(button),(left+right)/2),'each button must be centered in the tray')
  assert(button:IsVisible(),'stacking hid a native button')
  previous=buttonBottom
 end
 return top-bottom
end
local visible={ChatFrameMenuButton,ChatFrameToggleVoiceMuteButton,QuickJoinToastButton}
local menuParent=ChatFrameMenuButton:GetParent()
local menuScale=ChatFrameMenuButton:GetScale()
local savedClick=ChatFrameMenuButton.scripts.OnClick
assert(addon.InitializeChat())
flush()
local originalHeight=assertTray(ChatFrame1,visible)
assert(ChatFrameMenuButton.scripts.OnClick==savedClick)
ChatFrameMenuButton:Click();assert(ChatFrameMenuButton.clicks==1)
assert(ChatFrame1.editBox:GetHeight()==22)
local _,editAnchor=ChatFrame1.editBox:GetPoint()
assert(editAnchor==ChatFrame1,'chat typing must keep its native placement')

TextToSpeechButtonFrame.Button:Show();flush()
assert(assertTray(ChatFrame1,{visible[1],visible[2],TextToSpeechButtonFrame,visible[3]})>originalHeight)
TextToSpeechButtonFrame.Button:Hide();flush()
assert(near(assertTray(ChatFrame1,visible),originalHeight))

FCFDock_SelectWindow(GENERAL_CHAT_DOCK,ChatFrame2);flush()
assertTray(ChatFrame2,visible)
local fullSize=ChatFrameMenuButton:GetScale()
ChatFrame2:ClearAllPoints()
ChatFrame2:SetPoint('BOTTOMLEFT',UIParent,'BOTTOMLEFT',31,28)
flush()
assertTray(ChatFrame2,visible)
assert(ChatFrameMenuButton:GetScale()<fullSize,'tray did not shrink to fit the left margin')
ChatFrame2:ClearAllPoints()
ChatFrame2:SetPoint('BOTTOMLEFT',UIParent,'BOTTOMLEFT',20,28)
flush()
assertTray(ChatFrame2,visible)
ChatFrame2:ClearAllPoints()
ChatFrame2:SetPoint('BOTTOMLEFT',UIParent,'BOTTOMLEFT',4,28)
flush()
assertTray(ChatFrame2,visible,true)
local _,chatAnchor,_,chatX=ChatFrame2:GetPoint()
assert(chatAnchor==UIParent and chatX==4,'placing the tray moved the native chat frame')
ChatFrame2:ClearAllPoints()
ChatFrame2:SetPoint('BOTTOMLEFT',UIParent,'BOTTOMLEFT',100,28)
flush()
ChatFrame2:SetScale(.85);flush()
assertTray(ChatFrame2,visible)
combat=true
setOption('chatCompactControls',false)
assertTray(ChatFrame2,visible)
combat=false;fire('PLAYER_REGEN_ENABLED')
assert(not sidebar)
local point,parent,relative,x,y=ChatFrameMenuButton:GetPoint()
assert(point=='TOPRIGHT' and parent==menuParent and relative=='TOPRIGHT' and x==-1 and y==-3)
assert(ChatFrameMenuButton:GetParent()==menuParent and ChatFrameMenuButton:GetScale()==menuScale)
assert(QuickJoinToastButton:GetParent()==UIParent and QuickJoinToastButton:GetScale()==1)
setOption('chatCompactControls',true)
assertTray(ChatFrame2,visible)
gamepad=true;fire('GAME_PAD_ACTIVE_CHANGED');assert(not sidebar)
assert(ChatFrameMenuButton:GetParent()==menuParent and ChatFrameMenuButton:GetScale()==menuScale)
gamepad=false;fire('GAME_PAD_ACTIVE_CHANGED');assertTray(ChatFrame2,visible)
''')
    print("PASS: chat controls stack outside the selected chat below its tabs, preserve typing, and restore native controls")
    if quiet_chat:
        lua.execute(QUIET_CHAT_CHECKS)
        print("PASS: quiet localized notices and clear selected chat tabs preserve native chat routing and handlers")


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_chat_sidebar((root / "Chat.lua").read_text(), quiet_chat=True)
