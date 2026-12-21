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

-- All prices compare a single unit. The tooltip preserves exact stack totals.
local first=row("Copper Ore")
local previous=0
for _,entry in ipairs({{"QTY","qty"},{"VENDOR","vendor"},{"AH PRICE","last"},
        {"DE AVG","de"},{"14D MEDIAN","med"},{"ASK EACH","ask"},{"ADVICE","advice"}}) do
    local head,cell=Find("Label",entry[1]),first[entry[2]]
    assert(head.x==first.x+cell.x and head.width==cell.width and cell.x>=previous)
    previous=cell.x+cell.width
end
assert(previous<=first.width)
assert(first.vendor.text=="1s00c" and first.last.text=="10s00c" and first.net.text=="Net 9s03c")
assert(first.de.text=="-" and first.ask.text=="-" and first.advice.text=="AH estimate")
local ore=A.lookup.c1
local plain=first.bg.red
ore.price,ore.qty,ore.vendor=1108,1,949
A.Draw()
assert(first.bg.red==plain)
ore.vendor=950
A.Draw()
local edge=first.bg.red
assert(edge>plain and first.advice.text=="Vendor close")
ore.vendor=975
A.Draw()
local middle=first.bg.red
first:OnEnter()
assert(GameTooltip.lines["Vendor for 1"]=="9s75c" and GameTooltip.lines["AH pays more by"]=="25c")
ore.vendor=1000
A.Draw()
local full=first.bg.red
assert(full>middle and middle>edge and first.advice.text=="Vendor")
assert(GameTooltip.lines["Vendor for 1"]=="10s00c" and not GameTooltip.lines["AH pays more by"])
ore.vendor=1100
ore.hold="Hold"
A.Draw()
assert(first.bg.red==full and first.advice.text=="Hold" and not first.check.enabled)
ore.vendor,ore.live,ore.hold=960,1200,nil
A.Draw()
assert(first.bg.red==plain and first.last.text=="12s00c")
ore.de=1400
A.Draw()
assert(first.de.text=="14s00c" and first.advice.text=="Disenchant")
assert(GameTooltip.lines["Disenchant / item (average net)"]=="14s00c")
ore.de,ore.deUnknown,ore.gear=nil,"unpriced",true
A.Draw()
assert(first.de.text=="?" and first.advice.text=="Hold")
first:OnLeave()
Find("EditBox",""):SetText("silver")
assert(first.data==A.lookup.c2 and first.de.text=="-" and first.bg.red==plain)
Find("EditBox","silver"):SetText("")
Click("Rescan")
print("Per-item columns, vendor gradient, DE advice, hover details and recycled rows passed")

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
assert(first.ask.text=="9s30c" and first.last.text=="10s00c" and first.advice.text=="AH")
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

-- A held, unpriced item still allows its DE exception to be edited and restored.
Click("Rescan")
local original=A.Scan
A.Scan=function()
    local rows,map=original()
    local r=map.c1
    r.gear,r.ignoreDE=true,A.db.items[1].ignoreDE
    if not r.ignoreDE then r.deUnknown,r.hold="unpriced","DE value unknown" end
    return rows,map
end
local function changeException(enabled)
    row("Copper Ore"):OnClick("RightButton")
    local caption=Find("Label","Skip DE comparison for this item")
    local option
    for _,f in ipairs(Frames) do
        if f.parent==caption.parent and f.kind=="CheckButton" and f.y==caption.y+4 then option=f end
    end
    assert(option and option:IsVisible() and option:GetChecked()~=enabled)
    option:SetChecked(enabled)
    Click("Save")
    assert(A.db.items[1].ignoreDE==enabled and A.db.items[1].cost==200 and A.db.items[1].keep==3)
    assert(row("Copper Ore").de.text==(enabled and "Off" or "?"))
end
Click("Rescan")
changeException(true)
changeException(false)
print("Per-item DE exception can be enabled and restored without resetting cost or keep count")
