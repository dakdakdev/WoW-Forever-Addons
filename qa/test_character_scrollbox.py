"""Exercise the Character window with a native list that initializes after its pane opens."""

from pathlib import Path

from lupa.lua51 import LuaRuntime

from test_auction_drag import WINDOW_MOCK


def verify_character_scrollbox(character_source):
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(r'''
local Frame=getmetatable(UIParent).__index
function Frame:GetChildren() return unpack(self.children or {}) end

local function characterLabel()
 local text=widget()
 text.face='native'
 function text:GetFont() return self.face end
 function text:SetFont(value) self.face=value end
 return text
end

local function characterRow(box)
 local row=widget(box)
 row.text=characterLabel()
 function row:GetFontString() return self.text end
 return row
end

function InCombatLockdown() return false end
function hooksecurefunc(owner,method,callback)
 local original=owner[method]
 owner[method]=function(...)
  original(...)
  callback(...)
 end
end

addon={
 OptionEnabled=function(key) return key=='character' end,
 OptionValue=function() end,
 ApplyNativeUIFont=function(region,enabled) region:SetFont(enabled and 'Dak' or 'native') end,
}
CharacterFrame=widget(UIParent)
CharacterFrame.TitleContainer={TitleText=characterLabel()}
PaperDollFrame=widget(CharacterFrame)
SkillsFrame=widget(CharacterFrame)
function CharacterFrame:ShowSubFrame(tab) self.activeSubframe=tab end

local box=widget(SkillsFrame)
SkillsFrame.children={box}
box.enumerations,box.subscriptions,box.callbacks=0,0,{}
function box:GetView() return self.view end
function box:GetDataProvider() return self:GetView().rows end
function box:RegisterCallback(event,callback,owner)
 self.subscriptions=self.subscriptions+1
 self.callbacks[event]=function(row) callback(owner,row) end
end
function box:ForEachFrame(callback)
 self.enumerations=self.enumerations+1
 return self:GetView():ForEachFrame(callback)
end
function box:FinishInitializing()
 local view={rows={characterRow(self)}}
 function view:ForEachFrame(callback)
  for _,row in ipairs(self.rows) do callback(row) end
 end
 self.view=view
 self.callbacks.initialized(view.rows[1])
end
ScrollUtil={}
function ScrollUtil.AddInitializedFrameCallback(scrollBox,callback,owner,iterateExisting)
 if iterateExisting then scrollBox:ForEachFrame(callback) end
 scrollBox:RegisterCallback('initialized',callback,owner)
end
function ScrollUtil.AddReleasedFrameCallback(scrollBox,callback,owner)
 scrollBox:RegisterCallback('released',callback,owner)
end
TestScrollBox=box
''')
    lua.execute(character_source, "DakUnitFrames", lua.globals().addon)
    lua.execute(r'''
local box=TestScrollBox
addon.InitializeCharacterWindows()
CharacterFrame:ShowSubFrame('SkillsFrame')
assert(CharacterFrame.TitleContainer.TitleText:GetFont()=='Dak')
assert(box.enumerations==0 and box.subscriptions==2,'register without enumerating an uninitialized view')

box:FinishInitializing()
local row=box:GetView().rows[1]
assert(row.text:GetFont()=='Dak','native initialization styles late rows without requiring a reopen')
box.callbacks.released(row)
assert(row.text:GetFont()=='native','released rows restore their original fonts')

addon.RefreshCharacterWindows()
assert(box.enumerations==1 and box.subscriptions==2 and row.text:GetFont()=='Dak')
CharacterFrame:ShowSubFrame('PaperDollFrame')
assert(row.text:GetFont()=='native','switching panes restores previously styled rows')
box.view=nil
CharacterFrame:ShowSubFrame('SkillsFrame')
assert(box.enumerations==1 and box.subscriptions==2,'reopening tolerates a missing view without duplicate callbacks')
''')
    print("PASS: Character tabs skip uninitialized native ScrollBox views and style rows when Blizzard initializes them")


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_character_scrollbox((root / "CharacterWindows.lua").read_text())
