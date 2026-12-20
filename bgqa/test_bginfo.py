"""Offline WoW Forever BGInfo compatibility tests, Python 3 + lupa.lua51.

Run with 'python3 bgqa/test_bginfo.py BGInfo' or supply BGInfo's release ZIP.
No game client, network, installed add-ons or player data are required.
"""
from pathlib import Path
from zipfile import ZipFile
import sys
from lupa.lua51 import LuaRuntime

src = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / "BGInfo"
if src.is_dir():
    files = {p.name: p.read_text(encoding="utf-8-sig") for p in src.iterdir() if p.suffix in (".toc", ".lua")}
else:
    with ZipFile(src) as z:
        files = {p[7:]: z.read(p).decode("utf-8-sig") for p in z.namelist()
                 if p.startswith("BGInfo/") and p.endswith((".toc", ".lua"))}
toc = files["BGInfo.toc"].splitlines()
assert "## Interface: 16001, 16002" in toc
assert "## SavedVariables: BGInfoDB" in toc
modules = [x.strip() for x in toc if x.strip().endswith(".lua")]
assert sorted(modules) == sorted(x for x in files if x.endswith(".lua"))

fixture = r"""
B = {}
C_UIWidgetManager={}
objects, SlashCmdList, UISpecialFrames, messages, queue, sent, drafts = {}, {}, {}, {}, {}, {}, {}
now = 200
date=os.date
function GetTime() return now end
function GetServerTime() return 1800000000+math.floor(now) end
function GetBuildInfo() return ptr and '1.60.2' or '1.60.1', ptr and '71567' or '71542', '', ptr and 16002 or 16001 end
function print(s) messages[#messages+1]=s end
C_Timer={After=function(delay,fn) queue[#queue+1]={at=now+delay,fn=fn} end}
function advance(dt)
 local untilTime=now+dt
 while #queue>0 do
   table.sort(queue,function(a,b) return a.at<b.at end)
   if queue[1].at>untilTime then break end
   local t=table.remove(queue,1)
   now=t.at
   t.fn()
 end
 now=untilTime
end

-- Use restricted strings/numbers of their real type so type() alone is insufficient.
S='SECRET_SENTINEL'
N=-999999
X=setmetatable({},{__index=function() error('secret table was indexed') end})
function issecretvalue(v) return v==S or v==N or v==X end
function ordinary(v,done)
 assert(not issecretvalue(v),'secret persisted')
 if type(v)=='table' then
   done=done or {}
   if done[v] then return end
   done[v]=true
   for k,w in pairs(v) do ordinary(k,done); ordinary(w,done) end
 elseif type(v)=='string' then
   assert(not v:find(S,1,true) and not v:find(tostring(N),1,true),'formatted secret persisted')
 end
end

local mt={}
for key in ([[
  SetFrameStrata SetFrameLevel EnableMouse SetClampedToScreen SetMovable SetBackdrop SetBackdropColor
  SetBackdropBorderColor RegisterForClicks RegisterForDrag SetPoint SetSize SetJustifyH SetShadowOffset
  SetAllPoints SetColorTexture SetTextColor SetWordWrap SetStatusBarTexture SetStatusBarColor SetMinMaxValues
  SetValue SetFont SetFontObject SetJustifyV SetTextInsets SetMaxLetters SetAutoFocus ClearAllPoints SetScale
  SetMultiLine SetScrollChild SetFocus HighlightText SetTexture SetTexCoord SetHighlightTexture
  LockHighlight UnlockHighlight
]]):gmatch('%S+') do mt[key]=function() end end
function CreateFrame(kind,name,parent)
 local f=setmetatable({shown=true,nameID=name,parent=parent,events={},scripts={},kind=kind},{__index=mt})
 objects[#objects+1]=f
 if name then _G[name]=f end
 return f
end
function mt:CreateTexture() return CreateFrame('Texture',nil,self) end
function mt:CreateFontString() return CreateFrame('FontString',nil,self) end
function mt:SetParent(p) self.parent=p end
function mt:GetFrameLevel() return 1 end
function mt:GetEffectiveScale() return 1 end
function mt:SetWidth(w) self.width=w end
function mt:GetWidth() return self.width or 180 end
function mt:SetHeight(h) self.height=h end
function mt:GetHeight() return self.height or 180 end
function mt:RegisterEvent(event) self.events[event]=true end
function mt:RegisterUnitEvent(event,unit) self.events[event]=unit end
function mt:UnregisterEvent(event) self.events[event]=nil end
function mt:SetScript(key,fn) self.scripts[key]=fn end
function mt:HookScript(key,fn) self.scripts[key]=fn end
function mt:SetText(s) ordinary(s); self.text=s end
function mt:GetText() return self.text or '' end
function mt:IsShown() return self.shown end
function mt:Show() self.shown=true end
function mt:Hide() self.shown=false end
function mt:SetShown(value) self.shown=value end
UIParent=CreateFrame('Frame'); UIParent.width=1920; UIParent.height=1080
GameTooltip=CreateFrame('Frame')
Minimap=CreateFrame('Frame')
function event(e,...)
 local token=...
 local n=#objects
 for i=1,n do
    local f=objects[i]
    local filter=f.events[e]
    if filter and (filter==true or filter==token) and f.scripts.OnEvent then f.scripts.OnEvent(f,e,...) end
 end
end
function step(dt)
 advance(dt)
 for _,f in ipairs(objects) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f,dt) end end
end
function findText(text)
 for _,f in ipairs(objects) do if f.shown and f.text and f.text:find(text,1,true) then return f end end
end
function activeBar()
 for _,f in ipairs(objects) do if f.shown and f.row and f.row.name=='Blacksmith' then return f end end
end
function clickBar()
 local f=assert(activeBar()); f.scripts.OnClick(f)
end

BGInfoDB={schema=1,nextID=7,
 matches={{id=7,character='Original Alt',map='Arathi Basin',ended=1720000000,result='Loss',roster={}}},
 honor={Unknown={{t=123}}},active={Unknown={marker=1}},timerState={Unknown={marker=2}},
 settings={summary=false,minimap=true,angle=40,timerLocked=true}}
first,last,guid='Dak','Fi','player-1'
function UnitName(unit) assert(unit=='player'); return first,last end
function UnitFullName(unit) assert(unit=='player'); return first,last end
function UnitGUID() return guid end
function UnitFactionGroup() return 'Alliance' end
function GetPVPSessionStats() return 14 end
function GetPVPLifetimeStats() return 1000,5 end
UNKNOWNOBJECT='Unknown Entity'
inBg=true; state=3
function GetInstanceInfo()
 if inBg then
   if ptr then return 'Arathi Basin','pvp',0,'',30,0,false,529,15,nil,false,811 end
   return 'Arathi Basin','pvp',0,'',30,0,false,529,15,nil,false
 end
 return 'Darnassus','none'
end
function GetBattlefieldInstanceRunTime() return (now-10)*1000 end
scores={}
function GetNumBattlefieldScores() return #scores end
function GetBattlefieldScore() legacyCalled=true end
Enum={PvPMatchState={Engaged=3,Complete=5}}
C_PvP={
 GetActiveMatchState=function() return state end,
 GetActiveMatchDuration=function() return 750 end,
 GetScoreInfoByPlayerGuid=function(id) assert(not issecretvalue(id)); return own end,
 GetScoreInfo=function(i) scoreReads=(scoreReads or 0)+1; return scores[i] end,
}
poi={name='Blacksmith',description='Alliance assaulted',textureIndex=17}
seconds=42
C_AreaPoiInfo={GetAreaPOIForMap=function(ui) assert(ui==1461); return {5} end,
 GetAreaPOIInfo=function(ui,id) assert(ui==1461 and id==5); return poi end,
 GetAreaPOISecondsLeft=function(id) assert(id==5); return seconds end}
shift=false; lockdown=false; combat=false
LE_PARTY_CATEGORY_INSTANCE=2
function IsShiftKeyDown() return shift end
function IsInGroup(cat) return instanceGroup~=false end
function IsInRaid() return true end
function InCombatLockdown() return combat end
C_ChatInfo={InChatMessagingLockdown=function() return lockdown end,
 SendChatMessage=function(s,c) sent[#sent+1]={s,c} end}
ChatFrameUtil={GetActiveWindow=function() return busy end,
 OpenChat=function(s) drafts[#drafts+1]=s end}
function start()
 event('ADDON_LOADED','BGInfo'); event('PLAYER_LOGIN'); event('PLAYER_ENTERING_WORLD',true,false)
 assert(B.db==BGInfoDB)
 assert(BGInfoDB.settings.angle==40 and BGInfoDB.matches[1].character=='Original Alt')
 assert(BGInfoMinimapButton:IsShown() and not BGInfoMainFrame:IsShown())
end
function finish()
 state=5
 event('PVP_MATCH_COMPLETE',1,750)
 event('PVP_MATCH_STATE_CHANGED')
 event('UPDATE_BATTLEFIELD_SCORE')
 assert(not BGInfoObjectiveTimers:IsShown())
 assert(#B.db.matches==2 and B.db.matches[2].result=='Win')
 return B.db.matches[2]
end
function clean()
 assert(B.db.active.Unknown.marker==1 and B.db.timerState.Unknown.marker==2 and #B.db.honor.Unknown==1)
 for _,s in ipairs(B.db.log) do
  assert(not s:find('Capture error',1,true) and not s:find('UI:',1,true),s)
 end
 assert(not legacyCalled)
 ordinary(B.db); ordinary(messages); ordinary(drafts); ordinary(sent)
end
"""

