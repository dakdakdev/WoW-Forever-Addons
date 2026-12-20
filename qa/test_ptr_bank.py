"""Exercise live bank pools and the 1.60.2 Camelot paginated bank grid."""
from pathlib import Path

from lupa.lua51 import LuaRuntime
from test_auction_drag import WINDOW_MOCK


SETUP = r"""
enabled=true
addon={}
function addon.OptionEnabled(key) return key=='bankWindow' and enabled end
function addon.ApplyNativeUIFont(region, on)
 assert(not combat and not region.forbidden and region.isFont, 'invalid font target or lockdown')
 region.styled=on
 if on then region.styles=(region.styles or 0)+1 end
end
function InCombatLockdown() return combat end
function fire(event)
 for _,f in ipairs(all) do
  if f.events[event] then f.scripts.OnEvent(f,event) end
 end
end
function hooksecurefunc(host,method,callback)
 assert(not combat and not host.forbidden)
 assert(method=='DisplayViewsForCurrentPage' or method=='OnPagedFramesUpdate'
        or method=='GenerateItemSlotsForSelectedTab')
 assert(not host.hooked,'duplicate bank hook')
 host.hooked=method
 local original=assert(host[method])
 host[method]=function(...)
  original(...)
  callback(...)
 end
end
function font()
 local f=widget()
 f.isFont=true
 return f
end
function newItem()
 local item=widget()
 item.Count=font()
 function item:IsForbidden() return self.forbidden end
 item:SetScript('OnClick',stockClick)
 return item
end
function stockClick() end
BankFrame=widget(UIParent)
panel=widget(BankFrame)
BankFrame.BankPanel=panel
panel.PurchaseButton=widget(panel)
panel.PurchaseButton.text=font()
function panel.PurchaseButton:GetFontString() return self.text end
function panel:IsForbidden() return self.forbidden end
local labelHost=mode=='live' and BankFrame or panel
cost,bag,search=font(),font(),font()
search.Instructions=font()
labelHost.BagCost,labelHost.BagText,labelHost.BankItemSearchBox=cost,bag,search
first=newItem()
items={[first]=true}
scans=0
if mode=='live' then
 panel.itemButtonPool={}
 function panel.itemButtonPool:EnumerateActive() return pairs(items) end
 function panel:EnumerateValidItems() return self.itemButtonPool:EnumerateActive() end
 function panel:GenerateItemSlotsForSelectedTab(page) items=page end
 function rebuild(page) panel:GenerateItemSlotsForSelectedTab(page) end
else
 function newGrid()
  local g=widget(panel)
  g.PagingControls={PageText=font()}
  function g:IsForbidden() return self.forbidden end
  function g:EnumerateValidEntries()
   assert(not self.forbidden)
   return pairs(items)
  end
  function g:OnPagedFramesUpdate() self.updated=true end
  if mode~='fallback' then
   -- The grid captures its callback when shown, before the skin is enabled.
   local onPage=g.OnPagedFramesUpdate
   function g:DisplayViewsForCurrentPage(page) items=page;onPage(self) end
  end
  return g
 end
 grid=newGrid()
 panel.PageText=font()
 if mode~='late' then panel.PaginatedContainerGrid=grid end
 function panel:EnumerateValidItems() return self.PaginatedContainerGrid:EnumerateValidEntries() end
 function rebuild(page)
  if mode=='fallback' then items=page;grid:OnPagedFramesUpdate()
  else grid:DisplayViewsForCurrentPage(page) end
 end
end
local enumerate=panel.EnumerateValidItems
function panel:EnumerateValidItems()
 assert(not combat and not self.forbidden and enabled and BankFrame:IsShown())
 scans=scans+1
 return enumerate(self)
end
"""

CHECKS = r"""
addon.InitializeBankWindow()
if mode=='late' then
 assert(not first.Count.styled and not grid.hooked)
 panel.PaginatedContainerGrid=grid
 fire('ADDON_LOADED')
end
addon.RefreshBankWindow()
assert(cost.styled and bag.styled and search.styled and search.Instructions.styled)
assert(panel.PurchaseButton.text.styled and first.Count.styles==1)
if grid then
 assert(grid.PagingControls.PageText.styled and panel.PageText.styled)
 assert(grid.hooked==(mode=='fallback' and 'OnPagedFramesUpdate' or 'DisplayViewsForCurrentPage'))
else
 assert(panel.hooked=='GenerateItemSlotsForSelectedTab')
end
local second,denied=newItem(),newItem()
denied.forbidden=true
local before=scans
rebuild({[second]=true,[denied]=true})
assert(scans==before+1 and second.Count.styled and not denied.Count.styled)
assert(second.scripts.OnClick==stockClick and (not grid or grid.updated))
rebuild({[first]=true,[second]=true})
assert(first.Count.styles==1 and second.Count.styles==1)
combat=true
local third=newItem()
rebuild({[third]=true})
assert(not third.Count.styled)
combat=false
fire('PLAYER_REGEN_ENABLED')
assert(third.Count.styled)
BankFrame:Hide()
local fourth=newItem()
rebuild({[fourth]=true})
assert(not fourth.Count.styled)
BankFrame:Show()
assert(fourth.Count.styled)
if mode=='ptr' then
 grid.forbidden=true
 local blocked=newItem()
 rebuild({[blocked]=true})
 assert(not blocked.Count.styled)
 grid.forbidden=false
 local previous=grid
 grid=newGrid()
 panel.PaginatedContainerGrid=grid
 addon.RefreshBankWindow()
 assert(blocked.Count.styled and grid.hooked)
 local stale=newItem()
 previous:DisplayViewsForCurrentPage({[stale]=true})
 assert(not stale.Count.styled)
 rebuild({[stale]=true})
 assert(stale.Count.styled)
end
enabled=false
addon.RefreshBankWindow()
assert(not cost.styled and not bag.styled and not search.styled and not search.Instructions.styled)
assert(not first.Count.styled and not second.Count.styled and not third.Count.styled and not fourth.Count.styled)
assert(not grid or not grid.PagingControls.PageText.styled)
local last=newItem()
rebuild({[last]=true})
assert(not last.Count.styled)
enabled=true
addon.RefreshBankWindow()
assert(last.Count.styled)
"""


def verify_ptr_bank(source):
    for mode in ("live", "ptr", "late", "fallback"):
        lua = LuaRuntime()
        lua.globals().mode = mode
        lua.execute(WINDOW_MOCK)
        lua.execute(SETUP)
        lua.execute(source, "DakUnitFrames", lua.globals().addon)
        lua.execute(CHECKS)
    print("PASS: live bank pool, PTR paging, late grids, combat deferral, native clicks and font restoration")


if __name__ == "__main__":
    path = Path(__file__).resolve().parents[1] / "DakUnitFrames" / "BagWindow.lua"
    verify_ptr_bank(path.read_text(encoding="utf-8-sig"))
