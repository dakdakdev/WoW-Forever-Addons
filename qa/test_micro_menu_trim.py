"""Check that the native menu surround is removed independently of button art."""

from pathlib import Path

from lupa.lua51 import LuaRuntime

from test_installer_action import ACTION_BAR_MOCK


def verify_micro_menu_trim(button_bar_source):
    lua = LuaRuntime()
    lua.execute(ACTION_BAR_MOCK)
    lua.execute(
        r'''
local frame=getmetatable(UIParent).__index
function frame:UnregisterEvent(event) self.events[event]=nil end
function frame:SetWidth(width) self.w=width end
function frame:SetHeight(height) self.h=height end
function frame:SetColorTexture(...) self.color={...} end
function frame:Show() self.shown=true end
function frame:Hide() self.shown=false end
function frame:CreateTexture()
 self.textures=self.textures or {}
 local texture=CreateFrame('Texture',nil,self)
 table.insert(self.textures,texture)
 return texture
end

function makeMenu(borderAlpha)
 local menu=CreateFrame('Frame','MicroMenu',UIParent)
 menu.BorderArt=CreateFrame('Texture',nil,menu)
 menu.BorderArt:SetAlpha(borderAlpha)
 menu.BackgroundArt=CreateFrame('Texture',nil,menu)
 menu.BackgroundArt:SetAlpha(.67)
 local button=CreateFrame('Button',nil,menu)
 button.layoutIndex=1
 button.Background=CreateFrame('Texture',nil,button)
 button.PushedBackground=CreateFrame('Texture',nil,button)
 button.scripts.OnClick=nativeClick
 function menu:GetChildren() return button end
 return menu,button
end
function nativeClick() return 'opened character sheet' end
function addonLoaded(name)
 for _,widget in ipairs(frames) do
  if widget.events.ADDON_LOADED and widget.scripts.OnEvent then
   widget.scripts.OnEvent(widget,'ADDON_LOADED',name)
  end
 end
end
'''
    )
    lua.execute(button_bar_source, "DakUnitFrames", lua.globals().addon)
    lua.execute(
        r'''
options.buttonBarMenuButtons=true
addon.InitializeButtonBar()

-- The micro menu can load after Dak UI. Its parent trim is separate from
-- the children, the native menu background, and the adjacent bag bar.
local menu,button=makeMenu(.83)
local bags=CreateFrame('Frame','BagsBar',UIParent)
bags.BorderArt=CreateFrame('Texture',nil,bags)
addonLoaded('Blizzard_MicroMenu')
assert(menu.BorderArt:GetAlpha()==0,'native gold menu surround is still visible')
assert(menu.BackgroundArt:GetAlpha()==.67 and bags.BorderArt:GetAlpha()==1)
assert(button.Background:GetAlpha()==0 and button.PushedBackground:GetAlpha()==1)
assert(button.scripts.OnClick==nativeClick and nativeClick()=='opened character sheet')
assert(button.textures[2].shown and button.textures[2].color[1]==.37,
       'individual slate button borders were changed')

options.buttonBarKeepArtwork=true
menu.BorderArt:SetAlpha(.55)
addon.RefreshButtonBar()
assert(menu.BorderArt:GetAlpha()==0 and button.Background:GetAlpha()==1)

options.buttonBarMenuButtons=false
combat=true
addon.RefreshButtonBar()
assert(menu.BorderArt:GetAlpha()==0)
combat=false
event('PLAYER_REGEN_ENABLED')
assert(menu.BorderArt:GetAlpha()==.83 and not button.textures[2].shown)

options.buttonBarMenuButtons=true
addon.RefreshButtonBar()
assert(menu.BorderArt:GetAlpha()==0)
local newMenu=makeMenu(.71)
addon.RefreshButtonBar()
assert(menu.BorderArt:GetAlpha()==.83 and newMenu.BorderArt:GetAlpha()==0)

ElvUI={{private={actionbar={enable=true}}}}
addon.RefreshButtonBar()
assert(newMenu.BorderArt:GetAlpha()==.71 and bags.BorderArt:GetAlpha()==1)
'''
    )
    print("PASS: native gold micro menu surround is hidden while bag and button art are preserved")


if __name__ == "__main__":
    verify_micro_menu_trim(Path("DakUnitFrames/ButtonBar.lua").read_text())
