"""Run unchanged Dak code against absent, late, partial and broken Auctionator APIs."""
from pathlib import Path

from lupa.lua51 import LuaRuntime
from test_item_advice import SETUP as TOOLTIP
from test_gold_tracker import SETUP as BAGS
from test_recipe_costs import NAMES, FIXTURE as PATTERN

ADVICE = r"""
addon.InitializeOptions()
addon.InitializeItemAdvice()
enchanter=true
C_CVar={GetCVar=function() return '3' end}
AUCTIONATOR_CONFIG={auction_duration=12}
-- A stale config alone should not switch duration when the provider is gone.
assert(addon.AuctionFeeSettings().hours==24)
check('Vendor','1g 00s 00c ea','AH and DE unpriced')
enchanter=false
local function broken() error('market DB not ready') end
local proxy=setmetatable({}, {__index=broken})
opaque=setmetatable({}, {__index=function() error('restricted table') end})
for _,bad in ipairs({false,1,true,{},secret,opaque,proxy,{API=33},{API=proxy},
 {API={v1=true}},{API={v1=opaque}},{API={v1=proxy}},
 {API={v1={GetAuctionPriceByItemLink=broken,GetAuctionPriceByItemID=broken}}}}) do
 Auctionator=bad
 AUCTIONATOR_CONFIG=proxy
 check('Vendor','1g 00s 00c ea','AH price missing')
 assert(addon.AuctionFeeSettings().hours==24)
end
local api={}
Auctionator={API={v1=api}}
for _,value in ipairs({secret,false,'100000',0,-1,0/0,math.huge,1e100}) do
 api.GetAuctionPriceByItemID=function() return value end
 check('Vendor','1g 00s 00c ea','AH price missing')
end
-- Ordinary items support an ID-only provider. A random suffix needs its own quote.
api.GetAuctionPriceByItemID=function() return 100000 end
check('AH net','≈ 8g 90s 00c ea')
for _,plain in ipairs({'item:100','|Hitem:100|h[Gloves]|h','item:100:0:0:0','item:100:0:0:0:0:0:0:0'}) do
 assert(addon.GetAuctionatorPrice(100,plain)==100000)
end
assert(not addon.GetAuctionatorPrice(100,'item:100:0:-21:4095'))
for _,suffix in ipairs({'333','-21'}) do
 link='|Hitem:100::::::'..suffix..'::60|h[Gloves]|h'
 data.hyperlink=link
 api.GetAuctionPriceByItemLink=nil
 check('Vendor','1g 00s 00c ea','AH price missing')
 api.GetAuctionPriceByItemLink=broken
 check('Vendor','1g 00s 00c ea','AH price missing')
 api.GetAuctionPriceByItemLink=function() return 0 end
 check('Vendor','1g 00s 00c ea','AH price missing')
 api.GetAuctionPriceByItemLink=function() return 200000 end
 check('AH net','≈ 18g 40s 00c ea')
end
"""

CRAFT = r"""
addon.InitializeItemAdvice()
Auctionator=nil
AUCTIONATOR_CONFIG=nil
AuctionHouseItemListLineMixin={GetRowData=function(self) return self.row end}
local owner={GetRowData=AuctionHouseItemListLineMixin.GetRowData,
 row={itemKey={itemID=14510},minPrice=650000,totalQuantity=8}}
function tip:GetOwner() return owner end
function IsShiftKeyDown() return true end
local function hover()
 clear()
 local card={hyperlink=item(14156),id=14156,lines={}}
 tip.processingInfo={getterName='GetItemKey',getterArgs={14510},tooltipData=card}
 post(tip,card)
 local rows={}
 for _,v in ipairs(tip.lines) do rows[v[1]]=v[2] end
 return rows
end
local rows=hover()
assert(rows['Dak  ·  Recipe AH net']=='≈ 61g 45s 00c ea')
assert(rows['AH listing']=='65g 00s 00c ea' and not rows['Auctionator price'])
assert(rows['Dak  ·  Craft cost']=='6/7 unpriced')
assert(rows['Known subtotal']=='1g 00s 00c')
assert(rows['2 × Rune Thread']=='Vendor base  1g 00s 00c')
owner=nil
local function bad() error('seller list missing') end
for _,badAPI in ipairs({true,{},setmetatable({}, {__index=bad}),{API=1},{API={v1=33}},
 {API={v1=setmetatable({}, {__index=bad})}},{API={v1={GetVendorPriceByItemID=bad}}}}) do
 Auctionator=badAPI
 rows=hover()
 assert(rows['Dak  ·  Recipe Vendor']=='1g 50s 00c ea')
 assert(rows['Dak  ·  Craft cost']=='6/7 unpriced' and rows['Known subtotal']=='1g 00s 00c')
end
Auctionator={API={v1={GetVendorPriceByItemID=function(_,id) return vendor[id] end}}}
rows=hover()
assert(rows['Dak  ·  Craft cost']=='6/7 unpriced' and rows['Known subtotal']=='90s 00c')
Auctionator.API.v1.GetAuctionPriceByItemID=lookup
rows=hover()
assert(rows['Dak  ·  Recipe AH net']=='≈ 70g 95s 00c ea')
assert(rows['Dak  ·  Craft cost']=='≈ 470g 91s 39c')
"""

