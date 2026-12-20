local addonName, addon = ...

local white = 'Interface\\Buttons\\WHITE8X8'
local panel, handles, driver, receipts
local tracking = false
local trackBags, trackRate, editing = false, false, false
local rateTicker, bagTimer
local subscriptions=setmetatable({}, {__mode='k'})
local awaitingItems = {}
local openingStock, startedAt, startingCash, stockSample
local bagEvents = {
 'BAG_UPDATE_DELAYED', 'GET_ITEM_INFO_RECEIVED', 'ITEM_DATA_LOAD_RESULT', 'ITEM_CHANGED',
 'AUCTION_HOUSE_CLOSED', 'ADDON_LOADED',
}

local function readable(value)
 return not (issecretvalue and issecretvalue(value))
end

local function numeric(value)
 return readable(value) and type(value)=='number' and value==value and math.abs(value)<math.huge
end

local function option(key, fallback)
 local value=addon.OptionValue and addon.OptionValue(key)
 if value==nil then return fallback end
 return value
end

local function coins(amount)
 if not numeric(amount) then return '—' end
 local absolute=math.floor(math.abs(amount)+.5)
 if GetCoinTextureString then return GetCoinTextureString(absolute, 11) end
 return ('%dg %02ds %02dc'):format(math.floor(absolute/10000),math.floor(absolute/100)%100,absolute%100)
end

local function signedCoins(amount)
 local sign=math.abs(amount)<.5 and '' or amount<0 and '−' or '+'
 return sign..coins(amount)
end

local function updateMoney()
 panel.cash:SetText(coins(GetMoney()))
end

-- Copper per second × 36 gives silver per hour. Round before choosing
-- the sign so a tiny loss never reads as −0.00g.
local function showRate(row,change,elapsed,estimate)
 if not numeric(change) or not elapsed or elapsed<5 then
  row:SetText('—')
  row:SetTextColor(.7,.75,.8)
  return
 end
 local silver=math.floor(math.abs(change)*36/elapsed+.5)
 local sign=silver==0 and '' or change<0 and '−' or '+'
 row:SetText(('%s%s%d.%02dg'):format(estimate and '≈ ' or '',sign,math.floor(silver/100),silver%100))
 if change<0 and silver>0 then row:SetTextColor(1,.54,.47)
 elseif estimate then row:SetTextColor(1,.84,.37)
 else row:SetTextColor(1,1,1) end
end

local function updateSession()
 if not trackRate then return end
 local sample=stockSample
 local elapsed=startedAt and GetTime()-startedAt
 local cash=sample and sample.cash
 if not sample and startingCash then
  local money=GetMoney()
  if numeric(money) then cash=money-startingCash end
 end
 showRate(panel.coinRate,cash,elapsed,false)
 showRate(panel.combined,sample and sample.total,elapsed,true)
 local prefix=sample and sample.vendorIncomplete and '≈ ' or ''
 panel.session:SetText(sample and (prefix..signedCoins(sample.net)) or '—')
 panel.rate:SetText(sample and elapsed>=5 and (prefix..signedCoins(sample.net*3600/elapsed)) or '—')
 panel.itemChange:SetText(sample and ('≈ '..signedCoins(sample.items)) or '—')
 panel.rateNote:SetText(not sample and 'Waiting for bag and coin data.'
  or sample.unpriced>0 and 'Best available · some prices missing'
  or sample.feeNote or 'Best of vendor, net AH or DE')
end

-- Keep all access to the optional addon here, including its merchant cache.
-- Some versions provide fields via a metatable before their DB is ready.
local function index(object,key) return object[key] end
local function record(object)
 return readable(object) and type(object)=='table' and not (issecrettable and issecrettable(object))
end
local function field(object,key)
 if not record(object) then return end
 local ok,value=pcall(index,object,key)
 if ok and readable(value) then return value end
end

local function auctionAPI()
 local api=field(field(Auctionator,'API'),'v1')
 if record(api) then return api end
end

local function auctionGetters(api)
 local byLink=field(api,'GetAuctionPriceByItemLink')
 local byID=field(api,'GetAuctionPriceByItemID')
 return type(byLink)=='function' and byLink or nil,type(byID)=='function' and byID or nil
end

local function unitPrice(getter,key)
 if type(getter)~='function' then return end
 local success,price=pcall(getter,addonName,key)
 -- MAXIMUM_BID_PRICE from Blizzard_AuctionData, also before the AH loads.
 if success and numeric(price) and price>0 and price<=99999999999 then return price end
