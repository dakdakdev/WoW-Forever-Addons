"""Exercise the native loot-roll lifecycle and combined panel ownership."""

from pathlib import Path

from lupa.lua51 import LuaRuntime


def verify_loot_lifecycle(source, verify_sparse_rows=False):
    lua = LuaRuntime()
    lua.execute(r'''
    addon={}
    options={lootWindows=true,lootWindowsOpacity=92,lootWindowsGoldBorder=false}
    local noop=function() end
    local methods={}
    local nativeGeometry=false
    function methods:Hide() self.shown=false end
    function methods:EnableMouse(value) self.mouse=value end
    function methods:Show()
     local wasShown=self.shown
     self.shown=true
     if not wasShown then
      if self.scripts.OnShow then self.scripts.OnShow(self) end
      for _,callback in ipairs(self.hooks.OnShow or {}) do callback(self) end
     end
    end
    function methods:IsShown() return self.shown end
    function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    function methods:GetAlpha() return self.alpha end
    function methods:SetAlpha(alpha) self.alpha=alpha end
    function methods:GetFrameLevel() return self.level end
    function methods:SetFrameLevel(level) self.level=level end
    function methods:SetScript(key,handler) self.scripts[key]=handler end
    function methods:HookScript(key,callback)
     self.hooks[key]=self.hooks[key] or {}
     table.insert(self.hooks[key],callback)
    end
    function methods:GetFont() return 'Fonts/FRIZQT.ttf',12,'' end
    function methods:SetFont() end
    function methods:CreateTexture()
     return CreateFrame('Texture',nil,self)
    end
    function methods:SetColorTexture(r,g,b,a)
     self.rgba={r,g,b,a}
    end
    function methods:SetText(text) self.text=text end
    function methods:Raise() self.raised=true end
    function methods:RegisterEvent(name) self.events[name]=true end
    function methods:ForEachFrame(callback)
     for _,row in ipairs(self.rows) do callback(row) end
    end
    function methods:IsForbidden() return self.forbidden==true end
    function methods:IsProtected() return self.protected==true end
    function methods:CheckGeometry()
     assert(nativeGeometry or not (combat and self.protected), 'addon attempted to change protected loot geometry in combat')
    end
    function methods:SetPoint(...)
     self:CheckGeometry()
     assert(nativeGeometry or not self.anchorUnwritable,'native loot anchor rejected the new layout')
     self.point={...}
    end
    function methods:GetPoint()
     assert(nativeGeometry or not self.anchorUnreadable,'native loot anchor is temporarily inaccessible')
     return unpack(self.point or {})
    end
    function methods:GetNumPoints() return self.point and 1 or 0 end
    function methods:ClearAllPoints() self:CheckGeometry();self.point=nil;self.anchor=nil end
    function methods:SetAllPoints(relative) self.anchor=relative or self.parent end
    function methods:SetShown(shown) if shown then self:Show() else self:Hide() end end
    function methods:GetParent() return self.parent end
    function methods:GetName() return self.name end
    function methods:SetHeight(height) self:CheckGeometry();self.height=height end
    function methods:GetHeight() return self.height or 67 end
    function methods:GetWidth() return self.width or 300 end
    function methods:GetSize() return self:GetWidth(),self:GetHeight() end
    function methods:SetSize(width,height) self:CheckGeometry();self.width,self.height=width,height end
    function methods:GetLeft() return self.left or 500 end
    function methods:GetTop() return self.top or 660 end
    function methods:GetRight() return self:GetLeft()+self:GetWidth() end
    function methods:GetBottom() return self:GetTop()-self:GetHeight() end
    function methods:GetCenter() return self:GetLeft()+self:GetWidth()/2,self:GetTop()-self:GetHeight()/2 end
    function methods:GetEffectiveScale() return 1 end
    function InCombatLockdown() return combat==true end
    function tContains(tbl, v) for _, candidate in ipairs(tbl) do if candidate==v then return true end end end
    function hooksecurefunc(name,callback)
     local original=_G[name]
     _G[name]=function(...) original(...); callback(...) end
    end
    function GroupLootContainer_Update(self)
     nativeGeometry=true
     for i=1,self.maxIndex do
      local card=self.rollFrames[i]
      if card then card:ClearAllPoints();card:SetPoint('CENTER',self,'BOTTOM',0,100*(i-.5)) end
     end
     if self.maxIndex==0 then self:Hide()
     else self:SetHeight(100*self.maxIndex);self:Show();self.layoutParent:Layout() end
     nativeGeometry=false
    end
    local metas={__index=function(_,key)
     if methods[key] then return methods[key] end
     if type(key)=='string' and key:match('^Set') then return noop end
    end}
    created={}
    function CreateFrame(kind,name,parent,template)
     local frame=setmetatable({kind=kind,name=name,template=template,shown=true,parent=parent,
      level=parent and parent.level+1 or 1,alpha=1,hooks={},scripts={},children={},events={}},metas)
     table.insert(created,frame)
     if name then _G[name]=frame end
     if parent then table.insert(parent.children,frame) end
     return frame
    end
    function wipe(entries) for key in pairs(entries) do entries[key]=nil end end
    function addon.OptionEnabled(key) return options[key]==true end
    function addon.OptionValue(key) return options[key] end
    function addon.ApplyNativeUIFont(region,state) region.dakFont=state end
    function addon.NewUIFontString(parent) return CreateFrame('FontString',nil,parent) end
    function addon.AttachLayoutHandles(spec)
     lootSpec=spec
     return CreateFrame('Frame')
    end
    function MockScroll(parent)
     local scroll=CreateFrame('Frame',nil,parent)
     scroll.rows={}
     return scroll
    end
    ScrollUtil={
     AddAcquiredFrameCallback=function(scroll,callback,owner)
      assert(owner and not scroll.acquire)
      scroll.acquire=function(row)
       table.insert(scroll.rows,row)
       callback(owner,row)
      end
     end,
    }
    function MockCard(name)
     local card=CreateFrame('Frame',name,UIParent)
     card:SetFrameLevel(15)
     card.Background=CreateFrame('Texture',nil,card)
     card.Border=CreateFrame('Texture',nil,card)
     card.Name=CreateFrame('FontString',nil,card)
     card.Timer=CreateFrame('StatusBar',nil,card)
     card.Timer:SetFrameLevel(card:GetFrameLevel()-1)
     card.IconFrame=CreateFrame('Button',nil,card)
     card.IconFrame.Count=CreateFrame('FontString',nil,card.IconFrame)
     card.LootButtonContainer=CreateFrame('Frame',nil,card)
     card.LootButtonContainer.NeedButton=CreateFrame('Button',nil,card.LootButtonContainer)
     card.LootButtonContainer.NeedButton:SetScript('OnClick',function()
      clicks=(clicks or 0)+1
      clickedRollID=card.rollID
     end)
     card:Hide()
     return card
    end
    function MockHistory(name)
     local panel=CreateFrame('Frame',name)
     panel.Bg=CreateFrame('Frame',nil,panel)
     panel.NineSlice=CreateFrame('Frame',nil,panel)
     panel.TitleContainer={TitleText=CreateFrame('FontString',nil,panel)}
     panel.NoInfoString=CreateFrame('FontString',nil,panel)
     panel.ScrollBox=MockScroll(panel)
     panel:Hide()
     return panel
    end
    function MockHistoryRow(history)
     local row=CreateFrame('Frame',nil,history.ScrollBox)
     row.BackgroundArtFrame={NameFrame=CreateFrame('Texture',nil,row), BorderFrame=CreateFrame('Texture',nil,row)}
     row.ItemName=CreateFrame('FontString',nil,row)
     row.WinningRollInfo={WinningRoll=CreateFrame('FontString',nil,row)}
     row.PendingRollInfo={CurrentWinnerText=CreateFrame('FontString',nil,row)}
     row.AllPassedInfo={AllPassedText=CreateFrame('FontString',nil,row)}
     return row
    end
    UIParent=CreateFrame('Frame')
    UIParent:SetSize(1600,900)
    UIParent.left,UIParent.top=0,900
    DakUnitFramesDB={}
    local text
    function print(value) text=value end
    function LastPrint() return text end
    ''')
    lua.execute(source, "DakUnitFrames", lua.globals().addon)
    lua.globals().verifySparseRows = verify_sparse_rows

    lua.execute(r'''
    local first=MockCard('GroupLootFrame1')
    local second=MockCard('GroupLootFrame2')
    local third=MockCard('GroupLootFrame3')
    local container=CreateFrame('Frame','GroupLootContainer',UIParent)
    container.rollFrames={}
    container.maxIndex=0
    container.layoutParent={Layout=function() layouts=(layouts or 0)+1 end}
    container:Hide()
    local hist=MockHistory('GroupLootHistoryFrame')
    local pickup=MockHistory('LootFrame')
    local nativeClick=first.LootButtonContainer.NeedButton.scripts.OnClick
    first.rollID,second.rollID=123,456
    local function add(i,card)
     container.rollFrames[i]=card
     container.maxIndex=math.max(container.maxIndex,i)
     GroupLootContainer_Update(container)
     card:Show()
    end
    local function remove(i)
     container.rollFrames[i]:Hide()
     container.rollFrames[i]=nil
     while container.maxIndex>0 and not container.rollFrames[container.maxIndex] do
      container.maxIndex=container.maxIndex-1
     end
     GroupLootContainer_Update(container)
    end
    local function bottomOffset(card)
     local point,relative,anchor,_,y=card:GetPoint()
     assert(relative==container and anchor=='BOTTOM' and (point=='CENTER' or point=='BOTTOM'))
     return point=='CENTER' and y-card:GetHeight()/2 or y
    end
    local function nativePosition(card,slot)
     return card:GetPoint()=='CENTER' and select(5,card:GetPoint())==100*(slot-.5)
    end
    addon.InitializeLootWindows()
    local events
    for _,frame in ipairs(created) do if frame.events.ADDON_LOADED then events=frame end end
    assert(events and hist.ScrollBox.acquire and pickup.ScrollBox.acquire)
    add(1,first)
    local stack=container.children[#container.children]
    local sharedHistory=stack.children[#stack.children]
    assert(stack:IsShown() and stack.parent==container and sharedHistory.kind=='Button')
    assert(container.height==98)
    assert(bottomOffset(first)==4 and first.rollID==123)
    local button1=first.children[#first.children]
    assert(button1.kind=='Button' and not button1:IsShown())
    add(2,second)
    assert(stack:IsShown() and #container.children==1 and container.height==167)
    assert(bottomOffset(second)==73 and bottomOffset(first)==4)
    assert(first.LootButtonContainer.NeedButton.scripts.OnClick==nativeClick)
    nativeClick()
    assert(clicks==1 and second.rollID==456)
    sharedHistory.scripts.OnClick(sharedHistory)
    assert(hist:IsShown() and hist.raised)
    pickup:Show()
    local pickupRow=CreateFrame('Frame',nil,pickup.ScrollBox)
    pickupRow.Item=CreateFrame('Button',nil,pickupRow)
    pickupRow.Item:SetScript('OnClick',nativeClick)
    pickupRow.NameFrame=CreateFrame('Texture',nil,pickupRow)
    pickupRow.BorderFrame=CreateFrame('Texture',nil,pickupRow)
    pickupRow.Text=CreateFrame('FontString',nil,pickupRow)
    pickup.ScrollBox.acquire(pickupRow)
    assert(pickupRow.Text.dakFont and pickupRow.NameFrame:GetAlpha()==0 and pickupRow.Item.scripts.OnClick==nativeClick)

    remove(1)
    assert(container.height==98 and bottomOffset(second)==4)
    local award=CreateFrame('Frame','BonusRollLootWonFrame',UIParent)
    add(1,award)
    assert(not stack:IsShown() and container.height==200)
    assert(select(5,award:GetPoint())==50 and select(5,second:GetPoint())==150)
    assert(second.children[#second.children]:IsShown())
    remove(1)
    assert(stack:IsShown() and container.height==98)

    options.lootWindows=false
    addon.RefreshLootWindows()
    assert(not stack:IsShown() and nativePosition(second,2) and container.height==200)
    assert(second.Background:GetAlpha()==1 and hist.Bg:GetAlpha()==1 and pickupRow.NameFrame:GetAlpha()==1)
    assert(not pickupRow.Text.dakFont)
    options.lootWindows=true
    addon.RefreshLootWindows()
    assert(stack:IsShown() and bottomOffset(second)==4 and container.height==98)
    combat=true
    options.lootWindows=false
    addon.RefreshLootWindows()
    assert(not stack:IsShown() and bottomOffset(second)==4)
    combat=false
    events.scripts.OnEvent(events,'PLAYER_REGEN_ENABLED')
    assert(nativePosition(second,2) and container.height==200)

    options.lootWindows=true
    combat=true
    addon.RefreshLootWindows()
    add(1,third)
    assert(stack:IsShown() and container.height==200)
    assert(second:GetPoint()=='CENTER' and third:GetPoint()=='CENTER')
    combat=false
    events.scripts.OnEvent(events,'PLAYER_REGEN_ENABLED')
    assert(container.height==167 and bottomOffset(second)==73 and bottomOffset(third)==4)
    ElvUI={{private={general={lootRoll=true}}}}
    events.scripts.OnEvent(events,'ADDON_LOADED','ElvUI')
    assert(not stack:IsShown() and nativePosition(second,2) and second.Background:GetAlpha()==1)
    assert(hist.Bg:GetAlpha()==0 and pickup.Bg:GetAlpha()==0)
    ElvUI[1].private.general.loot=true
    addon.RefreshLootWindows()
    assert(pickup.Bg:GetAlpha()==1 and pickupRow.NameFrame:GetAlpha()==1)
    remove(1)
    remove(2)
    assert(not stack:IsShown() and not container:IsShown())

    ElvUI=nil
    local cancelled=MockCard('GroupLootFrame4')
    cancelled:SetScript('OnShow',function()
     -- Forever can reject a roll inside native OnShow, before the addon's
     -- OnShow hook runs. Collapsing here must not leave an empty roll panel.
     remove(1)
    end)
    addon.RefreshLootWindows()
    add(1,cancelled)
    assert(not stack:IsShown() and not container:IsShown() and not cancelled:IsShown())

    if verifySparseRows then
     -- The native animation/cancel releases a middle frame without shifting
     -- higher slot indices. Native AddFrame later fills the first hole.
     local function queueRoll(card,rollID)
      local firstEmpty=1
      while container.rollFrames[firstEmpty] do firstEmpty=firstEmpty+1 end
      card.rollID=rollID
      add(firstEmpty,card)
     end
     local function assertNoGap()
      assert(first:IsShown() and third:IsShown() and not second:IsShown())
      assert(container.maxIndex==3 and container.rollFrames[1]==first and
       not container.rollFrames[2] and container.rollFrames[3]==third,'addon modified the native sparse roll table')
      local firstY,thirdY=first.point[5],third.point[5]
      if stack:IsShown() then
       assert(thirdY-firstY<120,'unified backing spans the empty middle loot slot')
      else
       assert(first.children[#first.children]:IsShown() and third.children[#third.children]:IsShown(),
        'native geometry fallback did not preserve each card and its History action')
      end
      assert(first.rollID==101 and third.rollID==303)
     end
     combat=true
     for _,frame in ipairs({container,first,second,third}) do frame.protected=true end
     queueRoll(first,101)
     queueRoll(second,202)
     queueRoll(third,303)
     second.LootButtonContainer.NeedButton.scripts.OnClick()
     assert(clickedRollID==202)
     remove(2)
     assertNoGap()
     assert(first.point[1]=='CENTER' and first.point[5]==50 and third.point[1]=='CENTER' and third.point[5]==250,
      'protected native anchors changed during combat')
     queueRoll(second,404)
     assert(container.rollFrames[2]==second and second:IsShown())
     second.LootButtonContainer.NeedButton.scripts.OnClick()
     assert(clickedRollID==404,'a repooled frame retained the previous roll identity')
     remove(2)
     assertNoGap()
     combat=false
     events.scripts.OnEvent(events,'PLAYER_REGEN_ENABLED')
     assertNoGap()
     assert(stack:IsShown() and container.height==167,'leaving combat did not rejoin the compact rolls')

     for _,frame in ipairs({first,second,third}) do frame.protected=false end
     combat=true
     local beforeLayouts=layouts
     GroupLootContainer_Update(container)
     assertNoGap()
     assert(stack:IsShown() and third.point[5]-first.point[5]==69,'writable in-combat loot rows did not compact')
     assert(container.height==300 and layouts==beforeLayouts+1,'in-combat compaction changed the native alert container layout')

     third.anchorUnwritable=true
     GroupLootContainer_Update(container)
     assertNoGap()
     assert(not stack:IsShown() and first.point[5]==50 and third.point[5]==250,
      'failed anchor write left a partially compacted stack')
     third.anchorUnwritable=false
     third.anchorUnreadable=true
     GroupLootContainer_Update(container)
     assert(not stack:IsShown() and first.point[5]==50 and third.point[5]==250,
      'inaccessible native geometry did not fall back to separate loot cards')
     third.anchorUnreadable=false
     GroupLootContainer_Update(container)
     assert(stack:IsShown() and third.point[5]-first.point[5]==69)

     combat=false
     events.scripts.OnEvent(events,'PLAYER_REGEN_ENABLED')
     assert(addon.SetLootRollLayoutEditing,'the combined loot panel has no edit-mode placement API')
     addon.SetLootRollLayoutEditing(true)
     assert(lootSpec and lootSpec.setPosition and lootSpec.reset and lootSpec.region:IsShown())
     lootSpec.setPosition(-410,130)
     local stored=assert(DakUnitFramesDB.nativeLayout.lootRolls)
     assert(stored.x==-410 and stored.y==130)
     local dock=select(2,first:GetPoint())
     assert(dock~=container and dock==select(2,third:GetPoint()) and first:GetParent()==UIParent,
      'editing did not move both native cards with the combined panel')
     assert(stack.anchor==dock and select(4,dock:GetPoint())==-410 and select(5,dock:GetPoint())==130)
     GroupLootContainer_Update(container)
     assert(stack:IsShown() and select(2,first:GetPoint())==dock and select(2,third:GetPoint())==dock,
      'Blizzard reflow overwrote the saved loot panel position')
     DakUnitFramesDB.nativeLayout={lootRolls={x=-360,y=95}}
     addon.RefreshLootWindows()
     assert(select(4,dock:GetPoint())==-360 and select(5,dock:GetPoint())==95,
      'changing profile layout did not update the live loot panel')
     addon.ResetLootRollLayout()
     assert(not DakUnitFramesDB.nativeLayout.lootRolls and select(2,first:GetPoint())==container)
     remove(1)
     remove(3)
     addon.SetLootRollLayoutPreview(false)
     assert(not lootSpec.region:IsShown())
     addon.SetLootRollLayoutPreview(true)
     assert(lootSpec.region:IsShown() and not first:IsShown() and not second:IsShown() and not third:IsShown())
     addon.SetLootRollLayoutEditing(false)
     assert(not lootSpec.region:IsShown(),'empty loot layout preview survived leaving edit mode')
    end
    ''')
    print('PASS: loot-roll lifecycle, native click identity, cancelled setup, bonus fallback, combat defer, and pickup rows')
    if verify_sparse_rows:
        print('PASS: middle roll removal and repooling, combat compaction, protected anchors, and failed geometry rollback')
        print('PASS: loot edit placement, native reflow at saved position, reset, and edit-only preview')



if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    verify_loot_lifecycle((root / "DakUnitFrames" / "LootWindows.lua").read_text())
