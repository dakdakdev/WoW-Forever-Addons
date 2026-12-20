"""Verify vendor-adjusted session net coin and the gold tracker details view."""

from pathlib import Path

from lupa.lua51 import LuaRuntime


SETUP = r'''
addon = {}
options = {}
DakUnitFramesDB = {options=options}
function addon.OptionValue(key) return options[key] end
local function noop() end
local methods = {}
function methods:CreateFontString() return CreateFrame('FontString', nil, self) end
function methods:SetSize(width,height) self.width,self.height=width,height end
function methods:GetSize() return self.width,self.height end
function methods:SetPoint(...) self.point={...} end
function methods:GetCenter() return self.width/2,self.height/2 end
function methods:GetLeft() return self.parent.width/2+self.point[4] end
function methods:GetTop() return self.parent.height/2+self.point[5] end
function methods:SetText(value) self.text=value end
function methods:SetShown(shown) self.shown=shown end
function methods:IsShown() return self.shown end
function methods:Show() self.shown=true end
function methods:Hide() self.shown=false end
function methods:SetScript(key,callback) self[key]=callback end
function methods:RegisterEvent(key) self.events[key]=true end
function methods:UnregisterEvent(key) self.events[key]=nil end
function methods:UnregisterAllEvents() self.events={} end
local frames={}
function CreateFrame(kind,name,parent)
 local frame=setmetatable({events={},kind=kind,parent=parent},{__index=function(_,key)
  return methods[key] or (key:match('^[A-Z]') and noop or nil)
 end})
 frames[#frames+1]=frame
 if name then _G[name]=frame end
 return frame
end
function fire(event,...)
 for _,frame in ipairs(frames) do
  if frame.events[event] then frame.OnEvent(frame,event,...) end
 end
end
UIParent=CreateFrame('Frame','UIParent')
UIParent:SetSize(1200,800)
clock,money=10,10000
function GetTime() return clock end
function GetMoney() return money end
function GetCoinTextureString(value) return value..'c' end
function InCombatLockdown() return false end

local timers={}
local function timer(delay,callback,repeating)
 local handle={expires=clock+delay,callback=callback,repeating=repeating}
 function handle:Cancel() self.cancelled=true end
 timers[#timers+1]=handle
 return handle
end
C_Timer={
 NewTimer=function(delay,callback) return timer(delay,callback) end,
 NewTicker=function(delay,callback) return timer(delay,callback,delay) end,
}
function advance(seconds)
 clock=clock+seconds
 for _,handle in ipairs(timers) do
  if not handle.cancelled and handle.expires<=clock then
   if handle.repeating then handle.expires=clock+handle.repeating else handle.cancelled=true end
   handle.callback()
  end
 end
end

NUM_TOTAL_EQUIPPED_BAG_SLOTS=5
Enum={BagIndex={Backpack=0}}
function stack(id,link,count)
 return {itemID=id,hyperlink=link,stackCount=count,isBound=false,hasNoValue=false}
end
bags={
 [0]={stack(1,'|Hitem:1|h',2)},
 [5]={stack(2,'|Hitem:2|h',1)},
 [6]={stack(3,'|Hitem:3|h',10)},
}
vendor={['|Hitem:1|h']=100,['|Hitem:3|h']=9999}
market={['|Hitem:1|h']=1500}
requested={}
local capacity={[0]=16,[5]=10,[6]=16}
C_Container={
 GetContainerNumSlots=function(bag) return capacity[bag] or 0 end,
 GetContainerItemInfo=function(bag,slot) return bags[bag][slot] end,
}
C_Item={
 GetItemInfo=function(link) return nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,vendor[link] end,
 RequestLoadItemDataByID=function(id) requested[id]=true end,
}
Auctionator={API={v1={
 GetAuctionPriceByItemLink=function(_,link) return market[link] end,
}}}
'''


