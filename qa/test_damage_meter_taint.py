"""Exercise damage meter cosmetics without entering Blizzard's update paths."""

from pathlib import Path

from lupa.lua51 import LuaRuntime


def verify_damage_meter_taint(meter_source, options_source, native_layout_source, *,
                              compact_idle=False, isolated_chrome=False):
    assert "register('meter'" not in native_layout_source, "Dak must not move or resize native meter windows"
    assert "SetupSessionWindow" not in native_layout_source, "Dak must not watch native meter setup"
    lua = LuaRuntime()
    lua.globals().isolatedChrome = isolated_chrome
    lua.execute(r'''
local function forbidden()
 error('Dak entered the native meter update, geometry, or combat-data path')
end

hooksecurefunc=forbidden
issecretvalue=function() return false end
C_DamageMeter=setmetatable({}, {__index=forbidden, __newindex=forbidden})
ScrollUtil=setmetatable({}, {__index=forbidden, __newindex=forbidden})
combat=false
function InCombatLockdown() return combat end
function loadNativeMeter()
 DamageMeter=setmetatable({}, {__index=forbidden, __newindex=forbidden})
end

local watchers, timers, nextFrame, ownedChrome = {}, {}, {}, {}
local decoration
local nativeWrite, nativeRowScans
local function cosmeticWrite()
 assert(not combat, 'Dak wrote to native cosmetic regions in combat')
end

local function nativeCosmeticWrite(detail)
 cosmeticWrite()
 if isolatedChrome then nativeWrite=nativeWrite or detail end
end

UIParent={}
function CreateFrame(_, _, parent)
 local watcher={events={}, scripts={}}
 watchers[#watchers+1]=watcher
 function watcher:RegisterEvent(event) self.events[event]=true end
 function watcher:UnregisterEvent(event) self.events[event]=nil end
 function watcher:SetScript(script, handler) self.scripts[script]=handler end
 if parent then
  if parent~=UIParent then nativeCosmeticWrite('added a child to a native meter frame') end
  ownedChrome[#ownedChrome+1]=watcher
  watcher.regions={}
  watcher.shown=true
  function watcher:CreateTexture()
   local region=decoration(true)
   self.regions[#self.regions+1]=region
   region.shown=true
   return region
  end
  function watcher:EnableMouse(value) assert(not value,'meter chrome captured mouse input') end
  watcher.EnableMouseWheel=watcher.EnableMouse
  watcher.SetMouseClickEnabled=watcher.EnableMouse
  watcher.SetMouseMotionEnabled=watcher.EnableMouse
  function watcher:SetFrameStrata(strata) self.strata=strata end
  function watcher:SetFrameLevel(level) self.level=level end
  function watcher:SetAllPoints(anchor) self.anchor=anchor end
  function watcher:SetPoint(_, anchor) self.anchor=anchor end
  function watcher:ClearAllPoints() self.anchor=nil end
  function watcher:Show() self.shown=true end
  function watcher:Hide() self.shown=false end
  function watcher:SetShown(shown) self.shown=shown end
  function watcher:IsShown() return self.shown end
 end
 return watcher
end

C_Timer={}
function C_Timer.NewTicker(_, callback)
 local ticker={callback=callback}
 function ticker:Cancel() self.cancelled=true end
 function ticker:IsCancelled() return self.cancelled end
 timers[#timers+1]=ticker
 return ticker
end
function C_Timer.After(_, callback)
 nextFrame[#nextFrame+1]=callback
end

function tick()
 local scheduled=nextFrame
 nextFrame={}
 for _,callback in ipairs(scheduled) do callback() end
 for _,ticker in ipairs(timers) do
  if not ticker.cancelled then ticker.callback(ticker) end
 end
end

function fire(event, ...)
 for _,watcher in ipairs(watchers) do
  if watcher.events[event] and watcher.scripts.OnEvent then watcher.scripts.OnEvent(watcher,event,...) end
 end
end

local nativeAtlas='UI-HUD-CoolDownManager-Bar'
local nativeTexture='NativeAtlasFile'
local flatTexture='Interface\\Buttons\\WHITE8X8'
local function fillTexture()
 local fill={atlas=nativeAtlas, texture=nativeTexture, tint={.3,.6,.9}}
 function fill:GetTexture() return self.texture end
 function fill:GetAtlas() return self.atlas end
 function fill:SetTexture(texture) nativeCosmeticWrite('changed the native row fill'); self.atlas,self.texture=nil,texture end
 function fill:SetAtlas(atlas) nativeCosmeticWrite('changed the native row atlas'); self.atlas,self.texture=atlas,nativeTexture end
 fill.SetVertexColor=forbidden
 return fill
end

decoration=function(owned)
 local region={}
 function region:SetColorTexture(...)
  if not owned then cosmeticWrite() end
  self.color={...}
 end
 function region:SetShown(shown) self.shown=shown end
 function region:Show() self.shown=true end
 function region:Hide() self.shown=false end
 function region:SetAllPoints(anchor) cosmeticWrite();self.anchor=anchor end
 function region:SetPoint(_,anchor) cosmeticWrite();self.anchor=anchor or self.anchor end
 function region:ClearAllPoints() cosmeticWrite();self.anchor=nil end
 region.SetWidth=cosmeticWrite
 region.SetHeight=cosmeticWrite
 return region
end

local function denyNativeOperations(frame)
 for _,method in ipairs({
  'HookScript', 'SetScript', 'RegisterCallback', 'SetSize', 'SetWidth', 'SetHeight', 'SetBarHeight',
  'SetParent', 'ClearAllPoints', 'SetPoint', 'SetFrameStrata', 'SetScale', 'SetPanExtent',
  'GetDamageMeterType', 'GetView', 'GetFrames', 'ForEachFrame', 'GetElementData', 'GetDataProvider',
  'SetDataProvider', 'Layout', 'FullUpdate', 'Refresh', 'SetupEntry', 'InitEntry', 'SetValue',
 }) do
  frame[method]=forbidden
 end
 return setmetatable(frame, {__newindex=forbidden})
end

local function nativeFrame(fields)
 fields.decorations={}
 fields.CreateTexture=function(self)
  nativeCosmeticWrite('attached artwork to a native meter frame')
  local region=decoration()
  self.decorations[#self.decorations+1]=region
  return region
 end
 fields.IsShown=function(self) return self.shown~=false end
 fields.IsVisible=fields.IsShown
 fields.GetFrameStrata=function() return 'MEDIUM' end
 fields.GetFrameLevel=function() return 3 end
 return denyNativeOperations(fields)
end

function newRow()
 local fill=fillTexture()
 local bar=denyNativeOperations({Name={GetText=forbidden}, Value={GetText=forbidden},
  GetStatusBarTexture=function() return fill end})
 return denyNativeOperations({StatusBar=bar, fill=fill, visible=true,
  IsVisible=function(self) assert(not combat);return self.visible end})
end

local function newBox()
 local rows={}
 local target=denyNativeOperations({GetChildren=function()
  assert(not combat, 'Dak scanned native rows in combat')
  if isolatedChrome then nativeRowScans=(nativeRowScans or 0)+1 end
  return unpack(rows)
 end})
 return denyNativeOperations({ScrollTarget=target, rows=rows})
end

function newWindow(index, uninitialized)
 local box, detail=newBox(),newBox()
 box.rows[1]=newRow()
 detail.rows[1]=newRow()
 local backdrop={shown=true}
 function backdrop:IsObjectType(kind) return kind=='Texture' end
 function backdrop:IsShown() assert(not combat);return self.shown end
 function backdrop:Hide() nativeCosmeticWrite('hid Blizzard\'s meter backdrop');self.shown=false end
 function backdrop:Show() nativeCosmeticWrite('showed Blizzard\'s meter backdrop');self.shown=true end
 local window=nativeFrame({
  Header={}, SessionTimer={}, SessionDropdown={SessionName={}}, DamageMeterTypeDropdown={TypeName={}}, shown=true,
  MinimizeContainer=nativeFrame({
   shown=true,
   Background=backdrop, NotActive={}, ScrollBox=not uninitialized and box or false, LocalPlayerEntry=newRow(),
   SourceWindow=nativeFrame({Background={}, ScrollBox=detail, shown=true}),
  }),
 })
 _G['DamageMeterSessionWindow'..index]=window
 return window, box.rows, detail.rows, box
end

opts={damageMeter=true}
DakUnitFramesDB={options=opts}
addon={ApplyNativeUIFont=function(label, styled) nativeCosmeticWrite('styled a native meter font'); label.styled=styled end}

function shownChrome()
 local count=0
 for _,frame in ipairs(ownedChrome) do
  if frame.shown then
   for _,texture in ipairs(frame.regions) do
    if texture.shown and texture.color then count=count+1 end
   end
  end
 end
 return count
end

local secretNumber={}
if isolatedChrome then issecretvalue=function(value) return value==secretNumber end end
local function nativeNumber(value,field)
 if issecretvalue(value) then
  assert(not nativeWrite, "Native meter cannot compare secret "..field.." after Dak "..tostring(nativeWrite))
  return 1
 end
 return value
end

function verifyNativeRefresh(window, rows, detailRows)
 -- Model the two comparisons in Refresh: row initialization (fresh or reused)
 -- and session-timer update. These can both execute with secret inputs.
 local function initEntries(entries)
  for _,entry in pairs(entries) do
   assert(nativeNumber(secretNumber,'specIconID')~=0)
   checkFill(entry,false)
   assert(not entry.StatusBar.Value.styled and not entry.StatusBar.Name.styled)
  end
 end
 initEntries(rows)
 initEntries(detailRows)
 initEntries({window.MinimizeContainer.LocalPlayerEntry})
 assert(nativeNumber(secretNumber,'durationSeconds')~=0)
 assert(not window.SessionTimer.styled, 'Dak styled the active session timer')
 assert(not nativeRowScans, 'Dak scanned Blizzard\'s recycled meter entries')
end

function checkFill(row, flat)
 local fill=row.fill
 assert(fill.texture==(flat and flatTexture or nativeTexture), 'unexpected meter bar texture')
 assert(fill.atlas==(not flat and nativeAtlas or nil), 'unexpected meter bar atlas')
 assert(fill.tint[1]==.3 and fill.tint[2]==.6 and fill.tint[3]==.9, 'native fill tint changed')
end
''')
    addon = lua.globals().addon
    lua.globals().compactIdle = compact_idle
    lua.execute(options_source, "DakUnitFrames", addon)
    lua.execute(meter_source, "DakUnitFrames", addon)
    if isolated_chrome:
        lua.execute(r'''
addon.InitializeDamageMeter()
local meter, rows, spells=newWindow(1)
loadNativeMeter()
fire('ADDON_LOADED','Blizzard_DamageMeter')
tick()
verifyNativeRefresh(meter,rows,spells)
local primaryChrome=shownChrome()
assert(primaryChrome>0,'the active meter lost its independent Dak artwork')

combat=true
fire('PLAYER_REGEN_DISABLED')
local combatChrome=shownChrome()
assert(combatChrome>primaryChrome,'the active meter body has no Dak artwork in combat')
meter.MinimizeContainer.shown=false
tick()
assert(shownChrome()<combatChrome and shownChrome()>0,'minimizing the meter should retain its header artwork')
meter.MinimizeContainer.shown=true
rows[2],spells[2]=newRow(),newRow()
local secondary, moreRows, moreSpells=newWindow(2)
tick()
verifyNativeRefresh(meter,rows,spells)
verifyNativeRefresh(secondary,moreRows,moreSpells)
combat=false
fire('PLAYER_REGEN_ENABLED')
tick()
assert(shownChrome()>primaryChrome,'late-created meter did not get its own Dak artwork')
local twoWindows=shownChrome()
meter.shown=false
tick()
assert(shownChrome()<twoWindows and shownChrome()>0,'native window hiding left detached Dak artwork visible')
meter.shown=true
tick()
assert(shownChrome()==twoWindows,'native window reopening did not restore Dak artwork')

opts.damageMeterFlatBars=false
opts.damageMeterOutline=true
addon.RefreshDamageMeter()
tick()
verifyNativeRefresh(meter,rows,spells)
assert(shownChrome()>0,'refreshing a skin option unexpectedly hid the meter artwork')

opts.damageMeter=false
addon.RefreshDamageMeter()
tick()
assert(shownChrome()==0,'disabling the meter skin left independent artwork visible')
verifyNativeRefresh(meter,rows,spells)
verifyNativeRefresh(secondary,moreRows,moreSpells)
''')
        print("PASS: Damage meter artwork is isolated from native row and duration refreshes with secret data")
        return
    lua.execute(r'''
assert(opts.damageMeterFlatBars==nil and addon.OptionEnabled('damageMeterFlatBars'))
addon.InitializeDamageMeter()
tick()
local window, rows, spells=newWindow(1)
local pinned=window.MinimizeContainer.LocalPlayerEntry
local secondary, secondaryRows, _, secondaryBox=newWindow(2,true)
secondary.MinimizeContainer.Background.shown=false
combat=true
loadNativeMeter()
fire('ADDON_LOADED','Blizzard_DamageMeter')
tick()
checkFill(rows[1],false)
assert(not window.SessionTimer.styled and #window.decorations==0)
combat=false
fire('PLAYER_REGEN_ENABLED')
tick()
checkFill(rows[1],true)
checkFill(spells[1],true)
checkFill(pinned,true)
assert(window.SessionTimer.styled and rows[1].StatusBar.Value.styled)
assert(window.decorations[1].shown and window.MinimizeContainer.decorations[1].shown)
checkFill(secondaryRows[1],false)

if compactIdle then
 local minimize=window.MinimizeContainer
 local header=window.decorations[1]
 local body=minimize.decorations[1]
 assert(not minimize.Background.shown, 'The original decorative backdrop must not leave an empty rectangle')
 minimize.SourceWindow.shown=false
 pinned.visible=false
 rows[1].visible=false
 tick()
 assert(header.shown and not body.shown, 'An empty meter should render as header-only')
 rows[1].visible=true
 tick()
 assert(body.shown, 'A newly visible native row needs the meter backdrop')
 rows[1].visible=false
 pinned.visible=true
 tick()
 assert(body.shown, 'The pinned player row needs the meter backdrop')
 pinned.visible=false
 tick()
 assert(not body.shown)
 combat=true
 fire('PLAYER_REGEN_DISABLED')
 assert(header.shown and body.shown and not minimize.Background.shown,
  'Only the Dak backdrop should return at the start of combat')
 combat=false
 fire('PLAYER_REGEN_ENABLED')
 assert(header.shown and not body.shown, 'An empty meter should compact when combat ends')
 minimize.SourceWindow.shown=true
 rows[1].visible=true
end

secondary.MinimizeContainer.ScrollBox=secondaryBox
rows[2]=newRow()
spells[2]=newRow()
tick()
checkFill(rows[2],true)
checkFill(spells[2],true)
checkFill(secondaryRows[1],true)

combat=true
rows[3]=newRow()
local third, thirdRows=newWindow(3)
tick()
checkFill(rows[3],false)
checkFill(thirdRows[1],false)
assert(not third.SessionTimer.styled and #third.decorations==0)
opts.damageMeterFlatBars=false
addon.RefreshDamageMeter()
tick()
checkFill(rows[1],true)
combat=false
fire('PLAYER_REGEN_ENABLED')
tick()
assert(not addon.OptionEnabled('damageMeterFlatBars'))
checkFill(rows[1],false)
checkFill(spells[1],false)
checkFill(pinned,false)
checkFill(thirdRows[1],false)
assert(rows[3].StatusBar.Name.styled and third.SessionTimer.styled)

opts.damageMeterFlatBars=true
addon.RefreshDamageMeter()
tick()
checkFill(rows[3],true)
checkFill(thirdRows[1],true)
opts.damageMeter=false
addon.RefreshDamageMeter()
tick()
checkFill(rows[3],false)
assert(window.SessionTimer.styled==false and rows[3].StatusBar.Name.styled==false)
assert(window.decorations[1].shown==false and window.MinimizeContainer.decorations[1].shown==false)
assert(window.MinimizeContainer.Background.shown, 'Disabling the skin should restore the original backdrop')
assert(not secondary.MinimizeContainer.Background.shown, 'Disabling the skin should keep a previously hidden backdrop hidden')
''')
    print("PASS: Damage meter chrome and flat fills without native hooks, geometry, or data access")
    if compact_idle:
        print("PASS: Empty meter header, visible and pinned rows, and combat backdrop restoration")


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_damage_meter_taint(
        *(root.joinpath(name).read_text() for name in ("DamageMeter.lua", "Options.lua", "NativeLayout.lua")),
        compact_idle=True, isolated_chrome=True,
    )
