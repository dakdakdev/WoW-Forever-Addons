"""Exercise the Forever talent skin with Blizzard's on-demand Player Spells window."""

from pathlib import Path

from lupa.lua51 import LuaRuntime

from test_auction_drag import WINDOW_MOCK


SETUP = r'''
local Frame=getmetatable(UIParent).__index
function Frame:CreateTexture(_,layer,_,sublevel)
 local texture=widget(self)
 texture.dakTexture=true
 texture.layer,texture.sublevel=layer,sublevel
 return texture
end
function Frame:SetColorTexture(...) self.color={...} end
function Frame:IsVisible() return self:IsShown() and (not self.parent or self.parent:IsVisible()) end
function Frame:IsForbidden() return self.forbidden==true end
function Frame:GetObjectType() return self.kind or 'Frame' end
function Frame:GetChildren()
 local children={}
 for _,item in ipairs(all) do
  if item.parent==self and (item.kind==nil or item.kind=='Button') and not item.dakTexture then
   children[#children+1]=item
  end
 end
 return unpack(children)
end
function Frame:GetRegions()
 local regions={}
 for _,item in ipairs(all) do
  if item.parent==self and (item.kind=='Texture' or item.kind=='FontString' or item.dakTexture) then
   regions[#regions+1]=item
  end
 end
 return unpack(regions)
end
function Frame:GetFontString() return self.Label end
function Frame:GetAtlas() return self.atlas end
function Frame:SetVertexColor(...) self.vertex={...} end
function Frame:GetVertexColor() return unpack(self.vertex or {1,1,1,1}) end
function Frame:Click() if self.scripts.OnClick then self.scripts.OnClick(self) end end

local timers={}
C_Timer={After=function(_,callback) timers[#timers+1]=callback end}
function flush()
 for _=1,10 do
  if #timers==0 then return end
  local pending=timers
  timers={}
  for _,callback in ipairs(pending) do callback() end
 end
 assert(#timers==0,'the talent skin repeatedly scheduled itself')
end
function fire(event,...)
 for _,frame in ipairs(all) do
  if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame,event,...) end
 end
 flush()
end

talentSkinEnabled=true
combat=false
function InCombatLockdown() return combat end
function hooksecurefunc(object,method,callback)
 local original=object[method]
 assert(type(original)=='function')
 object[method]=function(...)
  local results={original(...)}
  callback(...)
  return unpack(results)
 end
end

addon={
 OptionEnabled=function(key) return key=='talents' and talentSkinEnabled end,
 OptionValue=function() return nil end,
}
C_AddOns={IsAddOnLoaded=function() return false end}
function C_AddOns.LoadAddOn() error('skin should wait for Blizzard to load the talent window') end
function PlayerSpellsFrame_LoadUI() error('skin should not force the native frame to load') end

stockFace='Fonts\\FRIZQT__.TTF'
local function font(parent,caption)
 local result=widget(parent)
 result.kind,result.face,result.size,result.flags='FontString',stockFace,14,''
 result.text,result.shadow,result.offset=caption,{0,0,0,.5},{0,0}
 function result:SetFont(face,size,flags) self.face,self.size,self.flags=face,size,flags; return true end
 function result:GetFont() return self.face,self.size,self.flags end
 function result:SetShadowColor(...) self.shadow={...} end
 function result:GetShadowColor() return unpack(self.shadow) end
 function result:SetShadowOffset(...) self.offset={...} end
 function result:GetShadowOffset() return unpack(self.offset) end
 function result:GetText() return self.text end
 return result
end
local function art(parent,atlas,alpha)
 local region=widget(parent)
 region.kind,region.atlas,region.alpha='Texture',atlas,alpha or 1
 return region
end

function makePlayerSpells()
 local host=widget(UIParent)
 host:SetPoint('TOP',UIParent,'TOP',0,-41)
 host.Bg=art(host,'character-panel-background',.7)
 host.NineSlice=widget(host)
 host.NineSlice.alpha=.8
 host.TitleContainer=widget(host)
 host.TitleContainer.TitleText=font(host.TitleContainer,'Talents')
 host.SpellBookFrame=widget(host)
 host.SpellBookFrame.Label=font(host.SpellBookFrame,'Spellbook')
 local view=widget(host)
 view.Background=art(view,'Talents-Background-c60')
 view.ClassBackground=art(view,'talents-background-priest-shadow')
 view.BackgroundBorder=art(view,'Talents-inner-frame-c60')
 view.DividerHorizontalLeft=art(view,'Talents-divider-left-c60')
 view.ClassCurrencyDisplay=widget(view)
 view.ClassCurrencyDisplay.UnspentLabel=font(view.ClassCurrencyDisplay,'Unspent Points')
 view.ClassCurrencyDisplay.CurrentAmountContainer=widget(view.ClassCurrencyDisplay)
 view.ClassCurrencyDisplay.CurrentAmountContainer.CurrencyAmount=font(view.ClassCurrencyDisplay.CurrentAmountContainer,'3')
 view.ActiveSpec=widget(view)
 view.ActiveSpec.ActiveLabel=font(view.ActiveSpec,'Active')
 view.SearchBox=font(view,'Search')
 function view:RefreshTreeHeaders()
  local header=widget(self)
  header.Name=font(header,'Shadow')
  header.Text=font(header,'31')
  self.treeHeaders={header}
 end
 view:RefreshTreeHeaders()
 view.TalentNode=widget(view)
 view.TalentNode.kind='Button'
 view.TalentNode.Icon=art(view.TalentNode,'talent-icon')
 view.TalentNode.Rank=font(view.TalentNode,'2/5')
 view.TalentNode:SetScript('OnClick',function(self) self.rankStaged=(self.rankStaged or 2)+1 end)
 view.ApplyButton=widget(view)
 view.ApplyButton.kind='Button'
 view.ApplyButton.Label=font(view.ApplyButton,'Apply Changes')
 view.ApplyButton:SetScript('OnClick',function() view.rankApplied=view.TalentNode.rankStaged end)
 view:Hide()
 host:Hide()
 host.TalentsFrame=view
 PlayerSpellsFrame=host
 return host,view
end

function chromeStats(host,view)
 local count,shown,dark=0,0,0
 for _,item in ipairs(all) do
  if item.dakTexture and (item.parent==host or item.parent==view) then
   count=count+1
   if item:IsShown() then
    shown=shown+1
    local color=item.color
    if color and color[1]<color[2] and color[2]<color[3] and color[1]<.2 and color[4]>.5 then dark=dark+1 end
   end
  end
 end
 return count,shown,dark
end
'''


