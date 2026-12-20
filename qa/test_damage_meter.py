"""Exercise native damage-meter fills and session-row geometry."""

from pathlib import Path

from lupa.lua51 import LuaRuntime


def verify_damage_meter(source, options_source=None):
    lua = LuaRuntime()
    lua.execute(r'''
local function noOp() end
local function inaccessibleData() error('The meter skin must not access combat data.') end

combat = false
opts = {damageMeter=true}
DakUnitFramesDB = {options=opts}
addon = {
 OptionEnabled=function(key)
  if key=='damageMeterFlatBars' and opts[key]==nil then return true end
  return opts[key]==true
 end,
 OptionValue=function(key) return opts[key] end,
 ApplyNativeUIFont=function(label, styled) label.styled=styled end,
}
Enum = {DamageMeterType={DamageDone=0, Dps=1, HealingDone=2, DamageTaken=3}}
C_DamageMeter = setmetatable({}, {__index=inaccessibleData})

function InCombatLockdown() return combat end
function hooksecurefunc(owner, name, after)
 local native=owner[name]
 owner[name]=function(...)
  native(...)
  after(...)
 end
end

function CreateFrame()
 watcher={events={}, scripts={}}
 function watcher:RegisterEvent(event) self.events[event]=true end
 function watcher:UnregisterEvent(event) self.events[event]=nil end
 function watcher:SetScript(script, handler) self.scripts[script]=handler end
 return watcher
end

local nativeAtlas='UI-HUD-CoolDownManager-Bar'
local nativeTexture='NativeAtlasFile'
flatTexture='Interface\\Buttons\\WHITE8X8'
local function newTexture(atlas, texture)
 local region={atlas=atlas, texture=texture, vertexColor={.2,.5,.8}}
 function region:GetAtlas() return self.atlas end
 function region:GetTexture() return self.texture end
 function region:SetTexture(value)
  assert(not combat, 'fill mutations must wait for combat to end')
  self.atlas,self.texture=nil,value
 end
 function region:SetAtlas(value)
  assert(not combat, 'fill restoration must wait for combat to end')
  self.atlas,self.texture=value,nativeTexture
 end
 function region:SetVertexColor() error('The skin must preserve the native row tint.') end
 region.SetAllPoints=noOp
 region.SetPoint=noOp
 region.SetWidth=noOp
 region.SetHeight=noOp
 region.SetColorTexture=noOp
 region.SetShown=noOp
 return region
end

local function newFrame()
 return {CreateTexture=function()
  assert(not combat, 'chrome mutations must wait for combat to end')
  return newTexture()
 end}
end

function newRow()
 local bar={Name={GetText=inaccessibleData}, Value={GetText=inaccessibleData}}
 bar.fill=newTexture(nativeAtlas,nativeTexture)
 function bar:GetStatusBarTexture() return self.fill end
 local row={StatusBar=bar, heightWrites=0, GetData=inaccessibleData}
 function row:SetBarHeight(height)
  assert(not (combat and self.protected and not self.nativeSetup), 'protected row resized in combat')
  self.height=height
  self.heightWrites=self.heightWrites+1
 end
 function row:GetHeight() return self.height end
 function row:GetBarHeight() return self.height end
 function row:IsProtected() return self.protected end
 return row
end

local function newScrollBox(height)
 local box={rows={}, scrollPercentage=.75, layoutWrites=0}
 local view={elementExtent=height, panExtent=height, extentWrites=0, extent=0}
 function view:HasIdenticalElementExtent() return true end
 function view:GetIdenticalElementExtent() return self.elementExtent end
 function view:SetElementExtent(extent)
  assert(not combat, 'scroll extent changed in combat')
  self.elementExtent=extent
  self.extentWrites=self.extentWrites+1
 end
 function view:RecalculateExtent(scrollBox)
  assert(scrollBox==box and not combat, 'unexpected geometry recalculation')
  self.extent=#box.rows*self.elementExtent + math.max(0,#box.rows-1)*2
 end
 function box:GetView() return view end
 function box:ForEachFrame(visit)
  for _,row in ipairs(self.rows) do visit(row) end
 end
 function box:Layout()
  assert(not combat, 'scroll layout changed in combat')
  for index,row in ipairs(self.rows) do row.offset=(index-1)*(view.elementExtent+2) end
  self.layoutWrites=self.layoutWrites+1
 end
 function box:SetPanExtent(extent) view.panExtent=extent end
 function box:GetScrollPercentage() return self.scrollPercentage end
 box.GetDataProvider=inaccessibleData
 box.FullUpdate=inaccessibleData
 box.FullUpdateInternal=inaccessibleData
 box.Update=inaccessibleData
 return box
end

ScrollUtil={AddInitializedFrameCallback=function(box, handler) box.onInitialized=handler end}

local function newWindow(baseHeight, mode)
 local window=newFrame()
 local minimize=newFrame()
 local detail=newFrame()
 window.Header={}
 window.SessionTimer={}
 window.SessionDropdown={SessionName={}}
 window.DamageMeterTypeDropdown={TypeName={}}
 window.MinimizeContainer=minimize
 minimize.NotActive={}
 minimize.ScrollBox=newScrollBox(baseHeight)
 minimize.SourceWindow=detail
 minimize.LocalPlayerEntry=newRow()
 detail.ScrollBox=newScrollBox(baseHeight)
 detail.baseHeight=baseHeight
 window.baseHeight=baseHeight
 window.mode=mode
 window.Refresh=inaccessibleData
 function window:GetBarHeight() return self.baseHeight end
 function window:GetDamageMeterType() return self.mode end
 function window:GetScrollBox() return minimize.ScrollBox end
 function window:GetSourceWindow() return detail end
 function window:GetLocalPlayerEntry() return minimize.LocalPlayerEntry end
 function detail:GetScrollBox() return self.ScrollBox end
 function window:SetupEntry(row)
  row.nativeSetup=true
  row:SetBarHeight(self.baseHeight)
  row.nativeSetup=false
 end
 function window:SetBarHeight(height)
  assert(self.nativeResize, 'the skin must not call the native window height setter')
  if self.baseHeight==height then return end
  self.baseHeight=height
  local box=self:GetScrollBox()
  box:GetView():SetElementExtent(height)
  box:ForEachFrame(function(row) self:SetupEntry(row) end)
  self:SetupEntry(self:GetLocalPlayerEntry())
  detail.baseHeight=height
  local details=detail:GetScrollBox()
  details:GetView():SetElementExtent(height)
  details:ForEachFrame(function(row) row:SetBarHeight(height) end)
  details:GetView():RecalculateExtent(details)
  details:Layout()
 end
 function window:AcquireSessionRow(row)
  local box=self:GetScrollBox()
  row=row or newRow()
  row.height=box:GetView():GetIdenticalElementExtent()
  box.rows[#box.rows+1]=row
  self:SetupEntry(row)
  if box.onInitialized then box.onInitialized(box,row,{}) end
  return row
 end
 function window:AcquireDetailRow()
  local box=detail:GetScrollBox()
  local row=newRow()
  box.rows[#box.rows+1]=row
  row:SetBarHeight(detail.baseHeight)
  if box.onInitialized then box.onInitialized(box,row,{}) end
  return row
 end
 window:SetupEntry(window:GetLocalPlayerEntry())
 return window
end

DamageMeter={windows={}, baseHeight=24}
function DamageMeter:SetupSessionWindow(index, data)
 local window=newWindow(self.baseHeight,data.damageMeterType)
 self.windows[index]=window
 window:AcquireSessionRow()
 window:AcquireDetailRow()
end
function DamageMeter:GetSessionWindow(index) return self.windows[index] end
function DamageMeter:ForEachSessionWindow(visit)
 for _,window in pairs(self.windows) do visit(window) end
end
function DamageMeter:SetSessionWindowDamageMeterType(window, mode)
 window.mode=mode
 window:GetScrollBox():ForEachFrame(function(row) window:SetupEntry(row) end)
 window:SetupEntry(window:GetLocalPlayerEntry())
end
function DamageMeter:SetBarHeight(baseHeight)
 self.baseHeight=baseHeight
 self:ForEachSessionWindow(function(window)
  window.nativeResize=true
  window:SetBarHeight(baseHeight)
  window.nativeResize=false
 end)
end

function checkFill(row, flat)
 local fill=row.StatusBar.fill
 assert(fill:GetTexture()==(flat and flatTexture or nativeTexture), 'unexpected bar texture')
 assert(fill:GetAtlas()==(not flat and nativeAtlas or nil), 'unexpected bar atlas')
 assert(fill.vertexColor[1]==.2 and fill.vertexColor[2]==.5 and fill.vertexColor[3]==.8)
end

function checkHeight(actual, expected)
 assert(math.abs(actual-expected)<.001, ('expected %s, saw %s'):format(expected,actual))
end

function checkSessionHeight(window, expected, baseHeight)
 local box=window:GetScrollBox()
 checkHeight(window:GetBarHeight(),baseHeight)
 checkHeight(box:GetView():GetIdenticalElementExtent(),expected)
 checkHeight(window:GetLocalPlayerEntry():GetBarHeight(),expected)
 box:ForEachFrame(function(row) checkHeight(row:GetBarHeight(),expected) end)
end
''')
    if options_source is not None:
        lua.execute(options_source, "DakUnitFrames", lua.globals().addon)
    lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r'''
assert(opts.damageMeterFlatBars==nil and addon.OptionEnabled('damageMeterFlatBars'), 'default must match nameplates')
local modes=Enum.DamageMeterType
DamageMeter:SetupSessionWindow(1,{damageMeterType=modes.DamageDone})
DamageMeter:SetupSessionWindow(2,{damageMeterType=modes.HealingDone})
local damage=DamageMeter:GetSessionWindow(1)
local healing=DamageMeter:GetSessionWindow(2)
local box=damage:GetScrollBox()
local view=box:GetView()
local first=box.rows[1]
local second=damage:AcquireSessionRow()
local detail=damage:GetSourceWindow():GetScrollBox()
local spell=detail.rows[1]
local pinned=damage:GetLocalPlayerEntry()

combat=true
addon.InitializeDamageMeter()
assert(watcher.events.PLAYER_REGEN_ENABLED)
checkSessionHeight(damage,24,24)
checkFill(first,false)
combat=false
watcher.scripts.OnEvent(watcher,'PLAYER_REGEN_ENABLED')

checkSessionHeight(damage,26.4,24)
checkSessionHeight(healing,24,24)
checkHeight(spell:GetBarHeight(),24)
checkHeight(detail:GetView():GetIdenticalElementExtent(),24)
checkFill(first,true)
checkFill(spell,true)
checkFill(pinned,true)
checkFill(healing:GetScrollBox().rows[1],true)
assert(damage.SessionTimer.styled and first.StatusBar.Value.styled)
checkHeight(second.offset,28.4)
checkHeight(view.extent,54.8)
checkHeight(view.panExtent,26.4)
assert(box:GetScrollPercentage()==.75 and detail.layoutWrites==0)

local heightWrites,extentWrites,layoutWrites=first.heightWrites,view.extentWrites,box.layoutWrites
for _=1,3 do addon.RefreshDamageMeter() end
assert(first.heightWrites==heightWrites and view.extentWrites==extentWrites and box.layoutWrites==layoutWrites,
 'refresh must not repeatedly resize existing rows')

local reused=table.remove(box.rows)
damage:AcquireSessionRow(reused)
checkHeight(reused:GetBarHeight(),26.4)
damage:SetupEntry(pinned)
checkHeight(pinned:GetBarHeight(),26.4)

DamageMeter:SetupSessionWindow(3,{damageMeterType=modes.Dps})
local dps=DamageMeter:GetSessionWindow(3)
checkSessionHeight(dps,26.4,24)
checkHeight(dps:GetSourceWindow():GetScrollBox().rows[1]:GetBarHeight(),24)

combat=true
local combatRow=damage:AcquireSessionRow()
checkHeight(combatRow:GetBarHeight(),26.4)
checkFill(combatRow,false)
local protectedRow=newRow()
protectedRow.protected=true
damage:AcquireSessionRow(protectedRow)
checkHeight(protectedRow:GetBarHeight(),24)
DamageMeter:SetSessionWindowDamageMeterType(healing,modes.DamageDone)
checkSessionHeight(healing,24,24)
combat=false
watcher.scripts.OnEvent(watcher,'PLAYER_REGEN_ENABLED')
checkSessionHeight(damage,26.4,24)
checkSessionHeight(healing,26.4,24)
checkFill(combatRow,true)

DamageMeter:SetSessionWindowDamageMeterType(damage,modes.DamageTaken)
checkSessionHeight(damage,24,24)
checkHeight(damage:AcquireSessionRow():GetBarHeight(),24)
DamageMeter:SetSessionWindowDamageMeterType(damage,modes.Dps)
checkSessionHeight(damage,26.4,24)
DamageMeter:SetBarHeight(30)
checkSessionHeight(damage,33,30)
checkSessionHeight(healing,33,30)
checkSessionHeight(dps,33,30)
checkHeight(spell:GetBarHeight(),30)
checkHeight(detail:GetView():GetIdenticalElementExtent(),30)
checkHeight(view.panExtent,33)
checkHeight(second.offset,35)
assert(box:GetScrollPercentage()==.75)

opts.damageMeterFlatBars=false
assert(not addon.OptionEnabled('damageMeterFlatBars'), 'saved opt-out must be respected')
addon.RefreshDamageMeter()
checkFill(first,false)
checkFill(spell,false)
checkFill(pinned,false)
checkSessionHeight(damage,33,30)

opts.damageMeterFlatBars=true
addon.RefreshDamageMeter()
checkFill(reused,true)
combat=true
opts.damageMeter=false
addon.RefreshDamageMeter()
checkFill(reused,true)
checkSessionHeight(damage,33,30)
combat=false
watcher.scripts.OnEvent(watcher,'PLAYER_REGEN_ENABLED')
checkFill(reused,false)
checkFill(spell,false)
checkFill(pinned,false)
checkSessionHeight(damage,30,30)
checkSessionHeight(dps,30,30)
assert(damage.SessionTimer.styled==false and first.StatusBar.Value.styled==false)
checkHeight(damage:AcquireSessionRow():GetBarHeight(),30)
''')


if __name__ == "__main__":
    addon_directory = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_damage_meter(
        (addon_directory / "DamageMeter.lua").read_text(),
        (addon_directory / "Options.lua").read_text(),
    )
    print("PASS damage meter textures and player damage row height")
