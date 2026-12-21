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
    local tick=A.PriceTick(r.commodity,try(AH.SupportsCopperValues))
    if not tick then return nil,"Unknown price tick" end
    local m={tick=tick,own=false,depth=0}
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

-- A post is never retried here. Keep an in-memory receipt even after the tab closes.
local function clean(value)
    if issecretvalue and issecretvalue(value) then return end
    if type(value)=="string" and value~="" then
        return value:gsub("[\r\n]"," "):gsub("|",""):sub(1,155)
    end
end

local function note(text)
    local p=Q.pending
    if p and #p.trace<18 then
        p.trace[#p.trace+1]=("%.2fs %s"):format(GetTime()-p.start,text)
    end
end

local function releaseReceipt(result)
    local p=Q.pending
    if not p then return end
    -- A cancelled native popup may leave its arguments in the sell frame.
    -- Only remove our own exact packet, never one prepared by another seller.
    if p.packet and p.frame.pendingPost==p.packet then p.frame.pendingPost=nil end
    p.result=("%.2fs %s"):format(GetTime()-p.start,result)
    p.frame,p.packet=nil,nil
    Q.pending=nil
end

function A.LastPost()
    local p=Q.receipt
    if not p then return "No posting attempt since login or reload." end
    return p.description.."  /  "..table.concat(p.trace,"  /  ").."  /  "..(p.result or "Waiting")
end

function A.Stop(message)
    local r=Q.row
    if r and not r.finished then r.status="Stopped" end
    if Q.state=="posting" and r and not r.finished then
        r.selected,r.finished=false,true
        r.status=message or "No confirmation"
        local p=Q.pending
        if p and p.error and not r.status:find(p.error,1,true) then
            r.status=r.status.." ("..p.error..")"
        end
        releaseReceipt(r.status)
        message=r.name.." - "..r.status
        print("|cff65d7c8Dak Auto List|r  "..message..". Check Auctions before retrying. /dal last")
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
    r.live,r.tick=book.low,book.tick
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
        r.status,r.quote,r.live=nil,nil,nil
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

-- Count actual contents, including locked copies. A temporary lock is not a sale.
local function countCarried(id)
    local count=0
    for bag=0,A.LastCarriedBag() do
        for slot=1,(C_Container.GetContainerNumSlots(bag) or 0) do
            local info=C_Container.GetContainerItemInfo(bag,slot)
            if info and info.itemID==id then count=count+info.stackCount end
        end
    end
    return count
end

local function confirm(reason)
    releaseReceipt(reason)
    finish("Posted",true)
end

local function verifyChangedBags(p)
    if countCarried(Q.row.id)~=p.before-Q.quote.qty then return false end
    if p.created then
        confirm("Created event and exact bag change")
        return true
    end
    if not p.ownedUpdated then return false end
    -- A matching entry in a freshly requested list plus the exact inventory
    -- decrease can corroborate a missing event. Neither alone is sufficient.
    local r,q=Q.row,Q.quote
    for _,entry in ipairs(try(AH.GetOwnedAuctions) or {}) do
        if entry.itemKey and entry.auctionID and entry.auctionID>0 and entry.status==0
           and entry.quantity==q.qty and entry.itemKey.itemID==r.id
           and (r.commodity or A.SameKey(r.key,entry.itemKey))
           and (not r.variant or (entry.itemLink and try(C_Item.GetItemNameByID,entry.itemLink)==r.name))
           and (entry.buyoutAmount==q.unit or (r.commodity and entry.buyoutAmount==q.gross)) then
            confirm("Verified in Auctions and bags")
            return true
        end
    end
    return false
end

local function watchPost(age)
    local p=Q.pending
    if not p then A.Stop("Missing post details") return end
    if not p.returned then
        A.Stop("WoW interrupted "..p.method.." before it returned")
        return
    end
    if p.packet and p.frame.pendingPost==p.packet then
        if age>30 then A.Stop("Confirmation expired") return end
        if age>1 and StaticPopup_Visible and not StaticPopup_Visible("AUCTION_HOUSE_POST_WARNING") then
            A.Stop("Confirmation closed")
        end
        return
    elseif p.packet then
        p.packet,p.frame=nil,nil
        Q.since=GetTime()
        Q.message="Waiting for auction confirmation"
        note("Native dialog completed")
        A.Draw()
        return
    end
    if age>=15 then
        if verifyChangedBags(p) then return end
        if countCarried(Q.row.id)==p.before then
            A.Stop("No creation event in 15s. Bag count unchanged")
        else A.Stop("No creation event in 15s. Bag count changed") end
        return
    end
    if age>=1 and (not p.checked or GetTime()-p.checked>=0.5) then
        p.checked=GetTime()
        if verifyChangedBags(p) then return end
        if not p.asked and countCarried(Q.row.id)==p.before-Q.quote.qty and AH.QueryOwnedAuctions
            and try(AH.IsThrottledMessageSystemReady) then
            p.asked=true
            note("Checking Auctions")
            try(AH.QueryOwnedAuctions,{{sortOrder=Enum.AuctionHouseSortOrder.Price,reverseSort=false}})
        end
    end
end

function A.Step()
    if Q.state=="idle" then return end
    if not active() or InCombatLockdown() then A.Stop("Queue stopped") return end
    local t=GetTime()
    local age=t-Q.since
    if Q.state=="advance" then advance()
    elseif Q.state=="posting" then
        watchPost(age)
    elseif Q.state=="ready" then
        if age>=12 then
            Q.quote=nil
            Q.row.status,Q.row.quote,Q.row.live=nil,nil,nil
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
        Q.row.status,Q.row.quote,Q.row.live=nil,nil,nil
        change("send","Refreshing expired quote")
        return
    end
    if not try(AH.IsThrottledMessageSystemReady) then
        Q.message="AH is busy. Click again when ready."
        A.Draw()
        return
    end
    local r,reason=A.Recheck(Q.row)
    if not r then Q.row.quote=nil finish(reason) return end
    local book,why=A.Book(r)
    if not book then Q.row.quote,Q.row.live=nil,nil finish(why) return end
    Q.row.live,Q.row.tick=book.low,book.tick
    Q.row.quote=nil
    if bulkReview(r,book) then return end
    local q,hold=A.Quote(r,book,A.Config())
    if not q then finish(hold) return end
    for _,field in ipairs({"unit","qty","dep","gain","low","duration","cut","net","de"}) do
        if q[field]~=Q.quote[field] then
            Q.quote=nil
            Q.row.status,Q.row.quote=nil,nil
            change("send","Quote changed. Review the new price.")
            return
        end
    end
    Q.row.quote=q
    -- Never overwrite another pending confirmation. Blizzard checks the
    -- commodity frame first even if the next post is a single item.
    local cf,ifrm=AuctionHouseFrame.CommoditiesSellFrame,AuctionHouseFrame.ItemSellFrame
    if (cf and cf.pendingPost) or (ifrm and ifrm.pendingPost) then
        A.Stop("Resolve the existing Sell confirmation first")
        return
    end
    local method=r.commodity and "PostCommodity" or "PostItem"
    local p={method=method,start=GetTime(),before=countCarried(r.id),trace={},
        description=("Beta 3   %s   %s (%d) x%d at %s, %dh"):format(
            method,r.name,r.id,q.qty,A.Money(q.unit),A.hours[q.duration])}
    Q.pending,Q.receipt=p,p
    -- Lock the queue logically first so a synchronous event can find this request.
    -- The hardware click must reach the native call before any button redraw.
    Q.state,Q.since,Q.message="posting",p.start,"Waiting for auction confirmation"
    local needsConfirmation
    if r.commodity then
        needsConfirmation=C_AuctionHouse.PostCommodity(r.loc,q.duration,q.qty,q.unit)
    else
        needsConfirmation=C_AuctionHouse.PostItem(r.loc,q.duration,1,nil,q.unit)
    end
    if Q.pending~=p then return end
    p.returned=true
    note("Return "..tostring(needsConfirmation))
    if needsConfirmation then
        local frame=ifrm
        if r.commodity then frame=cf end
        if not frame or not frame.CachePendingPost then
            A.Stop("WoW requested confirmation. Use the Sell tab")
            return
        end
        -- The standard dialog's Accept button is the only path to ConfirmPost.
        if r.commodity then
            frame:CachePendingPost(r.loc,q.duration,q.qty,q.unit)
        else
            frame:CachePendingPost(r.loc,q.duration,1,nil,q.unit)
        end
        p.frame,p.packet=frame,frame.pendingPost
        Q.message="Accept or cancel Blizzard's posting confirmation."
    end
    A.Draw()
end

function A.AuctionEvent(event,arg,text)
    local p=Q.pending
    if not p then
        if event=="AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" and
           (Q.state=="waiting" or Q.state=="more") then A.Stop("AH dropped a search. Try again.") end
        A.Results(event,arg)
        return
    end
    if event=="AUCTION_HOUSE_AUCTION_CREATED" then
        if issecretvalue and issecretvalue(arg) then arg=nil end
        if type(arg)=="number" and arg>0 then
            confirm("Auction created")
        else
            p.created=true
            note("Created event without ID")
            verifyChangedBags(p)
        end
    elseif event=="AUCTION_HOUSE_SHOW_ERROR" then
        local reason=clean(try(AuctionHouseUtil and AuctionHouseUtil.GetErrorText,arg))
        local code=(issecretvalue and issecretvalue(arg)) and "?" or tostring(arg)
        A.Stop(("AH error %s%s"):format(code,reason and (" - "..reason) or ""))
    elseif event=="AUCTION_HOUSE_POST_ERROR" or event=="AUCTION_MULTISELL_FAILURE" then
        A.Stop(event=="AUCTION_HOUSE_POST_ERROR" and "WoW rejected the post" or "Multi-sell failed")
    elseif event=="AUCTION_HOUSE_POST_WARNING" then
        note("Blizzard confirmation requested")
    elseif event=="ADDON_ACTION_BLOCKED" or event=="ADDON_ACTION_FORBIDDEN" then
        local addon,fn=clean(arg),clean(text)
        note("Action blocked - "..(addon or "?").." "..(fn or "?"))
        if addon=="DakAutoList" or (fn and fn:find(p.method,1,true)) then
            A.Stop("WoW blocked "..p.method.." ("..(addon or "unknown addon")..")")
        end
    elseif event=="UI_ERROR_MESSAGE" then
        -- A generic error can be unrelated to selling. Keep its text while
        -- continuing to wait for the authoritative auction event.
        p.error=clean(text) or clean(arg)
        if p.error then
            note("UI error "..p.error)
            Q.message="WoW - "..p.error
            if p.returned then A.Draw() end
        end
    elseif event=="OWNED_AUCTIONS_UPDATED" and p.asked then
        p.ownedUpdated=true
        verifyChangedBags(p)
    elseif event=="AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then
        note("AH dropped a request")
        Q.message="AH dropped a request. Waiting for confirmation."
        if p.returned then A.Draw() end
    elseif event=="AUCTION_HOUSE_THROTTLED_MESSAGE_SENT" then
        note("Request sent")
    elseif event=="AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED" then
        note("Response received")
    end
end
