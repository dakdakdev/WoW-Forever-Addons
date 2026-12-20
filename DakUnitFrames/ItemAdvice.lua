local _,addon=...

-- Append text after Blizzard builds an item. Never resize, show, anchor or
-- rebuild the shared tooltip (which may later be displaying a unit in combat).
local registered
local appended=setmetatable({}, {__mode='k'})
local function readable(v)
 return not (issecretvalue and issecretvalue(v))
end
local function usable(t)
 return readable(t) and type(t)=='table' and not (issecrettable and issecrettable(t))
end
local function number(n)
 return readable(n) and type(n)=='number' and n==n and math.abs(n)<math.huge
end
local function query(fn,...)
 if type(fn)~='function' then return end
 local ok,result=pcall(fn,...)
 if ok and readable(result) then return result end
end

-- Auctionator 360 stores the retail radio-button values even in Forever.
-- Its 12 / 24 / 48 buttons select Blizzard duration indices 1 / 2 / 3.
local auctionatorHours={[12]=2,[24]=8,[48]=24}
local blizzardHours={2,8,24}
local depositPercent={[2]=5,[8]=20,[24]=60}
local function automaticHours()
 local duration=query(addon.GetAuctionatorDuration)
 if number(duration) and auctionatorHours[duration] then return auctionatorHours[duration] end
 local index=query(C_CVar and C_CVar.GetCVar or GetCVar,'auctionHouseDurationDropdown')
 return blizzardHours[tonumber(index)] or 8
end

function addon.AuctionFeeSettings()
 local read=addon.OptionValue
 local cut=read('itemAdviceCut')==15 and 15 or 5
 local hours=read('itemAdviceDuration')
 if not number(hours) or not depositPercent[hours] then hours=automaticHours() end
 local losses=read('itemAdviceLosses')
 if not number(losses) or losses<0 or losses>3 or losses~=math.floor(losses) then losses=1 end
 return {cut=cut,hours=hours,losses=losses,allowCrafted=read('itemAdviceCrafted')==true}
end

-- Fees are rounded per posting, not on each unit. The deposit on the
-- successful auction is returned in the sale invoice. Only failed posts
-- cost a deposit. Split changed inventory into full stacks and a remainder.
-- Rates: wowfah.com/reports/wow-forever-auction-house-fees-measured
function addon.NetAuctionValue(price,sell,quantity,fees,maxStack)
 if not number(price) or price<=0 or not number(quantity) or quantity<1 or quantity~=math.floor(quantity) then return end
 if not number(sell) or sell<0 then
  if fees.losses>0 then return end
  sell=nil
 end
 local limit=number(maxStack) and maxStack>=1 and math.floor(maxStack) or quantity
 local full,tail=math.floor(quantity/limit),quantity%limit
 local rate=depositPercent[fees.hours]*(fees.cut==15 and 5 or 1)
 local cut=full*math.floor(price*limit*fees.cut/100)+math.floor(price*tail*fees.cut/100)
 local deposit
 if sell then
  deposit=full*math.max(1,math.floor(sell*limit*rate/100))
  if tail>0 then deposit=deposit+math.max(1,math.floor(sell*tail*rate/100)) end
 end
 return price*quantity-cut-(deposit or 0)*fees.losses,cut,deposit
end

-- Only apply this list to uncommon equipment. A known recipe or a creator
-- mark identifies crafted gear. A listing alone supplies no sales evidence.
-- Generated with the recipe data using client item classes and live quality.
local craftedEquipment=addon.CraftedEquipment or {}
local makerFormat=type(ITEM_CREATED_BY)=='string' and ITEM_CREATED_BY or '<Made by %s>'
local function stripColor(s)
 return s:gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')
