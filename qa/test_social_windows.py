"""Cover reversible cosmetics on WoW Forever's native social and calendar panels."""

from pathlib import Path

from lupa.lua51 import LuaRuntime

from test_auction_drag import WINDOW_MOCK


def verify_social_windows(social_source, chrome_source, typography_source):
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(r'''
local Frame=getmetatable(UIParent).__index
function Frame:CreateTexture()
 local texture=widget(self)
 texture.dakArt=true
 return texture
end
function Frame:SetColorTexture(...) self.color={...} end
function Frame:GetFontString() return self.Text end
function Frame:IsForbidden() return self.forbidden end
function Frame:Click() self.scripts.OnClick(self) end

local dock=widget(UIParent)
stockFont='Fonts\\FRIZQT__.TTF'
function label(parent)
 local text=widget(parent)
 text.file,text.size,text.flags=stockFont,12,''
 function text:GetFont() return self.file,self.size,self.flags end
 function text:SetFont(file,size,flags) self.file,self.size,self.flags=file,size,flags; return true end
 return text
end
function panel()
 local frame=widget(UIParent)
 frame:SetPoint('TOPLEFT',dock,'BOTTOMLEFT',18,-5)
 frame.Bg,frame.NineSlice=widget(frame),widget(frame)
 frame.Bg:SetAlpha(.85)
 frame.TitleContainer={TitleText=label(frame)}
 frame:Hide()
 return frame
end
function nativeButton(parent)
 local button=widget(parent)
 button.Text=label(button)
 button:SetScript('OnClick',function(self) self.clicks=(self.clicks or 0)+1 end)
 return button
end
function fire(event,...)
 for _,frame in ipairs(all) do
  if frame.events[event] then frame.scripts.OnEvent(frame,event,...) end
 end
end
function mockChromeCount(parent)
 local count,visible=0,0
 for _,region in ipairs(all) do
  if region.parent==parent and region.dakArt then
   count=count+1
   if region:IsShown() then visible=visible+1 end
  end
 end
 return count,visible
end
enabled=true
combat=false
loaded={}
C_AddOns={IsAddOnLoaded=function(name) return loaded[name] end,
           LoadAddOn=function() error('A skin should not force-load native windows.') end}
function InCombatLockdown() return combat end
addon={OptionEnabled=function(key) return key=='socialWindows' and enabled end}
''')
    addon = lua.globals().addon
    lua.execute(chrome_source, "DakUnitFrames", addon)
    lua.execute(typography_source, "DakUnitFrames", addon)
    lua.execute(social_source, "DakUnitFrames", addon)
    lua.execute(r'''
local dakFont='Interface\\AddOns\\DakUnitFrames\\Media\\LiberationSans-Bold.ttf'
addon.InitializeSocialWindows()
assert(not FriendsFrame and not CalendarFrame)
FriendsFrame=panel()
FriendsFrameTitleText=label(FriendsFrame)
FriendsFrameAddFriendButton=nativeButton(FriendsFrame)
CommunitiesFrame=panel()
CommunitiesFrame.CommunitiesList={Bg=widget(CommunitiesFrame),TopFiligree=widget(CommunitiesFrame)}
CommunitiesFrame.Chat={Text=label(CommunitiesFrame)}
GuildBankFrame=panel()
GuildBankFrame.TabTitle=label(GuildBankFrame)
GuildBankFrame.DepositButton=nativeButton(GuildBankFrame)
GuildBankFrameBottomLeftOuter=widget(GuildBankFrame)
GuildBankFrame.ItemButton=nativeButton(GuildBankFrame)
CalendarFrame=panel()
CalendarFrameTopLeftTexture=widget(CalendarFrame)
CalendarMonthBackground=widget(CalendarFrame)
CalendarMonthName=label(CalendarFrame)
CalendarWeekday1Name=label(CalendarFrame)
CalendarWeekday1Background=widget(CalendarFrame)
CalendarTodayTexture=widget(CalendarFrame)
CalendarFrame.DayButton=nativeButton(CalendarFrame)

local windows={{FriendsFrame,'Blizzard_FriendsFrame'},{CommunitiesFrame,'Blizzard_Communities'},
 {GuildBankFrame,'Blizzard_GuildBankUI'},{CalendarFrame,'Blizzard_Calendar'}}
for _,entry in ipairs(windows) do
 local host,addOn=unpack(entry)
 local p,relative,rp,x,y=host:GetPoint()
 fire('ADDON_LOADED',addOn)
 assert(not host:IsShown() and mockChromeCount(host)==0,'native windows open on their own schedule')
 host:Show()
 local count,visible=mockChromeCount(host)
 assert(count==5 and visible==5 and host.Bg:GetAlpha()==0)
 assert(host.TitleContainer.TitleText:GetFont()==dakFont)
 local afterP,afterRelative,afterRP,afterX,afterY=host:GetPoint()
 assert(afterP==p and afterRelative==relative and afterRP==rp and afterX==x and afterY==y)
 host:Hide()
 host:Show()
 assert(mockChromeCount(host)==5,'reopening does not duplicate chrome')
end

assert(FriendsFrameTitleText:GetFont()==dakFont and FriendsFrameAddFriendButton.Text:GetFont()==dakFont)
assert(CommunitiesFrame.CommunitiesList.TopFiligree:GetAlpha()==0 and CommunitiesFrame.Chat.Text:GetFont()==stockFont)
assert(GuildBankFrameBottomLeftOuter:GetAlpha()==0 and GuildBankFrame.TabTitle:GetFont()==dakFont)
assert(CalendarFrameTopLeftTexture:GetAlpha()==0 and CalendarTodayTexture:GetAlpha()==1)
assert(CalendarMonthName:GetFont()==dakFont and CalendarWeekday1Name:GetFont()==dakFont)
for _,button in ipairs({FriendsFrameAddFriendButton,GuildBankFrame.DepositButton,GuildBankFrame.ItemButton,CalendarFrame.DayButton}) do
 button:Click(); assert(button.clicks==1,'skin must preserve native control action')
end

loaded.ForeverGuildUI=true
fire('ADDON_LOADED','ForeverGuildUI')
assert(CommunitiesFrame.Bg:GetAlpha()==.85 and CommunitiesFrame.TitleContainer.TitleText:GetFont()==stockFont)
assert(FriendsFrame.Bg:GetAlpha()==0 and GuildBankFrame.Bg:GetAlpha()==0)
CalendarMonthBackground:SetAlpha(.42)
combat=true
enabled=false
addon.RefreshSocialWindows()
assert(FriendsFrame.Bg:GetAlpha()==0,'defer skin restoration in combat')
combat=false
fire('PLAYER_REGEN_ENABLED')
for _,entry in ipairs(windows) do
 local host=entry[1]
 local count,visible=mockChromeCount(host)
 assert(count==5 and visible==0 and host.Bg:GetAlpha()==.85)
 assert(host.TitleContainer.TitleText:GetFont()==stockFont)
end
assert(CalendarMonthBackground:GetAlpha()==.42 and CalendarMonthName:GetFont()==stockFont)
assert(FriendsFrameAddFriendButton.Text:GetFont()==stockFont and GuildBankFrameBottomLeftOuter:GetAlpha()==1)
''')
    print("PASS: Friends, Guild, Guild Bank and Calendar skins defer and restore with native controls intact")


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_social_windows(*(root.joinpath(f"{name}.lua").read_text(encoding="utf-8")
                            for name in ("SocialWindows", "WindowChrome", "Typography")))
