local NAME, A = ...
local AH = C_AuctionHouse
local function try(f,...)
    if type(f) == "function" then
        local ok,v = pcall(f,...)
        if ok then return v end
    end
end
A.Try = try
-- The four ordinary bag slots exclude the equipped reagent bag in Forever.
-- Use the same boundary for selection, rechecks and post confirmation.
function A.LastCarriedBag()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or (Enum.BagIndex and Enum.BagIndex.ReagentBag)
        or ((NUM_BAG_SLOTS or 4) + (NUM_REAGENTBAG_SLOTS or 0))
end

-- Individual buyouts use whole silver even on copper-enabled markets.
function A.PriceTick(commodity,copper)
    if copper~=nil then return commodity and copper and 1 or 100 end
end
A.hours = {2,8,24}
A.defaults = {duration=2,discount=5,margin=10,floor=80,minGain=100,reserve=10000,strict=false}
local function valid(n,lo,hi)
    return type(n) == "number" and n >= lo and n <= hi and n == math.floor(n)
end

function A.Init()
    if type(DakAutoListDB) ~= "table" then DakAutoListDB = {} end
    A.db = DakAutoListDB
    local d = A.db
    if type(d.items) ~= "table" then d.items = {} end
    for k,v in pairs(A.defaults) do
        if d[k] == nil then d[k] = v end
    end
    if not valid(d.duration,1,3) then d.duration=2 end
end

function A.Fee()
    local npc, player = UnitFactionGroup("npc"), UnitFactionGroup("player")
    local map = C_Map and try(C_Map.GetBestMapForUnit,"player")
    -- Auctionator's history may combine markets. Keep the higher rate outside known faction houses.
    if map == 1434 or map == 1446 or map == 1452 then return 15 end
    if (player == "Alliance" or player == "Horde") and player == npc then return 5 end
    if not npc and valid(map,1453,1458) then return 5 end
    return 15
end

function A.Config()
    local c = {cut=A.cut or 15,money=GetMoney()}
    for k in pairs(A.defaults) do c[k]=A.db[k] end
    return c
end

function A.SameKey(a,b)
    return a and b and a.itemID == b.itemID and (a.itemLevel or 0) == (b.itemLevel or 0)
       and (a.itemSuffix or 0) == (b.itemSuffix or 0)
       and (a.battlePetSpeciesID or 0) == (b.battlePetSpeciesID or 0)
end

local function auctionator(r)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    local db = Auctionator and Auctionator.Database
    local epoch = Auctionator and Auctionator.Constants and Auctionator.Constants.SCAN_DAY_0
    if not api or not db or type(epoch) ~= "number" then return "Auctionator not ready" end
    local key = tostring(r.id)
    if not r.commodity then
        local keys
        local util=Auctionator.Utilities
        try(util and util.DBKeyFromLink,r.link,function(v) keys=v end)
        if not keys or not keys[1] then return "Waiting for item details" end
        key=keys[1]
        local base=try(C_Item.GetItemNameByID,r.id)
        if not base then return "Waiting for base item" end
        if r.name ~= base or (r.key.itemSuffix or 0) ~= 0 or key:sub(1,3)=="gr:" then
            -- Never value a rare suffix from the combined base-item history.
            if key:sub(1,3) ~= "gr:" or r.name == base then return "Unknown item variant" end
            r.variant=true
        end
    end
    local history = try(db.GetPriceHistory,db,key)
    local age
    r.median,r.days,r.recent,age = A.History(history,math.floor((time()-epoch)/86400))
    if r.variant then
        r.price=try(db.GetPrice,db,key)
        r.age=try(db.GetPriceAge,db,key)
    else
        r.price=try(api.GetAuctionPriceByItemLink,NAME,r.link)
        r.age=try(api.GetAuctionAgeByItemLink,NAME,r.link)
    end
    if not r.variant and key==tostring(r.id) then
        r.price=r.price or try(api.GetAuctionPriceByItemID,NAME,r.id)
        r.age=r.age or try(api.GetAuctionAgeByItemID,NAME,r.id)
    end
    if r.price and not history then return "History unavailable" end
    if age ~= r.age then return "Inconsistent scan dates" end
