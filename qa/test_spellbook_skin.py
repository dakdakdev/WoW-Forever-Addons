"""Verify the spellbook skin shares a frame with talents without sharing options."""
from pathlib import Path

from lupa.lua51 import LuaRuntime

from test_auction_drag import WINDOW_MOCK
from test_talents_skin import SETUP


SPELLBOOK_MOCK = r'''
local callbacks={}
EventRegistry={}
function EventRegistry:RegisterCallback(event,callback,owner)
 callbacks[event]={owner,callback}
end
function EventRegistry:TriggerEvent(event)
 local callback=callbacks[event]
 if callback then callback[2](callback[1]) end
end

spellbookEnabled=true
local oldOptionEnabled=addon.OptionEnabled
addon.OptionEnabled=function(key)
 if key=='spellbook' then return spellbookEnabled end
 return oldOptionEnabled(key)
end

function makeBookLabel(parent,caption)
 local label=widget(parent)
 label.face,label.size,label.flags=stockFace,16,''
 label.text,label.color=caption,{.20,.13,.06,1}
 function label:GetFont() return self.face,self.size,self.flags end
 function label:SetFont(face,size,flags) self.face,self.size,self.flags=face,size,flags end
 function label:GetTextColor() return unpack(self.color) end
 function label:SetTextColor(...) self.color={...} end
 return label
end

function makeSpellRow(pages,spellName)
 local row=widget(pages)
 row.Name=makeBookLabel(row,spellName)
 row.SubName=makeBookLabel(row,'Rank 2')
 row.RequiredLevel=makeBookLabel(row,'Requires level 8')
 row.Button=widget(row)
 row.Button.Icon=widget(row.Button)
 row.Button:SetScript('OnClick',function(self) self.casts=(self.casts or 0)+1 end)
 row.Button:SetScript('OnDragStart',function(self) self.pickup=true end)
 return row
end

function makeSpellBook(host)
 local book=host.SpellBookFrame
 book.BookBGHalved=widget(book)
 book.BookBGLeft=widget(book)
 book.BookBGRight=widget(book)
 book.TopBar=widget(book)
 book.SearchBox=makeBookLabel(book,'Search spells')
 book.PagedSpellsFrame=widget(book)
 local pages=book.PagedSpellsFrame
 pages.PagingControls=widget(pages)
 pages.PagingControls.PageText=makeBookLabel(pages.PagingControls,'1/2')
 pages.rows={makeSpellRow(pages,'Fireball')}
 local header=widget(pages)
 header.Text=makeBookLabel(header,'Fire')
 pages.rows[2]=header
 function pages:EnumerateFrames() return ipairs(self.rows) end
 return book
end
'''


CHECKS = r'''
local dakFace='Interface\\AddOns\\DakUnitFrames\\Media\\LiberationSans-Bold.ttf'
addon.InitializeTalents()
assert(not PlayerSpellsFrame,'skinning forced a Blizzard load')
local host,talents=makePlayerSpells()
local book=makeSpellBook(host)
local pages=book.PagedSpellsFrame
local title=host.TitleContainer.TitleText
local spec=widget(host)
spec.Label=makeBookLabel(spec,'Specialization')
spec:Hide()
book:Hide()
fire('ADDON_LOADED','Blizzard_PlayerSpells')
host:Show()
book:Show()

local first,header=pages.rows[1],pages.rows[2]
assert(title.face==dakFace and host.NineSlice:GetAlpha()==0 and book.TopBar:GetAlpha()<1)
assert(first.Name.face==dakFace and first.SubName.face==dakFace and first.RequiredLevel.face==dakFace)
assert(header.Text.face==dakFace and pages.PagingControls.PageText.face==dakFace)
assert(first.Name:GetTextColor()==.20 and first.Name.flags=='' and first.Name.size==16,
       'page skin altered the native ink, outline or text size')
assert(book.BookBGHalved:GetAlpha()>.9 and book.BookBGRight:GetAlpha()>.9,
       'page backdrop lost contrast against dark native labels')
assert(first.Button.Icon:GetAlpha()==1 and first.Button.Icon:IsShown())
first.Button:Click()
first.Button.scripts.OnDragStart(first.Button)
assert(first.Button.casts==1 and first.Button.pickup,'spell cast or pickup was overridden')
local total=chromeStats(host,book)

local second=makeSpellRow(pages,'Scorch')
pages.rows[1]=second
EventRegistry:TriggerEvent('PlayerSpellsFrame.SpellBookFrame.DisplayedSpellsChanged')
assert(second.Name.face==dakFace,'recycled page was not styled')
assert(chromeStats(host,book)==total,'a page change created duplicate chrome')

spellbookEnabled=false
addon.RefreshTalents()
assert(title.face==stockFace and book.TopBar:GetAlpha()==1 and host.NineSlice:GetAlpha()==.8)
assert(first.Name.face==stockFace and second.Name.face==stockFace,'pooled spell labels not restored')
book:Hide()
talents:Show()
assert(title.face==dakFace and talents.treeHeaders[1].Name.face==dakFace,'spellbook switch disabled talents')
talentSkinEnabled=false
addon.RefreshTalents()
assert(title.face==stockFace)

talents:Hide()
spec:Show()
spellbookEnabled=true
addon.RefreshTalents()
assert(title.face==stockFace and spec.Label.face==stockFace and host.NineSlice:GetAlpha()==.8)
spec:Hide()
combat=true
book:Show()
assert(title.face==stockFace,'combat applied a deferred skin change immediately')
combat=false
fire('PLAYER_REGEN_ENABLED')
assert(title.face==dakFace and second.Name.face==dakFace and chromeStats(host,book)==total)
'''


def verify_spellbook_skin(typography, chrome, talents):
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(SETUP)
    lua.execute(SPELLBOOK_MOCK)
    addon = lua.globals().addon
    for source in (typography, chrome, talents):
        lua.execute(source, "DakUnitFrames", addon)
    lua.execute(CHECKS)
    print("PASS: spellbook chrome, dynamic pages, native casting and pickup, tab isolation, and combat deferral")


if __name__ == "__main__":
    addon = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_spellbook_skin(*((addon / name).read_text() for name in ("Typography.lua", "WindowChrome.lua", "Talents.lua")))
