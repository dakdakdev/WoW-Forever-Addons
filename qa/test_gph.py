"""Exercise compact hourly rates with real options, resale advice and DE estimates."""
from pathlib import Path

from lupa.lua51 import LuaRuntime
from test_gold_tracker import SETUP


SCENARIO = r"""
addon.InitializeOptions()
options.goldTracker=true
options.itemAdvice=false -- Hiding tooltip advice must not disable DE pricing.
if addon.NetAuctionValue then options.itemAdviceLosses=0 end
local quotes={[1]=100,[2]=20000,[3]=4100,[4]=99999,[11287]=99999}
local sells={[1]=50,[2]=1000,[3]=4000,[4]=1500,[11287]=500,[11178]=0}
local function idOf(key) return tonumber(key) or tonumber(key:match('item:(%d+)')) end
local function loot(id,bound)
 local item=stack(id,'|Hitem:'..id..'|h',1)
 item.isBound=bound or false
 return item
end
bags[0],bags[5]={loot(1)},{}
C_Item.GetItemInfo=function(key)
 local id=idOf(key)
 local gear=id==4 or id==11287
 return 'Item','|Hitem:'..id..'|h',gear and 3 or 1,50,45,'','',1,gear and 'INVTYPE_HAND' or '',
  1,sells[id],gear and 4 or 7,1,gear and 2 or 0
end
C_SpellBook={IsSpellKnown=function(id) return id==13262 end}
local function price(_,key) return quotes[idOf(key)] end
local rescan
Auctionator.API.v1={GetAuctionPriceByItemID=price,GetAuctionPriceByItemLink=price,
 RegisterForDBUpdate=function(_,callback) rescan=callback end}
addon.InitializeGoldTracker()
t=DakUIGoldTracker
assert(t.title.text=='GPH' and t.coinRate.text=='—' and t.combined.text=='—')
local labels={}
for _,row in ipairs(t.rows) do
 assert(row.label:IsShown()==row.value:IsShown())
 if row.value:IsShown() then labels[#labels+1]=row.label.text end
end
assert(table.concat(labels,',')=='Coin,Coin + items' and t.details.text=='Details')
function checkRates(coin,both)
 assert(t.coinRate.text==coin,t.coinRate.text..' expected '..coin)
 assert(t.combined.text=='≈ '..both,t.combined.text..' expected ≈ '..both)
end
advance(5)
checkRates('0.00g','0.00g')
money=money+10000
bags[0][2]=loot(2)
fire('PLAYER_MONEY')
fire('BAG_UPDATE_DELAYED')
advance(3595)
checkRates('+1.00g','+2.90g')
t.details.OnClick()
assert(t.cash:IsShown() and t.rate:IsShown() and t.session:IsShown() and t.itemChange:IsShown()
 and t.vendor:IsShown() and t.auction:IsShown() and t.coinRate:IsShown() and t.combined:IsShown())
assert(t.itemChange.text=='≈ +19000c' and t.session.text=='+11000c')
if addon.NetAuctionValue then
 assert(t.auction.text=='19095c' and t.rateNote.text:find('5%% cut'))
 -- Fee controls revalue expanded bag totals even with both rate rows off.
 options.goldTrackerShowRate=false
 addon.RefreshGoldTracker()
 addon.SetOptionValue('itemAdviceCut',15)
 addon.RepriceGoldTracker()
 advance(.3)
 assert(t.auction.text=='17085c' and t.vendor.text=='1050c')
 addon.SetOptionValue('itemAdviceCut',5)
 options.goldTrackerShowRate=true
 addon.RefreshGoldTracker()
 assert(t.auction.text=='19095c' and t.itemChange.text=='≈ +19000c')
 checkRates('+1.00g','+2.90g')
end
t.details.OnClick()
options.goldTrackerShowBagValues=false
addon.RefreshGoldTracker()
assert(t.coinRate:IsShown() and t.combined:IsShown())

-- Vendor beats net AH on 3. Bound gear 4 can be disenchanted, 11287 cannot.
bags[0][3],bags[0][4],bags[0][5]=loot(3),loot(4,true),loot(11287,true)
fire('BAG_UPDATE_DELAYED')
advance(.3)
checkRates('+1.00g','+3.50g') -- No shard quote yet, fall back to vendor.
quotes[1],quotes[11178]=999999,10000
rescan()
advance(.3)
checkRates('+1.00g','+4.30g') -- A new price for unchanged stock contributes zero.
assert(t.itemChange.text=='≈ +33000c')
addon.SetOptionValue('itemAdviceCut',15)
addon.RepriceGoldTracker()
advance(.3)
checkRates('+1.00g','+4.00g')
-- Sell the vendor item and turn the rare gear into its shard. Neither
-- conversion should add a second copy of its previous resale value.
money=money+4000
bags[0][3],bags[0][4]=nil,loot(11178)
fire('BAG_UPDATE_DELAYED')
fire('PLAYER_MONEY')
advance(.3)
checkRates('+1.40g','+4.00g')
assert(t.itemChange.text=='≈ +26000c')
addon.ResetGoldTrackerSession()
assert(t.coinRate.text=='—' and t.combined.text=='—')
money=money-5000
fire('PLAYER_MONEY')
advance(1800)
checkRates('−1.00g','−1.00g')
addon.ResetGoldTrackerSession()
money=money-49
fire('PLAYER_MONEY')
advance(3600)
checkRates('0.00g','0.00g') -- No negative zero below half a silver per hour.

-- Tradeable gear can still be worth more as shards. Respect explicit
-- restrictions and partial data without silently fabricating earnings.
addon.ResetGoldTrackerSession()
quotes[4]=6000
bags[0][6]=loot(4)
fire('BAG_UPDATE_DELAYED')
advance(3600)
checkRates('0.00g','+0.85g')
C_TooltipInfo={GetHyperlink=function()
 return {lines={{leftText='Cannot be disenchanted'}}}
end}
rescan()
advance(.3)
checkRates('0.00g','+0.51g')
Auctionator=nil
fire('AUCTION_HOUSE_CLOSED')
advance(.3)
checkRates('0.00g','+0.15g')
assert(t.rateNote.text:find('missing'))
function issecrettable(v) return rawequal(v,bags[0][6]) end
money=money+10000
fire('PLAYER_MONEY')
advance(.3)
assert(t.coinRate.text=='+1.00g' and t.combined.text=='—')
issecrettable=nil
fire('PLAYER_REGEN_ENABLED')
advance(.3)
checkRates('+1.00g','+1.15g')
"""