end

local function ordinaryLink(link)
 if not link then return true end
 local suffix=link:match('item:%d+:[^:|]*:[^:|]*:[^:|]*:[^:|]*:[^:|]*:([^:|]*)')
  or link:match('item:%d+:[^:|]*:([^:|]*)') -- older links omit the four gem fields
 return not suffix or suffix=='' or tonumber(suffix)==0
end

local function auctionPrice(id,link,byLink,byID)
 if not (byLink or byID) then return end
 if link then
  local price=unitPrice(byLink,link)
  if price then return price end
  -- An ID-only provider cannot appraise a random suffix. Never let the
  -- base item's price silently replace a missing exact quote.
  if not ordinaryLink(link) then return end
 end
 return unitPrice(byID,id)
end

-- Tooltips work with the tracker disabled and pick up late addon loads.
function addon.GetAuctionatorPrice(id,link)
 return auctionPrice(id,link,auctionGetters(auctionAPI()))
end

function addon.GetAuctionatorVendorPrice(id)
 return unitPrice(field(auctionAPI(),'GetVendorPriceByItemID'),id)
end

function addon.GetAuctionatorDuration()
 if auctionAPI() then return field(AUCTIONATOR_CONFIG,'auction_duration') end
end

-- Keep only completed, already available browse results. Never send a query,
-- request another page, persist a price or carry quotes into another visit.
local observer,visit,pendingBrowse,observations,expiry
local lifetime,limit=3600,512
local function clearBrowse()
 if expiry then expiry:Cancel();expiry=nil end
 if observations then observations=nil;addon.RepriceGoldTracker() end
end

local function selectedCut()
 return option('itemAdviceCut',5)==15 and 15 or 5
end

-- A cached commodity distinguishes the two deposit schedules without
-- guessing from a localized auctioneer name or the player's current zone.
-- At duration index 2 (8h), one unit costs 20% or 100% of vendor value.
local function marketCut(id)
 local _,_,_,_,_,_,_,_,_,_,sell=C_Item.GetItemInfo(id)
 if not numeric(sell) or sell<5 then return end
 local deposit=C_AuctionHouse.CalculateCommodityDeposit(id,2,1)
 if not numeric(deposit) then return end
 if deposit==math.floor(sell/5) then return 5 end
 if deposit==sell then return 15 end
end

local function zeroOrAbsent(n)
 return readable(n) and (n==nil or n==0)
end

local function collectBrowse()
 local ah=C_AuctionHouse
 if not visit or not ah or not C_Item or not C_Item.IsItemDataCachedByID then return end
 local full=ah.HasFullBrowseResults()
 if not readable(full) or full~=true then return end
 local rows=ah.GetBrowseResults()
 if not record(rows) or #rows==0 or #rows>limit then return end
 local batch,cut,probes={},visit.cut,0
 for _,row in ipairs(rows) do
  local key=record(row) and row.itemKey
  local id=record(key) and key.itemID
  if numeric(id) and id>0 and id==math.floor(id) then
   local price=false
   if batch[id]==nil and zeroOrAbsent(key.itemSuffix) and zeroOrAbsent(key.itemLevel)
    and zeroOrAbsent(key.battlePetSpeciesID) and numeric(row.totalQuantity) and row.totalQuantity>0
    and numeric(row.minPrice) and row.minPrice>0 and row.minPrice<=99999999999 then
    local cached=C_Item.IsItemDataCachedByID(id)
    local info=readable(cached) and cached==true and ah.GetItemKeyInfo(key)
    if record(info) and readable(info.itemID) and info.itemID==id
     and readable(info.isEquipment) and info.isEquipment==false
     and readable(info.isPet) and info.isPet==false then
     price=row.minPrice
     if not cut and probes<12 and readable(info.isCommodity) and info.isCommodity==true then
      probes=probes+1
      cut=marketCut(id)
     end
    end
   end
   -- Multiple variants sharing an ID cannot be represented by a single quote.
   batch[id]=price
  end
 end
 if not cut then return end
 visit.cut=cut
 if cut==selectedCut() then return batch,cut end
end