def run(title, code, ptr=True):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.globals().ptr = ptr
    lua.execute(fixture)
    for mod in modules:
        lua.execute(files[mod], 'BGInfo', lua.globals().B, name='@BGInfo/' + mod)
    assert '## Version: ' + lua.globals().B.version in toc
    lua.execute(code + chr(10) + 'clean()', name='@' + title)
    print("PASS", title)


for ptr in (False, True):
    run("Simulated PTR 71567" if ptr else "Simulated live 71542", r"""
    start()
    assert(B.char=='Dak Fi' and B.db.honor[B.char][1].hk==14)
    assert(B.db.active[B.char].mapID==529 and B.db.timerState[B.char].instanceID==529)
    assert(BGInfoObjectiveTimers:IsShown() and activeBar().time.text=='0:42')
    assert(not scoreReads)
    SlashCmdList.BGINFO('')
    local b=assert(findText('Settings')).parent
    b.scripts.OnClick(b)
    assert(findText('Forever interface '..(ptr and '16002' or '16001')))
    assert(B.diagnostics():find(ptr and '71567' or '71542',1,true))
    assert(not scoreReads)
    scores={{guid='other',name='Other Ally',faction=1,damageDone=9000},
            {guid=guid,name='Dak Fi',faction=1,killingBlows=2,damageDone=5000,honorGained=25,
             stats={{name='Bases defended',pvpStatID=2,pvpStatValue=3}}}}
    local m=finish()
    assert(m.me==m.roster[2] and m.me.objectives[1].value==3 and B.rank(m,'damage',true)==2)
    assert(B.csv({m}):find('Dak Fi',1,true))
    B.recover(); advance(12)
    assert(#B.db.matches==2 and B.db.nextID==8)
    inBg=false; event('PLAYER_ENTERING_WORLD',false,false)
    assert(not B.db.active[B.char] and not B.db.timerState[B.char])
    """, ptr)

