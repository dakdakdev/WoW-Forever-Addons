-- Minimal widget and auction fixtures. Unknown widget methods are errors.
Frames,Events,SlashCmdList={}, {}, {}
local W={}
for _,name in ipairs({"SetAllPoints","SetTextColor","SetJustifyH","SetWordWrap",
    "SetAutoFocus","SetMaxLetters","SetTexCoord","SetAlpha","SetTexture","SetDesaturated",
    "RegisterForClicks","EnableMouse","EnableMouseWheel","ClearFocus","AddLine"}) do
    W[name]=function() end
end
function W:SetColorTexture(r,g,b) self.red,self.green,self.blue=r,g,b end
function W:SetOwner(owner) self.owner=owner self.lines={} end
function W:AddDoubleLine(left,right) self.lines[left]=right end
GameFontHighlight,GameFontHighlightSmall={},{}
function W:SetFontObject(font) self.font=font end
function W:SetPoint(anchor,x,y) self.x=x self.y=y end
function W:SetSize(w,h) self.width,self.height=w,h end
function W:SetFrameLevel(n) self.level=n end
function W:GetFrameLevel() return self.level or 1 end
function W:SetScript(s,f) self[s]=f end
function W:SetEnabled(v) self.enabled=v end
function W:SetChecked(v) self.checked=v end
function W:GetChecked() return self.checked end
function W:GetText() return self.text end
function W:SetText(v) self.text=v if self.OnTextChanged then self:OnTextChanged() end end
function W:CreateTexture() return CreateFrame("Texture",nil,self) end
function W:CreateFontString() return CreateFrame("Label",nil,self) end
function W:RegisterEvent(e) Events[e]=self end
function W:UnregisterEvent(e) Events[e]=nil end
function W:Show() if not self.shown then self.shown=true if self.OnShow then self:OnShow() end end end
function W:Hide() if self.shown then self.shown=false if self.OnHide then self:OnHide() end end end
function W:SetShown(v) if v then self:Show() else self:Hide() end end
function W:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function CreateFrame(kind,name,parent)
    local f=setmetatable({kind=kind,parent=parent,shown=true,enabled=true,text=""},{__index=W})
    Frames[#Frames+1]=f
    return f
end
function Fire(e,...) local f=assert(Events[e],e) f:OnEvent(e,...) end
function Find(kind,text)
    for _,f in ipairs(Frames) do if f.kind==kind and f.text==text and f:IsVisible() then return f end end
    error("No visible "..kind.." with text "..text)
end
function Click(text)
    local b=Find("Button",text)
    assert(b.enabled,text.." is disabled")
    b:OnClick("LeftButton")
end
local lib={}
function lib:CreateTab(id,panel,txt)
    assert(id=="DakAutoList" and txt=="Auto List" and not self.panel)
    self.panel=panel
end
function lib:SetSelected(id) assert(id=="DakAutoList") self.panel:Show() end
function LibStub(name) assert(name=="LibAHTab-1-0") return lib end
AuctionHouseFrame=CreateFrame("Frame")
AuctionHouseFrame.Tabs={}
GameTooltip=CreateFrame("Frame")
C_Timer={After=function(_,fn) fn() end}
Clock=100
function GetTime() return Clock end
function GetMoney() return 200000 end
function time() return 100*86400 end
function UnitFactionGroup() return "Alliance" end
function InCombatLockdown() return false end
Enum={ItemCommodityStatus={Item=1,Commodity=2},AuctionHouseSortOrder={Price=0,Buyout=4}}
ItemLocation={CreateFromBagAndSlot=function(_,bag,slot) return {slot=slot,bag=bag} end}
local items={{"Copper Ore",1},{"Silver Ore",1},{"Rare Stone",3},{"Old Dust",1}}
C_Container={
    GetContainerNumSlots=function(bag) return bag==0 and #items or 0 end,
    GetContainerItemID=function(_,s) return s end,
    GetContainerItemInfo=function(_,s) return {hyperlink="item:"..s,itemID=s,stackCount=10} end,
}
C_Item={
    GetItemInfo=function(link)
        local item=items[tonumber(link:sub(6))]
        return item[1],link,item[2],1,1,"","",20,"",1,100,7
    end,
    GetItemGUID=function(loc) return "guid"..loc.slot end,
}
Auctionator={API={v1={GetAuctionPriceByItemLink=function() return 1000 end,
    GetAuctionAgeByItemLink=function(_,link) return link=="item:4" and 3 or 0 end}},
    Database={GetPriceHistory=function(_,key)
        local d=key=="4" and 97 or 100
        return {{rawDay=d,minSeen=1000},{rawDay=d-1,minSeen=990},{rawDay=d-2,minSeen=1000}}
    end},Constants={SCAN_DAY_0=0}}
local h=C_AuctionHouse
function h.IsSellItemValid() return true end
function h.GetAvailablePostCount() return 10 end
function h.GetItemCommodityStatus() return 2 end
function h.MakeItemKey(id) return {itemID=id} end
function h.GetItemKeyInfo(key) return key end
function h.CalculateCommodityDeposit() return 100 end
function h.SupportsCopperValues() return true end
function h.IsThrottledMessageSystemReady() return true end
function h.SendSearchQuery(key) Search=key.itemID end
function h.HasFullCommoditySearchResults() return true end
function h.GetNumCommoditySearchResults() return 1 end
function h.GetCommoditySearchResultInfo(id)
    return {itemID=id,quantity=50,unitPrice=1000,containsOwnerItem=false,containsAccountItem=false}
end
Posts={}
function h.PostCommodity(loc,dur,qty,unit)
    Posts[#Posts+1]={id=loc.slot,qty=qty,unit=unit,dur=dur}
    return false
end