end

local function collect(bag,slot)
    local info=C_Container.GetContainerItemInfo(bag,slot)
    if not info or info.isBound or info.isLocked or not info.itemID then return end
    local loc=ItemLocation:CreateFromBagAndSlot(bag,slot)
    if not try(AH.IsSellItemValid,loc,false) then return end
    local link=info.hyperlink or try(C_Item.GetItemLink,loc)
    if not link then return end
    local id=info.itemID
    local name,_,quality,level,_,_,_,_,equip,icon,vendor,class,_,bind= C_Item.GetItemInfo(link)
    if not name or not quality or not id or not class or class==12 or class==17 then return end
    local kind=try(AH.GetItemCommodityStatus,loc)
    if kind~=Enum.ItemCommodityStatus.Item and kind~=Enum.ItemCommodityStatus.Commodity then return end
    local commodity=kind==Enum.ItemCommodityStatus.Commodity
    local guid=try(C_Item.GetItemGUID,loc)
    local key=commodity and try(AH.MakeItemKey,id) or try(AH.GetItemKeyFromItem,loc)
    if not key or key.itemID~=id or (key.battlePetSpeciesID or 0)~=0 then return end
    local token=commodity and ("c"..id) or ("i"..(guid or (bag..":"..slot)))
    local r={id=id,link=link,loc=loc,bag=bag,slot=slot,guid=guid,token=token,key=key,
        name=name,quality=quality,icon=icon or info.iconFileID,vendor=info.hasNoValue and 0 or vendor,
        equip=equip,level=level,bind=bind,noValue=info.hasNoValue,
        class=class,commodity=commodity,count=info.stackCount,gear=class==2 or class==4}
    local reagentBag=Enum.BagIndex and Enum.BagIndex.ReagentBag
    if bag==reagentBag or (not reagentBag and bag>(NUM_BAG_SLOTS or 4)) then
        r.reagents=info.stackCount
    end
    if not commodity and not guid then r.block="Missing item identity" end
    local enchant=tonumber(link:match("item:%d+:(%d+)"))
    if enchant and enchant>0 then r.block="Enchanted item" end
    if quality>=5 then r.block="Legendary or higher" end
    if equip=="INVTYPE_BAG" then r.gear=true end
    return r
end

-- Cache each material once per bag scan. A recheck always gets fresh prices.
local function materialPrices(c,copper)
    local seen={}
    local tick=A.PriceTick(true,copper)
    local api=Auctionator and Auctionator.API and Auctionator.API.v1
    local db=Auctionator and Auctionator.Database
    local epoch=Auctionator and Auctionator.Constants and Auctionator.Constants.SCAN_DAY_0
    return function(id,units)
        if not api or not db or type(epoch)~="number" then return end
        if seen[id]==nil then
            seen[id]=false
            local age=try(api.GetAuctionAgeByItemID,NAME,id)
            local low=try(api.GetAuctionPriceByItemID,NAME,id)
            if valid(age,0,2) and valid(low,1,100000000000) then
                local history=try(db.GetPriceHistory,db,tostring(id))
                local med,days,recent,latest=A.History(history,math.floor((time()-epoch)/86400))
                -- A spike or crash in a single material should not decide the fate of gear.
                if days>=3 and age==latest and valid(c.floor,50,100) and
                    low<=2*med and low*100>=math.max(med,recent)*c.floor then
                    seen[id]=low
                end
            end
        end
        if seen[id] then return A.MaterialNet(seen[id],tick,units,c) end
    end
end

