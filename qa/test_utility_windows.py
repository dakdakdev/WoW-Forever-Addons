"""Verify the appearance and native boundaries of the additional Forever panel skins."""

from pathlib import Path

from lupa.lua51 import LuaRuntime

from test_auction_drag import WINDOW_MOCK


SETUP = r'''
local Frame=getmetatable(UIParent).__index
function Frame:SetColorTexture(...) self.color={...} end
function Frame:IsForbidden() return self.forbidden==true end
function Frame:Click() if self.scripts.OnClick then self.scripts.OnClick(self) end end
function Frame:GetFontString() return self.label end

local nativeFont='Fonts\\FRIZQT__.TTF'
function label(parent)
 local region=widget(parent)
 region.file,region.size,region.flags=nativeFont,12,''
 function region:GetFont() return self.file,self.size,self.flags end
 function region:SetFont(file,size,flags) self.file,self.size,self.flags=file,size,flags end
 return region
end
function nativeText(region) return region.file==nativeFont and region.flags=='' end
function dakText(region) return region.file:find('LiberationSans%-Bold') and region.flags=='' end
function control(parent)
 local frame=widget(parent)
 frame.label=label(frame)
 frame:SetScript('OnClick',function(self) self.clicked=(self.clicked or 0)+1 end)
 return frame
end
function panel(name)
 local frame=widget(UIParent)
 frame:SetPoint('TOPLEFT',UIParent,'TOPLEFT',24,-28)
 frame.Bg=widget(frame);frame.Bg:SetAlpha(.87)
 frame.NineSlice=widget(frame)
 frame.TitleContainer={TitleText=label(frame)}
 frame:Hide()
 _G[name]=frame
 return frame
end
function textureCount(parent)
 local accents=0
 for _,frame in ipairs(all) do
  if frame.parent==parent and frame.color then accents=accents+1 end
 end
 return accents
end
function emit(event,...)
 for _,frame in ipairs(all) do
  if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame,event,...) end
 end
end
local settings={interactionWindows=true,inspectWindow=true,legacyWindow=true,macroWindow=true}
addon={OptionEnabled=function(key) return settings[key] end}
function toggle(key,state) settings[key]=state;addon.RefreshUtilityWindows() end
local addons={}
C_AddOns={IsAddOnLoaded=function(name) return addons[name] end,
 LoadAddOn=function() error('cosmetic skin must not load a native addon') end}
function markLoaded(name) addons[name]=true;emit('ADDON_LOADED',name) end
combat=false
function InCombatLockdown() return combat end

panel('MerchantFrame');MerchantFrameBottomLeftBorder=widget(MerchantFrame)
MerchantItem1={Name=label(MerchantFrame),ItemButton=control(MerchantFrame)}
MerchantFrameTab1=control(MerchantFrame)
panel('TradeFrame');TradeFrameTradeButton=control(TradeFrame)
TradeFramePlayerNameText=label(TradeFrame)
TradeFrame.PlayerAccepted=widget(TradeFrame);TradeFrame.PlayerAccepted:SetAlpha(.6)
panel('QuestFrame');QuestProgressText=label(QuestFrame)
QuestFrameAcceptButton=control(QuestFrame)
panel('GossipFrame');GossipFrame.Background=widget(GossipFrame)
GossipFrame.GreetingPanel={GoodbyeButton=control(GossipFrame),GreetingText=label(GossipFrame)}
panel('TaxiFrame');TaxiRouteMap={button=control(TaxiFrame)}
TaxiFrame.TopBorder=widget(TaxiFrame);TaxiFrame.InsetBg=widget(TaxiFrame)
'''


