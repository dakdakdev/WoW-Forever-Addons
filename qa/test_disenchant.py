"""Offline WoW Forever disenchant material, pricing and eligibility checks."""
from pathlib import Path

from lupa.lua51 import LuaRuntime


def verify_disenchant(source,extended=True):
    lua = LuaRuntime()
    lua.globals().extra=lua.table_from([249144,249232,249237,249385] if extended else [])
    lua.execute(r"""
addon={}
secret=setmetatable({},{
 __lt=function() error("secret comparison") end,
 __index=function() error("secret index") end,
 __tostring=function() error("secret disclosure") end,
})
function issecretvalue(value) return rawequal(value,secret) end
C_SpellBook={IsSpellKnown=function(id) assert(id==13262);return true end}
""")
    lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r"""
local estimate=assert(addon.EstimateDisenchant)
local gear={itemID=123,quality=2,classID=4,equipLoc='INVTYPE_CHEST',bindType=1,itemLevel=61,requiredLevel=1}
local quotes={[16204]=1000,[16203]=5000,[14344]=15000,[20725]=220000}
local function read(id) return quotes[id] end
local function decline(reason,fn)
 local amount,why=estimate(gear,fn or read)
 assert(amount==nil and why==reason,tostring(amount)..' '..tostring(why))
end
-- Armor and weapons use the item's current level, even for quest rewards
-- with no required level. Material prices are read again on the next hover.
assert(estimate(gear,read)==5375)
gear.classID=2;gear.equipLoc='INVTYPE_WEAPON'
assert(estimate(gear,read)==8720)
quotes[16203]=10000
assert(estimate(gear,read)==16220)
gear.itemLevel=60
assert(estimate(gear,read)==12030)
quotes[16204]=nil
decline('unpriced')
decline('unpriced',function() return secret end)
decline('unpriced',function() error("Auctionator not ready") end)
decline('unpriced',function() return 0/0 end)
decline('unpriced',function() return -1 end)
decline('unpriced',function() return math.huge end)
-- Verify all uncommon output IDs, both ends of each tier and the
-- corresponding blue shard without requiring irrelevant scan prices.
local rows={
 {5,15,10940,10938}, {16,20,10940,10939,10978}, {21,25,10940,10998,10978},
 {26,30,11083,11082,11084}, {31,35,11083,11134,11138}, {36,40,11137,11135,11139},
 {41,45,11137,11174,11177}, {46,50,11176,11175,11178}, {51,55,11176,16202,14343},
 {56,60,16204,16203,14344}, {61,73,16204,16203,14344},
}
for _,r in ipairs(rows) do
 for i=1,2 do
  local seen={}
  local function track(id)
   seen[id]=(seen[id] or 0)+1
   return 100
  end
  gear.itemLevel=r[i];gear.quality=2
  assert(estimate(gear,track)>0)
  for j=3,#r do assert(seen[r[j]]==1);seen[r[j]]=nil end
  assert(not next(seen))
  gear.quality=3
  if r[5] then
   assert(estimate(gear,track)==100 and seen[r[5]]==1)
   seen[r[5]]=nil
   if gear.itemLevel>=56 then assert(seen[20725]==1);seen[20725]=nil end
   assert(not next(seen))
  else
   decline('unknown',track)
  end
 end
end
gear.quality=3
gear.itemLevel=56
assert(estimate(gear,read)==16025)
decline('unpriced',function(id) if id==14344 then return 1000 end end)
gear.quality=4
for _,case in ipairs({{40,11177,300},{45,11177,300},{46,11178,300},{55,14343,300},
 {56,20725,100},{60,20725,100},{61,20725,150},{72,20725,150}}) do
 gear.itemLevel=case[1]
 assert(estimate(gear,function(id) assert(id==case[2]);return 100 end)==case[3])
end
gear.itemLevel=39;decline('unknown')
gear.itemLevel=secret;decline('unknown')
gear.itemLevel=60
for key,values in pairs({
 itemID={11287,11288,11289,11290,249234,217287,274444,274445,secret,unpack(extra)},
 quality={0,1,5,6,secret},classID={0,1,7,12,secret},bindType={4,5,6,7,8,9,secret},
 equipLoc={'','INVTYPE_NON_EQUIP','INVTYPE_BODY','INVTYPE_TABARD',secret},
 sell={0,secret},hasNoValue={true,secret},isPvP={true,secret},isQuestItem={true,secret},canDE={false,secret},
}) do
 local saved=gear[key]
 for _,value in ipairs(values) do
  gear[key]=value;decline('unavailable')
 end
 gear[key]=saved
end
-- A BoP PvP reward can have a zero sell price without a bag flag on
-- a linked tooltip. Explicit data still wins for a zero-value exception.
gear.sell=0
decline('unavailable')
gear.canDE=true
assert(estimate(gear,read)==220000)
gear.sell=nil
C_SpellBook.IsSpellKnown=function() return false end
decline('unavailable')
C_TradeSkillUI={GetProfessionInfoBySkillLineID=function(id)
 assert(id==333)
 return {professionID=id,skillLevel=1}
end}
assert(estimate(gear,read)==220000)
C_TradeSkillUI.GetProfessionInfoBySkillLineID=function() return {professionID=333,skillLevel=secret} end
decline('unavailable')
function GetProfessions() return nil,2 end
function GetProfessionInfo(n) assert(n==2);return 'Ench',0,1,75,0,0,333 end
assert(estimate(gear,read)==220000)
function GetProfessionInfo() return 'Tailoring',0,300,300,0,0,197 end
decline('unavailable')
GetProfessions=nil
C_SpellBook.IsSpellKnown=function() error('unavailable') end
IsPlayerSpell=function(id) return id==13262 end
assert(estimate(gear,read)==220000)
IsPlayerSpell=function() return secret end
decline('unavailable')
""")
    print("PASS: Forever disenchant tiers, profession, restrictions and fresh net material quotes")


if __name__ == "__main__":
    path = Path(__file__).resolve().parents[1] / "DakUnitFrames" / "Disenchant.lua"
    verify_disenchant(path.read_text(encoding="utf-8-sig"))
