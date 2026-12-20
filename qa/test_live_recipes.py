"""Exercise the public package's live recipe resolver with Lua 5.1."""
from pathlib import Path
from lupa.lua51 import LuaRuntime

CHECKS = r"""
local function count(t)
 local n=0
 for _ in pairs(t) do n=n+1 end
 return n
end
assert(count(addon.RecipeSpells)==1769 and count(addon.RecipeMaterials)==2209)
assert(count(addon.CraftedEquipment)==1371 and not addon.CraftedEquipment[217270])
assert(addon.CraftedEquipment[13863] and addon.CraftedEquipment[13867])
assert(not addon.RecipeSpells[4295] and addon.RecipeSpells[5974]==7153)
assert(addon.RecipeSpells[280324]==1308182 and addon.RecipeMaterials[1308182][1]==280309)
assert(addon.RecipeMaterials[1219580][2]==1)
for _,row in pairs(addon.RecipeMaterials) do
 if row[1]==0 then assert(row[2]==1) end
end
assert(addon.RecipeSpells[14510]==18455 and addon.RecipeMaterials[18455][6]==12)
assert(addon.RecipeSpells[254140]==1257495 and addon.RecipeMaterials[1257495][6]==4)
assert(addon.RecipeMaterials[addon.RecipeSpells[14504]][1]==13867)
assert(addon.RecipeMaterials[addon.RecipeSpells[14526]][3]==14256)
local secret,opaque={},{}
function issecretvalue(v) return rawequal(v,secret) end
function issecrettable(v) return rawequal(v,opaque) end
local pattern={itemID=777001,quality=3,classID=9}
local function cost(thing,spell)
 local first
 local tip={AddDoubleLine=function(_,label,value)
  assert(label:find('Craft cost',1,true))
  first=value
 end}
 addon.AppendCraftCost(tip,thing or pattern,spell,function(n) return n..'c' end)
 return first
end
local missing='Reagents unavailable'
assert(cost()==missing)
assert(cost({itemID=14526,classID=9})=='1/1 unpriced')
addon.GetAuctionatorPrice=function(id)
 if id==14256 then return 340 end
 if id==777003 then return 9 end
end
assert(cost({itemID=14526,classID=9})=='≈ 680c')
local function schema(spell)
 return {recipeID=spell,outputItemID=777002,quantityMin=1,quantityMax=1,
  reagentSlotSchematics={{quantityRequired=3,required=true,reagents={{itemID=777003}}}}}
end
Enum={TooltipDataLineType={LearnableSpell=6}}
local probes={}
C_TradeSkillUI={GetRecipeSchematic=function(spell,recraft)
 assert(recraft==false)
 probes[spell]=(probes[spell] or 0)+1
 if spell==444001 or spell==444002 then return schema(spell) end
end}
assert(cost()==missing and next(probes)==nil)
C_Item={
 GetItemSpell=function(key)
  assert(key==777001)
  return 'Learn',483
 end,
 GetFirstTriggeredSpellForItem=function(key,quality)
  assert(key==777001 and quality==3)
  return 444001
 end,
}
assert(cost()=='≈ 27c' and probes[483]==1 and probes[444001]==1 and not probes[777001])
local function learned(spell)
 return {type=6,spellID=spell}
end
local data={id=777002,lines={learned(444001),learned(444001)}}
C_TooltipInfo={GetItemByID=function(key) assert(key==777001) return data end}
C_Item.GetItemSpell=function() return 'Live recipe',444001 end
assert(cost()=='≈ 27c' and probes[444001]==2)
data.lines={learned(444002)}
assert(cost()==missing,'two different matching schematics')
data.lines={}
data.hyperlink='|Hitem:777004:|h[Other]|h'
assert(cost()==missing,'mismatched preview')
data.id=777001
assert(cost()==missing,'wrong product')
data.hyperlink=nil
C_Item.GetFirstTriggeredSpellForItem=nil
assert(cost()=='≈ 27c','item use spell')
C_Item.GetItemSpell=function() error('restricted') end
assert(cost()==missing)
data.lines={{type=5,spellID=444001},opaque,secret,{type=secret,spellID=444001},learned(secret)}
assert(cost()==missing,'restricted or unrelated tooltip rows')
data.lines={learned(444001)}
assert(cost()=='≈ 27c','learnable spell only')
C_Item.GetItemSpell=function() return secret,secret end
C_Item.GetFirstTriggeredSpellForItem=function() return secret end
data.lines=opaque
assert(cost()==missing)
data.lines={learned(444001)}
for _,response in ipairs({secret,opaque,false,schema(444002),{},
 {recipeID=444001,reagentSlotSchematics=opaque}, {recipeID=444001,outputItemID=secret},
 {recipeID=444001,reagentSlotSchematics={{quantityRequired=2,reagents={{itemID=777003},{itemID=777004}}}}},
 {recipeID=444001,reagentSlotSchematics={{quantityRequired=3,reagents={{itemID=777003}}},secret}},
}) do
 C_TradeSkillUI.GetRecipeSchematic=function() return response end
 assert(cost()==missing,'incomplete, mismatched or restricted recipe')
end
C_TradeSkillUI.GetRecipeSchematic=function() error('not learned') end
assert(cost()==missing)
C_TradeSkillUI.GetRecipeSchematic=schema
data.lines=secret
assert(cost()==missing)
assert(cost({itemID=777002,classID=7},444001)=='≈ 27c','profession result')
assert(cost({itemID=777004,classID=7},444001)==missing)
assert(cost({itemID=777001,classID=7})==missing)
C_Item.GetItemSpell=function() return 'Live recipe',444001 end
assert(cost()=='≈ 27c','retry on later tooltip')
"""