local function consumeBrowse()
 pendingBrowse=nil
 local ok,batch,cut=pcall(collectBrowse)
 if not ok or not batch then return end
 if not observations then
  observations={cut=cut,expires=GetTime()+lifetime,prices={},size=0}
  expiry=C_Timer.NewTimer(lifetime,clearBrowse)
 end
 local changed=false
 for id,price in pairs(batch) do
  local old=observations.prices[id]
  if old and not price then
   observations.prices[id]=nil
   observations.size=observations.size-1
   changed=true
  elseif price and price~=old and (old or observations.size<limit) then
   if not old then observations.size=observations.size+1 end
   observations.prices[id]=price
   changed=true
  end
 end
 if changed then addon.RepriceGoldTracker() end
end

function addon.InitializeBrowsePrices()
 if observer or not (CreateFrame and C_Timer and C_Timer.NewTimer and C_AuctionHouse) then return end
 observer=CreateFrame('Frame')
 for _,event in ipairs({'AUCTION_HOUSE_SHOW','AUCTION_HOUSE_CLOSED','AUCTION_HOUSE_DISABLED',
  'AUCTION_HOUSE_BROWSE_RESULTS_UPDATED','AUCTION_HOUSE_BROWSE_RESULTS_ADDED','AUCTION_HOUSE_BROWSE_FAILURE'}) do
  pcall(observer.RegisterEvent,observer,event)
 end
 observer:SetScript('OnEvent',function(_,event)
  if event=='AUCTION_HOUSE_BROWSE_RESULTS_UPDATED' or event=='AUCTION_HOUSE_BROWSE_RESULTS_ADDED' then
   if visit and not pendingBrowse and (trackRate or trackBags or option('itemAdvice',false)) then
    pendingBrowse=C_Timer.NewTimer(.15,consumeBrowse)
   end
   return
  end
  if pendingBrowse then pendingBrowse:Cancel();pendingBrowse=nil end
  if event=='AUCTION_HOUSE_BROWSE_FAILURE' then return end
  visit=nil
  if event~='AUCTION_HOUSE_CLOSED' then clearBrowse() end
  if event=='AUCTION_HOUSE_SHOW' then visit={} end
 end)
end

function addon.GetBrowsePrice(id,link)
 if observations and observations.cut==selectedCut() and GetTime()<observations.expires
  and observations.prices[id] and ordinaryLink(link) then return observations.prices[id] end
end

function addon.GetMarketPrice(id,link)
 local observed=addon.GetBrowsePrice(id,link)
 if observed then return observed,'AH browse' end
 return addon.GetAuctionatorPrice(id,link)
end

function addon.GetPriceStatus()
 local link,id=auctionGetters(auctionAPI())
 local count=observations and observations.cut==selectedCut() and GetTime()<observations.expires and observations.size or 0
 return ((link or id) and 'Auctionator API available' or 'Auctionator unavailable')..'  |  Browse quotes '..count
end

local function auctionable(item, bag, slot)
 -- Binding is part of the stock key. Unknown binding cannot be treated as
 -- a change from tradeable to bound, or the same stack loses its AH value.
 if not readable(item.isBound) then return nil end
 if item.isBound~=false then return false end
 if C_Item and C_Item.IsBoundToAccountUntilEquip and ItemLocation then
  local accountBound=C_Item.IsBoundToAccountUntilEquip(ItemLocation:CreateFromBagAndSlot(bag,slot))
  if not readable(accountBound) then return nil end
  if accountBound then return false end
 end
 return true
end

local function addStock(snapshot,id,link,count,tradable,noValue,excluded)
 local identity=link and link:match('|H(item:[^|]+)|h') or link or ('id:'..id)
 local key=(tradable and 'auction:' or 'vendor:')..identity
 local existing=snapshot[key]
 -- A pricing preference must never change the identity of opening stock.
 -- Retain the maker check for items that later leave the bags.
 if existing then
  existing.count=existing.count+count
  existing.excluded=existing.excluded or excluded
 else snapshot[key]={id=id,link=link,count=count,tradable=tradable,noValue=noValue,excluded=excluded} end
end

local function countByIdentity(snapshot,unlinked)
 if not next(unlinked) then return snapshot end
 local normalized={}
 for _,entry in pairs(snapshot) do
  local link=not unlinked[entry.id] and entry.link or nil
  addStock(normalized,entry.id,link,entry.count,entry.tradable,entry.noValue,entry.excluded)
 end
 return normalized
end