REGRESSION = r'''
local netAH=addon.NetAuctionValue~=nil
if netAH then options.itemAdviceLosses=0 end
addon.InitializeGoldTracker()
assert(not DakUIGoldTracker,'gold tracker should stay disabled by default')
advance(600)
money=11000
options.goldTracker=true
addon.RefreshGoldTracker()
local started=clock
local tracker=assert(DakUIGoldTracker)
assert(tracker.session.text=='0c','starting inventory and cash must form the same opening baseline')
assert(tracker.rate.text=='—')
assert(tracker.vendor.text=='≈ 200c' and tracker.auction.text==(netAH and '2850c' or '3000c'))
if netAH then
 assert(tracker.coverage.text:find('1 missing') and tracker.rows[#tracker.rows].label.text=='Bag AH net')
end
assert(requested[2],'an unpriced stack in an equipped bag should be requested')

vendor['|Hitem:2|h']=25
fire('ITEM_DATA_LOAD_RESULT',2,true)
advance(.3)
assert(tracker.vendor.text=='225c' and tracker.session.text=='0c',
 'resolving a price for an unchanged opening stack must not look like new income')

local function expectRate(net)
 local rounded=math.floor(math.abs(net)*3600/(clock-started)+.5)
 local sign=net>0 and '+' or net<0 and '−' or ''
 assert(tracker.rate.text==sign..rounded..'c',tracker.rate.text)
end
advance(10)
bags[0][1].stackCount=3
money=money+30
fire('BAG_UPDATE_DELAYED')
fire('PLAYER_MONEY')
advance(.3)
assert(tracker.cash.text=='11030c' and tracker.session.text=='+130c',
 'count vendor price, not the Auctionator quote, along with looted cash')
assert(tracker.vendor.text=='325c' and tracker.auction.text==(netAH and '4275c' or '4500c'))
assert(tracker.itemChange.text==(gph and '≈ +1425c' or '≈ +1500c'),'separate estimate must use the configured auction cut')
expectRate(130)

-- A vendor sale can deliver either event first. Neither ordering counts the
-- sale cash on top of the previous inventory estimate.
money=money+100
fire('PLAYER_MONEY')
assert(tracker.cash.text=='11130c' and tracker.session.text=='+130c')
bags[0][1].stackCount=2
fire('BAG_UPDATE_DELAYED')
advance(.3)
assert(tracker.session.text=='+130c')
expectRate(130)

bags[0][1].stackCount=1
fire('BAG_UPDATE_DELAYED')
assert(tracker.session.text=='+130c')
money=money+100
fire('PLAYER_MONEY')
advance(.3)
assert(tracker.session.text=='+130c','selling a starting item must not raise session net either')

options.goldTrackerShowBagValues=false
addon.RefreshGoldTracker()
assert(not tracker.vendor:IsShown() and not tracker.auction:IsShown())
bags[5][1].stackCount=3
money=money-30
fire('PLAYER_MONEY')
fire('BAG_UPDATE_DELAYED')
advance(.3)
assert(tracker.session.text=='+150c','hiding bag totals must not disable vendor tracking')

options.goldTrackerShowRate=false
addon.RefreshGoldTracker()
assert(not tracker.session:IsShown())
bags[0][1].stackCount=2
fire('BAG_UPDATE_DELAYED')
advance(.3)
options.goldTrackerShowRate=true
addon.RefreshGoldTracker()
assert(tracker.session:IsShown() and tracker.session.text=='+250c',
 'showing rate rows again must keep the existing baseline')

bags[0][2]=stack(4,'|Hitem:4|h',1)
fire('BAG_UPDATE_DELAYED')
advance(.3)
assert(requested[4],'new unpriced items should be requested with bag rows hidden')
assert(tracker.session.text=='≈ +250c','unpriced new inventory should make the total provisional')
vendor['|Hitem:4|h']=50
fire('GET_ITEM_INFO_RECEIVED',4,true)
advance(.3)
assert(tracker.session.text=='+300c','new inventory must be repriced when the vendor metadata arrives')

addon.ResetGoldTrackerSession()
assert(tracker.session.text=='0c' and tracker.rate.text=='—')
started=clock
money=money-75
advance(10)
fire('PLAYER_MONEY')
advance(.3)
assert(tracker.session.text=='−75c','cash-only spending must reduce net coin')
expectRate(-75)
'''