run("protected surname, held state and recovery", r"""
    last=S; guid=S
    start()
    assert(B.char==nil and not B.db.honor.Dak and not B.db.active.Dak)
    assert(BGInfoObjectiveTimers:IsShown() and activeBar().time.text=='0:42')
    SlashCmdList.BGINFO('')
    assert(B.diagnostics():find('Character: unavailable',1,true))
    scores={{name='Dak',faction=1,damageDone=9000},{name='Dak Fi',faction=1,damageDone=N},X}
    local m=finish()
    assert(m.character=='Unknown' and not m.me and #m.roster==2 and m.roster[2].damage==nil)
    last='Fi'; scores[2].damageDone=2200
    event('UNIT_NAME_UPDATE','player'); advance(1)
    assert(B.char=='Dak Fi' and m.character=='Dak Fi' and m.me.damage==2200)
    assert(B.db.honor[B.char][1].hk==14 and B.db.timerState[B.char].done)
    assert(B.db.active[B.char].recordID==m.id and B.db.matches[1].character=='Original Alt')
""")
run("protected tuple fallback, saved session and GUID-only attribution", r"""
    UnitName=nil; first=S; last=S
    start()
    assert(B.char==nil and activeBar())
    scores={{name='Other Ally',guid=guid,faction=1,damageDone=2000,healingDone=N,stats={X,{name=S,pvpStatValue=N}}}}
    local m=finish()
    assert(m.me.damage==2000 and m.me.healing==nil and #m.me.objectives==0)
    first='Dak'; last='Fi'; advance(3)
    assert(B.char=='Dak Fi' and m.character==B.char and #B.db.matches==2)
""")
run("missing identity and scoreboard protection", r"""
    first='Unknown Entity'; last=nil; guid=S
    start()
    assert(not B.char)
    scores={X,{name=S,guid=S,faction=N,stats=X}}
    local m=finish()
    advance(11)
    assert(not m.me and #m.roster==0 and m.character=='Unknown' and #B.db.matches==2)
    inBg=false; event('PLAYER_ENTERING_WORLD',false,false); event('PLAYER_LOGOUT')
    assert(not BGInfoObjectiveTimers:IsShown())
""")
run("name ambiguity, incomplete fields and retries", r"""
    guid=S
    start()
    scores={{name='Dak-Fi',guid=S,faction=1,damageDone=333},{name='Dak Fi',guid=S,faction=1,damageDone=222}}
    local m=finish()
    assert(not m.me)
    scores[2].name='Alternate Character'
    advance(1); assert(m.me.damage==333)
    scores={X}; advance(10)
    assert(m.me.damage==333 and #m.roster==2 and #B.db.matches==2)
""")
run("different public GUID cannot borrow a score or rank by name", r"""
    start()
    scores={{name='Dak Fi',guid='another',faction=1,damageDone=500}}
    local m=finish()
    assert(not m.me)
    own={guid=guid,name='Dak Fi',faction=1,damageDone=900}
    event('UPDATE_BATTLEFIELD_SCORE')
    assert(m.me.damage==900 and B.rank(m,'damage',true)==nil)
""")
run("cached character key never substitutes for a restricted scoreboard name", r"""
    start()
    first=S; last=S; guid=S
    scores={{name='Dak Fi',guid=S,faction=1,damageDone=675}}
    local m=finish()
    assert(m.character=='Dak Fi' and not m.me)
    first='Dak'; last='Fi'; advance(1)
    assert(m.me.damage==675 and #B.db.matches==2)
""")
run("same match returns after reload", r"""
    local prior={map='Arathi Basin',mapID=529,started=GetServerTime()-190,kind='pvp',side=1,session='prev'}
    BGInfoDB.active['Dak Fi']=prior
    local timer={map={key='ab'},instanceID=529,instanceName=prior.map,anchor=prior.started,rows={},nodes={},
                 stamp=GetServerTime()-1,mono=now-1,hidden=true}
    BGInfoDB.timerState['Dak Fi']=timer
    start()
    assert(B.db.active[B.char]==prior and B.db.timerState[B.char]==timer and timer.hidden)
    SlashCmdList.BGINFO_TIMERS('show')
    assert(activeBar().time.text=='0:42')
    local m=finish()
    assert(m.session=='prev' and m.id==8 and prior.recordID==8)
""")
run("objective sharing and draft fallback", r"""
    start()
    clickBar(); assert(#sent==0)
    shift=true; clickBar(); clickBar()
    assert(#sent==1 and sent[1][2]=='INSTANCE_CHAT' and sent[1][1]=='Blacksmith - Alliance captures in 0:42')
    advance(2); instanceGroup=false; clickBar()
    assert(#sent==2 and sent[2][2]=='RAID')
    advance(2); lockdown=true; clickBar()
    assert(#sent==2 and #drafts==1 and drafts[1]:find('/raid Blacksmith',1,true))
    advance(2); busy=true; clickBar(); assert(#drafts==1)
    advance(2); busy=false; lockdown=false; combat=true
    ChatFrame_OpenChat=ChatFrameUtil.OpenChat; ChatEdit_GetActiveWindow=ChatFrameUtil.GetActiveWindow; ChatFrameUtil=nil
    clickBar(); assert(#sent==2 and #drafts==2)
    advance(2); combat=false; lockdown=S; ChatEdit_GetActiveWindow=nil
    clickBar(); assert(#sent==2 and #drafts==2)
    C_ChatInfo.InChatMessagingLockdown=nil
    assert(B.diagnostics():find('Chat lockdown: nil',1,true))
""")
run("secret POIs, unknown arrival, announcement recovery and exit", r"""
    seconds=N; start()
    assert(activeBar().time.text=='--')
    event('CHAT_MSG_BG_SYSTEM_ALLIANCE',S)
    event('CHAT_MSG_BG_SYSTEM_HORDE','Horde has defended Blacksmith!')
    assert(not activeBar())
    poi=X; event('AREA_POIS_UPDATED'); step(1)
    event('CHAT_MSG_BG_SYSTEM_ALLIANCE','Alliance has assaulted Blacksmith!')
    assert(activeBar().time.text=='~1:01')
    SlashCmdList.BGINFO_TIMERS('hide'); assert(not BGInfoObjectiveTimers:IsShown())
    step(3)
    SlashCmdList.BGINFO_TIMERS('show'); assert(activeBar().time.text=='~0:58')
    inBg=false; event('PLAYER_ENTERING_WORLD',false,false)
    assert(not BGInfoObjectiveTimers:IsShown() and not B.db.timerState[B.char])
""")

