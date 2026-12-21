-- Exercise the live inventory and queue modules in a synthetic WoW session.
-- The harness loads the addon with an empty C_AuctionHouse before running this file.
local A = ...
local AH, Q = C_AuctionHouse, A.Q
local s, total, clock = nil, 0, 100
local ore, cloth, helm = 101, 102, 103
local function link(id) return "item:"..id..":0" end
local function key(id, level, suffix)
    return {itemID=id, itemLevel=level or 0, itemSuffix=suffix or 0, battlePetSpeciesID=0}
end
local function stack(id, qty, guid)
    return {itemID=id, stackCount=qty, hyperlink=link(id), guid=guid or ("guid"..id)}
end
local function offer(id, unit, qty)
    local v = {quantity=qty or 1, containsAccountItem=false, containsOwnerItem=false,
               numOwnerItems=0, owners={"AnotherPlayer"}}
    if id==helm then
        v.itemKey=key(id,55)
        v.itemLink=link(id)
        v.buyoutAmount=unit
    else
        v.itemID=id
        v.unitPrice=unit
    end
    return v
end

Enum = {ItemCommodityStatus={Unknown=0,Item=1,Commodity=2},
        AuctionHouseSortOrder={Price=0,Buyout=4}}
NUM_BAG_SLOTS = 4
function time() return 1000 + 86400*100 end
function GetTime() return clock end
function GetMoney() return s.money end
function InCombatLockdown() return s.combat end
function UnitFactionGroup(unit)
    if unit=="player" then return "Alliance" end
    return s.npc
end
C_Map = {GetBestMapForUnit=function() return s.map end}
A.Draw = function() end
A.panel = {IsVisible=function() return s.panel end}
AuctionHouseFrame = {IsVisible=function() return s.visible end}
ItemLocation = {CreateFromBagAndSlot=function(_,bag,slot) return {bag=bag,slot=slot} end}
local function bagItem(bag,slot) return (s.bags[bag] or {})[slot] end
local function at(loc) return bagItem(loc.bag,loc.slot) end
C_Container = {
    GetContainerNumSlots=function(bag) return #(s.bags[bag] or {}) end,
    GetContainerItemInfo=bagItem,
    GetContainerItemID=function(bag,slot) return bagItem(bag,slot).itemID end
}

local function itemName(item)
    if item==helm then return "Helm" end
    if item==link(helm) then return s.helmName end
    if item==link(ore) or item==ore then return "A Ore" end
    if item==link(cloth) or item==cloth then return "B Cloth" end
end
C_Item = {
    GetItemGUID=function(loc) return at(loc).guid end,
    GetItemNameByID=itemName,
    GetItemInfo=function(item)
        local gear=item==link(helm)
        return itemName(item),item,gear and 2 or 1,55,50,"","",20,
               gear and "INVTYPE_HEAD" or "",123,100,gear and 4 or 7
    end
}
function AH.IsSellItemValid(loc,errors) return not at(loc).invalid and errors==false end
function AH.GetAvailablePostCount(loc)
    local count=0
    for _,bag in pairs(s.bags) do
        for _,v in ipairs(bag) do
            if v.itemID==at(loc).itemID and not v.isBound and not v.isLocked then
                count=count+v.stackCount
            end
        end
    end
    return s.limit or count
end
function AH.GetItemCommodityStatus(loc) return at(loc).itemID==helm and 1 or 2 end
function AH.GetItemKeyFromItem(loc) return key(at(loc).itemID,55,s.suffix) end
AH.MakeItemKey=key
function AH.GetItemKeyInfo(k) if s.cached then return {itemID=k.itemID} end end
function AH.SupportsCopperValues() return s.copper end
function AH.IsThrottledMessageSystemReady() return not s.busy end
function AH.CalculateCommodityDeposit(id,duration,qty)
    if type(id)=="number" and duration==A.db.duration and qty>0 then return s.deposit end
