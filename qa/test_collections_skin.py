"""Exercise the Forever Collections skin against the native window lifecycle."""

from pathlib import Path

from lupa.lua51 import LuaRuntime

from test_auction_drag import WINDOW_MOCK


SETUP = r'''
local Frame=getmetatable(UIParent).__index
function Frame:CreateTexture()
 local texture=widget(self)
 texture.isTexture=true
 return texture
end
function Frame:GetRegions()
 local regions={}
 for _,frame in ipairs(all) do
  if frame:GetParent()==self and frame.isTexture then regions[#regions+1]=frame end
 end
 return unpack(regions)
end
function Frame:GetChildren()
 local children={}
 for _,frame in ipairs(all) do
  if frame:GetParent()==self and not frame.isTexture then children[#children+1]=frame end
 end
 return unpack(children)
end
function Frame:GetAtlas() return self.atlas end
function Frame:SetColorTexture(...) self.tint={...} end
function Frame:GetFontString() return self.Label end
function Frame:IsForbidden() return self.forbidden==true end
function Frame:Click() self.scripts.OnClick(self) end
function Frame:ForEachFrame(callback)
 for _,row in ipairs(self.rows) do callback(row) end
end
function Frame:RegisterCallback() end

function sendEvent(event,...)
 for _,frame in ipairs(all) do
  if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame,event,...) end
 end
end

stockFace='Fonts\\FRIZQT__.TTF'
local function font(parent,text,color)
 local result=widget(parent)
 result.face,result.size,result.flags,result.text,result.textColor=stockFace,12,'',text,color
 function result:SetFont(face,size,flags) self.face,self.size,self.flags=face,size,flags;return true end
 function result:GetFont() return self.face,self.size,self.flags end
 return result
end
local function control(parent,caption)
 local result=widget(parent)
 result.Label=font(result,caption)
 result:SetScript('OnClick',function(self) self.clicks=(self.clicks or 0)+1 end)
 return result
end
local function art(parent,atlas,alpha)
 local result=parent:CreateTexture()
 result.atlas,result.alpha=atlas,alpha
 return result
end
local function grid(pane)
 local result=widget(pane)
 result.BackgroundTile=art(result,'collections-background-tile',1)
 result.Corner=art(result,'collections-background-corner',.8)
 return result
end

combat,collectionsEnabled,auroraLoaded=false,true,false
function InCombatLockdown() return combat end
addon={OptionEnabled=function(key) return key=='collections' and collectionsEnabled end}
C_AddOns={
 IsAddOnLoaded=function(name) return name=='Aurora' and auroraLoaded end,
 LoadAddOn=function() error('The skin must wait for Blizzard to load Collections') end,
}

function hooksecurefunc(owner,name,callback)
 if type(owner)=='string' then owner,name,callback=_G,owner,name end
 local original=owner[name]
 assert(type(original)=='function')
 owner[name]=function(...)
  local results={original(...)}
  callback(...)
  return unpack(results)
 end
end

ScrollUtil={
 AddInitializedFrameCallback=function(box,callback) box.initializeRow=callback end,
 AddReleasedFrameCallback=function(box,callback) box.releaseRow=callback end,
}

function newPetRow(name)
 local row=control(PetJournal.ScrollBox,name)
 row.name=font(row,name,'gold')
 row.subName=font(row,'Critter','gray')
 row.selectedTexture=art(row,'PetList-ButtonSelect',1)
 PetJournal.ScrollBox.rows[#PetJournal.ScrollBox.rows+1]=row
 return row
end

function loadCollections()
 local host=widget(UIParent)
 host:Hide()
 host:SetPoint('CENTER',UIParent,'CENTER',0,0)
 host.TitleContainer=widget(host)
 host.TitleContainer.TitleText=font(host.TitleContainer,'Mounts')
 host.CloseButton=control(host,'Close')
 host.Bg=art(host,'collections-original-bg',.8)
 host.NineSlice=widget(host)
 host.NineSlice.alpha=.7
 host.TabContainer={PetsTab=control(host,'Pets'),ToysTab=control(host,'Toys')}
 MountJournal=widget(host)
 MountJournal.MountDisplay=widget(MountJournal)
 MountJournal.MountDisplay.YesMountsTex=art(MountJournal.MountDisplay,'mount-model-background',1)
 MountJournal.MountDisplay.ModelScene=widget(MountJournal.MountDisplay)
 PetJournal=widget(host)
 PetJournal.SummonButton=control(PetJournal,'Summon')
 PetJournal.ScrollBox=widget(PetJournal)
 PetJournal.ScrollBox.rows={}
 PetJournal.PetCard=widget(PetJournal)
 PetJournal.PetCard.PetBackground=art(PetJournal.PetCard,'pet-model-background',1)
 PetJournal.PetCard.PetInfo=widget(PetJournal.PetCard)
 PetJournal.PetCard.PetInfo.name=font(PetJournal.PetCard.PetInfo,'Tabby Cat')
 newPetRow('Tabby Cat')
 ToyBox=widget(host)
 ToyBox.iconsFrame=grid(ToyBox)
 ToyBox.iconsFrame.spellButton1=control(ToyBox.iconsFrame,'Click Toy')
 ToyBox.iconsFrame.spellButton1.name=font(ToyBox.iconsFrame.spellButton1,'Toy')
 ToyBox.iconsFrame.spellButton1.cooldown=widget(ToyBox.iconsFrame.spellButton1)
 ToyBox.searchBox=font(ToyBox,'Search')
 ToyBox.FilterDropdown=control(ToyBox,'Filter')
 ToyBox.PagingFrame={PageText=font(ToyBox,'1/3'),NextPageButton=control(ToyBox,'Next')}
 HeirloomsJournal=widget(host)
 HeirloomsJournal.iconsFrame=grid(HeirloomsJournal)
 function HeirloomsJournal:LayoutCurrentPage()
  local card=control(self.iconsFrame,'Heirloom')
  card.name=font(card,'Heirloom')
  self.heirloomEntryFrames={card}
 end
 HeirloomsJournal:LayoutCurrentPage()
 WardrobeCollectionFrame=widget(host)
 WardrobeCollectionFrame.ItemsTab=control(WardrobeCollectionFrame,'Items')
 WardrobeCollectionFrame.ItemsCollectionFrame=grid(WardrobeCollectionFrame)
 WardrobeCollectionFrame.SetsCollectionFrame=widget(WardrobeCollectionFrame)
 WardrobeCollectionFrame.SetsCollectionFrame.DetailsFrame={Name=font(WardrobeCollectionFrame,'Set')}
 function WardrobeCollectionFrame:SetTab(id) self.currentTab=id end
 local pages={MountJournal,PetJournal,ToyBox,HeirloomsJournal,WardrobeCollectionFrame}
 host.selected=1
 function CollectionsJournal_UpdateSelectedTab(self)
  for i,page in ipairs(pages) do page:SetShown(i==self.selected) end
  self.TitleContainer.TitleText.text=({'Mounts','Pets','Toys','Heirlooms','Appearances'})[self.selected]
 end
 function host:Select(tab) self.selected=tab;CollectionsJournal_UpdateSelectedTab(self) end
 host:SetScript('OnShow',CollectionsJournal_UpdateSelectedTab)
 host.TabContainer.PetsTab:SetScript('OnClick',function() host:Select(2) end)
 host.TabContainer.ToysTab:SetScript('OnClick',function() host:Select(3) end)
 CollectionsJournal=host
 return host
end
'''


