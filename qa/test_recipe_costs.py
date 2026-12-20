"""Exercise Blizzard item-key, sample-link, generic and profession result paths in Lua 5.1."""
from lupa.lua51 import LuaRuntime
from pathlib import Path
from test_item_advice import SETUP
from test_gold_tracker import SETUP as BAGS
NAMES=('Options','Disenchant','RecipeData','RecipeCosts','ItemAdvice','GoldTracker')

FIXTURE=r"""
addon.InitializeOptions()
local names={[14510]='Pattern: Bottomless Bag',[14156]='Bottomless Bag',[14048]='Bolt of Runecloth',
 [14342]='Mooncloth',[14344]='Large Brilliant Shard',[249429]='Pristine Scale',[249428]='Pristine Hide',
 [249431]='Viridian Dye',[14341]='Rune Thread'}
local function item(id) return '|cff0070dd|Hitem:'..id..'::::::::|h['..(names[id] or 'Item')..']|h|r' end
local function asID(v) return tonumber(v) or tonumber(v:match('item:(%d+)')) end
local vendor,cache,reads={ [14341]=4500 },{[14510]=750000,[14156]=6468421,
 [14048]=2887,[14342]=379900,[14344]=19994,[249429]=13000,[249428]=255,[249431]=1550,[14341]=4290},{}
C_Item.GetItemNameByID=function(id) return names[id] end
C_Item.GetItemInfo=function(v)
 local id=asID(v)
 if id==pendingItem then return end
 local kind=id==14510 and 9 or id==14156 and 1 or 7
 return names[id] or 'Item',item(id),3,60,0,'','',kind==7 and 20 or 1,'',1,id==14510 and 15000 or 40000,kind,0,0
end
local function lookup(_,key)
 local id=asID(key)
 reads[id]=(reads[id] or 0)+1
 return cache[id]
end
Auctionator={API={v1={GetAuctionPriceByItemLink=lookup,GetAuctionPriceByItemID=lookup,
 GetVendorPriceByItemID=function(_,id) return vendor[id] end}}}
AUCTIONATOR_CONFIG={auction_duration=24}
"""
TOOLTIP=r"""
addon.InitializeItemAdvice()
local function value(title)
 for _,v in ipairs(tip.lines) do if v[1]==title then return v[2] end end
end
local function expect(key,amount)
 assert(value(key)==amount,key..' expected '..tostring(amount)..' got '..tostring(value(key)))
end
local function show(get,args,actual,id,extra)
 clear()
 local data={hyperlink=item(actual),id=id or actual,lines={{leftText='Binds when equipped'}}}
 local info={getterName=get,getterArgs=args,tooltipData=data}
 if extra then for k,v in pairs(extra) do info[k]=v end end
 tip.processingInfo=info
 post(tip,data);local n=#tip.lines;post(tip,data)
 assert(#tip.lines==n,'postcall duplicated rows')
end
function tip:GetProcessingTooltipInfo() return self.processingInfo end
function IsShiftKeyDown() return details end
AuctionHouseItemListLineMixin={GetRowData=function(self) return self.rowData end}
local owner={GetRowData=AuctionHouseItemListLineMixin.GetRowData,
 rowData={itemKey={itemID=14510},minPrice=650000,totalQuantity=8}}
tip.GetOwner=function() return owner end
-- The native item key is the recipe, the returned link AND data ID can be its output.
show('GetItemKey',{14510,0,0},14156)
expect('Dak  ·  Recipe AH net','≈ 61g 45s 00c ea')
expect('Dak  ·  Craft cost','≈ 470g 91s 39c')
assert(not reads[14156] and not reads[14510] and #tip.lines==3)
for _,id in ipairs({14048,14342,14344,249429,249428,249431,14341}) do assert(reads[id]==1) end
details=true
show('GetHyperlink',{item(14510)},14156,14510)
expect('Dak  ·  Recipe AH net','≈ 61g 45s 00c ea')
expect('AH listing','65g 00s 00c ea')
expect('Vendor','1g 50s 00c ea')
expect('AH cut (5%)','3g 25s 00c')
expect('First sale net','61g 75s 00c ea')
expect('Deposit (8h)','30s 00c')
expect('12 × Mooncloth','AH  455g 88s 00c')
expect('2 × Rune Thread','AH  85s 80c')
cache[14341]=6000
show('GetItemKey',{14510,0,0},14156)
expect('2 × Rune Thread','Vendor  90s 00c')
expect('Dak  ·  Craft cost','≈ 470g 95s 59c')
vendor[14341]=nil
show('GetItemKey',{14510,0,0},14156)
expect('2 × Rune Thread','Vendor base  1g 00s 00c')
cache[14342]=nil
show('GetItemKey',{14510},14156)
expect('Dak  ·  Craft cost','1/7 unpriced')
expect('12 × Mooncloth','No price')
assert(value('Known subtotal'))
cache[14342]=379900;cache[14341]=4290
details=false
show('GetItemKey',{secret},14156);assert(#tip.lines==1)
show('GetItemKey',{14510},14156,nil,{append=true});assert(#tip.lines==1)
show('GetItemKey',{14510},14156,nil,{excludeLines={1}});assert(#tip.lines==1)
show('GetItemKey',{14510},14156,nil,{getterArgs=secret});assert(#tip.lines==1)
show('GetItemKey',{14156},14156);assert(#tip.lines==1,'recycled owner and item disagree')
owner=nil
show('GetItemByID',{14510},14156)
expect('Dak  ·  Recipe AH net','≈ 70g 95s 00c ea')
assert(not reads[14156])
show(nil,nil,14156,14510)
expect('Dak  ·  Recipe AH net','≈ 70g 95s 00c ea')
C_Container.GetContainerItemInfo=function() return {itemID=14510,hyperlink=item(14510),isBound=false,hasNoValue=false,stackCount=1} end
show('GetBagItem',{0,4},14156)
expect('Dak  ·  Recipe AH net','≈ 70g 95s 00c ea')
pendingItem=14510
show('GetItemKey',{14510},14156)
assert(requested==14510 and value('Dak  ·  Item data pending') and not reads[14156])
pendingItem=nil
show('GetHyperlink',{item(14156)},14156)
expect('Dak  ·  AH net','≈ 613g 70s 00c ea')
assert(not value('Dak  ·  Craft cost'))
show('GetRecipeResultItem',{18455},14156)
expect('Dak  ·  AH net','≈ 613g 70s 00c ea')
expect('Dak  ·  Craft cost','≈ 470g 91s 39c')
-- A live complete schematic supersedes the offline record. A mismatched
-- spell, partial data, or a restricted client uses the known recipe safely.
C_TradeSkillUI={GetRecipeSchematic=function(spell,recraft)
 assert(not recraft and spell==18455)
 return {recipeID=spell,outputItemID=14156,quantityMin=2,quantityMax=2,reagentSlotSchematics={
  {required=true,quantityRequired=2,reagents={{itemID=14342}}},
  {required=false,quantityRequired=9,reagents={{itemID=14341}}}}}
end}
details=true
show('GetItemKey',{14510},14156)
expect('Dak  ·  Craft cost (×2)','≈ 75g 98s 00c')
expect('Cost per item','≈ 37g 99s 00c')
for _,bad in ipairs({function() return secret end,function() error('not learned') end,
 function() return {recipeID=463972,outputItemID=14156,reagentSlotSchematics={{quantityRequired=1,reagents={{itemID=14341}}}}} end,
 function() return {recipeID=18455,outputItemID=14156,reagentSlotSchematics={{required=true,quantityRequired=secret}}} end}) do
 C_TradeSkillUI.GetRecipeSchematic=bad
 show('GetItemKey',{14510},14156)
 expect('Dak  ·  Craft cost','≈ 470g 91s 39c')
end
addon.SetOptionValue('itemAdviceCraftCost',false)
show('GetItemKey',{14510},14156)
assert(not value('Dak  ·  Craft cost') and value('Dak  ·  Recipe AH net'))
"""
BAG=r"""
options.goldTracker=true
options.goldTrackerShowDetails=true
bags[0]={};bags[5]={}
addon.InitializeGoldTracker()
bags[0][1]=stack(14510,item(14156),1)
fire('BAG_UPDATE_DELAYED');advance(3600)
local t=DakUIGoldTracker
assert(t.itemChange.text=='≈ +709500c' and t.vendor.text=='15000c' and t.auction.text=='709500c')
assert(not reads[14156])
bags[0][1].hyperlink=item(14510)
fire('BAG_UPDATE_DELAYED');advance(.3)
assert(t.itemChange.text=='≈ +709500c' and not reads[14156])
"""
def verify_recipe_costs(sources, public=True):
    for setup,tests in ((SETUP,TOOLTIP),(BAGS,BAG)):
        lua=LuaRuntime()
        lua.execute(setup)
        for n in NAMES:
            lua.execute(sources[n+'.lua'],'DakUnitFrames',lua.globals().addon)
        lua.execute(FIXTURE+tests)
        if setup==SETUP:
            addon=lua.globals().addon
            mapping=dict(addon.RecipeSpells)
            assert (len(mapping),len(list(addon.RecipeMaterials)))==((1769,2209) if public else (1688,2203))
            lua.globals().expected=len(mapping)
            assert mapping[14510]==18455 and 463972 not in addon.RecipeMaterials
            assert all(v in addon.RecipeMaterials for v in mapping.values())
            for key,row in addon.RecipeMaterials.items():
                assert key>0 and len(row)>=4 and len(row)%2==0
                assert all(row[i]>0 for i in range(3,len(row)+1))
            lua.execute(r'''
local checked=0
C_TradeSkillUI=nil
addon.GetAuctionatorPrice=function() return 1 end
Auctionator=nil
for id,spell in pairs(addon.RecipeSpells) do
 local data=addon.RecipeMaterials[spell]
 local want=0
 for pos=4,#data,2 do want=want+data[pos] end
 local t={AddDoubleLine=function(self,l,r)
  assert(l:find('Craft cost',1,true))
  if id>=266132 and id<=266137 then assert(r:find('unpriced'))
  else assert(r=='≈ '..want..'c',id..' '..r) end
  checked=checked+1
 end}
 addon.AppendCraftCost(t,{itemID=id},nil,function(m) return m..'c' end)
end
assert(checked==expected)
''')
            print(f'PASS: all {len(mapping)} bundled recipe tooltips tested for correct totals or bound inputs')
            print('PASS: recipe lookup, %d teaching items, %d material lists'%(len(mapping),len(list(addon.RecipeMaterials))))
            print('PASS: correct AH, bag, recipe result, recipe item and chat-link identities, no duplicate lines')
            print('PASS: native schematic, missing costs, quantities, vendor and AH purchase costs, toggles and restricted data')
        else: print('PASS: tracker values the pattern when its bag metadata includes a preview of the product')
if __name__=='__main__':
    verify_recipe_costs({n+'.lua':Path('DakUnitFrames',n+'.lua').read_text() for n in NAMES})