end
function AH.CalculateItemDeposit(loc,duration,qty)
    if at(loc).itemID==helm and duration==A.db.duration and qty==1 then return s.deposit end
end
function AH.SendSearchQuery(k,sorts,separate)
    if s.searchError then error("Synthetic search failed") end
    s.searches[#s.searches+1]={key=k,order=sorts[1].sortOrder,separate=separate}
end
local function results(k)
    local id=type(k)=="table" and k.itemID or k
    if id==helm then assert(type(k)=="table" and k.itemLevel==55)
    else assert(type(k)=="number") end
    return s.results[id]
end
local function full(k) return results(k) and s.full end
local function count(k) return #results(k) end
local function get(k,i) return results(k)[i] end
local function more(k)
    s.requested=s.requested+1
    if s.completeNow then s.full=true end
    return full(k)
end
AH.HasFullItemSearchResults,AH.HasFullCommoditySearchResults=full,full
AH.GetNumItemSearchResults,AH.GetNumCommoditySearchResults=count,count
AH.GetItemSearchResultInfo,AH.GetCommoditySearchResultInfo=get,get
AH.RequestMoreItemSearchResults,AH.RequestMoreCommoditySearchResults=more,more

-- Count attempted writes even when pcall swallows a mock error.
local function record(kind,loc,duration,qty,bid,unit)
    s.posts[#s.posts+1]={kind=kind,loc=loc,duration=duration,qty=qty,bid=bid,unit=unit}
    if not s.click then s.unauthorized=true end
    if s.inside then s.inside() end
    if s.postError then error("Synthetic post failed") end
    return s.warning
end
function AH.PostItem(loc,duration,qty,bid,buyout) return record("item",loc,duration,qty,bid,buyout) end
function AH.PostCommodity(loc,duration,qty,price) return record("commodity",loc,duration,qty,nil,price) end

local api = {}
function api.GetAuctionPriceByItemLink(caller,item)
    if caller=="DakAutoList" and itemName(item) then return s.price end
end
function api.GetAuctionAgeByItemLink(caller,item)
    if caller=="DakAutoList" and itemName(item) then return s.age end
end
function api.GetAuctionPriceByItemID(caller,id)
    if caller=="DakAutoList" and s.materials and s.materials[id] then return s.materials[id].price end
end
function api.GetAuctionAgeByItemID(caller,id)
    if caller=="DakAutoList" and s.materials and s.materials[id] then return s.materials[id].age end
end
local db = {}
function db:GetPriceHistory(k)
    s.historyKey=k
    local mat=s.materials and s.materials[tonumber(k)]
    local age,price=mat and mat.age or s.age,mat and mat.median or s.price
    local values={}
    for i=1,s.days do values[i]={rawDay=tostring(101-age-i),minSeen=price} end
    return values
end
function db:GetPrice(k) if k=="gr:103:5" then return s.price end end
function db:GetPriceAge(k) if k=="gr:103:5" then return s.age end end
local auctionator = {API={v1=api},Database=db,Constants={SCAN_DAY_0=1000},
    Utilities={DBKeyFromLink=function(item,cb)
        if item==link(helm) then cb({s.gearKey,tostring(helm)})
        else cb({item:match("item:(%d+)")}) end
    end}}

local function reset(...)
    if s then assert(not s.unauthorized,"Write outside a deliberate post click") end
    if Q.state~="idle" then A.Stop("End of test") end
    clock=clock+100
    s={money=500000,deposit=20,panel=true,visible=true,npc="Alliance",cached=true,
       copper=true,price=1000,age=0,days=4,warning=false,full=true,requested=0,
       bags={[0]={...}},results={[ore]={offer(ore,1000,8)},[cloth]={offer(cloth,1000,3)},
             [helm]={offer(helm,1000)}},searches={},posts={},helmName="Helm",gearKey=tostring(helm)}
    Auctionator=auctionator
    DakAutoListDB=nil
    A.Init()
    A.open=true
    A.cut=A.Fee()
end
local function state(expected)
    assert(Q.state==expected,("Expected %s, got %s (%s)"):format(expected,Q.state,tostring(Q.message)))
end
local function step(seconds)
    clock=clock+(seconds or 1)
    A.Step()
end
local function run(preview)
    A.rows=A.Scan()
    for _,r in ipairs(A.rows) do r.selected=true end
    A.Start(preview or false)
    step()
end
local function update(id)
    if id==helm then A.AuctionEvent("ITEM_SEARCH_RESULTS_UPDATED",key(helm,55,s.suffix))
    else A.AuctionEvent("COMMODITY_SEARCH_RESULTS_UPDATED",id or ore) end
end
local function ready()
    reset(stack(ore,5))
    run()
    state("waiting")
    update()
    state("ready")
end
local function click()
    s.click=true
    A.ClickPost()
    s.click=false
end
local function check(condition,message)
    assert(condition,message)
    total=total+1
end
local function noPosts(label) check(#s.posts==0,label) end

-- Carried stacks join across bags. Bound, locked, ineligible and bank copies stay out.
reset(stack(ore,5),stack(ore,50),stack(ore,50),stack(ore,50))
s.bags[0][2].isBound=true
s.bags[0][3].isLocked=true
s.bags[0][4].invalid=true
s.bags[1]={stack(ore,7,"more")}
s.bags[-1]={stack(ore,99)}
A.db.items[ore]={keep=2,cost=300}
run()
state("waiting")
check(#A.rows==1 and Q.row.count==12 and Q.row.qty==10,"Stack grouping or reserve failed")
check(#s.searches==1 and s.searches[1].order==0 and s.searches[1].separate,"Commodity search")
update(cloth)
A.AuctionEvent("ITEM_SEARCH_RESULTS_UPDATED",key(ore))
state("waiting")
update()
state("ready")
check(Q.quote.basis==3000 and Q.quote.gain==6005,"Unit cost and deposit")
step(3)
noPosts("A query or timer must never post")
click()
state("posting")
click()
A.Skip()
A.AuctionEvent("AUCTION_HOUSE_AUCTION_CREATED",0)
state("posting")
local p=s.posts[1]
check(#s.posts==1 and p.kind=="commodity" and p.qty==10 and p.unit==950 and
      p.loc.bag==0 and p.loc.slot==1 and p.duration==2,"One exact commodity post")
A.AuctionEvent("AUCTION_HOUSE_AUCTION_CREATED",777)
A.AuctionEvent("AUCTION_HOUSE_AUCTION_CREATED",777)
step()
state("idle")
check(Q.posted==1 and Q.net==9025,"Only count confirmed posts once")

-- Distinct rows need distinct review clicks. Discard irrelevant bids and mismatched keys.
reset(stack(ore,5),stack(helm,1))
run()
update()
click()
A.AuctionEvent("AUCTION_HOUSE_AUCTION_CREATED",778)
step()
step()
state("waiting")
check(#s.searches==2 and s.searches[2].order==4 and Q.row.manual,"Gear review")
A.AuctionEvent("ITEM_SEARCH_RESULTS_UPDATED",key(helm,54))
state("waiting")
local other=offer(helm,100)
other.itemKey=key(helm,53)
s.results[helm]={offer(helm,nil),other,offer(helm,1100),offer(helm,1000)}
update(helm)
state("ready")
step(2)
check(#s.posts==1,"No second automatic post")
click()
p=s.posts[2]
check(#s.posts==2 and p.kind=="item" and p.bid==nil and p.unit==900 and p.qty==1 and
      p.duration==2 and p.loc.slot==2,"Single gear buyout only")
A.AuctionEvent("AUCTION_HOUSE_AUCTION_CREATED",779)
step()
check(Q.posted==2 and Q.skipped==0,"Both posts confirmed")

reset(stack(helm,1))
s.suffix=5
s.helmName="Helm of Rain"
check(A.Scan()[1].hold,"An unknown suffix must not use base history")
s.gearKey="gr:103:5"
s.results[helm][1].itemKey=key(helm,55,5)
run()
update(helm)
state("ready")
check(s.historyKey==s.gearKey and Q.row.variant,"Variant history lookup")
s.bags[0][1].guid="different"
click()
noPosts("Replacement gear with the same name and ID")

-- Reject incomplete data before the queue requests a quote.
local checks={
    {"no price history",function() s.days=2 end},
    {"stale scan",function() s.age=3 end},
    {"missing price",function() s.price=nil end},
    {"Auctionator absent",function() Auctionator=nil end},
    {"strict cost",function() A.db.strict=true end},
    {"keep all",function() A.db.items[ore]={keep=5} end},
    {"never sell",function() A.db.items[ore]={ignore=true} end},
    {"missing deposit",function() s.deposit=nil end},
    {"cash reserve",function() s.money=10019 end},
    {"available quantity",function() s.limit=4 end},
}
for _,test in ipairs(checks) do
    reset(stack(ore,5))
    test[2]()
    run()
    state("idle")
    check(A.rows[1].hold and #s.searches==0 and #s.posts==0,test[1])
end

reset(stack(ore,5))
s.map=1446
check(A.Fee()==15,"Neutral auction house")
s.map,s.npc=nil,nil
check(A.Fee()==15,"Unknown auctioneer")
s.npc="Alliance"
check(A.Fee()==5,"Faction auctioneer")

-- A cached lot below 25g crosses the manual-review threshold in live results.
reset(stack(ore,200))
run()
Q.row.bulk=true
s.results[ore][1].unitPrice=1300
update()
step()
check(Q.state=="idle" and A.rows[1].manual and not A.rows[1].selected and not A.rows[1].finished,
      "A bulk lot above 25g must be checked by hand")
noPosts("Unexpected expensive bulk post")

-- Test complete result sets, paging and asynchronous, out-of-order updates.
reset(stack(ore,5))
s.busy=true
run()
state("send")
s.busy,s.cached=false,false
step()
check(#s.searches==0,"Wait for key data and throttling")
s.cached=true
step()
state("waiting")
s.full=false
update()
state("more")
step(0.25)
check(s.requested==0,"Respect search pacing")
step()
state("waiting")
s.full=true
s.results[ore][2]=offer(ore,1200)
s.results[ore][2].containsAccountItem=true
A.AuctionEvent("COMMODITY_SEARCH_RESULTS_ADDED",ore)
step()
check(s.requested==1 and Q.skipped==1 and #s.posts==0,"Account listing on later page")

reset(stack(helm,1))
s.full=false
s.completeNow=true
run()
update(helm)
step()
state("ready")
check(s.requested==1 and #s.posts==0,"Immediate page completion")

reset(stack(ore,5))
s.full=false
run()
for i=1,9 do update() step() end
state("idle")
check(s.requested==8 and Q.skipped==1 and #s.posts==0,"Bounded search paging")

reset(stack(ore,5))
s.results[ore]={offer(ore,1400),offer(ore,1000,2),offer(ore,1100),offer(ore,1000,3)}
local book=A.Book(A.Scan()[1])
check(book.low==1000 and book.depth==5 and book.second==1100,"Aggregate unsorted prices")

-- A refused row advances to the next selected item without a posting click.
reset(stack(ore,5),stack(cloth,3))
s.results[ore]={offer(ore,nil),offer(ore,1000)}
run()
update()
step()
step()
state("waiting")
update(cloth)
state("ready")
check(Q.skipped==1 and Q.row.id==cloth and #s.posts==0,"Do not price off incomplete commodity data")
click()
A.AuctionEvent("AUCTION_HOUSE_AUCTION_CREATED",780)
step()
state("idle")
check(Q.posted==1 and #s.posts==1 and s.posts[1].loc.slot==2,"Only the second item posted")

reset(stack(helm,1,"A"),stack(helm,1,"B"))
run()
update(helm)
click()
A.AuctionEvent("AUCTION_HOUSE_AUCTION_CREATED",781)
step()
step()
state("idle")
check(Q.skipped==1 and #s.posts==1 and #s.searches==1,"Avoid undercutting the previous listing")

-- Preview scans every row, retains eligible selections and never calls a posting API.
reset(stack(ore,5),stack(cloth,3))
s.results[ore][1].containsOwnerItem=true
run(true)
update()
step()
step()
update(cloth)
step()
state("idle")
check(Q.passed==1 and not A.rows[1].selected and A.rows[2].selected and
      not A.rows[2].finished and #s.posts==0,"Preview and hold")
A.Start(false)
step()
state("waiting")
check(#s.searches==3 and Q.row.id==cloth,"Requery preview selection before real posting")
update(cloth)
state("ready")
A.Skip()
step()
noPosts("Manual skip")

local changes={
    {"owner",function() s.results[ore][1].containsOwnerItem=true end},
    {"account",function() s.results[ore][1].containsAccountItem=true end},
    {"owner quantity",function() s.results[ore][1].numOwnerItems=1 end},
    {"unknown owner",function() s.results[ore][1].containsOwnerItem=nil end},
    {"empty market",function() s.results[ore]={} end},
    {"suspicious one-unit bait",function() s.results[ore]={offer(ore,1000),offer(ore,1600)} end},
    {"partial results",function() s.full=false end},
    {"market crash",function() s.results[ore][1].unitPrice=500 end},
    {"changed live price",function() s.results[ore][1].unitPrice=1010 end},
    {"deposit change",function() s.deposit=40 end},
    {"less cash",function() s.money=5 end},
    {"different cost",function() A.db.items[ore]={cost=999} end},
    {"bag quantity changed",function() s.bags[0][1].stackCount=6 end},
    {"bag locked",function() s.bags[0][1].isLocked=true end},
    {"unavailable scan",function() Auctionator=nil end},
    {"different duration",function() A.db.duration=3 end},
    {"different undercut",function() A.db.discount=8 end},
    {"combat",function() s.combat=true end},
    {"closed AH",function() s.visible=false end},
    {"hidden tab",function() s.panel=false end},
    {"throttled",function() s.busy=true end},
}
for _,test in ipairs(changes) do
    ready()
    test[2]()
    click()
    step()
    noPosts("Unsafe post after change: "..test[1])
end

ready()
step(12)
state("expired")
click()
step()
state("waiting")
update()
state("ready")
noPosts("Expired quote refresh must require another click")
update()
click()
noPosts("New search result invalidates the displayed quote")

reset(stack(ore,5))
run()
step(16)
step()
update()
click()
state("idle")
noPosts("Late search result")

-- Unconfirmed calls must never automatically retry, even when a late event arrives.
local originalPrint=print
print=function() end -- Suppress expected simulated chat warnings.
for _,failure in ipairs({"warning","exception","timeout","server","chat","dropped"}) do
    ready()
    s.warning=failure=="warning"
    s.postError=failure=="exception"
    if s.postError then
        local ok,err=pcall(click) -- simulate WoW catching an error at the UI boundary
        s.click=false
        assert(not ok and err:find("Synthetic post failed",1,true))
    else click() end
    if failure=="server" then A.AuctionEvent("AUCTION_HOUSE_POST_ERROR") end
    if failure=="chat" then A.AuctionEvent("UI_ERROR_MESSAGE",44) end
    if failure=="dropped" then A.AuctionEvent("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED") end
    step(16)
    state("idle")
    A.AuctionEvent("AUCTION_HOUSE_AUCTION_CREATED",888)
    click()
    step()
    check(#s.posts==1 and not A.rows[1].selected and A.rows[1].finished and Q.posted==0,"Uncertain post: "..failure)
end
-- Reproduce the old immediate abort with a client that sends a nil return before
-- reporting a created auction. An unrelated UI error cannot end this request.
ready()
s.warning=nil
click()
state("posting")
A.AuctionEvent("UI_ERROR_MESSAGE",44,"Unrelated notification")
A.AuctionEvent("AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED")
state("posting")
check(Q.posted==0 and #s.posts==1,"No success from nil or throttle alone")
A.AuctionEvent("AUCTION_HOUSE_AUCTION_CREATED",910)
step()
check(Q.posted==1 and A.LastPost():find("Return nil",1,true),"Delayed confirmation")

-- Realistic split stacks, preserving copper increments for a commodity. Detect
-- any redraw or wrapping pcall between the button and the native post method.
reset(stack(ore,20),stack(ore,20),stack(ore,20),stack(ore,20),stack(ore,13))
s.results[ore]={offer(ore,1050,200)}
run()
update()
local native,draw=AH.PostCommodity,A.Draw
local redraw,wrapped=false,false
A.Draw=function() redraw=true end
AH.PostCommodity=function(...)
    assert(not redraw,"Action UI was disabled before the click reached PostCommodity")
    for level=2,12 do
        local info=debug.getinfo(level,"f")
        if not info then break end
        if info.func==pcall then wrapped=true end
    end
    local answer=native(...)
    A.AuctionEvent("AUCTION_HOUSE_AUCTION_CREATED",911)
    return answer
end
click()
A.Draw,AH.PostCommodity=draw,native
step()
check(not wrapped and redraw and Q.posted==1 and #s.posts==1 and s.posts[1].qty==93
      and s.posts[1].unit==997,"Click-first split commodity sale with synchronous success")

-- No whole-silver buyout inside the permitted undercut window. Never post a
-- lower price to force a sale.
reset(stack(helm,1))
s.results[helm]={offer(helm,1050)}
run()
update(helm)
step()
check(Q.state=="idle" and #s.posts==0 and Q.skipped==1,"Impossible silver tick must hold")

-- The popup can fire synchronously while Post* is on the stack. Only Blizzard
-- may accept it. Test both posting signatures and cancellation cleanup.
local function sellFrame()
    return {CachePendingPost=function(self,...) self.pendingPost={n=select("#",...),...} end}
end
local cf,ifrm=sellFrame(),sellFrame()
AuctionHouseFrame.CommoditiesSellFrame,AuctionHouseFrame.ItemSellFrame=cf,ifrm
StaticPopup_Visible=function() return s.visibleWarning end
ready()
s.warning=true
s.visibleWarning=true
s.inside=function() A.AuctionEvent("AUCTION_HOUSE_POST_WARNING") end
click()
step(2)
check(Q.state=="posting" and cf.pendingPost.n==4 and cf.pendingPost[3]==5 and cf.pendingPost[4]==950,
      "Cache native commodity confirmation parameters")
cf.pendingPost=nil
step()
A.AuctionEvent("AUCTION_HOUSE_AUCTION_CREATED",912)
step()
check(Q.posted==1 and #s.posts==1 and not Q.pending,"Only the native dialog may confirm")

reset(stack(helm,1))
s.warning=true
run()
update(helm)
click()
check(ifrm.pendingPost.n==5 and ifrm.pendingPost[3]==1 and ifrm.pendingPost[4]==nil
    and ifrm.pendingPost[5]==900,"Native item confirmation keeps nil bid")
step(2)
check(Q.state=="idle" and not ifrm.pendingPost and Q.posted==0,"Cancelled warning cannot post")
ready()
local existing={}
cf.pendingPost=existing
click()
check(Q.state=="idle" and cf.pendingPost==existing and #s.posts==0,"Preserve another seller's packet")
cf.pendingPost=nil

-- Specific synchronous errors must survive return to the calling handler.
AuctionHouseUtil={GetErrorText=function(code) return code==10 and "Internal auction error" or "" end}
for _,case in ipairs({
    {"AUCTION_HOUSE_SHOW_ERROR",10,nil,"AH error 10 - Internal auction error"},
    {"AUCTION_HOUSE_SHOW_ERROR",555,nil,"AH error 555"},
    {"ADDON_ACTION_BLOCKED","DakAutoList","UNKNOWN()","WoW blocked PostCommodity"},
    {"ADDON_ACTION_FORBIDDEN","AnotherAddon","PostCommodity()","AnotherAddon"},
    {"AUCTION_MULTISELL_FAILURE",nil,nil,"Multi-sell failed"},
    {"AUCTION_HOUSE_POST_ERROR",nil,nil,"WoW rejected the post"},
}) do
    ready()
    s.inside=function() A.AuctionEvent(case[1],case[2],case[3]) end
    click()
    check(Q.state=="idle" and #s.posts==1 and Q.posted==0 and Q.message:find(case[4],1,true)
        and A.LastPost():find(case[4],1,true),"Missing diagnostic: "..case[1])
    step(20)
    check(#s.posts==1,"Do not retry rejected or blocked post")
end

-- A fresh owned row, matching quantity, price and item, plus a bag reduction
-- can corroborate a delayed or absent creation event. A lock alone cannot.
AH.QueryOwnedAuctions=function() s.queries=(s.queries or 0)+1 end
AH.GetOwnedAuctions=function() return s.owned or {} end
ready()
click()
s.bags[0][1].isLocked=true
step(2)
check(not s.queries and Q.state=="posting","A locked bag slot is not a posted item")
s.bags[0]={}
step()
step()
check(s.queries==1 and Q.posted==0,"At most one fallback lookup")
s.owned={{auctionID=301,itemKey=key(ore),quantity=5,status=0,buyoutAmount=999}}
A.AuctionEvent("OWNED_AUCTIONS_UPDATED")
state("posting")
s.owned[1].buyoutAmount=950
A.AuctionEvent("OWNED_AUCTIONS_UPDATED")
step()
check(Q.posted==1 and #s.posts==1,"Owned row matched with quantity decrease")
ready()
click()
A.AuctionEvent("AUCTION_HOUSE_AUCTION_CREATED",nil)
state("posting")
s.bags[0]={}
step(2)
step()
check(Q.posted==1 and not s.queries,"ID-less creation event plus exact inventory decrease")

-- Two loose ore and three full reagent stacks. Bag 6 is bank storage.
Enum.BagIndex={ReagentBag=5}
reset(stack(ore,2))
s.bags[5]={stack(ore,20),stack(ore,20),stack(ore,20),stack(cloth,9)}
s.bags[6]={stack(ore,20)}
local rows=A.Scan()
check(#rows==2 and rows[1].count==62 and rows[1].qty==62 and rows[1].reagents==60,"Count each carried ore stack once")
check(rows[2].id==cloth and rows[2].qty==9 and rows[2].bag==5,"Reagent-only material")

NUM_TOTAL_EQUIPPED_BAG_SLOTS=5
run()
update()
state("ready")
check(Q.quote.qty==62,"The equipped bag count and reagent bag index must not double-count")
s.bags[5][1].stackCount=19
click()
noPosts("Recheck the reagent bag before posting")

-- Some clients supply only the total equipped bag count. Preserve two ore in
-- ordinary bags and verify the remaining sixty leave the reagent bag.
Enum.BagIndex=nil
reset(stack(ore,2))
s.bags[5]={stack(ore,20),stack(ore,20),stack(ore,20)}
s.bags[6]={stack(ore,20)}
A.db.items[ore]={keep=2}
run()
update()
state("ready")
click()
check(#s.posts==1 and s.posts[1].qty==60,"Apply the keep count once across carried bags")
s.bags[5]={stack(ore,1)}
step()
check(not s.queries and Q.state=="posting","Partial reagent bag decrease cannot verify a post")
s.bags[5]={}
step()
check(s.queries==1 and Q.posted==0,"Full reagent bag decrease triggers an owned auction check")
s.owned={{auctionID=302,itemKey=key(ore),quantity=60,status=0,buyoutAmount=950}}
A.AuctionEvent("OWNED_AUCTIONS_UPDATED")
step()
check(Q.posted==1 and #s.posts==1,"Verify reagent sale against carried quantity and owned auctions")
NUM_TOTAL_EQUIPPED_BAG_SLOTS=nil

-- A green ilvl 55 helm can yield Dream Dust, Lesser Eternal Essence or
-- a Small Brilliant Shard. Price each outcome separately from the helm.
local dust,essence,shard=11176,16202,14343
C_SpellBook={ContainsAnyDisenchantSpell=function() return s.enchanter end}
local function gearMarket()
    reset(stack(helm,1))
    s.enchanter=true
    s.materials={
        [dust]={price=200,age=0,median=200},
        [essence]={price=400,age=1,median=400},
        [shard]={price=1000,age=2,median=1000},
    }
end
gearMarket()
s.materials[dust].price=400
run()
check(A.rows[1].de==1101,"Net disenchant average from three material prices")
update(helm)
click()
step()
check(Q.skipped==1 and A.rows[1].status=="DE average is higher" and #s.posts==0,
    "Protect gear worth more as materials")

for _,problem in ipairs({"missing","stale","inflated"}) do
    gearMarket()
    if problem=="missing" then s.materials[shard].price=nil
    elseif problem=="stale" then s.materials[essence].age=3
    else s.materials[dust].price=401 end
    run()
    check(A.rows[1].hold=="DE value unknown" and #s.searches==0 and #s.posts==0,
        "Hold gear when a material price is "..problem)
end

gearMarket()
s.materials[shard].price=nil
A.db.items[helm]={ignoreDE=true}
run()
update(helm)
state("ready")
check(Q.row.ignoreDE and not Q.row.de and Q.quote.basis==100,"Per-item DE override")
click()
check(#s.posts==1 and s.posts[1].kind=="item","Explicit override permits a reviewed sale")
A.AuctionEvent("AUCTION_HOUSE_AUCTION_CREATED",913)
step()

gearMarket()
s.enchanter=false
run()
update(helm)
state("ready")
check(not Q.row.de and not Q.row.deUnknown and Q.quote.basis==100,"No DE value for a non-enchanter")

gearMarket()
run(true)
update(helm)
step()
check(Q.passed==1 and A.rows[1].quote.basis==627,"Profitable gear preview uses the material average")
A.Start(false)
step()
update(helm)
state("ready")
s.materials[dust].price=400
click()
step()
check(Q.skipped==1 and #s.posts==0 and A.rows[1].de==1101 and not A.rows[1].quote,
    "Reprice materials on the final click and remove the old ask")

reset(stack(ore,10))
run()
s.price,s.age=1050,1
update()
check(Q.row.price==1050 and Q.row.median==1050 and Q.row.age==1 and Q.row.live==1000,
    "Use refreshed Auctionator history for both the row and the live check")
A.Stop("Done")

gearMarket()
C_TooltipInfo={GetBagItem=function() return {lines={{leftText="Cannot be disenchanted"}}} end}
local excluded=A.Scan()[1]
check(not excluded.de and not excluded.deUnknown and not excluded.hold,"Respect explicit DE exclusions")
C_TooltipInfo=nil
local unknown,why=A.EstimateDisenchant({itemID=20,quality=2,classID=2,equipLoc="INVTYPE_WEAPON",itemLevel=25},
    function() return 100 end)
check(not unknown and why=="unknown","Avoid guessing the essence for uncertain weapon levels")

print=originalPrint
check(not s.unauthorized,"No writes outside clicks")
print(("Dak Auto List inventory and queue: %d checks passed"):format(total))
