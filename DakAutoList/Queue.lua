local _, A = ...
local AH, try = C_AuctionHouse, A.Try
local Q = {state="idle",last=-10,seen={}}
A.Q=Q
local function change(state,message)
    Q.state,Q.message = state,message
    Q.since=GetTime()
    A.Draw()
end

local function active()
    return A.open and A.panel and A.panel:IsVisible() and AuctionHouseFrame:IsVisible()
end

local function complete(r)
    if r.commodity then return try(AH.HasFullCommoditySearchResults,r.id) end
    return try(AH.HasFullItemSearchResults,r.key)
end

-- All price levels must have loaded. Ignore bids and other variants. Use the lowest
-- actual buyout, without excluding an inconvenient first price and pricing off the next one.
function A.Book(r)
    if not complete(r) then return nil,"Incomplete results" end
    local copper=try(AH.SupportsCopperValues)
    if copper==nil then return nil,"Unknown price tick" end
    local m={tick=copper and 1 or 100,own=false,depth=0}
    local count,fetch,key=AH.GetNumItemSearchResults,AH.GetItemSearchResultInfo,r.key
    if r.commodity then count,fetch,key=AH.GetNumCommoditySearchResults,AH.GetCommoditySearchResultInfo,r.id end
    local n=try(count,key)
    if not n or n==0 then return nil,"No live listings" end
    for i=1,n do
        local v=try(fetch,key,i)
        if not v then return nil,"Price data still loading" end
        local matches=r.commodity and v.itemID==r.id or (not r.commodity and A.SameKey(r.key,v.itemKey))
        if matches and not r.commodity and r.gear then
            local name=v.itemLink and try(C_Item.GetItemNameByID,v.itemLink)
            if not name then return nil,"Cannot verify equipment" end
            matches=name==r.name
        end
        if matches then
            if v.containsOwnerItem==nil or v.containsAccountItem==nil then return nil,"Owner data unavailable" end
            if v.containsOwnerItem or v.containsAccountItem or (v.numOwnerItems or 0)>0 or
                (v.owners and v.owners[1]=="player") then m.own=true end
            if r.commodity and (not v.unitPrice or v.unitPrice<=0) then return nil,"Missing commodity price" end
            local p=r.commodity and v.unitPrice or v.buyoutAmount
            if p and p>0 then
                if not v.quantity or v.quantity<1 then return nil,"Invalid auction size" end
                if not m.low or p<m.low then
                    m.second,m.low,m.depth=m.low,p,v.quantity
                elseif p==m.low then m.depth=m.depth+v.quantity
                elseif not m.second or p<m.second then m.second=p end
            end
        end
    end
    return m
end

function A.Stop(message)
    local r=Q.row
    if r and not r.finished then r.status="Stopped" end
    if Q.state=="posting" and r and not r.finished then
        r.selected,r.finished=false,true
        r.status="Verify in Auctions"
        message="Post unconfirmed. Check Auctions before retrying."
        print("|cff65d7c8Dak Auto List|r  "..message)
    end
    Q.row,Q.quote,Q.todo=nil,nil,nil
    change("idle",message)
end

local function marketID(r)
    return table.concat({r.id,r.key.itemLevel or 0,r.key.itemSuffix or 0,r.name},"/")
end

local function finish(status,posted)
    local r=Q.row
    r.status,r.finished,r.selected=status,true,false
    if posted then
        Q.posted=Q.posted+1
        Q.net=Q.net+Q.quote.net
        Q.seen[marketID(r)]=true
    else
        Q.skipped=Q.skipped+1
    end
    Q.row,Q.quote=nil,nil
    change("advance","Preparing next item")
end

local function advance()
    Q.index=Q.index+1
    local r=Q.todo[Q.index]
    if not r then
        local text=("%d posted  /  %d skipped  /  %s estimated net if sold"):format(Q.posted,Q.skipped,A.Money(Q.net))
        if Q.preview then text=("%d passed  /  %d held  /  No auctions posted"):format(Q.passed,Q.skipped-Q.passed) end
        A.Stop(text)
        return
    end
    Q.row=r
    if Q.seen[marketID(r)] then finish("Already listed this run") return end
    local now,why=A.Recheck(r)
    if not now then finish(why) return end
    Q.pages=0
    change("send","Waiting for auction house")
end