local function disenchant(r,lookup)
    if not r.gear or r.quality<2 or r.quality>4 or r.commodity then return end
    local item={itemID=r.id,quality=r.quality,classID=r.class,equipLoc=r.equip,
        itemLevel=r.level,bindType=r.bind,sell=r.vendor,hasNoValue=r.noValue}
    local data=try(C_TooltipInfo and C_TooltipInfo.GetBagItem,r.bag,r.slot)
    for _,line in ipairs(data and data.lines or {}) do
        local s=line.leftText
        if not (issecretvalue and issecretvalue(s)) and type(s)=="string" then
            if s==ITEM_DISENCHANT_NOT_DISENCHANTABLE or s=="Cannot be disenchanted" then return end
            if s==ITEM_DISENCHANT_ANY_SKILL then item.canDE=true end
        end
    end
    local value,reason=A.EstimateDisenchant(item,lookup)
    r.de=value
    if reason=="unknown" or reason=="unpriced" then r.deUnknown=reason end
end

local function evaluate(r,c,copper,lookup)
    r.tick=A.PriceTick(r.commodity,copper)
    local opt=A.db.items[r.id] or {}
    r.keep=opt.keep or 0
    r.cost=opt.cost or 0
    if opt.ignore then r.block="Never sell" end
    if not valid(r.keep,0,99999) then r.block="Invalid keep count" end
    if not valid(r.cost,0,999999999) then r.block="Invalid unit cost" end
    if not r.commodity and r.keep~=0 then r.block="Protected item" end
    r.qty=r.commodity and math.max(0,r.count-(valid(r.keep,0,99999) and r.keep or r.count)) or 1
    local available=try(AH.GetAvailablePostCount,r.loc)
    if not available or available<r.qty then r.block=r.block or "Quantity unavailable" end
    if not r.block then
        r.block=auctionator(r)
        if opt.ignoreDE==true and r.gear then r.ignoreDE=true else disenchant(r,lookup) end
        if r.qty>0 then
            if r.commodity then r.dep=try(AH.CalculateCommodityDeposit,r.id,c.duration,r.qty)
            else r.dep=try(AH.CalculateItemDeposit,r.loc,c.duration,1) end
            if r.dep and copper==false then r.dep=math.ceil(r.dep/100)*100 end
        end
    end
    r.hold=A.Precheck(r,c)
    r.manual=not r.commodity or r.gear or r.quality>=3 or r.class==9 or
        (math.max(r.price or 0,r.median or 0)*r.qty>=250000)
end

-- Read only carried bags. A selected commodity represents all eligible copies less the keep count.
function A.Scan(onlyID)
    local list,map={},{}
    local config=A.Config()
    local copper=try(AH.SupportsCopperValues)
    for bag=0,A.LastCarriedBag() do
        for slot=1,(C_Container.GetContainerNumSlots(bag) or 0) do
            if not onlyID or C_Container.GetContainerItemID(bag,slot)==onlyID then
                local r=collect(bag,slot)
                if r then
                    local existing=map[r.token]
                    if existing and r.commodity then
                        existing.count=existing.count+r.count
                        if r.reagents then existing.reagents=(existing.reagents or 0)+r.reagents end
                    else
                        list[#list+1]=r
                        map[r.token]=r
                    end
                end
            end
        end
    end
    local lookup=materialPrices(config,copper)
    for _,r in ipairs(list) do evaluate(r,config,copper,lookup) end
    table.sort(list,function(a,b)
        if (not a.hold)~=(not b.hold) then return not a.hold end
        if a.name==b.name then return a.token<b.token end
        return a.name<b.name
    end)
    return list,map
end

function A.Recheck(r)
    local _,map=A.Scan(r.id)
    local now=map[r.token]
    if not now or not A.SameKey(now.key,r.key) or now.qty~=r.qty or now.count~=r.count
       or now.link~=r.link or now.cost~=r.cost or now.vendor~=r.vendor
       or now.guid~=r.guid or now.bag~=r.bag or now.slot~=r.slot then
        return nil,"Bags changed. Select again."
    end
    r.de,r.deUnknown,r.ignoreDE=now.de,now.deUnknown,now.ignoreDE
    r.reagents,r.dep,r.tick=now.reagents,now.dep,now.tick
    r.price,r.age,r.median,r.days,r.recent=now.price,now.age,now.median,now.days,now.recent
    r.hold=now.hold
    if now.hold then return nil,now.hold end
    return now
end