local function stockDelta(opening,current,cashChange,vendorPrice,resalePrice)
 -- A late item link must not look like one item was lost and a different
 -- one gained. Group an affected item ID only when one snapshot lacks a link.
 local unlinked={}
 for _,snapshot in ipairs({opening,current}) do
  for _,entry in pairs(snapshot) do if not entry.link then unlinked[entry.id]=true end end
 end
 local before,after=countByIdentity(opening,unlinked),countByIdentity(current,unlinked)
 local change,unpriced,vendorChange,vendorIncomplete=0,0,0,false
 local function addDifference(entry,difference)
  if difference==0 then return end
  local sell=vendorPrice(entry.id,entry.link,entry.noValue)
  if resalePrice then
   -- Only the changed quantity incurs hypothetical posting costs. The
   -- signed delta below removes an item once it converts to actual cash.
   local price,partial=resalePrice(entry,math.abs(difference))
   if partial then unpriced=unpriced+1 end
   change=change+(price or sell or 0)*difference
  end
  vendorChange=vendorChange+(sell or 0)*difference
  vendorIncomplete=vendorIncomplete or sell==false
 end
 for key,entry in pairs(after) do
  local prior=before[key]
  local difference=entry.count-(prior and prior.count or 0)
  addDifference(difference<0 and prior or entry,difference)
 end
 for key,entry in pairs(before) do if not after[key] then addDifference(entry,-entry.count) end end
 return {cash=cashChange,vendor=vendorChange,net=cashChange+vendorChange,vendorIncomplete=vendorIncomplete,
  items=change,total=cashChange+change,unpriced=unpriced}
end

local function waitForReadableData()
 driver:RegisterEvent('PLAYER_REGEN_ENABLED')
 driver:RegisterEvent('ADDON_RESTRICTION_STATE_CHANGED')
 stockSample=nil
 if receipts then receipts.Sample(nil) end
end

local function stockValue(current,vendorPrice,resalePrice,fees,hasMarket)
 local money=GetMoney()
 if not numeric(money) then
  panel.cash:SetText('—')
  return waitForReadableData()
 end
 driver:UnregisterEvent('PLAYER_REGEN_ENABLED')
 driver:UnregisterEvent('ADDON_RESTRICTION_STATE_CHANGED')
 panel.cash:SetText(coins(money))
 if not openingStock then
  openingStock,startedAt,startingCash=current,GetTime(),money
 end
 stockSample=stockDelta(openingStock,current,money-startingCash,vendorPrice,resalePrice)
 if not hasMarket then
  stockSample.feeNote='Vendor values only · AH prices missing'
 elseif fees then
  stockSample.feeNote=('%d%% cut · %dh · %d lost deposit%s'):format(
   fees.cut,fees.hours,fees.losses,fees.losses==1 and '' or 's')
 end
 if receipts then receipts.Sample(current,money,vendorPrice) end
end

-- Never turn an unreadable occupied slot into a sale or an opening balance.
-- Preserve the baseline and retry on the next inventory update or combat end.
local function incompleteInventory()
 waitForReadableData()
 panel.vendor:SetText('—')
 panel.auction:SetText('—')
 panel.coverage:SetText('Waiting for bag data')
 updateSession()
end