function A.Start(preview)
    if Q.state~="idle" or not active() or InCombatLockdown() then return end
    local todo={}
    for _,r in ipairs(A.rows) do
        if r.selected and not r.hold and not r.finished then
            r.status,r.quote,r.live=nil,nil,nil
            todo[#todo+1]=r
        end
    end
    if #todo==0 then return end
    Q.todo,Q.preview,Q.seen=todo,preview,{}
    Q.posted,Q.skipped,Q.index,Q.net,Q.passed=0,0,0,0,0
    change("advance","Preparing selection")
    advance()
end

function A.Skip()
    if Q.row and Q.state~="posting" then finish("Skipped") end
end

local function bulkReview(r,book)
    if Q.row.bulk and (r.manual or (book.low and book.low*r.qty>=250000)) then
        local row=Q.row
        row.manual,row.bulk=true,false
        finish("Select individually")
        row.finished=false
        A.Draw()
        return true
    end
end

local function process()
    local r=Q.row
    local now,why=A.Recheck(r)
    if not now then finish(why) return end
    local book,reason=A.Book(now)
    if not book then finish(reason) return end
    r.live=book.low
    if bulkReview(now,book) then return end
    local q,hold=A.Quote(now,book,A.Config())
    if not q then finish(hold) return end
    r.quote=q
    if Q.preview then
        Q.passed=Q.passed+1
        finish("Preview passed")
        r.selected,r.finished=true,false
        A.Draw()
        return
    end
    Q.quote=q
    r.status="Ready to post"
    change("ready","Review and click to post")
end

function A.Results(event,arg)
    local r=Q.row
    if not r or (Q.state~="waiting" and Q.state~="ready" and Q.state~="more") then return end
    if r.commodity then
        if event~="COMMODITY_SEARCH_RESULTS_UPDATED" and event~="COMMODITY_SEARCH_RESULTS_ADDED" then return end
        if arg~=r.id then return end
    elseif (event~="ITEM_SEARCH_RESULTS_UPDATED" and event~="ITEM_SEARCH_RESULTS_ADDED")
        or not A.SameKey(arg,r.key) then return end
    if Q.state=="ready" then
        Q.quote=nil
        r.status,r.quote=nil,nil
        change("send","Market changed. Refreshing.")
    elseif complete(r) then process()
    elseif Q.pages>=8 then finish("Too many result pages")
    else change("more","Loading all price levels") end
end

local function send(r)
    local sort=Enum.AuctionHouseSortOrder
    local order=r.commodity and sort.Price or sort.Buyout
    if not try(AH.GetItemKeyInfo,r.key) then return end
    Q.last=GetTime()
    change("waiting","Checking live buyouts")
    local ok=pcall(AH.SendSearchQuery,r.key,{{sortOrder=order,reverseSort=false}},true)
    if not ok then finish("Search request failed") end
end

function A.Step()
    if Q.state=="idle" then return end
    if not active() or InCombatLockdown() then A.Stop("Queue stopped") return end
    local t=GetTime()
    local age=t-Q.since
    if Q.state=="advance" then advance()
    elseif Q.state=="posting" then
        if age>15 then A.Stop("Check Auctions") end
    elseif Q.state=="ready" then
        if age>=12 then
            Q.quote=nil
            Q.row.status,Q.row.quote=nil,nil
            change("expired","Quote expired. Refresh to continue.")
        end
    elseif Q.state=="expired" then return
    elseif age>15 then finish("Search timed out")
    elseif (Q.state=="send" or Q.state=="more") and t-Q.last>=0.8 and try(AH.IsThrottledMessageSystemReady) then
        if Q.state=="send" then send(Q.row)
        else
            Q.last=t
            Q.pages=Q.pages+1
            local r=Q.row
            change("waiting","Checking more prices")
            local ok,full
            if r.commodity then ok,full=pcall(AH.RequestMoreCommoditySearchResults,r.id)
            else ok,full=pcall(AH.RequestMoreItemSearchResults,r.key) end
            if Q.state=="waiting" then
                if not ok then finish("Could not load all results")
                elseif full and complete(r) then process() end
            end
        end
    end
end

-- Called exclusively by the visible button's OnClick. Never post from an event, loop or timer.
function A.ClickPost()
    if Q.state=="expired" then change("send","Refreshing price") return end
    if Q.state~="ready" or not active() or InCombatLockdown() then return end
    if GetTime()-Q.since>=12 then
        Q.quote=nil
        Q.row.status,Q.row.quote=nil,nil
        change("send","Refreshing expired quote")
        return
    end
    if not try(AH.IsThrottledMessageSystemReady) then
        Q.message="AH is busy. Click again when ready."
        A.Draw()
        return
    end
    local r,reason=A.Recheck(Q.row)
    if not r then finish(reason) return end
    local book,why=A.Book(r)
    if not book then finish(why) return end
    if bulkReview(r,book) then return end
    local q,hold=A.Quote(r,book,A.Config())
    if not q then finish(hold) return end
    for _,field in ipairs({"unit","qty","dep","gain","low","duration","cut","net"}) do
        if q[field]~=Q.quote[field] then
            Q.quote=nil
            Q.row.status,Q.row.quote=nil,nil
            change("send","Quote changed. Review the new price.")
            return
        end
    end
    change("posting","Waiting for auction confirmation")
    local ok,warning
    if r.commodity then
        ok,warning=pcall(AH.PostCommodity,r.loc,q.duration,q.qty,q.unit)
    else
        ok,warning=pcall(AH.PostItem,r.loc,q.duration,1,nil,q.unit)
    end
    if Q.state=="posting" and (not ok or warning~=false) then
        -- Do not accept server warnings or issue automatic retries.
        A.Stop("Post requires manual verification")
    end
end

function A.AuctionEvent(event,arg)
    if event=="AUCTION_HOUSE_AUCTION_CREATED" then
        if Q.state=="posting" and type(arg)=="number" and arg>0 then finish("Posted",true) end
    elseif event=="AUCTION_HOUSE_POST_ERROR" or event=="AUCTION_HOUSE_POST_WARNING"
        or event=="AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then
        if Q.state~="idle" then A.Stop("Auction house interrupted the queue") end
    elseif event=="UI_ERROR_MESSAGE" and Q.state=="posting" then A.Stop("Post interrupted")
    else A.Results(event,arg) end
end