TRACKER = r"""
addon.InitializeOptions()
options.goldTracker=true
options.goldTrackerShowDetails=true
Auctionator=nil
bags[5]={}
C_Item.GetItemInfo=function(key)
 return 'Cloth','|Hitem:1|h',1,1,1,'','',20,'',1,100,7,1,0
end
addon.InitializeGoldTracker()
local t=DakUIGoldTracker
assert(t.session.text=='0c' and t.vendor.text=='200c')
assert(t.auction.text=='—' and t.coverage.text=='Auctionator unavailable')
bags[0][1].stackCount=3
money=money+10000
fire('BAG_UPDATE_DELAYED')
advance(3600)
local function underpriced()
 assert(t.session.text=='+10100c' and t.itemChange.text=='≈ +100c')
 assert(t.coinRate.text=='+1.00g' and t.combined.text=='≈ +1.01g')
 assert(t.auction.text=='—' and t.vendor.text=='300c')
 assert(t.rateNote.text:find('missing'))
end
underpriced()
local function bad() error('bad API') end
local proxy=setmetatable({},{__index=bad})
for _,provider in ipairs({true,proxy,{API=2},{API={v1=33}},{API={v1=proxy}},
 {API={v1={RegisterForDBUpdate=bad,GetAuctionPriceByItemID=bad}}}}) do
 Auctionator=provider
 fire('ADDON_LOADED','Auctionator')
 advance(.3)
 underpriced()
end
local callback,subscriptions,quote=nil,0,20000
local attempts=0
Auctionator={API={v1={RegisterForDBUpdate=function()
 attempts=attempts+1
 error('not initialized yet')
end}}}
for i=1,8 do fire('BAG_UPDATE_DELAYED'); advance(.3) end
assert(attempts==1)
underpriced()
-- API methods can appear just after the ADDON_LOADED handler has run.
Auctionator={}
fire('ADDON_LOADED','Auctionator')
Auctionator.API={v1={
 GetAuctionPriceByItemID=function(_,id) if id==1 then return quote end end,
 RegisterForDBUpdate=function(_,cb) callback=cb; subscriptions=subscriptions+1 end,
}}
advance(.3)
assert(callback and subscriptions==1)
assert(t.itemChange.text=='≈ +18980c' and t.auction.text=='56940c')
assert(t.session.text=='+10100c','repricing changed opening stock or cash')
quote=30000
callback()
fire('PLAYER_ENTERING_WORLD')
advance(.3)
assert(subscriptions==1 and t.itemChange.text=='≈ +28480c')
assert(t.session.text=='+10100c' and t.auction.text=='85440c')
for i=1,8 do callback(); advance(.3) end
assert(subscriptions==1)
quote=0
callback()
advance(.3)
underpriced()
Auctionator=nil
fire('AUCTION_HOUSE_CLOSED')
advance(.3)
underpriced()
assert(t.coverage.text=='Auctionator unavailable')
options.goldTracker=false
addon.RefreshGoldTracker()
callback()
advance(.3)
assert(not t:IsShown())
"""


