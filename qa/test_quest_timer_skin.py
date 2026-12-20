"""Exercise cosmetic styling of the native Forever Quest Timers panel."""

from pathlib import Path

from lupa.lua51 import LuaRuntime

from test_auction_drag import WINDOW_MOCK


def verify_quest_timer_skin(typography_source, chrome_source, quest_timer_source):
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(r'''
local Frame=getmetatable(UIParent).__index
function Frame:CreateTexture(_,layer,_,sublevel)
 local texture=widget(self)
 texture.layer,texture.sublevel=layer,sublevel
 return texture
end
function Frame:SetColorTexture(...) self.color={...} end
function Frame:SetText(text) self.text=text end
function Frame:Click() if self.scripts.OnClick then self.scripts.OnClick(self) end end
function hooksecurefunc(object,key,after)
 local native=object[key]
 object[key]=function(...) native(...);after(...) end
end
local originalFont='Fonts\\FRIZQT__.TTF'
local function label(parent)
 local font=widget(parent)
 font.face,font.size,font.flags=originalFont,12,''
 function font:GetFont() return self.face,self.size,self.flags end
 function font:SetFont(face,size,flags)
  self.face,self.size,self.flags=face,size,flags
  self.fontChanges=(self.fontChanges or 0)+1
  return true
 end
 return font
end
function isNative(font) return font.face==originalFont and font.flags=='' end
function isDak(font) return font.face:find('LiberationSans%-Bold') and font.flags=='OUTLINE' end

local tracker=widget(UIParent)
function createTimer()
 local frame=widget(tracker)
 frame:SetPoint('TOP',tracker,'TOP',0,-10)
 frame.Border=widget(frame)
 frame.Border:SetAlpha(.8)
 frame.Header={LeftBG=widget(frame),CenterBG=widget(frame),RightBG=widget(frame),Text=label(frame)}
 frame.Header.Text:SetText('Quest Timers')
 frame.activeElements={}
 function frame:UpdateQuestTimers(timers)
  for i,info in ipairs(timers) do
   local row=self.activeElements[i]
   if not row then
    row=widget(self)
    row:SetPoint('TOP',self,'TOP',0,-30-(i-1)*16)
    row.Name=label(row)
    row:SetScript('OnClick',function(self) openedQuest=self.questID end)
    self.activeElements[i]=row
   end
   row.questID=info.questID
   row.Name:SetText(info.time)
  end
  for i=#self.activeElements,#timers+1,-1 do self.activeElements[i]=nil end
  if #timers>0 then self:SetHeight(43+16*#timers);self:Show() else self:Hide() end
 end
 frame:Hide()
 return frame
end
function fire(event,...)
 for _,frame in ipairs(all) do
  if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame,event,...) end
 end
end
function art(frame)
 local allArt={}
 for _,region in ipairs(all) do
  if region.parent==frame and region.color then allArt[#allArt+1]=region end
 end
 return allArt
end
enabled,combat,gold,opacity=true,false,false,60
function InCombatLockdown() return combat end
addon={OptionEnabled=function(key)
 return (key=='objectives' and enabled) or (key=='objectivesGoldBorder' and gold)
end, OptionValue=function(key) return key=='objectivesOpacity' and opacity end}
C_AddOns={LoadAddOn=function() error('The skin must wait for native timer loading.') end}
''')
    for source in (typography_source, chrome_source, quest_timer_source):
        lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r'''
addon.InitializeQuestTimers()
QuestTimerFrame=createTimer()
local frame=QuestTimerFrame
fire('ADDON_LOADED','Blizzard_QuestTimer')
assert(#art(frame)==0 and frame.Border:GetAlpha()==.8)
frame:UpdateQuestTimers({{questID=1688,time='1 Hr 51 Min'}})
assert(#art(frame)==7 and frame:GetHeight()==59 and frame.Border:GetAlpha()==0)
assert(frame.Header.LeftBG:GetAlpha()==0 and frame.Header.RightBG:GetAlpha()==0 and frame.Header.CenterBG:GetAlpha()==0)
assert(frame.Header.Text.text=='Quest Timers' and isDak(frame.Header.Text))
local first=frame.activeElements[1]
assert(isDak(first.Name) and first.Name.text=='1 Hr 51 Min')
first:Click();assert(openedQuest==1688)
local fontChanges=first.Name.fontChanges
frame:UpdateQuestTimers({{questID=1688,time='1 Hr 50 Min'},{questID=4192,time='16 Sec'}})
local second=frame.activeElements[2]
assert(isDak(second.Name) and second.Name.text=='16 Sec')
assert(first.Name.fontChanges==fontChanges and first.Name.text=='1 Hr 50 Min')
assert(frame:GetHeight()==75 and frame:GetNumPoints()==1 and select(2,frame:GetPoint())==frame.parent)
assert(art(frame)[1].color[4]==.60 and art(frame)[2].color[1]==.37)
opacity,gold=44,true;addon.RefreshQuestTimers()
assert(art(frame)[1].color[4]==.44 and art(frame)[2].color[1]==.79)
combat,enabled=true,false;addon.RefreshQuestTimers()
assert(frame.Border:GetAlpha()==0 and isDak(second.Name))
combat=false;fire('PLAYER_REGEN_ENABLED')
assert(frame.Border:GetAlpha()==.8 and frame.Header.LeftBG:GetAlpha()==1)
assert(isNative(first.Name) and isNative(second.Name) and isNative(frame.Header.Text))
for _,region in ipairs(art(frame)) do assert(not region:IsShown()) end
enabled=true;addon.RefreshQuestTimers();assert(#art(frame)==7 and isDak(second.Name))
frame:UpdateQuestTimers({});assert(not frame:IsShown())
frame:UpdateQuestTimers({{questID=639,time='29 Sec'}})
assert(#art(frame)==7 and isDak(frame.activeElements[1].Name))
''')
    print("PASS: Quest Timers matches Objectives chrome and preserves native timer rows, clicks, and positioning")


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_quest_timer_skin(*((root / f"{name}.lua").read_text() for name in ("Typography", "WindowChrome", "QuestTimers")))
