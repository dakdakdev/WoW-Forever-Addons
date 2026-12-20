local NAME,A=...
local Q=A.Q
local U={buttons={},offset=0,filter="",selectedOnly=false}
local teal,gold,muted,white,coral="65d7c8","f6ce83","a4b6c8","eaf1f7","ff9988"
local function rgb(hex)
    return tonumber(hex:sub(1,2),16)/255,tonumber(hex:sub(3,4),16)/255,tonumber(hex:sub(5,6),16)/255
end
local function tint(fs,color) fs:SetTextColor(rgb(color)) end
local function fill(parent,color,layer)
    local t=parent:CreateTexture(nil,layer or "BACKGROUND")
    t:SetAllPoints()
    t:SetColorTexture(rgb(color))
    return t
end
local function box(f,x,y,w,h)
    f:SetPoint("TOPLEFT",x,-y)
    f:SetSize(w,h)
    return f
end
local function label(p,x,y,w,txt,color,font,align)
    local t=box(p:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight"),x,y,w,20)
    t:SetJustifyH(align or "LEFT")
    t:SetWordWrap(false)
    t:SetText(txt or "")
    tint(t,color or white)
    return t
end
local function button(p,x,y,w,txt,fn,h)
    local b=box(CreateFrame("Button",nil,p,"UIPanelButtonTemplate"),x,y,w,h or 24)
    b:SetText(txt)
    b:SetScript("OnClick",fn)
    return b
end
local function input(p,x,y,w,max)
    local edit=box(CreateFrame("EditBox",nil,p,"InputBoxTemplate"),x,y,w,24)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(max or 24)
    edit:SetScript("OnEscapePressed",function(b) b:ClearFocus() end)
    edit:SetScript("OnEnterPressed",function(b) b:ClearFocus() end)
    return edit
end

-- Accept exact whole copper or denominations in order. Never silently truncate an invalid cost.
function A.ParseMoney(text)
    local s=text:lower():gsub("^%s+",""):gsub("%s+$","")
    if s:match("^%d+$") then return tonumber(s) end
    local total,found=0,false
    for _,coin in ipairs({{"g",10000},{"s",100},{"c",1}}) do
        local digits,rest=s:match("^(%d+)%s*"..coin[1].."%s*(.*)$")
        if digits then total=total+tonumber(digits)*coin[2] found=true s=rest end
    end
    if found and s=="" then return total end
end

local function rows()
    local view,n,bulk={},0,0
    for _,r in ipairs(A.rows) do
        if r.selected then n=n+1 end
        if (not U.selectedOnly or r.selected) and (U.filter=="" or r.name:lower():find(U.filter,1,true)) then
            view[#view+1]=r
            if not r.manual and not r.hold and not r.finished then bulk=bulk+1 end
        end
    end
    return view,n,bulk
end

local function refresh(preserve)
    if Q.state~="idle" then return end
    local previous=A.lookup
    A.rows,A.lookup=A.Scan()
    if preserve and previous then
        for _,r in ipairs(A.rows) do
            local old=previous[r.token]
            if old and old.selected and old.count==r.count and old.qty==r.qty and
                old.guid==r.guid and old.link==r.link and not r.hold and
                (not r.manual or old.manual) then r.selected,r.bulk=true,old.bulk end
        end
    end
    U.dirty=false
    Q.message=nil
    A.Draw()
end

local function tooltip(b)
    local r=b.data
    if not r then return end
    local tip=GameTooltip
    tip:SetOwner(b,"ANCHOR_RIGHT")
    tip:SetText(r.link)
    local function line(l,v) tip:AddDoubleLine(l,tostring(v),0.65,0.76,0.84,1,1,1) end
    line("In bags / to list",r.count.." / "..r.qty)
    line("Vendor / unit",A.Money(r.vendor))
    line("Entered cost / unit",r.cost>0 and A.Money(r.cost) or "None (loot)")
    if r.price then line("Auctionator / unit",A.Money(r.price).."  ("..(r.age or "?").."d old)") end
    if r.median then
        line("14-day median ("..r.days.." days)",A.Money(r.median))
        line("Latest 3 scan days",A.Money(r.recent))
    end
    if r.live then line("Live low / unit",A.Money(r.live)) end
    if r.dep then line("Deposit for this quantity",A.Money(r.dep)) end
    if r.quote then
        line("Buyout / unit",A.Money(r.quote.unit))
        line("Net if sold",A.Money(r.quote.net))
        line("Above cost or vendor, less buffer",A.Money(r.quote.gain))
    end
    if r.hold or r.status then tip:AddLine(r.hold or r.status,1,0.77,0.5,true) end
    if r.manual then tip:AddLine("Excluded from bulk selection. Check individually.",1,0.8,0.48,true) end
    tip:AddLine("Right-click for item rules.",0.4,0.84,0.78)
    tip:Show()
end

local function toggle(r)
    if Q.state=="idle" and r and not r.hold and not r.finished then
        r.selected,r.bulk=not r.selected,false
        if r.status=="Select individually" then r.status=nil end
        Q.message=nil
        A.Draw()
    end
end

local function makeRow(p,i)
    local b=box(CreateFrame("Button",nil,p),8,86+(i-1)*31,758,30)
    b:RegisterForClicks("LeftButtonUp","RightButtonUp")
    b.bg=fill(b,"18222e")
    local high=fill(b,"56758b","HIGHLIGHT")
    high:SetAlpha(0.24)
    b.check=box(CreateFrame("CheckButton",nil,b,"UICheckButtonTemplate"),0,1,28,28)
    b.check:EnableMouse(false)
    b.icon=box(b:CreateTexture(nil,"ARTWORK"),32,3,24,24)
    b.icon:SetTexCoord(.06,.94,.06,.94)
    b.name=label(b,63,5,165)
    b.qty=label(b,230,5,44,"",white,nil,"RIGHT")
    b.last=label(b,281,5,94,"",muted,nil,"RIGHT")
    b.med=label(b,381,5,88,"",muted,nil,"RIGHT")
    b.ask=label(b,475,5,88,"",gold,nil,"RIGHT")
    b.status=label(b,577,5,177,"",muted,"GameFontHighlightSmall")
    b:SetScript("OnEnter",tooltip)
    b:SetScript("OnLeave",function() GameTooltip:Hide() end)
    b:SetScript("OnClick",function(self,mouse)
        if Q.state~="idle" or not self.data then return end
        if mouse=="RightButton" then U.Edit(self.data) else toggle(self.data) end
    end)
    return b
end

local function paintRow(b,r,i,busy)
    b.data=r
    b:SetShown(r~=nil)
    if not r then return end
    b.check:SetChecked(r.selected or false)
    b.check:SetEnabled(not busy and not r.finished and not r.hold)
    b.bg:SetColorTexture(rgb(Q.row==r and "254451" or r.selected and "18393b" or i%2==0 and "192634" or "141f2b"))
    b.icon:SetTexture(r.icon)
    b.icon:SetDesaturated(r.hold~=nil)
    b.name:SetText(r.name)
    local rarity=ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[r.quality]
    if rarity and not r.hold then b.name:SetTextColor(rarity.r,rarity.g,rarity.b)
    else tint(b.name,r.hold and muted or white) end
    b.qty:SetText(r.qty)
    b.last:SetText(A.Money(r.live or r.price))
    tint(b.last,r.live and teal or muted)
    b.med:SetText(A.Money(r.median))
    b.ask:SetText(A.Money(r.quote and r.quote.unit))
    local text=r.status or r.hold or (r.manual and "Select individually" or r.keep>0 and ("Keeping "..r.keep)
        or r.cost>0 and ("Cost "..A.Money(r.cost)) or "Loot")
    if Q.row==r and Q.state~="ready" then text=Q.state=="posting" and "Posting..." or Q.state=="expired" and "Expired" or "Checking..." end
    b.status:SetText(text)
    tint(b.status,(r.status=="Posted" or r.status=="Preview passed" or r==Q.row) and teal or
        (r.status or r.hold) and coral or r.manual and gold or muted)
end

function A.Draw()
    if not A.panel or not A.rows then return end
    local c=A.Config()
    local busy=Q.state~="idle"
    local view,n,bulk=rows()
    local last=math.max(0,#view-#U.buttons)
    if Q.row and U.focus~=Q.row then
        U.focus=Q.row
        for i,r in ipairs(view) do
            if r==Q.row and (i<=U.offset or i>U.offset+#U.buttons) then U.offset=i-1 break end
        end
    end
    U.offset=math.floor(math.max(0,math.min(U.offset,last)))
    for i,b in ipairs(U.buttons) do paintRow(b,view[i+U.offset],i,busy) end
    U.empty:SetShown(#view==0)
    U.up:SetEnabled(U.offset>0)
    U.down:SetEnabled(U.offset<last)
    U.range:SetText(("%d-%d of %d"):format(#view>0 and U.offset+1 or 0,math.min(#view,U.offset+#U.buttons),#view))
    U.meta:SetText(("%d%% undercut    /    %dh    /    %d%% fee    /    %d%% floor"):format(c.discount,A.hours[c.duration],c.cut,c.floor))
    U.select:SetEnabled(not busy and bulk>0)
    U.clear:SetEnabled(not busy and n>0)
    U.only:SetEnabled(not busy)
    U.only:SetText(U.selectedOnly and "Show all" or "Selected")
    U.scan:SetEnabled(not busy)
    U.rules:SetEnabled(not busy)
    U.search:EnableMouse(not busy)
    U.preview:SetShown(not busy)
    U.preview:SetEnabled(n>0)
    U.stop:SetShown(busy)
    U.skip:SetShown(busy)
    U.skip:SetEnabled(Q.row~=nil and Q.state~="posting")
    U.action:SetEnabled((not busy and n>0) or Q.state=="ready" or Q.state=="expired")
    U.action:SetText(not busy and "Auto List" or Q.state=="ready" and "Post auction" or
        Q.state=="expired" and "Refresh quote" or Q.state=="posting" and "Posting..." or "Checking...")
    U.hint:SetText(c.strict and "Unit cost required. Right-click an item to set it." or "No cost means loot. Right-click to set cost, keep count or never sell.")
    if busy then
        U.title:SetText(("%s %d / %d    %s"):format(Q.preview and "Preview" or "Queue",Q.index,#Q.todo,Q.row and Q.row.name or ""))
        if Q.quote then
            local q=Q.quote
            U.detail:SetText(("%d x %s   /   Net %s   /   Deposit %s   /   Gain %s"):format(q.qty,A.Money(q.unit),A.Money(q.net),A.Money(q.dep),A.Money(q.gain)))
            U.hint:SetText(Q.message)
        else U.detail:SetText(Q.message or "") end
    else
        U.title:SetText(("%d selected   /   %d eligible for bulk selection in this view"):format(n,bulk))
        U.detail:SetText(Q.message or (U.dirty and "Bags changed. Rescan to update quantities." or "Preview checks live prices. Auto List prepares one auction per click."))
    end
end

local ruleFields={
    {"discount","Undercut (%)",5,10},
    {"floor","History floor (%)",50,100},
    {"margin","Minimum gain over basis (%)",0,999},
    {"minGain","Minimum gain per auction",0,999999999,true},
    {"reserve","Keep this much gold",0,999999999,true},
}
local itemFields={
    {"cost","Paid or crafted cost per unit",0,999999999,true},
    {"keep","Keep in bags",0,99999},
}
local function editor(p)
    local shade=CreateFrame("Frame",nil,p)
    shade:SetAllPoints()
    shade:SetFrameLevel(p:GetFrameLevel()+30)
    shade:EnableMouse(true)
    fill(shade,"03080f"):SetAlpha(.82)
    shade:Hide()
    local card=box(CreateFrame("Frame",nil,shade),140,34,502,389)
    fill(card,"1c2a39")
    local title=label(card,24,17,454,"",gold,"GameFontNormalLarge")
    local desc=label(card,24,45,454,"",muted)
    local fields,option,current,duration={},nil,nil,2
    for i=1,5 do
        local y=79+(i-1)*31
        fields[i]={name=label(card,24,y,273),value=input(card,305,y-2,165,20)}
    end
    local cycle=button(card,24,238,176,"",function(self)
        duration=duration%3+1
        self:SetText("Duration   "..A.hours[duration].." hours")
    end)
    local toggleBox=box(CreateFrame("CheckButton",nil,card,"UICheckButtonTemplate"),19,267,28,28)
    local caption=label(card,50,271,430)
    local note=label(card,24,303,462,"",teal,"GameFontHighlightSmall")
    local function close()
        for _,field in ipairs(fields) do field.value:ClearFocus() end
        shade:Hide()
    end
    local function apply()
        if Q.state~="idle" then return end
        local v={}
        for i,d in ipairs(option) do
            local text=fields[i].value:GetText()
            local n
            if d[5] then n=A.ParseMoney(text)
            elseif text:match("^%d+$") then n=tonumber(text) end
            if not n or n<d[3] or n>d[4] then
                tint(note,coral)
                note:SetText(d[5] and "Enter money like 2g40s, 50s or 15c. Maximum 99999g99s99c."
                    or (d[2].." must be "..d[3].." to "..d[4].."."))
                return
            end
            v[d[1]]=n
        end
        if current then
            if not current.commodity and v.keep>0 then
                note:SetText("Use Never sell to protect individual items.")
                tint(note,coral)
                return
            end
            v.ignore=toggleBox:GetChecked() or false
            A.db.items[current.id]=v
        else
            v.duration=duration
            v.strict=toggleBox:GetChecked() or false
            for k,value in pairs(v) do A.db[k]=value end
        end
        close()
        refresh(true)
    end
    button(card,268,342,98,"Cancel",close)
    button(card,374,342,103,"Save",apply)
    U.Edit=function(r)
        if Q.state~="idle" then return end
        U.search:ClearFocus()
        GameTooltip:Hide()
        option,current=r and itemFields or ruleFields,r
        local values=r and (A.db.items[r.id] or {}) or A.db
        title:SetText(r and r.name or "Listing rules")
        desc:SetText(r and "Applies to all copies of this item ID on this character." or "Prices must clear both the 14-day and recent scan floors.")
        for i,field in ipairs(fields) do
            local d=option[i]
            field.name:SetShown(d~=nil)
            field.value:SetShown(d~=nil)
            if d then
                field.name:SetText(d[2]..(not d[5] and not r and ("  ("..d[3].."-"..d[4]..")") or ""))
                local n=values[d[1]] or 0
                field.value:SetText(d[5] and A.Money(n) or tostring(n))
            end
        end
        cycle:SetShown(not r)
        duration=A.db.duration
        cycle:SetText("Duration   "..A.hours[duration].." hours")
        toggleBox:SetChecked(r and values.ignore or (not r and values.strict) or false)
        caption:SetText(r and "Never sell this item" or "Require a nonzero unit cost for every item")
        tint(note,teal)
        note:SetText(r and "Cost 0 means loot. Enter 2g40s or raw copper. Keep applies to commodities."
            or "Gain reserves one lost deposit. Enter money like 2g40s or raw copper.")
        shade:Show()
    end
    U.close=close
end

local function create()
    if A.panel then return end
    local lib=LibStub and LibStub("LibAHTab-1-0",true)
    if not lib or not AuctionHouseFrame or not AuctionHouseFrame.Tabs then
        print("|cff65d7c8Dak Auto List|r  Enable an up-to-date Auctionator with LibAHTab.")
        return
    end
    local p=CreateFrame("Frame","DakAutoListPanel",AuctionHouseFrame)
    p:Hide()
    p:SetPoint("TOPLEFT",AuctionHouseFrame,"TOPLEFT",5,-38)
    p:SetPoint("BOTTOMRIGHT",AuctionHouseFrame,"BOTTOMRIGHT",-5,28)
    p:SetFrameLevel(AuctionHouseFrame:GetFrameLevel()+6)
    p:EnableMouse(true)
    fill(p,"0d161f")
    label(p,14,7,204,"Dak Auto List",teal,"GameFontNormalLarge")
    U.meta=label(p,222,7,457,"",muted,nil,"RIGHT")
    U.rules=button(p,693,5,84,"Rules",function() U.Edit() end)
    U.search=input(p,19,35,172,42)
    local placeholder=label(U.search,1,2,162,"Filter bag items...",muted)
    U.search:SetScript("OnTextChanged",function(self)
        U.filter=self:GetText():lower()
        placeholder:SetShown(U.filter=="")
        U.offset=0
        A.Draw()
    end)
    U.select=button(p,205,35,109,"Select bulk",function()
        local list=rows()
        for _,r in ipairs(list) do
            if not r.selected and not r.hold and not r.manual and not r.finished then r.selected,r.bulk=true,true end
        end
        Q.message=nil
        A.Draw()
    end)
    U.clear=button(p,317,35,66,"Clear",function()
        for _,r in ipairs(A.rows) do r.selected=false end
        U.selectedOnly=false
        Q.message=nil
        A.Draw()
    end)
    U.only=button(p,386,35,95,"Selected",function()
        U.selectedOnly=not U.selectedOnly
        U.offset=0
        A.Draw()
    end)
    U.scan=button(p,485,35,86,"Rescan",function() refresh(true) end)
    U.range=label(p,580,37,192,"",muted,nil,"RIGHT")
    label(p,19,63,190,"BAG ITEM",gold,"GameFontHighlightSmall")
    for _,d in ipairs({{238,44,"QTY"},{289,94,"SCAN / LIVE"},{389,88,"14D MEDIAN"},{483,88,"ASK EACH"}}) do
        label(p,d[1],63,d[2],d[3],gold,"GameFontHighlightSmall","RIGHT")
    end
    label(p,585,63,171,"STATUS",gold,"GameFontHighlightSmall")
    for i=1,9 do U.buttons[i]=makeRow(p,i) end
    U.empty=label(p,15,203,745,"No matching items. Clear the filter or rescan once bag items have loaded.",muted,nil,"CENTER")
    local function scroll(n) U.offset=U.offset+n A.Draw() end
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel",function(_,n) scroll(-n*3) end)
    U.up=button(p,768,86,21,"+",function() scroll(-9) end)
    U.down=button(p,768,340,21,"-",function() scroll(9) end)
    local rule=box(p:CreateTexture(nil,"ARTWORK"),13,371,760,1)
    rule:SetColorTexture(rgb("304354"))
    U.title=label(p,15,381,465,"",teal,"GameFontNormal")
    U.detail=label(p,15,405,755,"",white)
    U.hint=label(p,15,433,755,"",muted,"GameFontHighlightSmall")
    local function start(preview)
        U.search:ClearFocus()
        U.search:SetText("")
        U.selectedOnly=false
        A.Start(preview)
    end
    U.preview=button(p,520,376,98,"Preview",function() start(true) end,28)
    U.stop=button(p,481,376,66,"Stop",function() A.Stop("Queue stopped") end,28)
    U.skip=button(p,550,376,66,"Skip",A.Skip,28)
    U.action=button(p,621,376,155,"Auto List",function()
        if Q.state=="idle" then start(false) else A.ClickPost() end
    end,28)
    editor(p)
    p:SetScript("OnShow",function()
        U.selectedOnly,U.offset=false,0
        U.search:SetText("")
        refresh(false)
    end)
    p:SetScript("OnHide",function()
        if Q.state~="idle" then A.Stop("Tab closed") end
        U.close()
        U.search:ClearFocus()
        GameTooltip:Hide()
    end)
    local elapsed=0
    p:SetScript("OnUpdate",function(_,delta)
        elapsed=elapsed+delta
        if elapsed>=.10 then
            elapsed=0
            if Q.state~="idle" then A.Step() end
        end
    end)
    lib:CreateTab(NAME,p,"Auto List","Dak Auto List")
    A.panel=p
    A.lib=lib
end

local events=CreateFrame("Frame")
for _,name in ipairs({
    "ADDON_LOADED","AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED","AUCTION_HOUSE_DISABLED",
    "COMMODITY_SEARCH_RESULTS_UPDATED","ITEM_SEARCH_RESULTS_UPDATED",
    "COMMODITY_SEARCH_RESULTS_ADDED","ITEM_SEARCH_RESULTS_ADDED",
    "AUCTION_HOUSE_AUCTION_CREATED","AUCTION_HOUSE_POST_WARNING","AUCTION_HOUSE_POST_ERROR",
    "AUCTION_HOUSE_SHOW_ERROR","AUCTION_MULTISELL_FAILURE","OWNED_AUCTIONS_UPDATED",
    "ADDON_ACTION_BLOCKED","ADDON_ACTION_FORBIDDEN","AUCTION_HOUSE_THROTTLED_MESSAGE_SENT",
    "AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED",
    "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED","BAG_UPDATE_DELAYED","UI_ERROR_MESSAGE","PLAYER_REGEN_DISABLED",
}) do events:RegisterEvent(name) end

events:SetScript("OnEvent",function(self,event,arg,text)
    if event=="ADDON_LOADED" then
        if arg==NAME then A.Init() self:UnregisterEvent(event) end
    elseif event=="AUCTION_HOUSE_SHOW" then
        A.open=true
        A.cut=A.Fee()
        C_Timer.After(0,function() if A.open then create() end end)
    elseif event=="AUCTION_HOUSE_CLOSED" or event=="AUCTION_HOUSE_DISABLED" then
        A.open=false
        if Q.state~="idle" then A.Stop("Auction house closed") end
        if A.panel then A.panel:Hide() end
    elseif event=="PLAYER_REGEN_DISABLED" then
        if Q.state~="idle" then A.Stop("Combat started") end
    elseif event=="BAG_UPDATE_DELAYED" then
        if A.panel and A.panel:IsVisible() then U.dirty=true A.Draw() end
    elseif Q.state~="idle" then A.AuctionEvent(event,arg,text) end
end)

SLASH_DAKAUTOLIST1="/dal"
SLASH_DAKAUTOLIST2="/dakautolist"
SlashCmdList.DAKAUTOLIST=function(cmd)
    if cmd and cmd:lower():match("^%s*last%s*$") then
        print("|cff65d7c8Dak Auto List|r  "..A.LastPost())
        return
    end
    if A.open and A.lib then A.lib:SetSelected(NAME)
    else print("|cff65d7c8Dak Auto List|r  Visit an auctioneer, then open Auto List.") end
end