di_setup = r"""
function GetInstanceInfo() return 'Darkspear Islands','pvp',0,'',30,0,false,2997,15 end
function C_AreaPoiInfo.GetAreaPOIForMap(ui)
 assert(ui==2524)
 return {8768}
end
function C_AreaPoiInfo.GetAreaPOIInfo(ui,id)
 if ui==2524 and id==8768 then return diPoi end
end
function C_AreaPoiInfo.GetAreaPOISecondsLeft(id)
 if id==8768 then return diSeconds end
end
diPoi={name='Camp'}
function objective(state) return {iconState=state,state2Tooltip='Prise de Campement'} end
baseLeft,baseRight=objective(0),objective(0)
flagLeft,flagRight={iconState=0,state2Tooltip=''},{iconState=0,state2Tooltip=''}
icons={shownState=1,leftIcons={baseLeft,flagLeft},rightIcons={flagRight,baseRight}}
points={shownState=1,leftBarValue=100,rightBarValue=200}
function C_UIWidgetManager.GetDoubleStateIconRowVisualizationInfo(id)
 if id==7860 then return icons end
end
function C_UIWidgetManager.GetDoubleStatusBarWidgetVisualizationInfo(id)
 if id==7467 then return points end
end
function pulse(id)
 event('UPDATE_UI_WIDGET',{widgetID=id or 7860})
 step(.25)
end
function rows() return B.db.timerState[B.char].rows end
function countRows()
 local total=0
 for _ in pairs(rows()) do total=total+1 end
 return total
end
function bar(key)
 for _,f in ipairs(objects) do if f.shown and f.row and f.row.key==key then return f end end
end
"""

