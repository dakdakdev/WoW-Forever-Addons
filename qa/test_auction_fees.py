"""Exercise WoW Forever fees across a real tooltip callback and GPH session."""
from pathlib import Path
from lupa.lua51 import LuaRuntime
from test_gold_tracker import SETUP as BAG
from test_item_advice import SETUP as TIP

COMMON=r"""
addon.InitializeOptions()
local options=DakUnitFramesDB.options
local function idOf(x) return tonumber(x) or tonumber(x:match('item:(%d+)')) end
local function itemLink(id) return '|Hitem:'..id..'|h' end
local prices={[13867]=27566,[13863]=400000,[16204]=2303,[16203]=34300,[14344]=23389,[99999]=27566,[200]=19}
local vendorPrice={[13867]=12570,[13863]=5000,[16204]=1,[16203]=1,[14344]=1,[99999]=12570,[200]=2}
local function getPrice(_,key) return prices[idOf(key)] end
Auctionator={API={v1={GetAuctionPriceByItemID=getPrice,GetAuctionPriceByItemLink=getPrice}}}
AUCTIONATOR_CONFIG={auction_duration=24}
local function gear(id) return id==13867 or id==13863 or id==99999 end
C_Item.GetItemInfo=function(key)
 local id=idOf(key)
 if not vendorPrice[id] then return end
 return 'Item',itemLink(id),gear(id) and 2 or 1,61,56,'','',gear(id) and 1 or 20,
  gear(id) and 'INVTYPE_SHOULDER' or '',1,vendorPrice[id],gear(id) and 4 or 7,1,gear(id) and 2 or 0
end
local enchanted=true
C_SpellBook={IsSpellKnown=function(id) return id==13262 and enchanted end}
local fees=addon.AuctionFeeSettings()
assert(fees.cut==5 and fees.hours==8 and fees.losses==1 and not fees.allowCrafted)
"""
MATH=r"""
local calculate=addon.NetAuctionValue
for _,case in ipairs({{12,2,628,3142},{24,8,2514,12570},{48,24,7542,37710}}) do
 AUCTIONATOR_CONFIG.auction_duration=case[1]
 local f=addon.AuctionFeeSettings()
 assert(f.hours==case[2])
 for _,cut in ipairs({5,15}) do
  f.cut=cut
  for losses=0,3 do
   f.losses=losses
   local net,c,d=calculate(27566,12570,1,f,1)
   assert(c==(cut==5 and 1378 or 4134))
   assert(d==(cut==5 and case[3] or case[4]))
   assert(net==27566-c-losses*d)
  end
 end
end
AUCTIONATOR_CONFIG=nil
C_CVar={GetCVar=function() return '3' end}
assert(addon.AuctionFeeSettings().hours==24)
C_CVar.GetCVar=function() return secret end
assert(addon.AuctionFeeSettings().hours==8)
AUCTIONATOR_CONFIG={auction_duration=12}
options.itemAdviceDuration=24
assert(addon.AuctionFeeSettings().hours==24)
local net,c,d=calculate(19,2,20,fees,20)
assert(net==353 and c==19 and d==8)
assert(calculate(19,2,21,fees,20)==371)
assert(calculate(100,0,20,fees,20)==1899)
assert(calculate(100,0,20,fees,1)==1880)
assert(calculate(100,nil,1,fees)==nil and calculate(secret,3,2,fees)==nil)
assert(calculate(19,secret,20,fees)==nil)
fees.losses=0
assert(calculate(19,2,20,fees)==361 and calculate(19,nil,20,fees)==361)
assert(addon.CraftedGearExcluded(13867,2,4,fees))
assert(addon.CraftedGearExcluded(13863,2,4,fees))
assert(not addon.CraftedGearExcluded(13867,3,4,fees))
assert(not addon.CraftedGearExcluded(99999,2,4,fees))
"""
HOVER=r"""
addon.InitializeItemAdvice()
function IsShiftKeyDown() return shifted end
local function hover(id,lines,count)
 data={id=id,hyperlink=itemLink(id),guid='A',lines=lines or {}}
 C_Container.GetContainerItemInfo=function()
  return {itemID=id,stackCount=count or 1,isBound=false,hasNoValue=false}
 end
 clear();post(tip,data);local n=#tip.lines;post(tip,data);assert(n==#tip.lines)
end
local function row(key)
 for _,v in ipairs(tip.lines) do if v[1]==key then return v[2] end end
end
local function match(title,value)
 assert(row(title)==value,title..' was '..tostring(row(title)))
end
hover(13867)
match('Dak  ·  Disenchant','≈ 1g 98s 88c ea')
match('Crafted green · AH excluded','')
assert(#tip.lines==3)
shifted=true
hover(13867)
match('Vendor','1g 25s 70c ea')
match('Disenchant · net average','≈ 1g 98s 88c ea')
match('AH net · excluded','≈ 2g 36s 74c ea')
match('Deposit (8h)','25s 14c')
match('AH cut (5%)','13s 78c')
enchanted=false
hover(13867);match('Dak  ·  Vendor','1g 25s 70c ea')
hover(99999);match('Dak  ·  Auction house','≈ 2g 36s 74c ea')
hover(99999,{{leftText='|cff00ff00<Made by Dak>|r'}});match('Dak  ·  Vendor','1g 25s 70c ea')
hover(99999,{{leftText=secret}});match('Dak  ·  Auction house','≈ 2g 36s 74c ea')
enchanted=true
options.itemAdviceCrafted=true
hover(13867);match('Dak  ·  Auction house','≈ 2g 36s 74c ea')
options.itemAdviceDuration=24
hover(13867);match('Dak  ·  Disenchant','≈ 1g 98s 87c ea')
match('AH net','≈ 1g 86s 46c ea')
options.itemAdviceDuration=8
options.itemAdviceLosses=0
hover(13867);match('Dak  ·  Auction house','≈ 2g 61s 88c ea')
options.itemAdviceLosses=1
hover(200,nil,20);match('AH cut (5%) × 20','19c');match('Deposit (8h) × 20','8c')
match('Dak  ·  Auction house','≈ 18c ea')
options.itemAdviceCrafted=false
vendorPrice[16204]=nil
hover(13867);match('Dak  ·  Vendor','1g 25s 70c ea')
assert(requested==16204 and row('Best known  ·  DE estimate unavailable'))
"""
TRACK=r"""
options.goldTracker=true;options.goldTrackerShowDetails=true;options.itemAdvice=false
bags[0]={};bags[5]={}
addon.InitializeGoldTracker()
local t=DakUIGoldTracker
local function refresh() addon.RepriceGoldTracker();advance(.3) end
local function gain(amount)
 local expected=amount==0 and '≈ 0c' or '≈ +'..amount..'c'
 assert(t.itemChange.text==expected,t.itemChange.text..' wanted '..expected)
end
for i=1,12 do bags[0][i]=stack(13867,itemLink(13867),1) end
fire('BAG_UPDATE_DELAYED');advance(3600)
gain(12*19888)
assert(t.auction.text=='0c' and t.coverage.text:find('12 skipped'))
assert(t.combined.text=='≈ +23.87g' and t.coinRate.text=='0.00g')
prices[13867]=5000000;refresh();gain(12*19888)
enchanted=false;refresh();gain(12*12570)
enchanted=true
vendorPrice[16204]=nil;refresh();gain(12*12570)
assert(requested[16204] and t.rateNote.text:find('missing'))
vendorPrice[16204]=1;fire('ITEM_DATA_LOAD_RESULT',16204,true);advance(.3);gain(12*19888)
prices[13867]=27566;options.itemAdviceCrafted=true;refresh()
gain(12*23674);assert(t.auction.text==(12*23674)..'c')
options.itemAdviceLosses=0;refresh();gain(12*26188)
options.itemAdviceLosses=1;options.itemAdviceDuration=24;refresh();gain(12*19887)
assert(t.auction.text==(12*18646)..'c')
options.itemAdviceCrafted=false;options.itemAdviceDuration=8
bags[0]={stack(200,itemLink(200),20)};refresh();gain(353);assert(t.auction.text=='353c')
bags[0]={};money=money-8;fire('PLAYER_MONEY');advance(.3);gain(0)
-- A real auction bill and seller invoice are reflected in cash only.
money=money+361+8;fire('PLAYER_MONEY');advance(.3);gain(0)
assert(t.coinRate.text=='+0.04g' and t.combined.text=='≈ +0.04g')
C_TooltipInfo={GetBagItem=function() return {lines={{leftText='<Made by Dak>'}}} end}
bags[0]={stack(99999,itemLink(99999),1)};refresh();gain(19888)
assert(t.auction.text=='0c')
"""
def verify_auction_fees(*modules):
    for fixture, scenario, desc in [(TIP,MATH,'AH fee math, stack limits, duration mapping, neutral cut and losses'),
                                    (TIP,HOVER,'Shift fee breakdown, disenchant lots, maker tags and fee-aware recommendations'),
                                    (BAG,TRACK,'twelve crafted shoulders, realistic GPH, missing materials, overrides and cash reconciliation')]:
        lua=LuaRuntime()
        lua.execute(fixture)
        for source in modules: lua.execute(source,'DakUnitFrames',lua.globals().addon)
        if "label=route=='Auction house' and 'AH net'" in ''.join(modules):
            scenario=scenario.replace('Dak  ·  Auction house','Dak  ·  AH net')
        lua.execute(COMMON+scenario)
        print('PASS: '+desc)

if __name__=='__main__':
    verify_auction_fees(*(Path('DakUnitFrames',name+'.lua').read_text() for name in ['Options','Disenchant','RecipeData','ItemAdvice','GoldTracker']))
