"""Run the entire TOC through a fresh account and exercise optional providers."""
from lupa.lua51 import LuaRuntime
from test_installer import RUNTIME_MOCK
from test_combat_font import MOCK as FONTS

BOOT = r"""
setup({1920,1080})
character,combat,currentMotion,writes,reloads='NewPlayer',false,'0',{},0
addon={}
function frameMethods:GetFont() return self.face,self.fontSize,self.flags end
function frameMethods:SetFont(name,size,flags) self.face,self.fontSize,self.flags=name,size,flags;return true end
C_AddOns={IsAddOnLoaded=function(name)
 return name=='Auctionator' and market or name=='OpenMap' and mapProvider or false
end,LoadAddOn=function(name) error('unexpected forced load of '..name) end}
if market then
 Auctionator={API={v1={GetAuctionPriceByItemID=function(_,id) assert(id==8170);return 100 end}}}
end
if mapProvider then
 OpenMapAPI={major=1,IsWindowHeld=function() return true end,
  HoldWindow=function() error('fresh login tried to grab the map') end}
end
function CreateColor(r,g,b,a) return {r=r,g=g,b=b,a=a} end
for _,name in ipairs(order) do
 assert(loadstring(sources[name],name))('DakUnitFrames',addon)
end
Dispatch('ADDON_LOADED','DakUnitFrames')
Dispatch('VARIABLES_LOADED')
Dispatch('PLAYER_LOGIN')
Dispatch('PLAYER_ENTERING_WORLD',true,false)
flush()
assert(DakUnitFramesDB.installerPending and addon.UsesBlizzardLayout())
assert(DakUIInstallerWindow and DakUIInstallerWindow:IsShown())
assert(SlashCmdList.DAKUNITFRAMES and #writes==0 and reloads==0 and not DakUF_player)
assert(addon.GetAuctionatorPrice(8170)==(market and 100 or nil))
local lines={}
function print(line) lines[#lines+1]=line end
function C_AddOns.GetAddOnMetadata(name,key)
 assert(name=='DakUnitFrames' and key=='Version')
 return 'beta'
end
function GetBuildInfo() return '1.60.1','71542' end
SlashCmdList.DAKUNITFRAMES('status')
assert(#lines==4 and not lines[2]:find('Different'))
assert(lines[3]:find(market and 'API available' or 'unavailable'))
assert(lines[4]:find(mapProvider and 'OpenMap' or 'Blizzard map'))
assert(not table.concat(lines):find('NewPlayer'))
function GetBuildInfo() return '1.60.2','71567' end
Auctionator={API=2}
OpenMapAPI=42
SlashCmdList.DAKUNITFRAMES(' STATUS ')
assert(lines[6]:find('Different') and lines[7]:find('unavailable') and lines[8]:find('unavailable'))
Dispatch('PLAYER_LOGOUT')
"""

def verify_public_install(sources, entries):
    for market in (False,True):
        for map_provider in (False,True):
            vm=LuaRuntime()
            vm.globals().order=vm.table_from(entries)
            vm.globals().sources=vm.table_from(sources)
            vm.globals().market=market
            vm.globals().mapProvider=map_provider
            vm.execute(RUNTIME_MOCK+BOOT)
    print('PASS: entire TOC and first account login with neither, each or both market and map providers')
    for locale,face,unit,damage in [('koKR','2002','2002B','K_Damage'),('zhCN','ARKai_T','ARKai_T','ARKai_C'),
                                    ('zhTW','blei00d','blei00d','bKAI00M')]:
        vm=LuaRuntime()
        vm.execute(FONTS)
        g=vm.globals()
        g.locale=locale
        g.STANDARD_TEXT_FONT='Fonts/'+face+'.TTF'
        g.UNIT_NAME_FONT='Fonts/'+unit+'.TTF'
        g.DAMAGE_TEXT_FONT='Fonts/'+damage+'.TTF'
        vm.execute('function GetLocale() return locale end; original=DAMAGE_TEXT_FONT; CombatTextFont=newFont()')
        for name in ('Typography.lua','FloatingCombatText.lua'):
            vm.execute(sources[name],'DakUnitFrames',g.addon)
        vm.execute(r"""
local region=newFont()
addon.SetUIFont(region,14)
assert(region.face==STANDARD_TEXT_FONT)
addon.SetUIFont(region,13,true)
assert(region.face==UNIT_NAME_FONT)
local stockLabel=newFont()
stockLabel.face='local/native.ttf'
addon.ApplyNativeUIFont(stockLabel,true,19)
assert(stockLabel.face=='local/native.ttf' and stockLabel.size==19)
addon.ApplyNativeUIFont(stockLabel,false)
assert(stockLabel.face=='local/native.ttf' and stockLabel.size==64)
DakUnitFramesDB={options={floatingCombatTextFont=true}}
addon.InitializeFloatingCombatText()
assert(not preload and DAMAGE_TEXT_FONT==original)
""")
    print('PASS: Korean, simplified Chinese and traditional Chinese clients retain local name, UI and combat fonts')
    vm=LuaRuntime()
    vm.execute(FONTS)
    vm.execute(r"""
LibStub={}
function GetTime() return 100 end
function UnitOnTaxi() return true end
""")
    vm.execute(sources["TaxiTimer.lua"],"DakUnitFrames",vm.globals().addon)
    vm.execute(r"""
local text=addon.CreateTaxiTimer({})
assert(text()=='Flight --:--')
LibStub=function() error('library still loading') end
fire('ADDON_LOADED','Unrelated')
LibStub=function() return {RegisterMessage=function() error('incomplete bus') end} end
fire('ADDON_LOADED','Ace3')
LibStub=function() return {RegisterMessage=function(_,key,callback)
 assert(key=='RXP_FLIGHT_START' and type(callback)=='function')
 seen=(seen or 0)+1
end} end
fire('ADDON_LOADED','RXPGuides')
fire('ADDON_LOADED','Unrelated')
assert(seen==1 and text()=='Flight --:--')
""")
    print('PASS: taxi timer survives missing or broken optional AceEvent providers and registers once on recovery')
