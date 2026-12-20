local _,addon=...

local function readable(value)
 return not (issecretvalue and issecretvalue(value))
end
local function positive(value)
 return readable(value) and type(value)=='number' and value>0 and value<math.huge
end
local function record(t)
 return readable(t) and type(t)=='table' and not (issecrettable and issecrettable(t))
end
local function read(fn,...)
 if type(fn)~='function' then return end
 local ok,value=pcall(fn,...)
 if ok and readable(value) then return value end
end

-- Prefer the client's complete, fixed recipe. Unlearned recipes and
-- recipes outside the profession window can lack a usable schematic.
local function schematic(spell,product)
 local s=read(C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic,spell,false)
 if not record(s) or not readable(s.recipeID) or s.recipeID~=spell
  or not readable(s.outputItemID) or not record(s.reagentSlotSchematics) then return end
 if positive(product) and positive(s.outputItemID) and product~=s.outputItemID then return end
 local amount=positive(s.quantityMin) and positive(s.quantityMax) and s.quantityMin==s.quantityMax and s.quantityMin or 0
 local result={s.outputItemID or 0,amount}
 for _,slot in ipairs(s.reagentSlotSchematics) do
  if not record(slot) or not readable(slot.required) then return end
  if slot.required~=false then
   local candidates=slot.reagents
   if not positive(slot.quantityRequired) or not record(candidates) or #candidates~=1
    or not record(candidates[1]) or not positive(candidates[1].itemID) then return end
   result[#result+1]=candidates[1].itemID
   result[#result+1]=slot.quantityRequired
  end
 end
 if #result>2 then return result end
end

local function materials(item,craftSpell)
 local spell=craftSpell or addon.RecipeSpells[item.itemID]
 if not spell and addon.ResolveRecipeItem then return read(addon.ResolveRecipeItem,item,schematic) end
 if not positive(spell) then return end
 local saved=addon.RecipeMaterials[spell]
 local product=craftSpell and item.itemID or (saved and saved[1])
 local ok,live=pcall(schematic,spell,product)
 if ok and live then return live end
 if saved and (not craftSpell or saved[1]==0 or saved[1]==product) then return saved end
end

-- Auctionator's merchant cache is a purchase price per unit for goods
-- available in unlimited quantities. GetItemInfo's sell price is unrelated.
-- Standard per-unit copper before discounts. Use these only before an
-- unlimited-supply merchant has been visited. Source: metabot.gg WoW Forever.
local vendorBase={
 [2320]=10, -- Coarse Thread
 [2321]=100, -- Fine Thread
 [4291]=500, -- Silken Thread
 [8343]=2000, -- Heavy Silken Thread
 [14341]=5000, -- Rune Thread
 [2324]=25, -- Bleach
 [2325]=1000, -- Black Dye
 [2604]=50, -- Red Dye
 [2605]=100, -- Green Dye
 [4340]=350, -- Gray Dye
 [4341]=500, -- Yellow Dye
 [4342]=2500, -- Purple Dye
 [6260]=50, -- Blue Dye
 [6261]=1000, -- Orange Dye
 [10290]=2500, -- Pink Dye
 [2880]=100, -- Weak Flux
 [3466]=2000, -- Strong Flux
 [3857]=500, -- Coal
 [4399]=200, -- Wooden Stock
 [4400]=2000, -- Heavy Stock
 [10647]=2000, -- Engineer's Ink
 [10648]=500, -- Blank Parchment
 [6217]=124, -- Copper Rod
 [11291]=4500, -- Star Wood
 [4470]=38, -- Simple Wood
 [247786]=10, -- Mote of Magic
 [10284]=200, -- Simple Flour
 [2692]=40, -- Hot Spices
 [3713]=160, -- Soothing Spices
 [159]=5, -- Refreshing Spring Water
 [2678]=2, -- Mild Spices
 [4536]=5, -- Shiny Red Apple
 [3371]=4, -- Empty Vial
 [3372]=40, -- Leaded Vial
 [8925]=500, -- Crystal Vial
 [18256]=6000, -- Imbued Vial
 [4289]=50, -- Salt
 [18567]=150000, -- Elemental Flux
}
-- Only observe regular supplies. A limited item, exchange currency or
-- buyback price is never a repeatable source of crafting materials.
local merchant,offers=nil,{}
local function readOffers()
 if not addon.OptionEnabled('itemAdvice') or not addon.OptionEnabled('itemAdviceCraftCost') then return end
 local count=read(GetMerchantNumItems)
 if not positive(count) or count>1000 or not (C_MerchantFrame and GetTime) then return end
 local now=GetTime()
 for i=1,count do
  local id=read(GetMerchantItemID,i)
  if positive(id) and vendorBase[id] then
   local info=read(C_MerchantFrame.GetItemInfo,i)
   if record(info) and readable(info.numAvailable) and info.numAvailable==-1
    and readable(info.hasExtendedCost) and info.hasExtendedCost==false
    and readable(info.isPurchasable) and info.isPurchasable==true
    and readable(info.currencyID) and not info.currencyID
    and positive(info.price) and positive(info.stackCount) then
    offers[id]={price=info.price/info.stackCount,expires=now+3600}
   end
  end
 end
end
function addon.InitializeMerchantPrices()
 if merchant or not (CreateFrame and GetMerchantItemID and GetMerchantNumItems) then return end
 merchant=CreateFrame('Frame')
 merchant:RegisterEvent('MERCHANT_SHOW')
 merchant:RegisterEvent('MERCHANT_UPDATE')
 merchant:SetScript('OnEvent',function() pcall(readOffers) end)
end

local function buyPrice(id)
 -- Ritual quest materials bind on pickup. Never turn an erroneous
 -- market quote for one of them into an all-gold craft estimate.
 if id>=266138 and id<=266143 then return nil,'Soulbound' end
 local browse=read(addon.GetBrowsePrice,id)
 local auction=browse or read(addon.GetAuctionatorPrice,id)
 local offer=offers[id]
 local current=offer and GetTime()<offer.expires
 local vendor=current and offer.price or read(addon.GetAuctionatorVendorPrice,id)
 local observed=positive(vendor)
 if not observed then vendor=vendorBase[id] end
 if positive(vendor) and (not positive(auction) or vendor<=auction) then
  return vendor,current and 'Vendor seen' or observed and 'Vendor' or 'Vendor base'
 end
 if positive(auction) then return auction,browse and 'AH browse' or 'AH' end
end

local function reagentName(id)
 local name=read(C_Item and C_Item.GetItemNameByID,id)
 if not name then name=read(C_Item and C_Item.GetItemInfo or GetItemInfo,id) end
 if type(name)=='string' and name~='' then return name end
 read(C_Item and C_Item.RequestLoadItemDataByID,id)
 return 'Item '..id
end

-- Replacement cost of all inputs for one craft. Inventory on hand,
-- learning the recipe, and selling the result are separate decisions.
function addon.AppendCraftCost(tip,item,craftSpell,money)
 local mats=materials(item,craftSpell)
 local function row(label,text,warning)
  if warning then tip:AddDoubleLine(label,text,.84,.83,.70,1,.73,.45)
  else tip:AddDoubleLine(label,text,.56,.85,1,.95,.95,.95) end
 end
 if not mats or #mats<4 then
  row('Dak  ·  Craft cost','Reagents unavailable',true)
  return
 end
 local total,missing,lines=0,0,item.detail and {} or nil
 local usedBrowse=false
 for index=3,#mats,2 do
  local id,qty=mats[index],mats[index+1]
  local price,source=buyPrice(id)
  if source=='AH browse' then usedBrowse=true end
  if price then total=total+qty*price else missing=missing+1 end
  if lines then
   lines[#lines+1]={qty..' × '..reagentName(id),price and (source..'  '..money(qty*price)) or source or 'No price',not price}
  end
 end
 local label='Dak  ·  Craft cost'
 if usedBrowse then label=label..' · browse' end
 if mats[2]>1 and mats[2]==math.floor(mats[2]) then label=label..' (×'..mats[2]..')' end
 if missing>0 then
  row(label,('%d/%d unpriced'):format(missing,(#mats-2)/2),true)
  if lines and total>0 then row('Known subtotal',money(total),true) end
 else
  row(label,'≈ '..money(total))
  if lines and mats[2]>1 and mats[2]==math.floor(mats[2]) then row('Cost per item','≈ '..money(total/mats[2])) end
 end
 if lines then
  for _,line in ipairs(lines) do row(line[1],line[2],line[3]) end
 end
end
