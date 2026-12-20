"""Keep Blizzard's parchment typography when the Dak map skin is active."""

from pathlib import Path

from lupa.lua51 import LuaRuntime


def verify_world_map_quest_text(typography, world_map):
    lua = LuaRuntime()
    lua.execute(r'''
    local methods={}
    local fontMethods=setmetatable({}, {__index=methods})
    function widget(parent, isFont)
     local frame=setmetatable({alpha=1, shown=true, children={}, regions={}, hooks={}},
      {__index=isFont and fontMethods or methods})
     frame:SetParent(parent)
     return frame
    end
    function methods:SetParent(parent)
     local key=self.isRegion and 'regions' or 'children'
     if self.parent then
      local siblings=self.parent[key]
      for index,sibling in ipairs(siblings) do
       if sibling==self then table.remove(siblings,index);break end
      end
     end
     self.parent=parent
     if parent then table.insert(parent[key],self) end
    end
    function methods:GetParent() return self.parent end
    function methods:GetRegions() return unpack(self.regions) end
    function methods:GetChildren() return unpack(self.children) end
    function methods:CreateTexture() return widget(self) end
    function methods:SetPoint() end
    function methods:SetHeight() end
    function methods:SetWidth() end
    function methods:SetColorTexture(...) self.tint={...} end
    function methods:Show() self.shown=true end
    function methods:Hide() self.shown=false end
    function methods:GetAlpha() return self.alpha end
    function methods:SetAlpha(alpha) self.alpha=alpha end
    function methods:RegisterEvent() end
    function methods:UnregisterEvent() end
    function methods:SetScript() end
    function methods:HookScript(event,callback) self.hooks[event]=callback end
    function fontMethods:SetFont(...) self.face={...};return true end
    function fontMethods:GetFont() return unpack(self.face) end
    function fontMethods:SetShadowColor(...) self.shadow={...} end
    function fontMethods:GetShadowColor() return unpack(self.shadow) end
    function fontMethods:SetShadowOffset(...) self.offset={...} end
    function fontMethods:GetShadowOffset() return unpack(self.offset) end
    function CreateFrame() return widget() end
    function InCombatLockdown() return false end
    function hooksecurefunc(object, method, callback)
     if type(object)=='string' then object,method,callback=_G,object,method end
     local original=object[method]
     object[method]=function(...)
      original(...)
      callback(...)
     end
    end
    function font(parent,file,size,ink)
     local region=widget(nil,true)
     region.isRegion=true
     region:SetParent(parent)
     region:SetFont(file,size,'')
     region:SetShadowColor(0,0,0,0)
     region:SetShadowOffset(0,0)
     region.ink=ink
     return region
    end
    enabled=true
    addon={OptionEnabled=function(key) return key=='worldMap' and enabled end,
     OptionValue=function() return nil end}
    WorldMapFrame=widget()
    local border=widget(WorldMapFrame)
    WorldMapFrame.BorderFrame=border
    border.NineSlice=widget(border)
    border.TitleText=font(border,'Blizzard title',14,'gold')
    QuestMapFrame=widget(WorldMapFrame)
    WorldMapFrame.QuestLog=QuestMapFrame
    local pane=widget(QuestMapFrame)
    QuestMapFrame.QuestsFrame=pane
    questList=widget(pane)
    pane.ScrollFrame=questList
    questList.EmptyText=font(questList,'Blizzard labels',12,'white')
    local details=widget(pane)
    pane.DetailsFrame=details
    details.BackFrame=widget(details)
    back=font(details.BackFrame,'Blizzard labels',12,'gold')
    details.ScrollFrame=widget(details)
    parchment=widget(details.ScrollFrame)
    details.ScrollFrame.Contents=parchment
    details.RewardsFrameContainer=widget(details)
    rewards=widget(details.RewardsFrameContainer)
    questTitle=font(parchment,'Blizzard quest heading',16,'brown heading')
    questBody=font(parchment,'Blizzard quest body',13,'dark ink')
    reward=font(rewards,'Blizzard reward label',12,'item quality')
    npc=widget()
    function QuestLogQuests_Update() end
    function QuestMapFrame:SetFrameLayoutIndex(row) row.layoutIndex=4 end
    function QuestMapFrame_UpdateQuestDetailsButtons() end
    function QuestInfo_Display(template, owner)
     if template=='rewards' then reward:SetParent(owner);return end
     questTitle:SetParent(owner)
     questBody:SetParent(owner)
     questBody.ink=owner==npc and 'light accessibility ink' or 'dark ink'
    end
    ''')
    addon = lua.globals().addon
    lua.execute(typography, "DakUnitFrames", addon)
    lua.execute(world_map, "DakUnitFrames", addon)
    lua.execute(r'''
    local dak='Interface\\AddOns\\DakUnitFrames\\Media\\LiberationSans-Bold.ttf'
    local function verifyQuestFonts()
     assert(questTitle.face[1]=='Blizzard quest heading' and questTitle.face[2]==16)
     assert(questBody.face[1]=='Blizzard quest body' and questBody.face[2]==13)
     assert(questBody.face[3]=='' and questBody.shadow[4]==0)
     assert(reward.face[1]=='Blizzard reward label' and reward.ink=='item quality')
    end
    addon.InitializeWorldMap()
    verifyQuestFonts()
    assert(WorldMapFrame.BorderFrame.TitleText.face[1]==dak)
    assert(questList.EmptyText.face[1]==dak and back.face[1]==dak)
    local row=widget(questList)
    local rowTitle=font(row,'Blizzard labels',12,'difficulty color')
    QuestMapFrame:SetFrameLayoutIndex(row)
    assert(rowTitle.face[1]==dak and rowTitle.ink=='difficulty color' and row.layoutIndex==4)
    QuestInfo_Display('details',parchment)
    QuestInfo_Display('rewards',rewards)
    QuestMapFrame_UpdateQuestDetailsButtons()
    verifyQuestFonts()
    assert(questBody.ink=='dark ink')
    QuestInfo_Display('gossip',npc)
    addon.RefreshWorldMap()
    verifyQuestFonts()
    assert(questBody.ink=='light accessibility ink')
    enabled=false
    addon.RefreshWorldMap()
    assert(back.face[1]=='Blizzard labels' and rowTitle.face[1]=='Blizzard labels')
    assert(WorldMapFrame.BorderFrame.NineSlice:GetAlpha()==1)
    verifyQuestFonts()
    ''')
    print("PASS: World Map quest parchment and reward fonts stay native while chrome and list text are skinned")


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "DakUnitFrames"
    verify_world_map_quest_text((root / "Typography.lua").read_text(), (root / "WorldMap.lua").read_text())