COMPACT_VIEW = r'''
local tracker=assert(DakUIGoldTracker)
local width,height=tracker:GetSize()
assert(height<100 and tracker.combined:IsShown())
if gph then
 assert(tracker.coinRate:IsShown() and not tracker.cash:IsShown() and not tracker.session:IsShown())
else
 assert(tracker.cash:IsShown() and tracker.session:IsShown())
end
assert(not tracker.rate:IsShown() and not tracker.vendor:IsShown() and not tracker.auction:IsShown()
 and not tracker.itemChange:IsShown() and not tracker.coverage:IsShown() and not tracker.rateNote:IsShown()
 and not tracker.reset:IsShown(), 'details and reset should be behind the expandable view')
assert(tracker.details.text=='Details' and tracker.details:IsShown())

local x,y=tracker.point[4],tracker.point[5]
local savedLayout=DakUnitFramesDB.goldTrackerLayout
tracker.details.OnClick()
assert(tracker.details.text=='Less' and tracker.height==savedLayout.height and tracker.width==width)
assert(tracker.point[4]==x and tracker.point[5]==y and DakUnitFramesDB.goldTrackerLayout==savedLayout,
 'expansion moved the panel or wrote over its saved position')
assert(tracker.rate:IsShown() and tracker.itemChange:IsShown() and tracker.vendor:IsShown()
 and tracker.auction:IsShown() and tracker.coverage:IsShown() and tracker.rateNote:IsShown()
 and tracker.reset:IsShown(), 'details should expose existing estimates, coverage and reset')
local session=tracker.session.text
tracker.details.OnClick()
assert(tracker.height==height and tracker.point[4]==x and tracker.point[5]==y and tracker.session.text==session)

options.goldTrackerShowBagValues=false
addon.RefreshGoldTracker()
if gph then
 assert(not tracker.rate:IsShown() and tracker.coinRate:IsShown() and tracker.combined:IsShown(),
  'hiding bag totals must preserve both GPH rows')
else
 assert(tracker.rate:IsShown() and not tracker.combined:IsShown(), 'cash and vendor rate must replace the combined estimate')
end
options.goldTrackerShowRate=false
addon.RefreshGoldTracker()
assert(tracker.cash:IsShown() and not tracker.session:IsShown() and not tracker.rate:IsShown() and tracker.height<height,
 'turning off rates should leave only the cash row')
options.goldTrackerShowRate=true
options.goldTrackerShowBagValues=true
addon.RefreshGoldTracker()

local handleSpec
function addon.AttachLayoutHandles(spec)
 handleSpec=spec
 return CreateFrame('Frame')
end
addon.ShowGoldTrackerLayout()
assert(tracker.height==savedLayout.height and not tracker.details:IsShown(), 'layout editing should show full panel bounds')
handleSpec.setPosition(-183,195)
handleSpec.setSize(288,235)
assert(DakUnitFramesDB.goldTrackerLayout.x==-183 and DakUnitFramesDB.goldTrackerLayout.y==195
 and DakUnitFramesDB.goldTrackerLayout.width==288 and DakUnitFramesDB.goldTrackerLayout.height==235)
addon.HideGoldTrackerLayout()
assert(tracker.width==288 and tracker.height==height and tracker.point[4]==-183 and tracker.point[5]==195)
tracker.details.OnClick()
assert(tracker.height==235 and tracker.point[4]==-183 and tracker.point[5]==195)
tracker.reset.OnClick()
assert(tracker.session.text=='0c' and tracker.rate.text=='—')
'''


