local A=...
Fire("ADDON_LOADED","DakAutoList")
Fire("AUCTION_HOUSE_SHOW")
SlashCmdList.DAKAUTOLIST()
assert(A.panel:IsVisible() and #A.rows==4 and A.cut==5)
assert(A.ParseMoney("2g40s")==24000 and A.ParseMoney("1g 1s 1c")==10101)
assert(A.ParseMoney("2.5g")==nil and A.ParseMoney("2g 4")==nil)
assert(A.ParseMoney("2s3s")==nil and A.ParseMoney("0c")==0 and A.ParseMoney("101")==101)
local function row(name) return Find("Label",name).parent end
local function selected(id) return A.lookup["c"..id].selected end
local function tick() Clock=Clock+1 A.panel:OnUpdate(1) end
Click("Select bulk")
assert(selected(1) and selected(2) and not selected(3) and not selected(4))
row("Rare Stone"):OnClick("LeftButton")
assert(selected(3))
row("Old Dust"):OnClick("LeftButton")
assert(not selected(4))
Click("Clear")
Find("EditBox",""):SetText("copper")
Click("Select bulk")
assert(selected(1) and not selected(2))
row("Copper Ore"):OnEnter()
row("Copper Ore"):OnClick("RightButton")
Find("EditBox","0c"):SetText("2s")
Find("EditBox","0"):SetText("3")
Click("Save")
assert(A.lookup.c1.qty==7 and not selected(1) and A.db.items[1].cost==200)
Click("Rules")
Find("EditBox","5"):SetText("12")
Click("Save")
assert(A.db.discount==5)
Find("EditBox","12"):SetText("7")
Click("Duration   8 hours")
Click("Save")
assert(A.db.discount==7 and A.db.duration==3)
Click("Select bulk")
Click("Preview")
tick()
assert(Search==1)
Fire("COMMODITY_SEARCH_RESULTS_UPDATED",1)
tick()
assert(A.Q.state=="idle" and #Posts==0 and selected(1))
Click("Auto List")
tick()
Fire("COMMODITY_SEARCH_RESULTS_UPDATED",1)
assert(#Posts==0)
Click("Post auction")
assert(#Posts==1 and Posts[1].qty==7 and Posts[1].unit==930 and Posts[1].dur==3)
assert(not Find("Button","Posting...").enabled)
Fire("AUCTION_HOUSE_AUCTION_CREATED",800)
tick()
assert(A.Q.state=="idle" and A.Q.posted==1)
Click("Rescan")
Click("Select bulk")
Click("Auto List")
tick()
A.panel:Hide()
tick()
assert(A.Q.state=="idle" and #Posts==1)
Fire("AUCTION_HOUSE_CLOSED")
Fire("AUCTION_HOUSE_SHOW")
SlashCmdList.DAKAUTOLIST()
assert(not selected(1) and A.db.items[1].keep==3)
print("Dak Auto List tab, filters, rules, preview, posting and close/reopen passed")

-- The visible Post button must still be enabled when the native call runs.
-- Simulate an immediate blocked action and an immediate auction error.
local h=C_AuctionHouse
local post=h.PostCommodity
local savedPrint,log=print,{}
print=function(s) log[#log+1]=s end
for _,kind in ipairs({"block","error","notification"}) do
    Click("Rescan")
    assert(not selected(1))
    row("Copper Ore"):OnClick("LeftButton")
    Click("Auto List")
    tick()
    Fire("COMMODITY_SEARCH_RESULTS_UPDATED",1)
    h.PostCommodity=function(...)
        assert(Find("Button","Post auction").enabled)
        if kind=="block" then Fire("ADDON_ACTION_BLOCKED","DakAutoList","PostCommodity()")
        elseif kind=="error" then Fire("AUCTION_HOUSE_SHOW_ERROR",10)
        else
            Fire("AUCTION_HOUSE_THROTTLED_MESSAGE_SENT")
            Fire("UI_ERROR_MESSAGE",123,"Unknown notification")
            post(...)
        end
        return nil
    end
    Click("Post auction")
    if kind=="notification" then
        assert(A.Q.state=="posting" and #Posts==2)
        Fire("AUCTION_HOUSE_AUCTION_CREATED",912)
        tick()
        assert(A.Q.posted==1)
    else assert(A.Q.state=="idle" and #Posts==1 and A.Q.posted==0) end
    SlashCmdList.DAKAUTOLIST("last")
    local receipt=log[#log]
    local expected=kind=="block" and "WoW blocked PostCommodity" or kind=="error" and "AH error 10" or "Auction created"
    assert(receipt:find("Copper Ore",1,true) and receipt:find(expected,1,true))
end
print=savedPrint
print("Direct button dispatch, synchronous error and /dal last diagnostics passed")