end
local makerPrefix=stripColor(makerFormat):match('^(.-)%%s')
local function creatorLine(text)
 if not makerPrefix or makerPrefix=='' or not readable(text) or type(text)~='string' then return false end
 return stripColor(text):sub(1,#makerPrefix)==makerPrefix
end
function addon.CraftedGearExcluded(id,quality,classID,fees,link,bag,slot)
 if fees.allowCrafted or not number(id) then return false end
 if not readable(quality) or not readable(classID) then return false end
 if quality and quality~=2 or classID and classID~=2 and classID~=4 then return false end
 if craftedEquipment[id] then return true end
 if quality~=2 or not C_TooltipInfo then return false end
 local data
 if bag and slot then data=query(C_TooltipInfo.GetBagItem,bag,slot)
 elseif link then data=query(C_TooltipInfo.GetHyperlink,link) end
 if usable(data) and usable(data.lines) then
  for _,line in ipairs(data.lines) do
   if usable(line) and creatorLine(line.leftText) then return true end
  end
 end
 return false
end

-- A recipe tooltip may describe its output in both data.hyperlink and
-- data.id. Use the current getter, which identifies the actual auction,
-- inventory item or link. Only GetRecipeResultItem requests the product.
local function itemID(link)
 if readable(link) and type(link)=='string' then
  return tonumber(link:match('^item:(%d+)') or link:match('|Hitem:(%d+)') or '')
 end
end

local function sourceInfo(tip,data)
 local info=query(tip.GetProcessingTooltipInfo,tip) or tip.processingInfo or tip.info
 if info==nil then info=query(tip.GetPrimaryTooltipInfo,tip) end
 if info==nil then return {} end
 if not usable(info) or not readable(info.getterName) or not readable(info.getterArgs)
  or not readable(info.append) or info.append or not readable(info.excludeLines) or info.excludeLines
  or not readable(info.tooltipData) or (info.tooltipData and info.tooltipData~=data) then return end
 return info
end

-- The Blizzard browse row's minPrice is a unit quote. totalQuantity
-- counts competing listings, never the size of a player's stack.
local function auctionRow(tip)
 local mixin=AuctionHouseItemListLineMixin
 if not mixin or not mixin.GetRowData then return end
 local owner=query(tip.GetOwner,tip)
 if not usable(owner) or (owner.IsForbidden and owner:IsForbidden())
  or owner.GetRowData~=mixin.GetRowData then return end
 local row=query(owner.GetRowData,owner)
 if not usable(row) then return end
 if usable(row.itemKey) and number(row.itemKey.itemID) and number(row.minPrice) and row.minPrice>0 then
  return row.itemKey.itemID,row.minPrice
 end
 if number(row.itemID) and number(row.unitPrice) and row.unitPrice>0 then
  return row.itemID,row.unitPrice
 end
 if number(row.buyoutAmount) and row.buyoutAmount>0 and number(row.quantity) and row.quantity==1 then
  return itemID(row.itemLink),row.buyoutAmount
 end
end

local function resolveItem(tip,data)
 local info=sourceInfo(tip,data)
 if not info then return end
 local get,args=info.getterName,info.getterArgs
 if args and not usable(args) then return end
 local first=args and args[1]
 if not readable(first) then return end
 local link=data.hyperlink
 local shown=itemID(link)
 local id,sourceLink,sourceBag,craftSpell
 if get=='GetItemKey' or get=='GetItemByID' then
  if not number(first) or first<1 then return end
  id=first
 elseif get=='GetHyperlink' then
  id=itemID(first)
  if not id then return end
  sourceLink=first
 elseif get=='GetBagItem' then
  if not number(first) or not number(args[2]) then return end
  sourceBag=query(C_Container and C_Container.GetContainerItemInfo,first,args[2])
  if not usable(sourceBag) or not number(sourceBag.itemID) or not readable(sourceBag.hyperlink) then return end
  id,sourceLink=sourceBag.itemID,sourceBag.hyperlink
 elseif get=='GetRecipeResultItem' and number(first) then
  craftSpell=first
 end
 if not id and data.guid and C_Item then
  local byGUID=query(C_Item.GetItemLinkByGUID,data.guid)
  if itemID(byGUID) then id,sourceLink=itemID(byGUID),byGUID end
 end
 local rowID,price
 if get=='GetItemKey' or get=='GetHyperlink' or get=='GetItemByID' or not get then
  rowID,price=auctionRow(tip)
  if rowID and id and rowID~=id then return end
  id=id or rowID
 end
 if not id then
  if number(data.id) and data.id>0 and not craftSpell then id=data.id
  else id=shown or data.id end
 end
 if not number(id) and TooltipUtil and TooltipUtil.GetDisplayedItem then
  local ok,_,shownLink,shownID=pcall(TooltipUtil.GetDisplayedItem,tip)
  if not ok or not readable(shownLink) or not readable(shownID) then return end
  id=number(shownID) and shownID or itemID(shownLink)
  sourceLink=shownLink
 end
 if not number(id) or id<=0 then return end
 if itemID(sourceLink)==id then link=sourceLink
 elseif shown~=id then link=nil end
 -- Embedded product text (binding, vendor value and creator) belongs
 -- only to that product. Never copy it into the pattern's appraisal.
 local same=(not shown or shown==id) and (not number(data.id) or data.id<=0 or data.id==id)
 return id,link,same and data or {},rowID==id and price or nil,craftSpell,sourceBag
end

local function bagFields(item,info)
 if number(info.stackCount) and info.stackCount>=1 then item.count=math.floor(info.stackCount) end
 if not readable(info.isBound) or info.isBound then item.blockAH=true
 elseif info.isBound==false then item.uncertainBinding=false end
 if not readable(info.hasNoValue) then item.hasNoValue=true;item.sell=nil
 elseif info.hasNoValue then item.hasNoValue=true;item.sell=0 end
end

-- Inspect the exact instance. A BoE link alone cannot tell whether this copy
-- has already been worn. Avoid using another copy of the same ID in a bag.
local function checkLocation(item,guid)
 if not (C_Item and readable(guid) and type(guid)=='string' and guid~='') then return end
 local loc=query(C_Item.GetItemLocation,guid)
 if not loc or (C_Item.DoesItemExist and not query(C_Item.DoesItemExist,loc)) then
  item.uncertainBinding=true
  return
 end
 local bound=query(C_Item.IsBound,loc)
 if bound or query(C_Item.IsBoundToAccountUntilEquip,loc) then item.blockAH=true end
 if bound==nil then item.uncertainBinding=true end
 if query(loc.IsEquipmentSlot,loc) then
  if item.bindType==2 then item.blockAH=true end
 elseif query(loc.IsBagAndSlot,loc) and C_Container and C_Container.GetContainerItemInfo then
  local bag,slot=loc:GetBagAndSlot()
  if not number(bag) or not number(slot) then return end
  local info=query(C_Container.GetContainerItemInfo,bag,slot)
  if usable(info) and readable(info.itemID) and info.itemID==item.itemID then
   bagFields(item,info)
  end
 end
end

local function checkLines(item,lines)
 if not usable(lines) then return end
 local binding=Enum.TooltipDataLineType and Enum.TooltipDataLineType.ItemBinding or 20
 local kinds=Enum.TooltipDataItemBinding or {}
 for _,line in ipairs(lines) do
  if usable(line) then
   if readable(line.type) and line.type==binding then
    local kind=line.bonding
    if not readable(kind) then item.blockAH=true
    elseif kind==(kinds.Quest or 0) then item.isQuestItem=true
    elseif kind==(kinds.BindOnEquip or 7) or kind==(kinds.BindOnUse or 8) then
     item.uncertainBinding=false
    elseif kind~=nil then item.blockAH=true end
   end
   local s=line.leftText
   if readable(s) and type(s)=='string' and s~='' then
    if s==ITEM_SOULBOUND or s==ITEM_ACCOUNTBOUND or s==ITEM_BNETACCOUNTBOUND
     or s==ITEM_BIND_ON_PICKUP then item.blockAH=true end
    if s==ITEM_BIND_QUEST then item.isQuestItem=true end
    if creatorLine(s) then item.made=true end
    if s==ITEM_CONJURED then item.conjured=true end
    if s==ITEM_DISENCHANT_ANY_SKILL then item.canDE=true end
    if s==ITEM_DISENCHANT_NOT_DISENCHANTABLE or s=='Cannot be disenchanted' then item.canDE=false end
    if s==ITEM_NO_VALUE then item.hasNoValue=true;item.sell=0 end
   end
  end
 end
end

local function inspect(data,id,link,sourceBag)
 if link and itemID(link)~=id then link=nil end
 local info=C_Item and C_Item.GetItemInfo or GetItemInfo
 if not info then return end
 local ok,name,fullLink,quality,level,required,_,_,maxStack,slot,_,sell,class,sub,bind=pcall(info,link or id)
 if not ok or not readable(name) or not name then return end
 if not (number(quality) and number(class) and readable(sub) and readable(slot) and readable(bind)
  and readable(level) and readable(required) and readable(sell)) then return end
 if itemID(fullLink) and itemID(fullLink)~=id then return end
 if not link and itemID(fullLink)==id then link=fullLink end
 local item={itemID=id,link=link,quality=quality,itemLevel=level,requiredLevel=required,
  maxStack=number(maxStack) and maxStack or nil,classID=class,subClassID=sub,equipLoc=slot,bindType=bind,sell=sell,
  hasNoValue=not number(sell) or sell<=0,isQuestItem=bind==4,blockAH=bind~=0 and bind~=2 and bind~=3}
 if sourceBag then bagFields(item,sourceBag) else checkLocation(item,data.guid) end
 -- A recipe can show the finished item's binding. The recipe's own
 -- binding comes from GetItemInfo and the exact copy in the bag.
 if class~=9 then checkLines(item,data.lines) end
 if not item.blockAH and C_Item and query(C_Item.IsItemBindToAccountUntilEquip,link or id) then
  item.blockAH=true
 end
 if item.uncertainBinding and bind~=0 then item.blockAH=true end
 return item
end

-- Quotes below are per unit. A bag scan shares its price caches across
-- changed stacks. Tooltip-only quotes ask the client for material data.
local function materialVendor(id)
 local get=C_Item and C_Item.GetItemInfo or GetItemInfo
 if type(get)~='function' then return end
 local ok,_,_,_,_,_,_,_,_,_,_,sell=pcall(get,id)
 if ok and number(sell) and sell>=0 then return sell end
 query(C_Item and C_Item.RequestLoadItemDataByID,id)
end

local function quote(item,lookup,count,fees,vendorPrice)
 if item.isQuestItem or item.conjured then return nil,'Keep' end
 local vendor=not item.hasNoValue and number(item.sell) and item.sell>0 and item.sell or nil
 local excluded=not item.blockAH and not fees.allowCrafted and
  (item.excluded or (item.quality==2 and (item.classID==2 or item.classID==4) and
   (item.made or craftedEquipment[item.itemID])))
 local auction,cut,deposit
 if not item.blockAH and (not excluded or item.detail) then
  local price=item.listing
  if not price then price,item.priceSource=lookup(item.itemID,item.link) end
  if number(price) and price>0 then item.gross=price end
  auction,cut,deposit=addon.NetAuctionValue(price,item.sell,count,fees,item.maxStack)
 end
 local function material(id,units)
  local price,source=lookup(id)
  if source=='AH browse' then item.browseDE=true end
  if not number(price) or price<=0 then return end
  local sell
  if fees.losses>0 then
   sell=vendorPrice(id)
   if not number(sell) or sell<0 then return end
  end
  -- A fractional mean yield is interpolated between adjacent whole lots.
  -- Never tax the source gear or subtract a cut from the weighted EV again.
  local low=math.floor(units)
  local net=addon.NetAuctionValue(price,sell,low,fees)
  if not net then return end
  if units>low then
   local high=addon.NetAuctionValue(price,sell,low+1,fees)
   if not high then return end
   net=net+(high-net)*(units-low)
  end
  return math.max(0,net/units)
 end
 local de,reason=addon.EstimateDisenchant(item,material)
 local value,route=vendor,'Vendor'
 if not excluded and auction and auction>(value or 0)*count then value,route=auction/count,'Auction house' end
 if number(de) and de>(value or 0) then value,route=de,'Disenchant' end
 local note
 if not item.blockAH and not excluded and not auction then note='AH price missing' end
 if reason=='unpriced' or reason=='unknown' then
  note=note and 'AH and DE unpriced' or 'DE estimate unavailable'
 end
 if item.detail then
  item.detail={vendor=vendor,auction=auction,cut=cut,deposit=deposit,de=de}
 end
 item.excluded=excluded
 if not value then return nil,note or 'No resale option',note end
 return value,route,note
end

-- A removed item keeps the binding and crafting evidence of its snapshot.
function addon.BagResaleValue(id,link,tradable,noValue,lookup,count,fees,vendorPrice,excluded)
 local item=inspect({},id,link)
 if not item then return nil,true end
 item.blockAH=item.blockAH or not tradable
 if noValue then item.hasNoValue=true;item.sell=0 end
 item.excluded=excluded
 if item.link and (item.classID==2 or item.classID==4) then
  local data=query(C_TooltipInfo and C_TooltipInfo.GetHyperlink,item.link)
  if usable(data) then checkLines(item,data.lines) end
 end
 local value,_,note=quote(item,lookup,count or 1,fees or addon.AuctionFeeSettings(),vendorPrice or materialVendor)
 return value or 0,note~=nil
end

local function money(amount)
 if amount<0 then return '−'..money(-amount) end
 local n=math.floor(amount+.5)
 if n<100 then return n..'c' end
 if n<10000 then return ('%ds %02dc'):format(math.floor(n/100),n%100) end
 return ('%dg %02ds %02dc'):format(math.floor(n/10000),math.floor(n/100)%100,n%100)
end

-- Keep the normal hover short. Shift exposes the hypothetical auction
-- even for crafted greens excluded from the recommendation.
local function feeBreakdown(tip,item,fees,route)
 local d=item.detail
 if not usable(d) or not (d.auction or d.de) then return end
 local count=item.count or 1
 local function row(title,value)
  tip:AddDoubleLine(title,value,.66,.77,.87,.94,.94,.94)
 end
 if d.vendor then row('Vendor',money(d.vendor)..' ea') end
 if d.de then row('Disenchant · net average','≈ '..money(d.de)..' ea') end
 if d.auction then
  row(item.listing and 'AH listing' or item.priceSource or 'Auctionator price',money(item.gross)..' ea')
  if route~='Auction house' then
   row(item.excluded and 'AH net · excluded' or 'AH net','≈ '..money(d.auction/count)..' ea')
  end
  local lot=count>1 and (' × %d'):format(count) or ''
  row(('AH cut (%d%%)'):format(fees.cut)..lot,money(d.cut))
  if d.deposit then row(('Deposit (%dh)'):format(fees.hours)..lot,money(d.deposit)) end
  if fees.losses>0 then row('First sale net',money(item.gross-d.cut/count)..' ea') end
 end
 if tip.AddLine then
  local basis=fees.losses==0 and 'First sale' or
   ('%d failed listing%s before sale'):format(fees.losses,fees.losses==1 and '' or 's')
  tip:AddLine(('%d%% cut · %dh · %s'):format(fees.cut,fees.hours,basis),.74,.80,.87,true)
  if d.de then tip:AddLine('DE uses each material’s own fees.',.74,.80,.87,true) end
 end
end

-- A tooltip can be post-processed twice or rebuilt with the same data ID.
-- Detect our existing line on this card, never suppress a freshly cleared card.
local function alreadyAdded(tip,data,id)
 local previous=appended[tip]
 if not previous or previous.id~=id or not tip.NumLines then return false end
 local count=tip:NumLines()
 if not number(count) or count<previous.index then return false end
 local name=tip.GetName and tip:GetName()
 local label=readable(name) and name and _G[name..'TextLeft'..previous.index]
 if label and label.GetText then
  local text=query(label.GetText,label)
  return text==previous.text
 end
 return previous.data==data
end

local function append(tip,data)
 if not addon.OptionEnabled('itemAdvice') or not tip or not tip.AddDoubleLine or not usable(data) then return end
 if tip.IsForbidden and tip:IsForbidden() then return end
 if tip.IsObjectType and not tip:IsObjectType('GameTooltip') then return end
 if not readable(data.id) or not readable(data.hyperlink) or not readable(data.guid) then return end
 local ok,id,link,context,listing,craftSpell,sourceBag=pcall(resolveItem,tip,data)
 if not ok or not id or alreadyAdded(tip,data,id) then return end
 local item=inspect(context,id,link,sourceBag)
 local value,route,note,fees
 if item then
  fees=addon.AuctionFeeSettings()
  item.listing=listing
  item.detail=query(IsShiftKeyDown)==true
  value,route,note=quote(item,addon.GetMarketPrice or addon.GetAuctionatorPrice,item.count or 1,fees,materialVendor)
 else
  route='Item data pending'
  if C_Item then query(C_Item.RequestLoadItemDataByID,id) end
 end
 local label=route=='Auction house' and 'AH net' or route
 if item and (route=='Auction house' and item.priceSource=='AH browse'
  or route=='Disenchant' and item.browseDE) then label=label..' · browse' end
 if item and item.classID==9 and value then label='Recipe '..label end
 local left='Dak  ·  '..label
 local right=value and ((route=='Vendor' and '' or '≈ ')..money(value)..' ea') or ''
 local count=tip.NumLines and tip:NumLines()
 if number(count) then appended[tip]={id=id,index=count+1,text=left,data=data} end
 if value then tip:AddDoubleLine(left,right,.57,1,.7,1,.84,.37)
 else tip:AddDoubleLine(left,'',.72,.78,.84,.72,.78,.84) end
 if value and note and tip.AddLine then tip:AddLine('Best known  ·  '..note,.86,.78,.60,true) end
 if item and item.excluded and tip.AddLine then
  tip:AddLine('Crafted green · AH excluded',.86,.78,.60,true)
 end
 if item and item.detail then feeBreakdown(tip,item,fees,route) end
 if item and addon.AppendCraftCost and addon.OptionEnabled('itemAdviceCraftCost') and
  (item.classID==9 or craftSpell) then
  addon.AppendCraftCost(tip,item,craftSpell,money)
 end
end

function addon.InitializeItemAdvice()
 if registered or not addon.OptionEnabled('itemAdvice') then return end
 if addon.InitializeBrowsePrices then addon.InitializeBrowsePrices() end
 if addon.InitializeMerchantPrices then addon.InitializeMerchantPrices() end
 local kind=Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item
 if not kind or not TooltipDataProcessor or not TooltipDataProcessor.AddTooltipPostCall then return end
 TooltipDataProcessor.AddTooltipPostCall(kind,append)
 registered=true
end