def verify_utility_windows(typography_source, chrome_source, utility_source):
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(SETUP)
    for source in (typography_source, chrome_source, utility_source):
        lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r'''
addon.InitializeUtilityWindows()
assert(MerchantFrame.Bg:GetAlpha()==.87 and textureCount(MerchantFrame)==0)
MerchantFrame:Show()
assert(MerchantFrame.Bg:GetAlpha()==0 and textureCount(MerchantFrame)==5)
assert(math.abs(MerchantFrameBottomLeftBorder:GetAlpha()-.22)<.001)
assert(dakText(MerchantItem1.Name) and dakText(MerchantFrameTab1.label))
MerchantItem1.ItemButton:Click();assert(MerchantItem1.ItemButton.clicked==1)
local point,relative,anchor,x,y=MerchantFrame:GetPoint()
assert(point=='TOPLEFT' and relative==UIParent and anchor=='TOPLEFT' and x==24 and y==-28)
MerchantFrame:Hide();MerchantFrame:Show();assert(textureCount(MerchantFrame)==5)

TradeFrame:Show();assert(dakText(TradeFramePlayerNameText))
assert(TradeFrame.PlayerAccepted:GetAlpha()==.6)
TradeFrameTradeButton:Click();assert(TradeFrameTradeButton.clicked==1)
QuestFrame:Show();assert(nativeText(QuestProgressText) and dakText(QuestFrameAcceptButton.label))
QuestFrameAcceptButton:Click();assert(QuestFrameAcceptButton.clicked==1)
GossipFrame:Show();assert(GossipFrame.Background:GetAlpha()==1)
assert(nativeText(GossipFrame.GreetingPanel.GreetingText) and dakText(GossipFrame.GreetingPanel.GoodbyeButton.label))
TaxiFrame:Show();TaxiRouteMap.button:Click();assert(TaxiRouteMap.button.clicked==1)
assert(TaxiFrame.TopBorder:GetAlpha()==0 and TaxiFrame.InsetBg:GetAlpha()==1)

panel('PetStableFrame');PetStableLevelText=label(PetStableFrame)
PetStableFrame.modelScene=widget(PetStableFrame)
panel('InspectFrame');InspectFrameTab1=control(InspectFrame)
panel('DressUpFrame');DressUpFrame.ModelScene=widget(DressUpFrame)
panel('LegacySystemFrame');LegacySystemFrame.TreePage={Background=widget(LegacySystemFrame)}
LegacySystemFrame.TreePage.LegacyTreeTraitPanel={ApplyButton=control(LegacySystemFrame)}
panel('MacroFrame');MacroFrameText=label(MacroFrame)
MacroSaveButton=control(MacroFrame)
markLoaded('Blizzard_StableUI');markLoaded('Blizzard_InspectUI')
markLoaded('Blizzard_LegacySystem');markLoaded('Blizzard_MacroUI')
for _,name in ipairs({'PetStableFrame','InspectFrame','DressUpFrame','LegacySystemFrame','MacroFrame'}) do
 _G[name]:Show();assert(dakText(_G[name].TitleContainer.TitleText),name)
end
assert(dakText(PetStableLevelText) and PetStableFrame.modelScene:GetAlpha()==1)
assert(dakText(InspectFrameTab1.label) and DressUpFrame.ModelScene:GetAlpha()==1)
assert(math.abs(LegacySystemFrame.TreePage.Background:GetAlpha()-.58)<.001)
LegacySystemFrame.TreePage.LegacyTreeTraitPanel.ApplyButton:Click()
assert(LegacySystemFrame.TreePage.LegacyTreeTraitPanel.ApplyButton.clicked==1)
assert(nativeText(MacroFrameText) and dakText(MacroSaveButton.label))

combat=true;toggle('interactionWindows',false)
assert(MerchantFrame.Bg:GetAlpha()==0 and dakText(MerchantItem1.Name))
combat=false;emit('PLAYER_REGEN_ENABLED')
assert(MerchantFrame.Bg:GetAlpha()==.87 and MerchantFrameBottomLeftBorder:GetAlpha()==1)
assert(TaxiFrame.TopBorder:GetAlpha()==1)
assert(nativeText(MerchantItem1.Name) and nativeText(TradeFramePlayerNameText))
assert(dakText(InspectFrameTab1.label))
toggle('interactionWindows',true);assert(dakText(MerchantItem1.Name) and textureCount(MerchantFrame)==5)
markLoaded('Aurora')
assert(nativeText(MerchantItem1.Name) and nativeText(InspectFrameTab1.label))
assert(LegacySystemFrame.TreePage.Background:GetAlpha()==1)
''')
    print("PASS: vendor, trade, quest, gossip, flight map, stable, inspect, preview, Legacy and macros keep native behavior")


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_utility_windows(*((root / f"{name}.lua").read_text() for name in ("Typography", "WindowChrome", "UtilityWindows")))