local function scanBags()
 if not tracking then return end
 if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then
  panel.vendor:SetText('—')
  panel.auction:SetText('—')
  panel.coverage:SetText('Bag data unavailable')
  if receipts then receipts.Sample(nil) end
  stockSample=nil
  updateSession()
  return
 end

 local backpack=Enum and Enum.BagIndex and Enum.BagIndex.Backpack or 0
 local backpackSlots=C_Container.GetContainerNumSlots(backpack)
 if not numeric(backpackSlots) or backpackSlots<1 then return incompleteInventory() end
 local missingPrices={}
 local api=(trackBags or trackRate) and auctionAPI()
 local byLink,byID=auctionGetters(api)
 local hasBrowse=observations and observations.cut==selectedCut() and GetTime()<observations.expires and observations.size>0
 local hasMarket=byLink or byID or hasBrowse
 local usedBrowse=false
 local fees=(trackBags or trackRate) and addon.AuctionFeeSettings and addon.AuctionFeeSettings()
 local getItemInfo=C_Item and C_Item.GetItemInfo or GetItemInfo
 local vendor,market,priced,eligible,skipped,unknownVendor=0,0,0,0,0,0
 local prices,itemData={},{}
 local stock={}
 local function rawPrice(id,link)
  if not hasMarket then return end
  local key=link or id
  if prices[key]==nil then
   local observed=hasBrowse and addon.GetBrowsePrice(id,link)
   if observed then usedBrowse=true end
   prices[key]=observed or auctionPrice(id,link,byLink,byID) or false
  end
  return prices[key] or nil
 end
 local function metadata(id,link)
  local itemKey=link or id
  local data=itemData[itemKey]
  if data then return data end
  data={sell=false}
  itemData[itemKey]=data
  if getItemInfo then
   local ok,_,_,quality,_,_,_,_,limit,_,_,sell,classID=pcall(getItemInfo,itemKey)
   if ok then
    if numeric(sell) and sell>=0 then data.sell=sell end
    if numeric(quality) then data.quality=quality end
    if numeric(classID) then data.classID=classID end
    if numeric(limit) and limit>0 then data.maxStack=limit end
   end
  end
  return data
 end
 local function vendorPrice(id,link,noValue)
  if noValue then return 0 end
  local sell=metadata(id,link).sell
  if sell==false then missingPrices[id]=true end
  return sell
 end
 -- Compare routes only for changed quantities, never for every item on
 -- the rate ticker. Dungeon receipts still use the vendor callback alone.
 local function resalePrice(entry,quantity)
  local best,partial=addon.BagResaleValue(entry.id,entry.link,entry.tradable,entry.noValue,
   rawPrice,quantity,fees,vendorPrice,entry.excluded and not (fees and fees.allowCrafted))
  if best==nil then missingPrices[entry.id]=true end
  return best,partial
 end
 for bag=backpack,NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
  local slots=bag==backpack and backpackSlots or C_Container.GetContainerNumSlots(bag)
  if not numeric(slots) or slots<0 then return incompleteInventory() end
  for slot=1,slots do
   local item=C_Container.GetContainerItemInfo(bag,slot)
   if not readable(item) or (item and issecrettable and issecrettable(item)) then return incompleteInventory() end
   if item then
    if not numeric(item.itemID) or item.itemID<=0 or not numeric(item.stackCount) or item.stackCount<=0 then
     return incompleteInventory()
    end
    local id,count=item.itemID,item.stackCount
    local tradable=auctionable(item,bag,slot)
    if tradable==nil or not readable(item.hasNoValue) or not readable(item.hyperlink) then
     return incompleteInventory()
    end
    local link=type(item.hyperlink)=='string' and item.hyperlink~='' and item.hyperlink or nil
    -- A recipe's preview link can refer to the product. The bag ID is
    -- authoritative for metadata, pricing and the opening inventory key.
    if link and tonumber(link:match('item:(%d+)') or '')~=id then link=nil end
    local noValue=item.hasNoValue==true
    local quality=numeric(item.quality) and item.quality or nil
    local checkCrafted=tradable and fees and not fees.allowCrafted and addon.CraftedGearExcluded
    local data=(trackBags or (checkCrafted and (not quality or quality==2))) and metadata(id,link)
    local excluded=false
    if data and checkCrafted then
     quality=data.quality or quality
     if (not quality or quality==2) and (not data.classID or data.classID==2 or data.classID==4) then
      -- A known recipe ID can still be recognized before item data arrives.
      excluded=addon.CraftedGearExcluded(id,quality,data.classID,fees,link,bag,slot)
      if not quality or not data.classID then missingPrices[id]=true end
     end
    end
    if trackBags then
     local sell=vendorPrice(id,link,noValue)
     if sell then
      vendor=vendor+sell*count
     else
      unknownVendor=unknownVendor+1
     end
     if tradable then
      eligible=eligible+1
      if excluded then
       skipped=skipped+1
      else
       local price=rawPrice(id,link)
       local net=price and fees and addon.NetAuctionValue(price,sell,count,fees,data.maxStack)
       if net and net>0 then market=market+net; priced=priced+1
       elseif net then skipped=skipped+1 end
      end
     end
    end
    addStock(stock,id,link,count,tradable,noValue,excluded)
   end
  end
 end

 stockValue(stock,vendorPrice,trackRate and addon.BagResaleValue and resalePrice,fees,hasMarket)
 if trackBags then
  panel.vendor:SetText((unknownVendor>0 and '≈ ' or '')..coins(vendor))
  local missing=eligible-priced-skipped
  panel.auction:SetText(hasMarket and (priced>0 or missing==0) and coins(market) or '—')
  local coverage=hasMarket and ('AH %d/%d'):format(priced,eligible) or 'Auctionator unavailable'
  if usedBrowse then coverage=coverage..' · browse' end
  if hasMarket and missing>0 then coverage=coverage..(' · %d missing'):format(missing) end
  if skipped>0 then coverage=coverage..(' · %d skipped'):format(skipped) end
  if unknownVendor>0 then coverage=coverage..(' · %d vendor unknown'):format(unknownVendor) end
  panel.coverage:SetText(coverage)
 end
 if usedBrowse and not trackBags and stockSample then stockSample.feeNote='Includes recent AH browse prices' end
 updateSession()

 local previous=awaitingItems
 awaitingItems=missingPrices
 if C_Item and C_Item.RequestLoadItemDataByID then
  for id in pairs(awaitingItems) do
   if not previous[id] then C_Item.RequestLoadItemDataByID(id) end
  end
 end