def verify_collections_skin(typography_source, chrome_source, source):
    lua = LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute(SETUP)
    lua.execute("function loadSource(src) assert(loadstring(src))('DakUnitFrames',addon) end")
    for code in (typography_source, chrome_source, source):
        lua.globals().loadSource(code)
    lua.execute(r'''
local dak='Interface\\AddOns\\DakUnitFrames\\Media\\LiberationSans-Bold.ttf'
addon.InitializeCollections()
assert(CollectionsJournal==nil)
local host=loadCollections()
local stockAnchor,stockClose=host.points[1],host.CloseButton.scripts.OnClick
sendEvent('ADDON_LOADED','Blizzard_Collections')
assert(host.Bg.alpha==.8 and host.NineSlice.alpha==.7)
host:Show()
assert(host.Bg.alpha==0 and host.NineSlice.alpha==0)
assert(host.TitleContainer.TitleText.face==dak)
assert(MountJournal.MountDisplay.YesMountsTex.alpha<1)
assert(MountJournal.MountDisplay.ModelScene.shown and MountJournal.MountDisplay.ModelScene.alpha==1)
local newChrome=0
for _,region in ipairs({host:GetRegions()}) do if region.tint then newChrome=newChrome+1 end end
assert(newChrome==6)
host.TabContainer.PetsTab:Click()
assert(PetJournal.shown and not MountJournal.shown and host.TitleContainer.TitleText.text=='Pets')
assert(PetJournal.PetCard.PetInfo.name.face==dak)
local box=PetJournal.ScrollBox
local row=newPetRow('Raptor')
box.initializeRow(addon,row)
assert(row.name.face==dak and row.name.textColor=='gold' and row.subName.textColor=='gray')
assert(row.selectedTexture.alpha==1 and row.selectedTexture.shown)
box.releaseRow(addon,row)
assert(row.name.face==stockFace)
PetJournal.SummonButton:Click()
assert(PetJournal.SummonButton.clicks==1)
host.TabContainer.ToysTab:Click()
local toy=ToyBox.iconsFrame.spellButton1
assert(toy.name.face==dak and ToyBox.searchBox.face==dak and ToyBox.PagingFrame.PageText.face==dak)
assert(ToyBox.iconsFrame.BackgroundTile.alpha<1 and ToyBox.iconsFrame.Corner.alpha<.8)
toy:Click()
ToyBox.PagingFrame.NextPageButton:Click()
assert(toy.clicks==1 and toy.cooldown.shown and toy.cooldown.alpha==1)
assert(ToyBox.PagingFrame.NextPageButton.clicks==1)
host:Select(4)
HeirloomsJournal:LayoutCurrentPage()
assert(HeirloomsJournal.heirloomEntryFrames[1].name.face==dak)
host:Select(5)
WardrobeCollectionFrame:SetTab(2)
assert(WardrobeCollectionFrame.currentTab==2)
assert(WardrobeCollectionFrame.ItemsTab.Label.face==dak)
assert(WardrobeCollectionFrame.SetsCollectionFrame.DetailsFrame.Name.face==dak)
assert(host.points[1]==stockAnchor and host.CloseButton.scripts.OnClick==stockClose)
local objects=#all
host:Hide();host:Show();host:Select(3)
assert(#all==objects)
combat=true;collectionsEnabled=false;addon.RefreshCollections()
assert(host.Bg.alpha==0 and toy.name.face==dak)
combat=false;sendEvent('PLAYER_REGEN_ENABLED')
assert(host.Bg.alpha==.8 and host.NineSlice.alpha==.7 and toy.name.face==stockFace)
assert(ToyBox.iconsFrame.BackgroundTile.alpha==1 and ToyBox.iconsFrame.Corner.alpha==.8)
assert(PetJournal.PetCard.PetBackground.alpha==1)
collectionsEnabled=true;addon.RefreshCollections()
assert(toy.name.face==dak)
auroraLoaded=true;sendEvent('ADDON_LOADED','Aurora')
assert(toy.name.face==stockFace and host.Bg.alpha==.8)
''')
    print("PASS: Collections navy chrome and all five native tabs, pooled rows, native controls, and combat-safe restoration")


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_collections_skin(*(root.joinpath(f"{name}.lua").read_text() for name in ("Typography", "WindowChrome", "Collections")))
