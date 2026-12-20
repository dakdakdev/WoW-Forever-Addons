"""Exercise independent chat and objective presentation choices."""
from pathlib import Path
from lupa.lua51 import LuaRuntime
from test_auction_drag import WINDOW_MOCK
from test_chat_sidebar import SETUP, QUIET_CHAT_SETUP


def verify_layers_visual(chat, typography, objectives):
    lua=LuaRuntime()
    for fixture in (WINDOW_MOCK, SETUP, QUIET_CHAT_SETUP):
        lua.execute(fixture)
    lua.execute("""
    local Frame=getmetatable(UIParent).__index
    function Frame:SetTextColor(...) self.tint={...} end
    function Frame:GetTextColor() return unpack(self.tint or {.35,.4,.5,1}) end
    filters={}
    function ChatFrameUtil.AddMessageEventFilter(k,f) assert(not filters[k]);filters[k]=f end
    function ChatFrameUtil.RemoveMessageEventFilter(k,f) assert(filters[k]==f);filters[k]=nil end
    """)
    lua.execute(chat,'DakUnitFrames',lua.globals().addon)
    lua.execute("""
    addon.InitializeChat()
    flush()
    local say,yell='CHAT_MSG_MONSTER_SAY','CHAT_MSG_MONSTER_YELL'
    local a,b=ChatFrame1Tab.Text,ChatFrame2Tab.Text
    assert(not filters[say] and not filters[yell] and a:GetTextColor()==.35)
    setOption('chatReadableTabs',true)
    assert(a:GetTextColor()==1 and b:GetTextColor()==.8)
    FCFDock_SelectWindow(GENERAL_CHAT_DOCK,ChatFrame2)
    flush()
    assert(a:IsIgnoringParentAlpha() and a:GetTextColor()==.8 and b:GetTextColor()==1)
    assert(not tabMarker(ChatFrame1Tab):IsShown() and tabMarker(ChatFrame2Tab):IsShown())
    assert(not filters[say])
    setOption('chatQuietNPC',true)
    setOption('chatReadableTabs',false)
    assert(not a:IsIgnoringParentAlpha() and a:GetTextColor()==.35 and b:GetTextColor()==.35)
    assert(not filters.CHAT_MSG_PARTY and not filters.CHAT_MSG_MONSTER_EMOTE and not filters.CHAT_MSG_RAID_BOSS_EMOTE)
    for _,event in ipairs({say,yell}) do
      local cb=assert(filters[event])
      local link='|Hitem:1|h[Bread]|h'
      local discard,text,name,lang,id=cb(ChatFrame1,event,link,'Vendor',nil,15)
      assert(discard==false and text=='|cffb4bfcd'..link..'|r' and name=='Vendor' and lang==nil and id==15)
      assert(cb(ChatFrame1,event,secretNotice)==nil)
      for _,zone in ipairs({'party','raid','pvp'}) do
        instanceKind=zone
        assert(cb(ChatFrame1,event,'Important')==nil)
      end
      instanceKind='none'
      combat=true
      assert(cb(ChatFrame1,event,'Important')==nil)
      combat=false
    end
    setOption('chatQuietNPC',false)
    assert(not filters[say] and not filters[yell])
    setOption('chatReadableTabs',true)
    a:SetTextColor(.62,.62,.62,1)
    setOption('chat',false)
    assert(a:GetTextColor()==.62 and b:GetTextColor()==.35)
    """)

    lua=LuaRuntime()
    lua.execute(WINDOW_MOCK)
    lua.execute("""
    local Frame=getmetatable(UIParent).__index
    function Frame:GetFrameLevel() return 0 end
    function Frame:SetFrameLevel() end
    function Frame:SetBackdrop() panel=self end
    function Frame:SetBackdropColor(...) self.fill={...} end
    function Frame:SetBackdropBorderColor() end
    function Frame:GetFont() return self.face or 'stock',self.size or 14,'' end
    function Frame:SetFont(face,size) self.face,self.size=face,size end
    function Frame:GetText() error('must leave native text untouched') end
    function Frame:SetText() error('must leave native text untouched') end
    function InCombatLockdown() return combat end
    options={objectives=true,objectivesHeaders=false,objectivesFont=16}
    addon={OptionEnabled=function(k) return options[k] end,OptionValue=function(k) return options[k] end}
    local t=widget(UIParent)
    ObjectiveTrackerFrame=t
    t.NineSlice=widget(t)
    title,body,item=widget(t),widget(t),widget(t)
    local block={HeaderText=title,usedLines={{Text=body}},addedRegions={[item]=true}}
    t.modules={{EnumerateActiveBlocks=function(_,fn) fn(block) end}}
    function t:Update() error('must leave native layout untouched') end
    function left()
      for i=#panel.points,1,-1 do
        local p=panel.points[i]
        if p[1]=='TOPLEFT' then return p[4] end
      end
    end
    """)
    for source in (typography, objectives):
        lua.execute(source,'DakUnitFrames',lua.globals().addon)
    lua.execute("""
    addon.InitializeObjectives()
    assert(title.size==16 and body.size==16 and left()==-5 and panel.fill[4]==.6)
    options.objectivesReadable=true
    addon.RefreshObjectives()
    assert(title.size==16 and left() < -5 and panel.fill[4]>.75)
    options.objectivesCompactTitles=true
    options.objectivesOpacity=0
    addon.RefreshObjectives()
    assert(title.size==12 and body.size==16 and panel.fill[4]==0)
    options.objectivesReadable=false
    options.objectivesOpacity=60
    addon.RefreshObjectives()
    assert(title.size==12 and left()==-5 and panel.fill[4]==.6)
    assert(#item.points==0 and #title.points==0 and #body.points==0)
    options.objectivesCompactTitles=false
    addon.RefreshObjectives()
    assert(title.size==16)
    options.objectives=false
    addon.RefreshObjectives()
    assert(title.size==14 and body.size==14 and not panel:IsShown())
    """)
    print('PASS: reversible tab visibility, outdoor NPC speech, tracker contrast, badge margin and compact titles')


if __name__=='__main__':
    root=Path(__file__).resolve().parents[1]/'DakUnitFrames'
    verify_layers_visual(*((root/(n+'.lua')).read_text() for n in ('Chat','Typography','Objectives')))
