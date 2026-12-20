"""Exercise native panel title movers, defaults, and reflow."""

from pathlib import Path

from lupa.lua51 import LuaRuntime


WINDOW_MOCK = r'''
local Frame={}
Frame.__index=Frame
all={}
function widget(parent)
 local frame=setmetatable({parent=parent,scripts={},events={},points={},shown=true,alpha=1},Frame)
 all[#all+1]=frame
 return frame
end
function Frame:CreateTexture() return widget(self) end
function Frame:SetPoint(...) self.points[#self.points+1]={...} end
function Frame:ClearAllPoints() self.points={} end
function Frame:GetNumPoints() return #self.points end
function Frame:GetPoint(index) return unpack(self.points[index or 1] or {},1,5) end
function Frame:SetAllPoints(other) self.attached=other end
function Frame:SetHeight(height) self.height=height end
function Frame:SetWidth(width) self.width=width end
function Frame:SetSize(width,height) self.width,self.height=width,height end
function Frame:GetHeight() return self.height end
function Frame:GetWidth() return self.width end
function Frame:GetSize() return self.width,self.height end
function Frame:SetColorTexture() end
function Frame:GetTextColor() return 1,1,1,1 end
function Frame:SetTextColor() end
function Frame:GetAlpha() return self.alpha end
function Frame:SetAlpha(alpha) self.alpha=alpha end
function Frame:GetEffectiveScale() return self.scale end
function Frame:GetScale() return self.scale end
function Frame:SetScale(scale) self.scale=scale end
function Frame:GetCenter() return self.width/2,self.height/2 end
function Frame:GetParent() return self.parent end
function Frame:GetLeft()
 if self.points[1][1]=='TOPLEFT' and self.points[1][2]==UIParent then
  if self.points[1][3]=='TOPLEFT' then return self.points[1][4] end
  return UIParent.width*.5*UIParent.scale/self.scale+self.points[1][4]
 end
 return self.left
end
function Frame:GetTop()
 if self.points[1][1]=='TOPLEFT' and self.points[1][2]==UIParent then
  if self.points[1][3]=='TOPLEFT' then
   return UIParent.height*UIParent.scale/self.scale+self.points[1][5]
  end
  return UIParent.height*.5*UIParent.scale/self.scale+self.points[1][5]
 end
 return self.top
end
function Frame:IsShown() return self.shown end
function Frame:SetShown(shown) if shown then self:Show() else self:Hide() end end
function Frame:Show()
 if self.shown then return end
 self.shown=true
 if self.scripts.OnShow then self.scripts.OnShow(self) end
end
function Frame:Hide()
 if not self.shown then return end
 self.shown=false
 if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Frame:EnableMouse(enabled) self.mouseEnabled=enabled end
function Frame:SetScript(event,handler) self.scripts[event]=handler end
function Frame:HookScript(event,handler)
 local original=self.scripts[event]
 self.scripts[event]=function(...) if original then original(...) end; handler(...) end
end
function Frame:RegisterEvent(event) self.events[event]=true end
function Frame:UnregisterEvent(event) self.events[event]=nil end
function CreateFrame(_,_,parent) return widget(parent) end

UIParent=widget()
UIParent.width,UIParent.height,UIParent.scale=1200,800,.8
'''