MERCHANT = r'''
local now,event,created=100,nil,0
function GetTime() return now end
function CreateFrame()
 created=created+1
 return {RegisterEvent=function() end,SetScript=function(_,_,callback) event=callback end}
end
function addon.OptionEnabled() return true end
function GetMerchantNumItems() return 1 end
function GetMerchantItemID() return 14341 end
local info={price=22500,stackCount=5,numAvailable=-1,hasExtendedCost=false,isPurchasable=true}
C_MerchantFrame={GetItemInfo=function() return info end}
C_TradeSkillUI=nil
addon.InitializeMerchantPrices()
addon.InitializeMerchantPrices()
assert(created==1)
function addon.GetAuctionatorPrice(id) if id~=14341 then return 1 end end
local function rows(id)
 local r={}
 addon.AppendCraftCost({AddDoubleLine=function(_,k,v) r[k]=v end},
  {itemID=id,classID=9,detail=true},nil,function(n) return n..'c' end)
 return r
end
local key='2 × Item 14341'
for _,invalid in ipairs({{'hasExtendedCost',true},{'numAvailable',4},{'isPurchasable',false},{'stackCount',0},{'currencyID',4}}) do
 local prev=info[invalid[1]]
 info[invalid[1]]=invalid[2]
 event(nil,'MERCHANT_SHOW')
 assert(rows(14510)[key]=='Vendor base  10000c')
 info[invalid[1]]=prev
end
event(nil,'MERCHANT_UPDATE')
assert(rows(14510)[key]=='Vendor seen  9000c')
now=3700
assert(rows(14510)[key]=='Vendor base  10000c')
for id=266132,266137 do
 local r=rows(id)
 assert(r['Dak  ·  Craft cost']:find('unpriced') and r['Known subtotal'])
 assert(r['1 × Item '..(id+6)]=='Soulbound')
end
'''

def verify_live_recipes(sources):
    lua = LuaRuntime()
    lua.execute("addon={}")
    for source in ("RecipeData.lua", "RecipeCosts.lua"):
        lua.execute(sources[source], "DakUnitFrames", lua.globals().addon)
    lua.execute(CHECKS)
    lua.execute(MERCHANT)
    print("PASS: native vendor offers, bundle sizes, expired and limited stock, soulbound ritual ingredients")
    print("PASS: Public recipe fallbacks and live item spells, ambiguous results, missing and restricted schematics")


if __name__ == "__main__":
    base = Path(__file__).resolve().parents[1]
    folder = base / "DakUnitFrames"
    verify_live_recipes({name: (folder/name).read_text() for name in ("RecipeData.lua","RecipeCosts.lua")})
