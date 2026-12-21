local _,addon=...

-- Standalone copy of Dak UI's disenchant model. Actual drops vary.
-- Classic distributions from foreverdb.net/profession/enchanting, Forever brackets
-- from legacyofwarcraft.com/db/forever/professions/disenchanting.html.
-- Start ilvl, dust, mean stack, essence, mean stack, shard, armor/weapon shard chance.
local bands={
 {5,  10940,1.5,10938,1.5,nil,  0,  0},
 {16, 10940,2.5,10939,1.5,10978,.05,.05},
 {21, 10940,5,  10998,1.5,10978,.10,.10},
 {26, 11083,1.5,11082,1.5,11084,.05,.05},
 {31, 11083,3.5,11134,1.5,11138,.05,.05},
 {36, 11137,1.5,11135,1.5,11139,.05,.05},
 {41, 11137,3.5,11174,1.5,11177,.05,.05},
 {46, 11176,1.5,11175,1.5,11178,.05,.05},
 {51, 11176,3.5,16202,1.5,14343,.05,.03},
 {56, 16204,1.5,16203,1.5,14344,.05,.03},
 {61, 16204,3.5,16203,2,  14344,.05,.03},
}

-- Some exceptions carry ordinary quality, class and slot metadata. Keep
-- the list independent of item names and of the player's locale.
local excluded={
 [11287]=true,[11288]=true,[11289]=true,[11290]=true,
 [217287]=true,[249234]=true, -- enchanting wands, including Dreambough
 [249144]=true,[249232]=true,[249237]=true,[249385]=true, -- Twisted Nether, Lesser/Greater Eternal and Brilliant
 [274444]=true,[274445]=true, -- Greater Insignias
}

local function readable(value)
 return not (issecretvalue and issecretvalue(value))
end

local function positive(value)
 return readable(value) and type(value)=='number' and value>0 and value<math.huge
end

local function record(value)
 return readable(value) and type(value)=='table' and not (issecrettable and issecrettable(value))
end

local function knowsDisenchant(check)
 if type(check)~='function' then return false end
 local ok,known=pcall(check,13262)
 return ok and readable(known) and known==true
end

local function enchantingSlot(slot)
 if not positive(slot) then return false end
 local ok,_,_,rank,_,_,_,line=pcall(GetProfessionInfo,slot)
 return ok and readable(line) and line==333 and positive(rank)
end

local function enchanter()
 local check=C_SpellBook and C_SpellBook.ContainsAnyDisenchantSpell
 if type(check)=='function' then
  local ok,known=pcall(check)
  if ok and readable(known) and type(known)=='boolean' then return known end
 end
 -- Older clients can expose Disenchant through the profession list.
 if knowsDisenchant(C_SpellBook and C_SpellBook.IsSpellKnown)
  or knowsDisenchant(IsPlayerSpell) or knowsDisenchant(IsSpellKnown) then return true end
 if GetProfessions and GetProfessionInfo then
  local ok,first,second=pcall(GetProfessions)
  if ok and (enchantingSlot(first) or enchantingSlot(second)) then return true end
 end
 if C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID then
  local ok,info=pcall(C_TradeSkillUI.GetProfessionInfoBySkillLineID,333)
  return ok and record(info)
   and readable(info.professionID) and info.professionID==333 and positive(info.skillLevel)
 end
 return false
end

local function eligible(item)
 local id,q,class,slot=item.itemID,item.quality,item.classID,item.equipLoc
 if not positive(id) or excluded[id] or not readable(q) or (q~=2 and q~=3 and q~=4)
  or not readable(class) or (class~=2 and class~=4)
  or not readable(slot) or type(slot)~='string' or slot=='' or slot=='INVTYPE_NON_EQUIP'
  or slot=='INVTYPE_BODY' or slot=='INVTYPE_TABARD'
  or not readable(item.bindType) or item.bindType==4
  or not readable(item.isQuestItem) or item.isQuestItem
  or not readable(item.canDE) or item.canDE==false then return false end
 if item.canDE==true then return true end
 -- Skip unverified no-value and rank gear when no explicit eligibility
 -- result is available. Being soulbound by itself doesn't prevent DE.
 return (item.bindType==nil or item.bindType==0 or item.bindType==1 or item.bindType==2 or item.bindType==3)
  and readable(item.hasNoValue) and not item.hasNoValue
  and readable(item.sell) and not (item.sell==0 and item.bindType==1)
  and readable(item.isPvP) and not item.isPvP
end

local function quote(price,id,units)
 local ok,value=pcall(price,id,units or 1)
 if ok and (positive(value) or (readable(value) and value==0)) then return value end
end

-- price(itemID, meanUnits) supplies net proceeds per unit for this outcome.
-- A known zero after fees is different from a missing quote.
function addon.EstimateDisenchant(item,price)
 if not record(item) or not eligible(item) or not enchanter() then
  return nil,'unavailable'
 end
 local level,q=item.itemLevel,item.quality
 if not positive(level) or level<5 or (q==3 and level<16) or (q==4 and level<40) then
  return nil,'unknown'
 end
 -- The essence tier for these weapons is uncertain in Forever.
 if q==2 and item.classID==2 and level>=21 and level<=30 then return nil,'unknown' end
 local band
 for i=#bands,1,-1 do
  if level>=bands[i][1] then band=bands[i] break end
 end
 local result
 if q==2 then
  local weapon=item.classID==2
  local shardChance=band[weapon and 8 or 7]
  local major=band[1]==5 and .80 or .75
  local minor=1-major-shardChance
  local dust=quote(price,band[2],band[3])
  local essence=quote(price,band[4],band[5])
  local shard=0
  if shardChance>0 then shard=quote(price,band[6]) end
  if dust and essence and shard then
   result=dust*band[3]*(weapon and minor or major)
    +essence*band[5]*(weapon and major or minor)+shard*shardChance
  end
 elseif q==3 then
  result=quote(price,band[6])
  if result and level>=56 then
   -- Rare high-level items generally yield a shard. Account for the
   -- roughly 1 in 200 crystal outcome in the average when both are priced.
   -- Source: 60.tools/auction-house/disenchanting (Forever, Dec 2026).
   local crystal=quote(price,20725)
   if not crystal then return nil,'unpriced' end
   result=.995*result+.005*crystal
  end
 else
  -- Epic ilvl 40 is the first Small Radiant tier. Don't include a
  -- Malleable Essence bonus for crafted raid gear (Dec 11 hotfix).
  local mat=level>=56 and 20725 or level==40 and 11177 or band[6]
  local units=level>=61 and 1.5 or level>=56 and 1 or 3
  local unit=quote(price,mat,units)
  if unit then result=unit*units end
 end
 if not positive(result) and result~=0 then return nil,'unpriced' end
 return math.floor(result+.5)
end
