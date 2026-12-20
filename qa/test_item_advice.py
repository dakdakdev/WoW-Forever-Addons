"""Use the real options, Auctionator bridge, material table and item postcall together."""
from pathlib import Path
from lupa.lua51 import LuaRuntime

SETUP = r"""
addon={}
DakUnitFramesDB={options={tooltips=false,goldTracker=false}}
function InCombatLockdown() return false end
secret={}
function issecretvalue(value) return rawequal(value,secret) end
function issecrettable(t) return t==opaque end
Enum={TooltipDataType={Item=0},TooltipDataLineType={ItemBinding=20}}
TooltipDataProcessor={AddTooltipPostCall=function(kind,callback)
 assert(kind==0 and not post,'registered a non-item callback or duplicate')
 post=callback
end}
local function fail() error('touched native tooltip lifecycle') end
tip={lines={},GetName=function() return 'TestTooltip' end,
 NumLines=function(self) return #self.lines end,
 IsForbidden=function(self) return self.forbidden end,
 Show=fail,Hide=fail,SetWidth=fail,SetHeight=fail,SetPoint=fail,SetScale=fail,
 AddDoubleLine=function(self,l,r)
  self.lines[#self.lines+1]={l,r}
  _G['TestTooltipTextLeft'..#self.lines]={GetText=function() return l end}
 end,
 AddLine=function(self,l) self:AddDoubleLine(l,'') end}
function clear()
 tip.lines={}
 tip:AddLine('Item name')
end
function check(route,amount,partial)
 clear()
 post(tip,data)
 post(tip,data)
 local row=tip.lines[2]
 if not route then assert(#tip.lines==1);return end
 assert(row and row[1]=='Dak  ·  '..route,(row and row[1] or 'absent')..' wanted '..route)
 assert(row[2]==(amount or ''),row[2]..' incorrect price')
 assert(#tip.lines==(partial and 3 or 2),'wrong line count')
 if partial then assert(tip.lines[3][1]:find(partial,1,true)) end
end
local location={
 IsEquipmentSlot=function() return equipped end,
 IsBagAndSlot=function() return not equipped end,
 GetBagAndSlot=function() return 0,10 end,
}
C_Container={GetContainerItemInfo=function(b,s)
 assert(b==0 and s==10)
 return {itemID=100,isBound=bound,hasNoValue=noValue}
end}
C_Item={
 GetItemLocation=function(guid) if guid=='A' then return location end end,
 DoesItemExist=function(loc) return loc==location end,
 IsBound=function(loc) assert(loc==location);return bound end,
 IsBoundToAccountUntilEquip=function(loc) return account end,
 GetItemInfo=function(key)
  if pending then return end
  return 'Gloves',link,quality,level,60,'Armor','Cloth',1,'INVTYPE_HAND',1,sell,4,1,bind
 end,
 RequestLoadItemDataByID=function(id) requested=id end,
}
C_SpellBook={IsSpellKnown=function(id) return enchanter and id==13262 end}
function install()
 Auctionator={API={v1={
 GetAuctionPriceByItemLink=function(who,l)
  assert(who=='DakUnitFrames' and l==link)
  reads=reads+1
  return price
 end,
 GetAuctionPriceByItemID=function(who,id)
  assert(who=='DakUnitFrames')
  if id==100 then reads=reads+1 end
  return mats[id]
 end}}}
end
ITEM_DISENCHANT_NOT_DISENCHANTABLE='Disenchanting blocked'
link='|cff0070dd|Hitem:100::::::::60|h[Gloves]|h|r'
data={id=100,hyperlink=link,guid='A',lines={}}
mats={}
reads=0
bound,bind,quality,level,sell=false,2,3,65,10000
"""
CASES = r"""
addon.InitializeOptions()
-- Baseline comparisons assume a first-sale refund. Listing failures are
-- tested separately with the dedicated fee and crafted-output scenarios.
if addon.AuctionFeeSettings then addon.SetOptionValue('itemAdviceLosses',0) end
assert(addon.OptionEnabled('itemAdvice') and not addon.OptionEnabled('questAutoTurnIn'))
assert(addon.OptionEnabled('targetDispelPriority') and addon.OptionEnabled('groupLargeDispelIcon'))
assert(not addon.OptionEnabled('tooltips') and not addon.OptionEnabled('goldTracker'))
addon.InitializeItemAdvice()
addon.InitializeItemAdvice()
assert(post)
check('Vendor','1g 00s 00c ea','AH price missing')
install()
price=10400
check('Vendor','1g 00s 00c ea')
price=20000
check('Auction house','≈ 1g 90s 00c ea')
addon.SetOptionValue('itemAdviceCut',15)
check('Auction house','≈ 1g 70s 00c ea')
addon.SetOptionValue('itemAdviceCut',5)
-- A new price on the same item, no panel or reload required.
enchanter=true
check('Auction house','≈ 1g 90s 00c ea','DE estimate unavailable')
mats[14344]=25000
check('Auction house','≈ 1g 90s 00c ea','DE estimate unavailable')
mats[20725]=25000
check('Disenchant','≈ 2g 37s 50c ea')
price=30000
check('Auction house','≈ 2g 85s 00c ea')
bound=true
reads=0
check('Disenchant','≈ 2g 37s 50c ea')
assert(reads==0,'queried the auction price of a bound copy')
data.lines={{leftText=ITEM_DISENCHANT_NOT_DISENCHANTABLE}}
check('Vendor','1g 00s 00c ea')
noValue=true
check('No resale option')
noValue=false
data.lines={}
bound=false
data.guid=nil
for _,kind in ipairs({1,3,5,6,9,10}) do
 data.lines={{type=20,bonding=kind}}
 check('Disenchant','≈ 2g 37s 50c ea')
end
data.lines={{type=20,bonding=7}}
check('Auction house','≈ 2g 85s 00c ea')
data.lines={}
bind=1
check('Disenchant','≈ 2g 37s 50c ea')
bind=4
check('Keep')
bind=2
data.guid='A'
account=true
check('Disenchant','≈ 2g 37s 50c ea')
account=false
equipped=true
check('Disenchant','≈ 2g 37s 50c ea')
equipped=false
price=1
mats[14344],mats[20725]=10,10
sell=10
check('Vendor','10c ea')
quality=2
mats[16204],mats[16203],mats[14344]=1000,5000,15000
check('Disenchant','≈ 51s 06c ea')
mats[16203]=nil
check('Vendor','10c ea','DE estimate unavailable')
enchanter=false
price=19
check('Auction house','≈ 19c ea')
price=nil
mats[100]=99
check('Auction house','≈ 95c ea')
link='|cff1eff00|Hitem:100::::::333::60|h[Random gloves]|h|r'
data.hyperlink=link
check('Vendor','10c ea','AH price missing')
link='|cff1eff00|Hitem:100::::::-21::60|h[Random gloves]|h|r'
data.hyperlink=link
check('Vendor','10c ea','AH price missing')
Auctionator.API.v1.GetAuctionPriceByItemLink=nil
-- An ID-only provider can always quote an ordinary, unmodified item.
link='|cff1eff00|Hitem:100::::::::60|h[Plain gloves]|h|r'
data.hyperlink=link
check('Auction house','≈ 95c ea')
Auctionator.API.v1.GetAuctionPriceByItemID=function() error('no database') end
check('Vendor','10c ea','AH price missing')
pending=true
check('Item data pending')
assert(requested==100)
pending=false
tip.forbidden=true;check(nil);tip.forbidden=false
local real=data
TooltipUtil={GetDisplayedItem=function() return 'Gloves',link,100 end}
data={lines={}}
check('Vendor','10c ea','AH price missing')
for _,bad in ipairs({secret,{id=secret},{id=100,hyperlink=secret},{id=100,guid=secret}}) do
 data=bad;check(nil)
end
opaque={id=100};data=opaque;check(nil)
data=real
addon.SetOptionValue('itemAdvice',false)
check(nil)
addon.SetOptionValue('itemAdvice',true)
addon.InitializeItemAdvice()
check('Vendor','10c ea','AH price missing')
"""

def verify_item_advice(options, tracker, disenchant, advice):
    lua=LuaRuntime()
    lua.execute(SETUP)
    for source in (options, tracker, disenchant, advice):
        lua.execute(source,"DakUnitFrames",lua.globals().addon)
    lua.execute(CASES.replace("check('Auction house'", "check('AH net'") if "label=route=='Auction house' and 'AH net'" in advice else CASES)
    print("PASS: item tooltip comparisons, defaults, late scans, fees, expected DE, missing prices, exact-copy restrictions, duplicate events, secret values and disabled skin")


if __name__=="__main__":
    root=Path(__file__).resolve().parents[1]/"DakUnitFrames"
    verify_item_advice(*[(root/(name+".lua")).read_text() for name in ("Options","GoldTracker","Disenchant","ItemAdvice")])