end

local function cancelBagScan()
 if bagTimer then bagTimer:Cancel(); bagTimer=nil end
end

local watchAuctionator
local function queueBagScan()
 if not tracking or bagTimer then return end
 bagTimer=C_Timer.NewTimer(.2,function()
  -- Auctionator may finish creating its API after ADDON_LOADED.
  watchAuctionator()
  bagTimer=nil
  scanBags()
 end)
end

watchAuctionator=function(retry)
 if not (trackBags or trackRate) then return end
 local api=auctionAPI()
 if not api or subscriptions[api]==true then return end
 local register=field(api,'RegisterForDBUpdate')
 -- A failed subscription must not throw on every subsequent bag update.
 -- Retry at world entry, when the API is replaced, or when a method appears.
 if type(register)~='function' or (not retry and subscriptions[api]==register) then return end
 local ok,result=pcall(register,addonName,queueBagScan)
 subscriptions[api]=ok and readable(result) and result~=false or register
end

local function onEvent(_,event,name,success)
 if event=='PLAYER_MONEY' then
  updateMoney()
  -- Publish cash and inventory changes in one sample when a sale updates both.
  queueBagScan()
 elseif event=='DISPLAY_SIZE_CHANGED' or event=='UI_SCALE_CHANGED' then
  addon.RefreshGoldTracker()
 elseif event=='PLAYER_ENTERING_WORLD' then
  updateMoney()
  watchAuctionator(true)
  queueBagScan()
 elseif event=='ADDON_LOADED' then
  if (trackBags or trackRate) and name=='Auctionator' then queueBagScan() end
 elseif event=='GET_ITEM_INFO_RECEIVED' or event=='ITEM_DATA_LOAD_RESULT' then
  if success and awaitingItems[name] then queueBagScan() end
 else
  queueBagScan()
 end
end

local function font(parent,size,template)
 if addon.NewUIFontString then return addon.NewUIFontString(parent,'OVERLAY',template,size) end
 return parent:CreateFontString(nil,'OVERLAY',template)
end