STORED_DETAILS = r'''
local tracker=assert(DakUIGoldTracker)
local saved=DakUnitFramesDB.goldTrackerLayout
local session=tracker.session.text
assert(tracker.details.text=='Less' and tracker.height==saved.height
 and tracker.vendor:IsShown() and tracker.auction:IsShown() and tracker.rate:IsShown() and tracker.reset:IsShown(),
 'an expanded view must remain expanded until the player chooses a compact view')
tracker.details.OnClick()
assert(options.goldTrackerShowDetails==false and tracker.details.text=='Details' and not tracker.vendor:IsShown(),
 'the collapse control must save the compact view in the active profile')
addon.RefreshGoldTracker()
assert(not tracker.vendor:IsShown() and tracker.session.text==session
 and DakUnitFramesDB.goldTrackerLayout==saved, 'changing detail visibility must preserve session and layout')
tracker.details.OnClick()
assert(options.goldTrackerShowDetails==true and tracker.details.text=='Less' and tracker.vendor:IsShown(),
 'the Details control must save the expanded view in the active profile')
tracker.details.OnClick()
'''


def verify_partial_inventory(source):
    lua = LuaRuntime()
    lua.execute(SETUP)
    lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute("""
options.goldTracker=true
local opaque={}
function issecretvalue(v) return v==opaque end
bags[0][1].stackCount=opaque
addon.InitializeGoldTracker()
local t=DakUIGoldTracker
assert(t.session.text=='—')
bags[0][1].stackCount=2
fire('PLAYER_REGEN_ENABLED')
advance(.3)
assert(t.session.text=='0c','partial opening inventory became a gain')
bags[0][1].itemID=opaque
money=money+30
fire('PLAYER_MONEY')
advance(.3)
assert(t.session.text=='—' and t.vendor.text=='—','unreadable stock counted as a loss')
bags[0][1].itemID=1
bags[0][1].stackCount=3
fire('PLAYER_REGEN_ENABLED')
advance(.3)
assert(t.session.text=='+130c','baseline lost during interruption')
""")
    print("PASS: incomplete bag snapshots cannot create gains or losses and recover after combat")


def verify_gold_tracker(source, compact_view=False, stored_details=False, resale=()):
    lua = LuaRuntime()
    lua.execute(SETUP)
    if resale:
        for module in resale:
            lua.execute(module, "DakUnitFrames", lua.globals().addon)
        lua.execute("""
gph=true
options.goldTrackerShowDetails=true
C_Item.GetItemInfo=function(link)
 if vendor[link] then return 'Cloth',link,1,1,1,'','',20,'',1,vendor[link],7,1,0 end
end
""")
    if compact_view:
        lua.execute("DakUnitFramesDB.goldTrackerLayout={x=-226,y=210,width=260,height=224}")
    lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(REGRESSION)
    print("PASS: vendor-adjusted session coin and rate, single-count sales, hidden rows, late prices and reset")
    if compact_view:
        lua.execute("options.goldTrackerShowBagValues=true; addon.RefreshGoldTracker()")
        if stored_details:
            lua.execute(STORED_DETAILS)
            preference = lua.globals().options.goldTrackerShowDetails
            reloaded = LuaRuntime()
            reloaded.execute(SETUP)
            reloaded.globals().options.goldTrackerShowDetails = preference
            reloaded.execute(source, "DakUnitFrames", reloaded.globals().addon)
            reloaded.execute(r'''
options.goldTracker=true
addon.InitializeGoldTracker()
assert(DakUIGoldTracker.details.text=='Details' and not DakUIGoldTracker.vendor:IsShown(),
 'logging in with a saved compact view must keep advanced rows collapsed')
''')
            print("PASS: gold tracker expanded and compact preferences survive refresh and reload")
        lua.execute(COMPACT_VIEW)
        print("PASS: compact gold tracker, expandable estimates and reset, preserved anchor, and layout editing")


if __name__ == "__main__":
    addon = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_partial_inventory((addon / "GoldTracker.lua").read_text())
    verify_gold_tracker((addon / "GoldTracker.lua").read_text(), compact_view=True, stored_details=True,
                        resale=[(addon / name).read_text() for name in ("Disenchant.lua","ItemAdvice.lua")])