BROWSE = r"""
Auctionator=nil
AUCTIONATOR_CONFIG=nil
options.goldTracker=true
options.goldTrackerShowDetails=true
options.itemAdviceLosses=0
bags[0],bags[5]={},{}
local full,rows,reads,queries,rate=true,{},0,0,5
local unavailable,uncached,restricted=false,false,{}
function issecretvalue(v) return rawequal(v,restricted) end
C_Item.IsItemDataCachedByID=function(id) return not uncached end
local function unexpected() queries=queries+1;error('must never query or post') end
C_AuctionHouse={
 SendBrowseQuery=unexpected,RequestMoreBrowseResults=unexpected,SendSearchQuery=unexpected,
 PostCommodity=unexpected,PostItem=unexpected,ReplicateItems=unexpected,
 HasFullBrowseResults=function() return full end,
 GetBrowseResults=function() reads=reads+1; return rows end,
 GetItemKeyInfo=function(k)
  if unavailable then error('AH closed') end
  return {itemID=k.itemID,isEquipment=k.itemID==13867,isPet=k.itemID==50,isCommodity=k.itemID~=14510}
 end,
 CalculateCommodityDeposit=function(id,duration,count)
  if duration~=2 or count~=1 then return nil end
  if not rate then return end
  return rate==5 and 8000 or rate==15 and 40000 or 12345
 end,
}
local function listing(id,copper,level,suffix)
 return {itemKey={itemID=id,itemLevel=level or 0,itemSuffix=suffix or 0,battlePetSpeciesID=0},
         minPrice=copper,totalQuantity=10}
end
local function event()
 fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
 advance(.16)
 advance(.26)
end
Enum.TooltipDataType={Item=0}
local post
TooltipDataProcessor={AddTooltipPostCall=function(_,handler) post=handler end}
local tip={}
function tip:AddDoubleLine(key,text) self[key]=text end
function tip:AddLine() end
function IsShiftKeyDown() return true end
addon.InitializeItemAdvice()
addon.InitializeGoldTracker()
local t=DakUIGoldTracker
local get=addon.GetBrowsePrice
rows={listing(14048,50000),listing(14342,1234),listing(14344,999),listing(14510,650000)}
event()
assert(reads==0 and not get(14510))
fire('AUCTION_HOUSE_SHOW')
full=false
event()
assert(reads==0 and not get(14510))
full=true
local real=rows
rows={}
for i=1,513 do rows[i]=listing(i,2) end
event()
assert(not get(1))
rows=real
uncached=true
event()
assert(not get(14048))
uncached=false
unavailable=true
event()
assert(not get(14048))
unavailable=false
rate=nil
event()
assert(not get(14048))
rate=42
event()
assert(not get(14048))
rate=15
event()
assert(not get(14048),'used a neutral price in a faction estimate')
rate=5
fire('AUCTION_HOUSE_SHOW')
local before=reads
bags[0]={stack(14510,item(14510),1)}
for i=1,12 do
 fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
 fire('AUCTION_HOUSE_BROWSE_RESULTS_ADDED')
end
advance(.16);advance(.26)
assert(reads==before+1 and get(14510)==650000 and get(14342)==1234)
assert(t.coverage.text:find('browse') and t.auction.text=='617500c')
assert(t.itemChange.text=='≈ +617500c' and t.session.text=='+15000c')
assert(not get(14510,'item:14510:0:0:0:0:0:-1:0'))
local card={id=14510,hyperlink=item(14510),lines={}}
tip.processingInfo={getterName='GetItemByID',getterArgs={14510},tooltipData=card}
post(tip,card)
assert(tip['Dak  ·  Recipe AH net · browse']=='≈ 61g 75s 00c ea')
assert(tip['AH browse']=='65g 00s 00c ea' and not tip['Auctionator price'])
assert(tip['Dak  ·  Craft cost · browse']=='3/7 unpriced')
assert(tip['12 × Mooncloth']=='AH browse  1g 48s 08c')
Auctionator={API={v1={GetAuctionPriceByItemID=function() return 42 end}}}
assert(addon.GetMarketPrice(14510)==650000 and addon.GetMarketPrice(999)==42)
Auctionator=nil
rows={listing(13867,9000),listing(50,50),listing(51,9000,1),listing(52,90,0,33),
 listing(53,90),listing(53,140),listing(54,0),listing(55,restricted),listing(56,90)}
rows[#rows].itemKey.battlePetSpeciesID=1
event()
for _,id in ipairs({13867,50,51,52,53,54,55,56}) do assert(not get(id)) end
options.itemAdviceCut=15
assert(not get(14510))
options.itemAdviceCut=5
rows={listing(14510,900000)}
fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
fire('AUCTION_HOUSE_CLOSED')
advance(.3)
assert(get(14510)==650000,'a late callback used a closed or different market')
advance(3601);advance(.3)
assert(not get(14510) and t.itemChange.text=='≈ +15000c' and t.auction.text=='—')
fire('AUCTION_HOUSE_SHOW')
options.itemAdviceCut=15
rate=15
rows=real
event()
assert(get(14510)==650000 and t.auction.text=='552500c')
fire('AUCTION_HOUSE_CLOSED')
fire('AUCTION_HOUSE_SHOW')
assert(not get(14510))
assert(queries==0)
"""


def verify_optional_market(sources):
    for fixture, scenario, description in (
        (TOOLTIP, ADVICE, 'optional Auctionator, invalid prices, ID-only and random-suffix tooltips'),
        (TOOLTIP, PATTERN + CRAFT, 'native AH prices, partial craft quotes and merchant fallback without Auctionator'),
        (BAGS, PATTERN + BROWSE, 'passive native AH quotes, verified house, partial pages, source labels, expiry and no queries'),
        (BAGS, TRACKER, 'vendor GPH, late Auctionator registration, repricing, failure and removal'),
    ):
        lua = LuaRuntime()
        lua.execute(fixture)
        for name in NAMES:
            lua.execute(sources[name + '.lua'], 'DakUnitFrames', lua.globals().addon)
        lua.execute(scenario)
        print('PASS: ' + description)


if __name__ == '__main__':
    path = Path(__file__).resolve().parents[1] / 'DakUnitFrames'
    verify_optional_market({p.name: p.read_text() for p in path.glob('*.lua')})