LAYOUT = r"""
for _,screen in ipairs({{800,450},{1920,1080},{3840,2160}}) do
 UIParent:SetSize(unpack(screen))
 DakUnitFramesDB.goldTrackerLayout={x=-9999,y=-9999,width=100,height=100}
 for _,bagsVisible in ipairs({false,true}) do
  options.goldTrackerShowBagValues=bagsVisible
  options.goldTrackerShowDetails=false
  addon.RefreshGoldTracker()
  local x,y=t:GetLeft(),t:GetTop()
  assert(t.width==233 and t.height<=76 and x>=6)
  t.details.OnClick()
  assert(t:GetLeft()==x and t:GetTop()==y and y-t.height>=6)
  local previous=0
  for _,row in ipairs(t.rows) do
   if row.label:IsShown() then
    local offset=-row.label.point[3]
    assert(offset-previous>=15 and offset==-row.value.point[3])
    previous=offset
   end
  end
  assert(t.height-previous>=15+19+(bagsVisible and 22 or 0))
  t.details.OnClick()
  assert(t:GetLeft()==x and t:GetTop()==y and t.height<=76)
 end
end
"""


def verify_gph(options, disenchant, advice, tracker):
    lua = LuaRuntime()
    lua.execute(SETUP)
    for source in (options, disenchant, advice, tracker):
        lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(SCENARIO)
    print("PASS: two GPH rows, signed rates, vendor vs net AH vs eligible DE, rescans, fees and single-count conversions")
    lua.execute(LAYOUT)
    print("PASS: minimum width, row spacing, footer space and fixed Details anchor across three screen sizes")


RESTRICTED_SLOTS = r"""
addon.InitializeOptions()
options.goldTracker=true
if addon.NetAuctionValue then options.itemAdviceLosses=0 end
local hidden={}
function issecretvalue(value) return rawequal(value,hidden) end
ItemLocation={CreateFromBagAndSlot=function(_,bag,slot) return bags[bag][slot] end}
C_Item.IsBoundToAccountUntilEquip=function(slot) return slot.accountBound end
C_Item.GetItemInfo=function(key)
 return 'Cloth','|Hitem:1|h',1,1,1,'','',20,'',1,1000,7,1,0
end
local stack1=bags[0][1]
bags[5]={}
stack1.accountBound=false
market[stack1.hyperlink]=20000
addon.InitializeGoldTracker()
local t=DakUIGoldTracker
advance(3600)
assert(t.combined.text=='≈ 0.00g')
for _,key in ipairs({'isBound','accountBound','hasNoValue','hyperlink'}) do
 local old=stack1[key]
 stack1[key]=hidden
 fire('BAG_UPDATE_DELAYED')
 advance(.25)
 assert(t.combined.text=='—' and t.itemChange.text=='—' and t.coinRate.text=='0.00g',
  key..' incorrectly read as '..t.combined.text)
 stack1[key]=old
 fire(key=='accountBound' and 'ADDON_RESTRICTION_STATE_CHANGED' or 'PLAYER_REGEN_ENABLED')
 advance(.25)
 assert(t.combined.text=='≈ 0.00g' and t.itemChange.text=='≈ 0c','no recovery for '..key)
end
-- Real gains during a restricted interval must survive the retry.
stack1.isBound=hidden
stack1.stackCount=3
money=money+10000
fire('PLAYER_MONEY')
advance(.25)
assert(t.coinRate.text=='+1.00g' and t.combined.text=='—')
stack1.isBound=false
fire('PLAYER_REGEN_ENABLED')
advance(.25)
assert(t.combined.text=='≈ +2.90g' and t.itemChange.text=='≈ +19000c')
-- No bad opening stock if reset during a restricted read.
stack1.hasNoValue=hidden
addon.ResetGoldTrackerSession()
assert(t.combined.text=='—' and t.session.text=='—')
stack1.hasNoValue=false
fire('PLAYER_REGEN_ENABLED')
advance(.25)
advance(5)
assert(t.combined.text=='≈ 0.00g' and t.session.text=='0c')
-- An unreadable balance must also refresh on release without new loot.
local before=money
money=hidden
fire('PLAYER_MONEY')
advance(.25)
assert(t.coinRate.text=='—' and t.combined.text=='—' and t.cash.text=='—')
money=before+100
fire('PLAYER_REGEN_ENABLED')
advance(.25)
assert(t.cash.text==money..'c' and t.session.text=='+100c')
"""

def verify_gph_restrictions(*modules):
    lua = LuaRuntime()
    lua.execute(SETUP)
    for source in modules:
        lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(RESTRICTED_SLOTS)
    print("PASS: restricted bag metadata and cash pause estimates, preserve gains and recover without another loot event")


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    modules = [(root / (name + ".lua")).read_text() for name in
               ("Options", "Disenchant", "ItemAdvice", "GoldTracker")]
    verify_gph(*modules)
    verify_gph_restrictions(*modules)