local function addRow(title,key,headline)
 local label=font(panel,headline and 13 or 12,'GameFontHighlightSmall')
 label:SetText(title)
 label:SetJustifyH('LEFT')
 label:SetWordWrap(false)
 local text=font(panel,headline and 14 or 12,'GameFontHighlightSmall')
 text:SetJustifyH('RIGHT')
 text:SetWordWrap(false)
 panel[key]=text
 panel.rows[#panel.rows+1]={label=label,value=text,key=key}
end

local function dimensions(width,height,x,y)
 local screenW,screenH=UIParent:GetSize()
 local rows=1+(trackRate and 5 or 0)+(trackBags and 2 or 0)
 local footer=7+(trackRate and 19 or 0)+(trackBags and 22 or 0)
 if receipts and receipts.enabled then footer=footer+25 end
 local minHeight=30+rows*15+footer
 width=math.max(math.min(233,screenW-12),math.min(width or 276,screenW-12))
 height=math.max(math.min(minHeight,screenH-12),math.min(height or minHeight+rows*3,screenH-12))
 x=math.max(6-screenW/2,math.min(screenW/2-width-6,x or .13*screenW))
 y=math.max(6-screenH/2+height,math.min(screenH/2-6,y or .27*screenH))
 return width,height,x,y,rows,footer
end

local function applyLayout()
 local geometry=DakUnitFramesDB and DakUnitFramesDB.goldTrackerLayout or {}
 local width,height,x,y,rows,footer=dimensions(geometry.width,geometry.height,geometry.x,geometry.y)
 local showDetails=editing or option('goldTrackerShowDetails',false)
 if not showDetails then
  -- Clamp the anchor for the full panel so expanding it keeps the same top edge.
  rows=trackRate and 2 or 1
  footer=7
  height=math.min(height,30+rows*19+footer)
 end
 panel:ClearAllPoints()
 panel:SetPoint('TOPLEFT',UIParent,'CENTER',x,y)
 panel:SetSize(width,height)

 panel.title:SetText(trackRate and 'GPH' or 'Gold')
 local visible={coinRate=trackRate,combined=trackRate,cash=showDetails or not trackRate,
  session=showDetails and trackRate,rate=showDetails and trackRate,itemChange=showDetails and trackRate,
  vendor=showDetails and trackBags,auction=showDetails and trackBags}
 local spacing=math.max(14,math.min(34,(height-30-footer)/rows))
 local offset=-29
 for _,row in ipairs(panel.rows) do
  local show=visible[row.key]
  row.label:SetShown(show)
  row.value:SetShown(show)
  if show then
   row.label:ClearAllPoints()
   row.value:ClearAllPoints()
   row.label:SetPoint('TOPLEFT',10,offset)
   row.value:SetPoint('TOPLEFT',row.label,'TOPRIGHT',6,0)
   row.value:SetPoint('TOPRIGHT',-10,offset)
   offset=offset-spacing
  end
 end
 panel.details:SetText(showDetails and 'Less' or 'Details')
 panel.details:SetShown(not editing)
 panel.reset:SetShown(showDetails)
 panel.coverage:SetShown(showDetails and trackBags)
 panel.rateNote:SetShown(showDetails and trackRate)
 local bottom=receipts and receipts.enabled and 31 or 6
 panel.coverage:ClearAllPoints()
 panel.coverage:SetPoint('BOTTOMLEFT',10,bottom)
 panel.coverage:SetPoint('BOTTOMRIGHT',-10,bottom)
 panel.rateNote:ClearAllPoints()
 if trackBags then
  panel.rateNote:SetPoint('BOTTOMLEFT',panel.coverage,'TOPLEFT',0,2)
  panel.rateNote:SetPoint('BOTTOMRIGHT',panel.coverage,'TOPRIGHT',0,2)
 else
  panel.rateNote:SetPoint('BOTTOMLEFT',10,bottom)
  panel.rateNote:SetPoint('BOTTOMRIGHT',-10,bottom)
 end
 if panel.runs then
  local show=showDetails and receipts.enabled and not editing
  panel.runs:SetShown(show)
  if not show then receipts.Close() end
 end
end

local function panelButton(width,label,onClick)
 local button=CreateFrame('Button',nil,panel,'UIPanelButtonTemplate')
 button:SetSize(width,20)
 button:SetText(label)
 if addon.SetUIFont and button.GetFontString then addon.SetUIFont(button:GetFontString(),11) end
 button:SetScript('OnClick',onClick)
 return button
end

local function createPanel()
 panel=CreateFrame('Frame','DakUIGoldTracker',UIParent,'BackdropTemplate')
 panel:SetFrameStrata('LOW')
 panel:SetBackdrop({bgFile=white,edgeFile=white,edgeSize=1})
 panel:SetBackdropBorderColor(.43,.54,.65,.95)
 panel.title=font(panel,14,'GameFontNormal')
 panel.title:SetPoint('TOPLEFT',10,-8)
 panel.details=panelButton(58,'Details',function()
  local db=DakUnitFramesDB
  if not db then return end
  db.options=db.options or {}
  db.options.goldTrackerShowDetails=not option('goldTrackerShowDetails',false)
  applyLayout()
 end)
 panel.details:SetPoint('TOPRIGHT',-8,-5)
 panel.reset=panelButton(62,'Reset rate',function() addon.ResetGoldTrackerSession() end)
 panel.reset:SetPoint('RIGHT',panel.details,'LEFT',-4,0)
 panel.rows={}
 addRow('Coin','coinRate',true)
 addRow('Coin + items','combined',true)
 addRow('On hand','cash')
 addRow('Net + vendor','session')
 addRow('GPH + vendor','rate')
 addRow('Item change','itemChange')
 addRow('Bag vendor','vendor')
 addRow('Bag AH net','auction')
 panel.coverage=font(panel,11,'GameFontDisableSmall')
 panel.coverage:SetJustifyH('LEFT')
 panel.coverage:SetWordWrap(true)
 panel.rateNote=font(panel,11,'GameFontDisableSmall')
 panel.rateNote:SetJustifyH('LEFT')
 panel.rateNote:SetWordWrap(true)
 driver=CreateFrame('Frame')
 driver:SetScript('OnEvent',onEvent)
end

local function editLayout(x,y,width,height)
 if InCombatLockdown() or not DakUnitFramesDB then return end
 local w,h,left,top=dimensions(width,height,x,y)
 DakUnitFramesDB.goldTrackerLayout={x=left,y=top,width=w,height=h}
 applyLayout()
end

function addon.ResetGoldTrackerSession()
 openingStock,startedAt,startingCash,stockSample=nil,nil,nil,nil
 if tracking then
  cancelBagScan()
  updateMoney()
  updateSession()
  scanBags()
 end
end

function addon.ResetGoldTrackerLayout()
 if InCombatLockdown() or not DakUnitFramesDB then return end
 DakUnitFramesDB.goldTrackerLayout=nil
 if panel then applyLayout() end
end

function addon.HideGoldTrackerLayout()
 local wasEditing=editing
 editing=false
 if handles then handles:Hide() end
 if panel then
  if wasEditing and panel:IsShown() then applyLayout() end
  if addon.ClearLayoutSelection then addon.ClearLayoutSelection(panel) end
 end
end

function addon.ShowGoldTrackerLayout()
 if InCombatLockdown() then return end
 local wasEditing=editing
 editing=true
 if not (panel and panel:IsShown() and addon.AttachLayoutHandles) then return end
 if not wasEditing then applyLayout() end
 if handles then handles:Show(); return end
 handles=addon.AttachLayoutHandles({
  region=panel,name='Gold tracker',page='Gold Tracker',layerKey='goldTracker',
  setPosition=function(x,y)
   local width,height=panel:GetSize()
   editLayout(x,y,width,height)
  end,
  setSize=function(width,height)
   local x,y=UIParent:GetCenter()
   editLayout(panel:GetLeft()-x,panel:GetTop()-y,width,height)
  end,
  reset=addon.ResetGoldTrackerLayout,
 })
end

function addon.RepriceGoldTracker()
 if trackRate or trackBags then queueBagScan() end
end

function addon.RefreshGoldTracker()
 local enabled=option('goldTracker',false)
 if not enabled then
  if receipts then receipts.Enable(false) end
  tracking,trackRate,trackBags=false,false,false
  awaitingItems={}
  stockSample=nil
  if rateTicker then rateTicker:Cancel(); rateTicker=nil end
  cancelBagScan()
  if driver then driver:UnregisterAllEvents() end
  if handles then handles:Hide() end
  if panel then
   panel:Hide()
   if addon.ClearLayoutSelection then addon.ClearLayoutSelection(panel) end
  end
  return
 end
 if not panel then createPanel() end
 addon.InitializeBrowsePrices()
 if addon.BindLayoutLayer then addon.BindLayoutLayer('goldTracker',panel) end

 local priorTracking,priorBags,priorRate=tracking,trackBags,trackRate
 tracking=true
 trackBags=option('goldTrackerShowBagValues',true)
 trackRate=option('goldTrackerShowRate',true)
 for _,event in ipairs({'PLAYER_MONEY','PLAYER_ENTERING_WORLD','DISPLAY_SIZE_CHANGED','UI_SCALE_CHANGED'}) do driver:RegisterEvent(event) end
 for _,event in ipairs(bagEvents) do driver:RegisterEvent(event) end

 local runs=option('goldTrackerDungeonReceipts',false) and addon.CreateDungeonReceipts~=nil
 if runs and not receipts then
  panel.runs=panelButton(190,'Dungeon runs',nil)
  panel.runs:SetPoint('BOTTOM',0,5)
  receipts=addon.CreateDungeonReceipts(panel,panel.runs,scanBags,stockDelta,signedCoins)
 end
 if receipts then receipts.Enable(runs) end
 watchAuctionator()
 if not priorTracking or trackBags and not priorBags or trackRate and not priorRate then scanBags() end
 if (trackRate or runs) and not rateTicker then
  rateTicker=C_Timer.NewTicker(5,function()
   updateSession()
   if receipts then receipts.Refresh() end
  end)
 end
 if not trackRate and not runs and rateTicker then rateTicker:Cancel(); rateTicker=nil end

 panel:SetBackdropColor(.066667,.094118,.133333,option('goldTrackerOpacity',92)/100)
 applyLayout()
 updateMoney()
 updateSession()
 if addon.ContextHidesGold and addon.ContextHidesGold() then panel:Hide() else panel:Show() end
 if editing then addon.ShowGoldTrackerLayout() end
end

function addon.InitializeGoldTracker()
 if option('goldTracker',false) then addon.RefreshGoldTracker() end
end