CHECKS = r'''
local dakFace='Interface\\AddOns\\DakUnitFrames\\Media\\LiberationSans-Bold.ttf'
addon.InitializeTalents()
assert(not PlayerSpellsFrame,'initialization opened Blizzard Player Spells')
local host,view=makePlayerSpells()
local title=host.TitleContainer.TitleText
local stockNodeClick=view.TalentNode.scripts.OnClick
local stockApplyClick=view.ApplyButton.scripts.OnClick
local point,anchor,relativePoint,x,y=host:GetPoint()
fire('ADDON_LOADED','Blizzard_PlayerSpells')
assert(not host:IsShown() and not view:IsShown(),'loading the window should not open it')
host:Show()
flush()
assert(title.face==stockFace and host.SpellBookFrame.Label.face==stockFace,
       'the talent skin leaked onto the spellbook tab')

host.SpellBookFrame:Hide()
view:Show()
flush()
local count,shown,dark=chromeStats(host,view)
assert(count>0 and shown>0 and dark>0,'a dark Dak background was not applied')
assert(host.NineSlice:GetAlpha()==0,'the stock talent border still shows')
assert(title.face==dakFace and title.size==14 and title.text=='Talents','title styling changed the native text or size')
assert(view.ApplyButton.Label.face==dakFace and view.ClassCurrencyDisplay.UnspentLabel.face==dakFace,
       'native talent control labels kept their stock fonts')
assert(view.treeHeaders[1].Name.face==dakFace and view.treeHeaders[1].Text.face==dakFace,
       'tree header labels were not styled')
view:RefreshTreeHeaders()
flush()
assert(view.treeHeaders[1].Name.face==dakFace and view.treeHeaders[1].Text.face==dakFace,
       'fresh tree header labels were not styled')
assert(view.ClassBackground:IsShown() and view.ClassBackground:GetAlpha()>0
       and view.ClassBackground:GetAlpha()<1 and view.ClassBackground.atlas=='talents-background-priest-shadow',
       'native talent class art was lost')
assert(view.TalentNode.Icon:GetAlpha()==1 and view.TalentNode.Rank.text=='2/5',
       'native talent icons or ranks changed')
assert(view.TalentNode.scripts.OnClick==stockNodeClick and view.ApplyButton.scripts.OnClick==stockApplyClick,
       'talent or apply click was overridden')
view.TalentNode:Click()
view.ApplyButton:Click()
assert(view.rankApplied==3,'native talent spend and apply controls stopped responding')
local nowPoint,nowAnchor,nowRelativePoint,nowX,nowY=host:GetPoint()
assert(nowPoint==point and nowAnchor==anchor and nowRelativePoint==relativePoint and nowX==x and nowY==y,
       'skinning repositioned the talent window')

view:Hide()
host.SpellBookFrame:Show()
flush()
local _,remaining=chromeStats(host,view)
assert(remaining==0,'Dak talent chrome remained on the spellbook')
assert(title.face==stockFace and host.NineSlice:GetAlpha()==.8,'native style did not return on tab switch')
assert(view.ClassBackground:GetAlpha()==1 and view.ApplyButton.Label.face==stockFace
       and view.treeHeaders[1].Name.face==stockFace,'stock talent art and labels were not restored')
host.SpellBookFrame:Hide()
view:Show()
flush()
assert(chromeStats(host,view)==count and title.face==dakFace,'reopening reused neither the skin nor the render state')

talentSkinEnabled=false
addon.RefreshTalents()
flush()
assert(title.face==stockFace and host.NineSlice:GetAlpha()==.8,'disabling did not restore native style')
assert(view.rankApplied==3,'disabling the skin reset gameplay state')

combat=true
talentSkinEnabled=true
addon.RefreshTalents()
flush()
assert(title.face==stockFace,'the talent skin touched the window during combat')
combat=false
fire('PLAYER_REGEN_ENABLED')
assert(title.face==dakFace and chromeStats(host,view)==count,'leaving combat did not reapply and reuse the talent skin')
'''


def verify_talents_skin(typography, chrome, talents):
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(SETUP)
    addon = lua.globals().addon
    lua.execute(typography, "DakUnitFrames", addon)
    lua.execute(chrome, "DakUnitFrames", addon)
    lua.execute(talents, "DakUnitFrames", addon)
    lua.execute(CHECKS)
    print("PASS: deferred Forever talent skin, native talent controls, tab restoration and combat-safe refresh")


if __name__ == "__main__":
    addon = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    sources = ((addon / name).read_text() for name in ("Typography.lua", "WindowChrome.lua", "Talents.lua"))
    verify_talents_skin(*sources)