for ptr in (False, True):
    suffix = " PTR" if ptr else " live"
    run("Warsong flag estimate, duplicate capture and return" + suffix, r"""
    function GetInstanceInfo() return 'Warsong Gulch','pvp',0,'',20,0,false,489,10 end
    start()
    local text='The Alliance captured the Horde flag!'
    event('CHAT_MSG_BG_SYSTEM_ALLIANCE',text)
    local row=assert(B.db.timerState[B.char].rows.flag)
    assert(row.estimated and row.expires==now+12 and B.timers.diagnostics():find('~0:12',1,true))
    step(1)
    event('CHAT_MSG_BG_SYSTEM_ALLIANCE',text)
    assert(B.db.timerState[B.char].rows.flag==row)
    event('CHAT_MSG_BG_SYSTEM_NEUTRAL','The flags are now placed at their bases.')
    assert(not B.db.timerState[B.char].rows.flag)
    """, ptr)
    run("Darkspear localized assault, late join and live deadline priority" + suffix, di_setup + r"""
    diPoi.name='Campement'
    baseLeft.iconState=1
    start()
    local key='node:campement'
    assert(countRows()==1 and bar(key).time.text=='--')
    baseLeft.iconState=2
    pulse()
    assert(countRows()==0)
    baseRight.iconState=1
    pulse()
    assert(countRows()==1 and rows()[key].side=='Horde' and bar(key).time.text=='~1:00')
    local untilTime=rows()[key].expires
    pulse()
    assert(rows()[key].expires==untilTime)
    diPoi.description='Alliance assaulted'
    diSeconds=18
    pulse()
    assert(rows()[key].source=='poi' and not rows()[key].estimated and rows()[key].side=='Alliance')
    assert(bar(key).time.text=='0:18')
    shift=true
    bar(key).scripts.OnClick(bar(key))
    assert(sent[1][1]=='Campement - Alliance captures in 0:18')
    diPoi.description=nil
    diSeconds=nil
    baseRight.iconState=0
    pulse()
    assert(not rows()[key])
    """, ptr)
    run("Darkspear flag score alone, delayed score, pickup, drop and restricted data" + suffix, di_setup + r"""
    start()
    points.leftBarValue=200
    pulse(7467)
    assert(not rows().flag)
    flagLeft.iconState=1
    pulse()
    flagLeft.iconState=0
    pulse()
    assert(not rows().flag)
    local reset=now
    points.leftBarValue=275
    pulse(7467)
    assert(rows().flag.expires==reset+24 and bar('flag').time.text=='~0:24' and rows().flag.estimated)
    flagRight.iconState=1
    pulse()
    assert(not rows().flag)
    flagRight.iconState=0
    points.rightBarValue=250
    pulse()
    reset=now
    step(1)
    assert(rows().flag.dropped and rows().flag.expires==reset+12 and bar('flag').time.text=='~0:11')
    flagLeft.iconState=1
    pulse()
    assert(not rows().flag)
    flagLeft.iconState=0
    points.leftBarValue=N
    pulse()
    step(1)
    assert(not rows().flag)
    baseLeft.state2Tooltip=S
    baseRight.iconState=N
    icons.rightIcons=X
    pulse()
    icons,points=X,X
    pulse()
    assert(countRows()==0)
    """, ptr)

run("Darkspear no widgets, chat estimates and POI correction", di_setup + r"""
    C_UIWidgetManager.GetDoubleStateIconRowVisualizationInfo=nil
    C_UIWidgetManager.GetDoubleStatusBarWidgetVisualizationInfo=nil
    start()
    event('CHAT_MSG_BG_SYSTEM_ALLIANCE','Alliance has assaulted Camp!')
    assert(bar('node:camp').time.text=='~1:00')
    shift=true
    local shown=bar('node:camp')
    shown.scripts.OnClick(shown)
    assert(sent[1][1]=='Camp - Alliance captures in ~1:00')
    diPoi.description='Horde assaulted'
    diSeconds=28
    pulse()
    assert(bar('node:camp').time.text=='0:28' and rows()['node:camp'].side=='Horde')
    event('CHAT_MSG_BG_SYSTEM_ALLIANCE','Alliance has assaulted Camp!')
    assert(bar('node:camp').time.text=='0:28')
    event('CHAT_MSG_BG_SYSTEM_ALLIANCE','Alliance has captured the flag!')
    assert(bar('flag').time.text=='~0:24')
""")