def verify_auction_drag(source, layout_source, crafting_source=None):
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(r'''
AuctionHouseFrame=widget(UIParent)
local auction=AuctionHouseFrame
auction.width,auction.height,auction.scale,auction.left,auction.top=800,538,.64,350,700
auction.TitleContainer=widget(auction)
auction.CloseButton=widget(auction)
auction.SearchBar=widget(auction)
auction:SetPoint('TOPLEFT',auction.SearchBar,'TOPLEFT',5,-12)
local stockClose=function() end
auction.CloseButton:SetScript('OnMouseUp',stockClose)
auction:Hide()

local layout={width=640,height=430.4,scale=.64}
DakUnitFramesDB={nativeLayout={auction=layout}}
addon={OptionEnabled=function(key)
 return (key=='auction' and skinEnabled) or (key=='crafting' and craftEnabled)
end,OptionValue=function() return nil end}
skinEnabled=true
shift,left,combat,cursorX,cursorY=false,false,false,0,0
function IsShiftKeyDown() return shift end
function IsMouseButtonDown(button) return button=='LeftButton' and left end
function InCombatLockdown() return combat end
function GetCursorPosition() return cursorX,cursorY end
function Fire(event,...)
 for _,frame in ipairs(all) do
  if frame.events[event] then frame.scripts.OnEvent(frame,event,...) end
 end
end
''')
    addon = lua.globals().addon
    lua.execute(source, 'DakUnitFrames', addon)
    lua.execute(layout_source, 'DakUnitFrames', addon)
    lua.execute(r'''
local auction=AuctionHouseFrame
local stockClose=auction.CloseButton.scripts.OnMouseUp
addon.InitializeAuction()
addon.InitializeNativeLayout()
Fire('PLAYER_ENTERING_WORLD')
auction:Show()
local handle
for _,frame in ipairs(all) do
 if frame.parent==auction.TitleContainer and frame.scripts.OnMouseDown then handle=frame end
end
assert(handle and handle.attached==auction.TitleContainer and not handle:IsShown())
assert(auction.CloseButton.scripts.OnMouseUp==stockClose and not auction.SearchBar.scripts.OnMouseDown)
local function down(button)
 handle.scripts.OnMouseDown(handle,button or 'LeftButton')
end
local function sample(x,y)
 cursorX,cursorY=x,y
 if handle.scripts.OnUpdate then handle.scripts.OnUpdate(handle) end
end
local function up()
 left=false
 handle.scripts.OnMouseUp(handle,'LeftButton')
end
local function original()
 local point,relative,relativePoint,x,y=auction:GetPoint(1)
 assert(point=='TOPLEFT' and relative==auction.SearchBar and relativePoint=='TOPLEFT' and x==5 and y==-12)
end
local function centered(x,y)
 local point,relative,relativePoint,actualX,actualY=auction:GetPoint(1)
 assert(point=='TOPLEFT' and relative==UIParent and relativePoint=='CENTER')
 assert(math.abs(actualX-x)<.01 and math.abs(actualY-y)<.01)
end

down()
assert(not handle.scripts.OnUpdate)
shift=true;Fire('MODIFIER_STATE_CHANGED','LSHIFT',1)
assert(handle:IsShown())
down('RightButton')
assert(not handle.scripts.OnUpdate)
left=true;down();sample(1,1);up();original()
assert(not DakUnitFramesDB.nativeLayout.auction.x)
left=true;cursorX,cursorY=0,0;down();sample(80,40);up()
centered(-275,262.5)
local saved=DakUnitFramesDB.nativeLayout.auction
assert(math.abs(saved.x+220)<.01 and math.abs(saved.y-210)<.01 and saved.width==640 and saved.height==430.4 and saved.scale==.64)

-- A second move still restores the original, not the prior temporary position.
left=true;down();sample(1000,1000);up();centered(-57.5,492.5)
auction:Hide()
original()
auction:Show()
centered(-57.5,492.5)
local home=DakUnitFramesDB.nativeLayout.auction
assert(math.abs(home.x+46)<.01 and math.abs(home.y-394)<.01)

-- Blizzard can reflow its panel while the mouse is still down.
left=true;cursorX,cursorY=0,0;down();sample(-80,-40)
centered(-182.5,430)
auction:ClearAllPoints();auction:SetPoint('LEFT',UIParent,'LEFT',60,7)
sample(-160,-80)
up()
assert(not handle.scripts.OnUpdate and auction:GetPoint(1)=='LEFT')
assert(DakUnitFramesDB.nativeLayout.auction==home)
addon.ApplyNativeLayout()
assert(auction:GetPoint(1)=='LEFT')
auction:Hide()
assert(auction:GetPoint(1)=='LEFT')
auction:Show()
centered(-57.5,492.5)
auction:ClearAllPoints();auction:SetPoint('LEFT',UIParent,'LEFT',70,7)
Fire('DISPLAY_SIZE_CHANGED')
assert(auction:GetPoint(1)=='LEFT')

-- Hide while locked down defers only the still-owned anchor restoration.
left=true;cursorX,cursorY=0,0;down();sample(80,40)
combat=true;Fire('PLAYER_REGEN_DISABLED')
assert(not handle:IsShown() and not handle.scripts.OnUpdate)
auction:Hide()
assert(auction:GetPoint(1)=='TOPLEFT')
combat=false;Fire('PLAYER_REGEN_ENABLED')
assert(auction:GetPoint(1)=='LEFT')
assert(DakUnitFramesDB.nativeLayout.auction==home)
auction:Show()
centered(-57.5,492.5)
shift=false;Fire('MODIFIER_STATE_CHANGED','LSHIFT',0)
assert(not handle:IsShown() and not handle.scripts.OnUpdate)
addon.ResetNativeLayout()
assert(not DakUnitFramesDB.nativeLayout.auction)
original()

-- With no saved position, the Auction House keeps its native left slot and reflows.
auction:ClearAllPoints();auction:SetPoint('TOPLEFT',UIParent,'TOPLEFT',20,0)
addon.ApplyNativeLayout()
local point,relative,side,x=auction:GetPoint(1)
assert(point=='TOPLEFT' and relative==UIParent and side=='TOPLEFT' and x==20)
auction:ClearAllPoints();auction:SetPoint('LEFT',UIParent,'LEFT',70,7)
Fire('DISPLAY_SIZE_CHANGED')
assert(auction:GetPoint(1)=='LEFT')
auction:ClearAllPoints();auction:SetPoint('TOPLEFT',UIParent,'TOPLEFT',20,0)
addon.ApplyNativeLayout()
assert(select(4,auction:GetPoint(1))==20 and not DakUnitFramesDB.nativeLayout.auction)

skinEnabled=false;addon.RefreshAuction()
shift=true;Fire('MODIFIER_STATE_CHANGED','LSHIFT',1)
assert(not handle:IsShown())
print('PASS: Shift-left Auction title drag saves home on release, allows native reflow, and restores on reopen/reset')
''')
    if crafting_source is None:
        return
    lua.execute(crafting_source, 'DakUnitFrames', addon)
    lua.execute(r'''
ProfessionsFrame=widget(UIParent)
local professions=ProfessionsFrame
professions.width,professions.height,professions.scale,professions.left,professions.top=800,538,.64,350,700
professions.TitleContainer=widget(professions)
professions.CloseButton=widget(professions)
professions.CraftingPage=widget(professions)
professions.CraftingPage.RecipeList={SearchBox=widget(professions.CraftingPage)}
local recipeSearch=professions.CraftingPage.RecipeList.SearchBox
local function place(side,x)
 professions:ClearAllPoints()
 professions:SetPoint('TOPLEFT',UIParent,side,x,-24)
end
local function leftSlot(x)
 local point,relative,side,actualX,y=professions:GetPoint(1)
 assert(point=='TOPLEFT' and relative==UIParent and side=='TOPLEFT' and actualX==x and y==-24)
end
place('TOPLEFT',35)
professions:Hide()
craftEnabled=true
addon.InitializeCrafting()
addon.ApplyNativeLayout()
professions:Show()
assert(not DakUnitFramesDB.nativeLayout.crafting)
leftSlot(35)
-- Opening and closing another panel leave Blizzard's placement in charge.
place('TOPLEFT',59)
Fire('DISPLAY_SIZE_CHANGED')
leftSlot(59)
place('TOPLEFT',35)
addon.ApplyNativeLayout()
leftSlot(35)

local handle
for _,frame in ipairs(all) do
 if frame.parent==professions.TitleContainer and frame.scripts.OnMouseDown then
  assert(not handle)
  handle=frame
 end
end
assert(handle and handle.attached==professions.TitleContainer and handle:IsShown())
assert(not professions.CloseButton.scripts.OnMouseDown and not recipeSearch.scripts.OnMouseDown)
local function start()
 cursorX,cursorY=0,0
 left=true
 handle.scripts.OnMouseDown(handle,'LeftButton')
end
local function sample(x,y)
 cursorX,cursorY=x,y
 if handle.scripts.OnUpdate then handle.scripts.OnUpdate(handle) end
end
local function release()
 left=false
 handle.scripts.OnMouseUp(handle,'LeftButton')
end
shift=false;Fire('MODIFIER_STATE_CHANGED','LSHIFT',0)
start()
assert(not handle:IsShown() and not handle.scripts.OnUpdate)
shift=true;Fire('MODIFIER_STATE_CHANGED','LSHIFT',1)
start();sample(1,1);release()
leftSlot(35)
assert(not DakUnitFramesDB.nativeLayout.crafting)
start();sample(160,0);release()
local home=DakUnitFramesDB.nativeLayout.crafting
assert(home and math.abs(home.x+372)<.01 and math.abs(home.y-380.8)<.01)
assert(not DakUnitFramesDB.nativeLayout.auction)
professions:Hide()
leftSlot(35)
professions:Show()
assert(select(3,professions:GetPoint(1))=='CENTER')
assert(math.abs(select(4,professions:GetPoint(1))+465)<.01)
place('TOPLEFT',59)
Fire('DISPLAY_SIZE_CHANGED')
leftSlot(59)
place('TOPLEFT',35)
addon.ApplyNativeLayout()
leftSlot(35)
assert(DakUnitFramesDB.nativeLayout.crafting==home)

addon.ResetNativeLayout()
assert(not DakUnitFramesDB.nativeLayout.crafting)
leftSlot(35)
local conflict=true
C_AddOns={IsAddOnLoaded=function(name) return name=='Skillet' and conflict end}
Fire('ADDON_LOADED','Skillet')
assert(not handle:IsShown())
conflict=false
addon.RefreshCrafting()
assert(handle:IsShown())
craftEnabled=false
addon.RefreshCrafting()
assert(not handle:IsShown())
print('PASS: Professions keeps native left alignment/reflow and shares Shift-left drag with Auction House')
''')


if __name__ == '__main__':
    root = Path(__file__).resolve().parents[1]
    verify_auction_drag((root / 'DakUnitFrames' / 'WindowChrome.lua').read_text(),
                        (root / 'DakUnitFrames' / 'NativeLayout.lua').read_text(),
                        (root / 'DakUnitFrames' / 'Crafting.lua').read_text())
