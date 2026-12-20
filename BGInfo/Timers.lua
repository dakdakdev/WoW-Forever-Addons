-- BG Info objective timers. Independent of the history recorder.
-- WoW Forever: read public area POI data and skip restricted values.
local _, B = ...
local T = {}; B.timers = T
local A = C_AreaPoiInfo or {}
local P = C_PvP or {}
local C = C_ChatInfo or {}
local M = C_Map or {}
local W = C_UIWidgetManager or {}
local now = GetTime
local function boolean(v) return B.plain(v,'boolean') end
local function number(v) v=B.num(v); if v and v==v and v<math.huge and v>-math.huge then return v end end
local function say(s) B.say(s) end
local function clock(s) s=math.max(0,math.ceil(s)); return ('%d:%02d'):format(math.floor(s/60),s%60) end
local maps={
    [30]={key='av',ui=1459,name='Alterac Valley',capture=301},
    [489]={key='wsg',ui=1460,name='Warsong Gulch',flag=12,flagMax=14},
    [529]={key='ab',ui=1461,name='Arathi Basin',capture=61},
    [2997]={key='di',ui=2524,name='Darkspear Islands',capture=60,flag=24,flagMax=26,drop=12},
}
local byUI={}; for _,m in pairs(maps) do byUI[m.ui]=m end
local known={
    ab={'Blacksmith','Stables','Farm','Lumber Mill','Gold Mine'},
    di={'Abandoned Tower','Camp','Ruins','Shipwreck Cove'},
    av={'Stormpike Aid Station','Stormpike Graveyard','Stonehearth Graveyard','Snowfall Graveyard','Iceblood Graveyard','Frostwolf Graveyard','Frostwolf Relief Hut','Dun Baldar North Bunker','Dun Baldar South Bunker','Icewing Bunker','Stonehearth Bunker','Iceblood Tower','Tower Point','East Frostwolf Tower','West Frostwolf Tower'},
}
local aliases={['north dun baldar bunker']='Dun Baldar North Bunker',['south dun baldar bunker']='Dun Baldar South Bunker',['frostwolf east tower']='East Frostwolf Tower',['frostwolf west tower']='West Frostwolf Tower',['north bunker']='Dun Baldar North Bunker',['south bunker']='Dun Baldar South Bunker'}
local nameLookup={}; for k,list in pairs(known) do nameLookup[k]={}; for _,n in ipairs(list) do nameLookup[k][n:lower()]=n end end
-- POI sprite indices for the Forever client (not Classic Era's shifted indices).
-- Factual index mapping cross-checked against DBM-PvP's Forever-specific branch.
local iconStates={}
local function icons(a,h,ao,ho) iconStates[a]={'Alliance','assault'}; iconStates[h]={'Horde','assault'}; iconStates[ao]={'Alliance','held'}; iconStates[ho]={'Horde','held'} end
icons(4,14,15,13); icons(9,12,11,10)
for _,base in ipairs({17,22,27,32,37,137,142,147,152}) do icons(base,base+2,base+1,base+3) end
icons(208,209,205,206); icons(213,214,210,211); icons(218,219,215,216)
local neutralIcons={[16]=true,[21]=true,[26]=true,[31]=true,[36]=true}
local function clean(s)
    s=B.str(s); if not s then return nil end
    return (s:gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r',''):gsub('^%s+',''):gsub('%s+$',''))
end
local function canonical(map,name)
    name=clean(name); if not name or name=='' then return end
    local n=name:lower(); local exact=nameLookup[map.key] and (nameLookup[map.key][n] or nameLookup[map.key][n:gsub('^the ','')])
    if exact then return exact end
    if map.key=='av' then
        if aliases[n] then return aliases[n] end
        if n:find('graveyard',1,true) or n:find('bunker',1,true) or n:find('tower',1,true) or n:find('aid station',1,true) or n:find('relief hut',1,true) then
            -- Actual map POI names, not guessed locations. Exclude obvious non-objective labels.
            if not n:find('entrance',1,true) and not n:find('portal',1,true) then return name end
        end
    elseif not map.capture and map.key=='other' then return name end
end
local function faction(text)
    if not text then return end
    local a=text:find('alliance',1,true); local h=text:find('horde',1,true)
    if a and not h then return 'Alliance' elseif h and not a then return 'Horde' end
end
local function stateFrom(info,seconds,map)
    local desc=(clean(info.description) or ''):lower()
    local atlas=(clean(info.atlasName) or ''):lower()
    local texture=number(info.textureIndex)
    local side=faction(desc) or faction(atlas)
    local d=desc..' '..atlas
    -- Explicit text wins when available. A generic atlas's left/right icon
    -- alone does not establish that a base is under assault.
    if d:find('destroyed',1,true) or d:find('burned',1,true) then return 'destroyed',side end
    if desc:find('neutral',1,true) or desc:find('uncontrolled',1,true) or desc:find('unclaimed',1,true) then return 'neutral' end
    if d:find('assault',1,true) or d:find('contested',1,true) or d:find('capturing',1,true) or d:find('attacking',1,true) then
        if not side then
            if atlas:find('lefticon',1,true) then side='Alliance' elseif atlas:find('righticon',1,true) then side='Horde' end
            if not side and iconStates[texture] and iconStates[texture][2]=='assault' then side=iconStates[texture][1] end
        end
        return 'assault',side
    end
    if side and (desc:find('controlled',1,true) or desc:find('captured',1,true) or desc:find('defended',1,true) or desc:find('owned',1,true)) then return 'held',side end
    if iconStates[texture] then return iconStates[texture][2],iconStates[texture][1] end
    if map.key=='ab' and neutralIcons[texture] then return 'neutral' end
    -- Some maps only expose an atlas plus a real positive POI timer.
    if seconds and seconds>0 then
        if not side then if atlas:find('lefticon',1,true) then side='Alliance' elseif atlas:find('righticon',1,true) then side='Horde' end end
        return 'assault',side
    end
    return nil
end
local function config()
    local s=B.db.settings
    if s.timerEnabled==nil then s.timerEnabled=true end
    s.timerPosition=s.timerPosition or {}
    B.db.timerState=B.db.timerState or {}
    return s
end
local function context()
    local name,kind,_,_,_,_,_,id=B.call(GetInstanceInfo)
    if B.str(kind)~='pvp' then return end
    name,id=B.str(name),number(id)
    local m=maps[id]
    if not m and name then
        local n=name:lower()
        for _,v in pairs(maps) do if n:find(v.name:lower(),1,true) then m=v; break end end
    end
    local ui
    if not m then ui=number(B.call(M.GetBestMapForUnit,'player')); m=byUI[ui] end
    if not m then m={key='other',name=name or 'Battleground',ui=ui} end
    return m,id,name or m.name
end
local function matchAnchor()
    local ms=number(B.call(GetBattlefieldInstanceRunTime or GetBattleFieldInstanceRunTime))
    if ms and ms>0 then return B.now()-ms/1000 end
end
local function complete()
    local s=number(B.call(P.GetActiveMatchState)); local e=Enum and Enum.PvPMatchState
    return s~=nil and s==(e and e.Complete or 5)
end
local function active()
    local s=number(B.call(P.GetActiveMatchState)); local e=Enum and Enum.PvPMatchState
    return s~=nil and s==(e and (e.Engaged or e.Active) or 3)
end
local function diag(s) if B.log then B.log('Timers: '..s) end end
local S,root,header,title,empty,hint,dragging
local bars={}
local POIdebug={}
local widgetSeen={}
local widgetMuteUntil=0
local lastShare=-100
local driver=CreateFrame('Frame')
local dirty,elapsed,scanElapsed=true,0,0
local function save()
    if not S or not B.db or not B.char then return end
    S.stamp=B.now(); S.mono=now()
    B.db.timerState[B.char]=S
end
T.save=save
local function put(k,r)
    if not S then return end
    r.key=k; S.rows[k]=r
end
local function clear(k) if S then S.rows[k]=nil end end
local function setCapture(n,side,seconds,source,estimate)
    local key='node:'..n:lower(); local old=S.rows[key]; local t=now()
    local dur=math.max(S.map.capture or 1,seconds or 0,old and old.duration or 0,1)
    local expires=seconds and t+seconds or nil
    if old and old.side==side and source=='poi' and old.source=='poi' and expires and old.expires and math.abs(expires-old.expires)<=1.25 then
        -- The API is commonly rounded to whole seconds. Keep the stable deadline.
        expires=old.expires
    end
    put(key,{name=n,side=side,kind='capture',expires=expires,duration=dur,estimated=estimate,source=source})
end
-- Reconcile one authoritative objective observation. Unknown on first sight is
-- NOT an observed assault: never fabricate a full countdown on a late join.
local function observe(n,state,side,seconds)
    local key='node:'..n:lower(); local old=S.nodes[key]; local row=S.rows[key]; local t=now()
    if not state then return end
    -- A battleground announcement can precede the map refresh by a frame.
    local timed=state=='assault' and seconds and seconds>0 and seconds<=900
    if not timed and old and old.announcedAt and t-old.announcedAt<2 and (old.state~=state or (side and old.side~=side)) then return end
    local changed=old and (old.state~=state or (old.side and side and old.side~=side))
    if state=='assault' then
        side=side or (old and old.state=='assault' and old.side) or nil
        if timed then
            setCapture(n,side,seconds,'poi',false)
        elseif changed and S.map.capture then
            setCapture(n,side,S.map.capture,'transition',true)
        elseif not row then
            -- Native time unavailable, but the objective's contested state is real.
            setCapture(n,side,nil,'unknown',true)
        elseif row.side~=side then row.side=side end
    else
        clear(key)
    end
    if not old or changed then diag(n..' '..state..' '..tostring(side or '?')..' / '..tostring(seconds or '-')) end
    S.nodes[key]={state=state,side=side,seen=t}
end

-- Darkspear's objective and score widgets are snapshots, not a stream of
-- announcements. Keep only public transition state for this match in memory.
local diPoints,diScore=7860,7467
local diBases={[8768]=true,[8771]=true,[8772]=true,[8773]=true}
local di={}
local function flagTimer(dropped,started,source)
    local old=S.rows.flag
    if old and old.hardEnd and now()<old.hardEnd and (dropped or not old.dropped) then return end
    local seconds=dropped and S.map.drop or S.map.flag
    put('flag',{name=S.map.key=='di' and 'Darkspear flag' or 'Flags',kind='flag',
        expires=started+seconds,hardEnd=started+(dropped and seconds+2 or S.map.flagMax),
        started=started,duration=seconds,dropped=dropped,estimated=true,source=source})
end
local function visibleWidget(fn,id)
    local info=B.tbl(B.call(fn,id))
    if info and not B.secret(info.shownState) and number(info.shownState)~=0 then return info end
end
local function readDIFlag(carrier)
    local t=now()
    local score=visibleWidget(W.GetDoubleStatusBarWidgetVisualizationInfo,diScore)
    local points={Alliance=score and number(score.leftBarValue),Horde=score and number(score.rightBarValue)}
    -- A score surge alone never starts a flag timer. Require a previously
    -- observed carrier to lose the flag, with readable scores on both sides
    -- of the transition. A normal resource tick is at most 50 points.
    if carrier==nil or not di.time or t-di.time>2.5 then
        di.pending=nil
    elseif carrier then
        di.pending=nil
        if carrier~=di.carrier then clear('flag') end
        local before,after=di.points[carrier],points[carrier]
        if before and after and after-before>50 and after-before<=250 then di.jump=t end
    elseif di.carrier and di.points[di.carrier] then
        di.pending={side=di.carrier,at=t,before=di.points[di.carrier],scored=di.jump and t-di.jump<=2}
    end
    if not carrier or carrier~=di.carrier then di.jump=nil end
    di.carrier,di.time,di.points=carrier,t,points
    local change=di.pending
    if not change then return end
    local age=t-change.at
    local delta=points[change.side] and points[change.side]-change.before
    if age>2 or (delta and (delta<0 or delta>250)) then
        di.pending=nil
    elseif delta and (delta>50 or change.scored) then
        flagTimer(false,change.at,'widget')
        di.pending=nil
    elseif delta and age>=.75 then
        -- Allow the score widget to catch up before inferring a drop.
        flagTimer(true,change.at,'widget')
    end
end
local function readDI(observed)
    local info=visibleWidget(W.GetDoubleStateIconRowVisualizationInfo,diPoints)
    local left=info and B.tbl(info.leftIcons)
    local right=info and B.tbl(info.rightIcons)
    if not left or not right then readDIFlag(nil); return end
    local bases,flags={},{}
    for side,icons in pairs({Alliance=left,Horde=right}) do
        for _,item in ipairs(icons) do
            local icon=B.tbl(item)
            local state=icon and number(icon.iconState)
            local text=icon and B.str(icon.state2Tooltip)
            if state and state>=0 and state<=2 and text then
                if text=='' then
                    flags[side]=state
                else
                    -- Match game-provided localized names. Icon order can change.
                    local match
                    for name in pairs(di.names) do
                        if (not match or #name>#match) and text:find(name,1,true) then match=name end
                    end
                    if match then
                        bases[match]=bases[match] or {}
                        bases[match][side]=state
                    end
                end
            end
        end
    end
    if flags.Alliance==0 and flags.Horde==0 then readDIFlag(false)
    elseif flags.Alliance==1 and flags.Horde==0 then readDIFlag('Alliance')
    elseif flags.Horde==1 and flags.Alliance==0 then readDIFlag('Horde')
    else readDIFlag(nil) end
    for name,status in pairs(bases) do
        local a,h=status.Alliance,status.Horde
        local key=name:lower()
        local current=observed[key]
        local timed=current and current.state=='assault' and current.seconds and current.seconds>0 and current.seconds<=900
        if not timed and a and h and (a~=h or a==0) then
            local state=(a==1 or h==1) and 'assault' or (a==2 or h==2) and 'held' or 'neutral'
            local side=a==1 and 'Alliance' or h==1 and 'Horde' or a==2 and 'Alliance' or h==2 and 'Horde' or nil
            observed[key]={name=name,state=state,side=side}
        end
    end
end
local function scan()
    if not S or S.done then return end
    local ui=S.map.ui; if not ui or S.map.key=='wsg' then return end
    local ids=B.tbl(B.call(A.GetAreaPOIForMap,ui))
    if not ids and S.map.key~='di' then S.poiAvailable=false; return end
    if S.map.key=='di' then
        ids=ids or {}
        if not di.names then
            di.names={}
            for _,name in ipairs(known.di) do di.names[name]=true end
        end
        local all={}
        for _,value in ipairs(ids) do local id=number(value); if id then all[id]=true end end
        for id in pairs(diBases) do all[id]=true end
        ids={}
        for id in pairs(all) do ids[#ids+1]=id end
    end
    local details,observed={},{}
    -- State variants can have different POI IDs. Deduplicate by objective name;
    -- prefer a row with an actual live countdown over an untimed duplicate.
    for _,raw in ipairs(ids) do
        local id=number(raw)
        if id then
            local info=B.tbl(B.call(A.GetAreaPOIInfo,ui,id))
            if info then
                local name=clean(info.name); local n=canonical(S.map,name)
                if S.map.key=='di' and diBases[id] and name and name~='' then
                    n=n or name
                    di.names[n]=true
                end
                local sec=number(B.call(A.GetAreaPOISecondsLeft,id))
                if sec==nil and not A.GetAreaPOISecondsLeft then local mins=number(B.call(A.GetAreaPOITimeLeft,id)); if mins and mins>0 then sec=mins*60 end end
                if name and #details<50 then details[#details+1]=('%d %s | tex=%s atlas=%s secs=%s desc=%s'):format(id,name,tostring(number(info.textureIndex) or '-'),clean(info.atlasName) or '-',tostring(sec or '-'),clean(info.description) or '-') end
                if n then
                    local st,side=stateFrom(info,sec,S.map)
                    -- Unknown battlegrounds: only use explicitly timed objectives.
                    if S.map.key=='other' and (not sec or sec<=0) and not S.nodes['node:'..n:lower()] then st=nil end
                    if st then
                        local k=n:lower(); local prev=observed[k]
                        if not prev or (st=='assault' and sec and sec>0 and not (prev.state=='assault' and prev.seconds and prev.seconds>0)) then
                            observed[k]={name=n,state=st,side=side,seconds=sec}
                        end
                    end
                end
            end
        end
    end
    if S.map.key=='di' then readDI(observed) end
    POIdebug=details
    S.poiAvailable=next(observed)~=nil
    for _,v in pairs(observed) do observe(v.name,v.state,v.side,v.seconds) end
    -- Missing/secret POIs do not cancel valid timers. An expired timer is
    -- displayed as pending briefly, then removed from the active countdowns.
    save()
end
local function startGate(seconds,source)
    if not S or S.done or active() or not seconds or seconds<=0 or seconds>180 then return end
    local old=S.rows.gate; local expires=now()+seconds
    if old and old.expires and math.abs(expires-old.expires)<2 and (old.source=='start' or source~='start') then return end
    put('gate',{name='Battle begins',kind='gate',expires=expires,duration=math.max(seconds,120),source=source,estimated=source~='start'})
    save()
end
local function contains(s,word) return s:find(word,1,true)~=nil end
local function announce(text,event,widget)
    text=clean(text); if not text or not S or S.done then return end
    local s=text:lower()
    local side=faction(s) or (event=='CHAT_MSG_BG_SYSTEM_ALLIANCE' and 'Alliance') or (event=='CHAT_MSG_BG_SYSTEM_HORDE' and 'Horde') or nil
    if S.map.flag and contains(s,'flag') then
        if contains(s,'captured') and not contains(s,'captured by the enemy') then flagTimer(false,now(),'announcement'); save(); return
        elseif contains(s,'placed at their bases') or contains(s,'flag has respawned') or contains(s,'flag is now available') or contains(s,'flag has been reset') or contains(s,'returned to its base') or contains(s,'picked up') or contains(s,'taken the flag') then
            di.pending=nil; clear('flag'); save(); return
        end
    end
    if contains(s,'battle') and (contains(s,'begin') or contains(s,'start')) then
        if contains(s,'two minutes') or contains(s,'2 minutes') then startGate(120,'announcement')
        elseif contains(s,'one minute') or contains(s,'1 minute') or contains(s,'60 seconds') then startGate(60,'announcement')
        elseif contains(s,'30 seconds') or contains(s,'thirty seconds') or contains(s,'half a minute') then startGate(30,'announcement')
        elseif contains(s,'15 seconds') or contains(s,'fifteen seconds') then startGate(15,'announcement')
        elseif contains(s,'has begun') or contains(s,'has started') or contains(s,'begins!') or contains(s,'begun!') then clear('gate'); save() end
    end
    if not S.map.capture then return end
    local assault=contains(s,'assaulted') or contains(s,'has assaulted') or contains(s,'claims the') or contains(s,'under attack')
    local defended=contains(s,'defended'); local captured=contains(s,'captured') or contains(s,'has taken') or contains(s,'has destroyed') or contains(s,'was destroyed')
    if not (assault or defended or captured) then return end
    -- Widget text can be a repeated announcement. Only parse explicit faction
    -- + verb + objective notifications, and never use persistent score labels.
    if widget and not faction(s) then return end
    local n
    for _,candidate in ipairs(known[S.map.key] or {}) do if contains(s,candidate:lower()) and (not n or #candidate>#n) then n=candidate end end
    if S.map.key=='av' then for alias,canonicalName in pairs(aliases) do if contains(s,alias) and (not n or #alias>#n) then n=canonicalName end end end
    if not n then return end
    local key='node:'..n:lower(); local old=S.nodes[key]
    if assault and not (defended or captured) then
        if not side then return end
        local row=S.rows[key]
        if row and row.source=='poi' and row.expires and row.expires>now() then return end
        -- Repeated chat/widget messages must not restart the same assault.
        if old and old.state=='assault' and old.side==side then return end
        S.nodes[key]={state='assault',side=side,seen=now(),announcedAt=now()}
        setCapture(n,side,S.map.capture,'announcement',true)
        diag('Announcement: '..n..' assaulted by '..side)
    else
        S.nodes[key]={state=contains(s,'destroyed') and 'destroyed' or 'held',side=side,seen=now(),announcedAt=now()}
        clear(key)
    end
    save(); dirty=true
end
local function widgetText(id)
    local raw=B.tbl(B.call(W.GetIconAndTextWidgetVisualizationInfo,id)) or B.tbl(B.call(W.GetTextWithStateWidgetVisualizationInfo,id))
    if raw and number(raw.shownState)~=0 then return clean(raw.text) end
end
local function seedWidgets()
    -- Seed existing announcements without replaying them on a late join/reload.
    -- If the widget set cannot be read, ignore the first couple of seconds of
    -- loading-time widget updates; POI and BG system events still work.
    if S.map.key~='di' then return end
    local id=number(B.call(W.GetTopCenterWidgetSetID)); local list=id and B.tbl(B.call(W.GetAllWidgetsBySetID,id))
    widgetMuteUntil=list and 0 or now()+2
    if list then for _,v in ipairs(list) do
        v=B.tbl(v); local wid=v and number(v.widgetID)
        if wid then widgetSeen[wid]=widgetText(wid) end
    end end
end
local function widgetEvent(info)
    if not S or S.done or S.map.key~='di' then return end
    info=B.tbl(info); if not info then return end
    local id=number(info.widgetID); if not id then return end
    if id==diPoints or id==diScore then return end -- consumed together by scan()
    local text=widgetText(id); if not text or text=='' then widgetSeen[id]=nil; return end
    if widgetSeen[id]==text then return end
    widgetSeen[id]=text
    if now()<widgetMuteUntil then return end
    -- Forever Darkspear's UiWidgetStringSource includes explicit assault/capture announcements.
    announce(text,nil,true)
end
local function rowText(r,t)
    local remain=r.expires and r.expires-t or nil
    local approx=r.estimated and '~' or ''
    if r.kind=='capture' then
        local subject=r.name..(r.side and ' - '..r.side or ' - Contested')
        if not remain then return subject,'--',subject..' assault; time unavailable' end
        if remain<=0 then return subject,'Due',subject..' capture pending' end
        local time=approx..clock(remain)
        return subject,time,r.name..' - '..(r.side and r.side..' captures in ' or 'capture in ')..time
    elseif r.kind=='gate' then
        local time=approx..clock(remain or 0); return r.name,time,r.name..' in '..time
    else
        if remain and remain<=0 then return r.name..' respawn','Due',r.name..' respawn due' end
        local time=approx..clock(remain or 0); return r.name..' respawn',time,r.name..' respawn in '..time
    end
end
local function expired(r,t)
    if r.kind=='flag' then return t>(r.hardEnd or r.expires or 0) end
    if r.kind=='gate' then return t>=(r.expires or 0) end
    return r.expires and t-r.expires>8
end
local function send(r)
    if not S or S.done or not context() or not r or S.rows[r.key]~=r or expired(r,now()) or not boolean(B.call(IsShiftKeyDown)) then return end
    if now()-lastShare<1 then return end
    local _,_,message=rowText(r,now())
    local instance=LE_PARTY_CATEGORY_INSTANCE and boolean(B.call(IsInGroup,LE_PARTY_CATEGORY_INSTANCE))
    local channel=(instance or not boolean(B.call(IsInRaid))) and 'INSTANCE_CHAT' or 'RAID'
    lastShare=now()
    local restricted=boolean(B.call(C.InChatMessagingLockdown))
    local checkedCombat,inCombat=pcall(InCombatLockdown)
    local combat=not checkedCombat or B.secret(inCombat) or boolean(inCombat)
    local fn=C.SendChatMessage or SendChatMessage
    -- Do not attempt to evade Blizzard's protected-chat rules. If restricted,
    -- offer the normal editable chat draft and let the player press Enter.
    if restricted==false and not combat and type(fn)=='function' then
        local ok,result=pcall(fn,message,channel)
        if ok and not (boolean(result)==false) then return end
    end
    local prefix=channel=='RAID' and '/raid ' or '/i '
    -- The globals are aliases gated by loadDeprecationFallbacks on Forever.
    local chat=ChatFrameUtil or {}
    local getActive=chat.GetActiveWindow or ChatEdit_GetActiveWindow
    local openChat=chat.OpenChat or ChatFrame_OpenChat
    if type(getActive)=='function' and type(openChat)=='function' then
        local checked,existing=pcall(getActive)
        if checked and not B.secret(existing) and not existing then
            local ok=pcall(openChat,prefix..message)
            if ok then say('Chat restricted: press Enter to share the prepared timer.'); return end
        end
    end
    say('Chat restricted. Share manually: '..prefix..message)
end
local colors={Alliance={.18,.41,.83},Horde={.78,.22,.18},neutral={.68,.54,.25}}
local function position(reset)
    if not root then return end
    local s=config(); if reset then s.timerPosition={} end
    local p=s.timerPosition
    local points={TOPLEFT=true,TOP=true,TOPRIGHT=true,LEFT=true,CENTER=true,RIGHT=true,BOTTOMLEFT=true,BOTTOM=true,BOTTOMRIGHT=true}
    root:ClearAllPoints()
    if points[p.point] and points[p.relative] and type(p.x)=='number' and type(p.y)=='number' then root:SetPoint(p.point,UIParent,p.relative,p.x,p.y)
    else root:SetPoint('TOPLEFT',UIParent,'TOPLEFT',32,-200) end
end
local function stopMove()
    if not dragging then return end
    dragging=false; root:StopMovingOrSizing()
    local p,_,rel,x,y=root:GetPoint(1)
    if p and rel and number(x) and number(y) then config().timerPosition={point=p,relative=rel,x=x,y=y} end
end
local function makeWindow()
    if root then return end
    root=CreateFrame('Frame','BGInfoObjectiveTimers',UIParent,'BackdropTemplate')
    root:SetSize(326,70); root:SetFrameStrata('MEDIUM'); root:SetClampedToScreen(true); root:SetMovable(true); root:EnableMouse(true)
    root:SetBackdrop({bgFile='Interface\\Tooltips\\UI-Tooltip-Background',edgeFile='Interface\\Tooltips\\UI-Tooltip-Border',tile=true,tileSize=16,edgeSize=12,insets={left=3,right=3,top=3,bottom=3}})
    root:SetBackdropColor(.035,.035,.035,.91); root:SetBackdropBorderColor(.66,.59,.39,1)
    header=CreateFrame('Frame',nil,root); header:SetPoint('TOPLEFT',5,-3); header:SetPoint('TOPRIGHT',-30,-3); header:SetHeight(25); header:EnableMouse(true); header:RegisterForDrag('LeftButton')
    title=header:CreateFontString(nil,'OVERLAY','GameFontNormal'); title:SetPoint('LEFT',7,0); title:SetText('Battleground Timers'); title:SetJustifyH('LEFT')
    header:SetScript('OnDragStart',function() if not config().timerLocked then dragging=true; root:StartMoving() end end)
    header:SetScript('OnDragStop',stopMove)
    local close=CreateFrame('Button',nil,root,'UIPanelCloseButton'); close:SetPoint('TOPRIGHT',1,1); close:SetSize(26,26)
    close:SetScript('OnClick',function() if S then S.hidden=true; save() end; root:Hide() end)
    empty=root:CreateFontString(nil,'OVERLAY','GameFontHighlightSmall'); empty:SetPoint('TOPLEFT',12,-32); empty:SetPoint('TOPRIGHT',-12,-32); empty:SetHeight(19); empty:SetJustifyH('LEFT'); empty:SetTextColor(.72,.72,.72)
    hint=root:CreateFontString(nil,'OVERLAY','GameFontDisableSmall'); hint:SetPoint('BOTTOMLEFT',11,7); hint:SetText('Shift-click to announce  |  Drag title to move')
    root:SetScript('OnHide',function() stopMove() end)
    position(false); root:Hide()
end
local function makeBar(i)
    local b=CreateFrame('Button',nil,root); b:SetSize(304,21); b:SetPoint('TOPLEFT',11,-30-(i-1)*23)
    b:RegisterForClicks('LeftButtonUp')
    local bg=b:CreateTexture(nil,'BACKGROUND'); bg:SetAllPoints(); bg:SetColorTexture(.06,.06,.06,.94)
    local bar=CreateFrame('StatusBar',nil,b); bar:SetPoint('TOPLEFT',1,-1); bar:SetPoint('BOTTOMRIGHT',-1,1); bar:SetStatusBarTexture('Interface\\TargetingFrame\\UI-StatusBar'); bar:EnableMouse(false); b.bar=bar
    local highlight=b:CreateTexture(nil,'HIGHLIGHT'); highlight:SetAllPoints(); highlight:SetColorTexture(1,1,1,.11)
    -- Put text on the statusbar's overlay so its fill cannot obscure the text.
    b.name=bar:CreateFontString(nil,'OVERLAY','GameFontHighlightSmall'); b.name:SetPoint('LEFT',6,0); b.name:SetPoint('RIGHT',-60,0); b.name:SetJustifyH('LEFT'); b.name:SetWordWrap(false); b.name:SetShadowOffset(1,-1)
    b.time=bar:CreateFontString(nil,'OVERLAY','GameFontHighlight'); b.time:SetPoint('RIGHT',-6,0); b.time:SetJustifyH('RIGHT'); b.time:SetShadowOffset(1,-1)
    b:SetScript('OnClick',function(self) send(self.row) end)
    b:SetScript('OnEnter',function(self)
        local r=self.row; if not r then return end
        local _,_,msg=rowText(r,now()); GameTooltip:SetOwner(self,'ANCHOR_RIGHT'); GameTooltip:AddLine(msg,1,1,1,true)
        GameTooltip:AddLine(r.source=='poi' and 'Time from battleground map' or r.estimated and 'Estimated; ~ marks approximate times' or 'Game start timer',.8,.8,.8,true)
        GameTooltip:AddLine('Shift-click: share with your battleground raid',1,.82,0,true)
        GameTooltip:AddLine('If chat is restricted, press Enter to send the draft.',.8,.8,.8,true); GameTooltip:Show()
    end)
    b:SetScript('OnLeave',function() GameTooltip:Hide() end)
    b:SetScript('OnHide',function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    bars[i]=b; return b
end
local function render()
    if not S or S.done or not config().timerEnabled or S.hidden then if root then root:Hide() end; return end
    makeWindow()
    local t=now(); local list={}
    for k,r in pairs(S.rows) do
        if expired(r,t) then
            if r.kind=='capture' then
                -- Keep an unresolved, contested objective visible but do not
                -- start its countdown again without a fresh transition.
                r.expires=nil; r.source='unknown'; r.estimated=true
            else S.rows[k]=nil end
        end
        if S.rows[k] then list[#list+1]=r end
    end
    table.sort(list,function(a,b)
        local x,y=a.expires or math.huge,b.expires or math.huge
        if x==y then return a.key<b.key end; return x<y
    end)
    local count=math.min(24,#list)
    for i=1,count do
        local r=list[i]; local b=bars[i] or makeBar(i); b.row=r
        local n,tm=rowText(r,t); b.name:SetText(n); b.time:SetText(tm)
        local c=colors[r.side] or colors.neutral; b.bar:SetStatusBarColor(c[1],c[2],c[3],.94)
        local remaining=r.expires and math.max(0,r.expires-t) or 0
        b.bar:SetMinMaxValues(0,math.max(1,r.duration or 1)); b.bar:SetValue(math.min(r.duration or 1,remaining)); b:Show()
    end
    for i=count+1,#bars do bars[i].row=nil; bars[i]:Hide() end
    if count==0 then
        empty:SetText(S.map.key=='other' and 'No timed objectives available.' or S.map.capture and not S.poiAvailable and 'Waiting for objective data...' or 'No active objective timers.'); empty:Show()
    else empty:Hide() end
    local height=55+math.max(1,count)*23
    if root:GetHeight()~=height then root:SetHeight(height) end
    hint:SetText(config().timerLocked and 'Shift-click to announce  |  Position locked' or 'Shift-click to announce  |  Drag title to move')
    root:Show()
end
local function finish()
    if S then S.done=true; S.rows={}; save() end
    if root then root:Hide() end
    driver:SetScript('OnUpdate',nil)
end
local enter
local function update(_,dt)
    elapsed=elapsed+dt; scanElapsed=scanElapsed+dt
    if elapsed<.20 then return end; elapsed=0
    local current, currentID, currentName=context()
    if not S or not current then
        if root then root:Hide() end
        if B.db and B.char then B.db.timerState[B.char]=nil end
        S=nil; driver:SetScript('OnUpdate',nil); return
    end
    if current.key~=S.map.key or currentID~=S.instanceID or currentName~=S.instanceName then
        enter(false); return
    end
    if complete() then finish(); return end
    local anchor=matchAnchor()
    if anchor and not S.anchor then S.anchor=anchor end
    if dirty or scanElapsed>=1 then dirty=false; scanElapsed=0; scan() end
    if active() then clear('gate') end
    -- Expiry housekeeping continues even while the window is manually hidden.
    local t=now()
    for k,r in pairs(S.rows) do
        if expired(r,t) then
            if r.kind=='capture' then r.expires=nil; r.source='unknown'; r.estimated=true else S.rows[k]=nil end
        end
        local n=S.nodes[k]
        if r.kind=='capture' and not r.expires and n and t-(n.seen or 0)>20 then S.rows[k]=nil end
    end
    render()
end
enter=function(reload)
    if not B.db then return end
    config()
    local m,id,name=context()
    if not m then
        if root then root:Hide() end; S=nil
        if B.char then B.db.timerState[B.char]=nil end
        driver:SetScript('OnUpdate',nil); POIdebug={}; widgetSeen={}; return
    end
    local a=matchAnchor(); local old=S or (B.char and B.db.timerState[B.char])
    local same=old and old.map and old.map.key==m.key and old.instanceID==id and old.instanceName==name
    local recent=same and old.stamp and B.now()-old.stamp>=-2 and B.now()-old.stamp<7200 and old.mono and now()>=old.mono
    local sameAnchor=recent and a and old.anchor and math.abs(a-old.anchor)<8
    local sameReload=recent and reload and B.now()-old.stamp<90 and (not a or not old.anchor or sameAnchor)
    local reuse=same and not old.done and (S==old and (not a or not old.anchor or sameAnchor) or sameAnchor or sameReload)
    if reuse then S=old; S.map=m; S.anchor=a or S.anchor; S.rows=S.rows or {}; S.nodes=S.nodes or {}
    else
        S={map=m,instanceID=id,instanceName=name,anchor=a,rows={},nodes={},hidden=false}; POIdebug={}; widgetSeen={}; lastShare=-100
        diag('Entered '..name..' map='..tostring(m.ui or '?'))
    end
    if not reuse or reload then di={} end
    if not reuse or reload or next(widgetSeen)==nil then seedWidgets() end
    if complete() then finish(); return end
    save(); dirty=true; elapsed=0; scanElapsed=0; driver:SetScript('OnUpdate',update); scan(); render()
end
function T.command(arg)
    arg=(arg or ''):lower():match('^%s*(.-)%s*$'); local s=config()
    if arg=='on' then s.timerEnabled=true; if S then S.hidden=false; save() end; say('Battleground timers enabled.')
    elseif arg=='off' then s.timerEnabled=false; say('Battleground timers disabled.')
    elseif arg=='reset' then s.timerPosition={}; position(true); say('Timer position reset.')
    elseif arg=='lock' then s.timerLocked=true; say('Timer window locked.')
    elseif arg=='unlock' then s.timerLocked=false; say('Timer window unlocked.')
    elseif arg=='hide' then if S then S.hidden=true; save() end; say('Timer window hidden for this match.')
    elseif arg=='show' then s.timerEnabled=true; if S then S.hidden=false; save() end; say(S and 'Timer window enabled for this match.' or 'Timer window will appear in a battleground.')
    elseif arg=='' or arg=='toggle' then
        if S and not S.done then s.timerEnabled=true; S.hidden=root and root:IsShown() or false; save(); say(S.hidden and 'Timer window hidden for this match.' or 'Timer window shown.')
        else say('Timers only show inside a battleground. Use /bgtimers on or off to change the automatic setting.') end
    else say('/bgtimers show | hide | on | off | lock | unlock | reset'); return end
    render(); if B.refresh then B.refresh(true) end
end
function T.diagnostics()
    local lines={'--- Objective timers ---','Native seconds API: '..type(A.GetAreaPOISecondsLeft),'Legacy minutes API: '..type(A.GetAreaPOITimeLeft),'Chat lockdown: '..tostring(boolean(B.call(C.InChatMessagingLockdown))),'Battleground: '..(S and S.instanceName or 'none'),'UI map: '..tostring(S and S.map.ui or '-'),'Window: '..tostring(root and root:IsShown() or false)}
    if S then for _,r in pairs(S.rows) do local _,_,msg=rowText(r,now()); lines[#lines+1]=msg..' ['..tostring(r.source)..']' end end
    for _,v in ipairs(POIdebug) do lines[#lines+1]=v end
    return table.concat(lines,'\n')
end
-- Keep timer logic independent from recorder initialization. Events are optional
-- on other clients; unsupported registration does not block history.
for _,event in ipairs({'PLAYER_ENTERING_WORLD','PLAYER_LEAVING_WORLD','ZONE_CHANGED_NEW_AREA','PLAYER_JOINED_PVP_MATCH','PVP_MATCH_ACTIVE','PVP_MATCH_COMPLETE','PVP_MATCH_STATE_CHANGED','START_TIMER','AREA_POIS_UPDATED','UPDATE_UI_WIDGET','CHAT_MSG_BG_SYSTEM_ALLIANCE','CHAT_MSG_BG_SYSTEM_HORDE','CHAT_MSG_BG_SYSTEM_NEUTRAL','PLAYER_LOGOUT'}) do pcall(driver.RegisterEvent,driver,event) end
driver:SetScript('OnEvent',function(_,event,...)
    if not B.db then return end
    if event=='PLAYER_ENTERING_WORLD' then local _,reloading=...; enter(boolean(reloading))
    elseif event=='PLAYER_LEAVING_WORLD' then if S then save() end; if root then root:Hide() end; driver:SetScript('OnUpdate',nil)
    elseif event=='PLAYER_LOGOUT' then save()
    elseif event=='ZONE_CHANGED_NEW_AREA' or event=='PLAYER_JOINED_PVP_MATCH' then enter(false)
    elseif event=='PVP_MATCH_COMPLETE' then finish()
    elseif event=='PVP_MATCH_ACTIVE' then if not S or S.done then enter(false) end; clear('gate'); render()
    elseif event=='PVP_MATCH_STATE_CHANGED' then if complete() then finish() elseif active() then if not S or S.done then enter(false) end; clear('gate'); render() end
    elseif not S or S.done then return
    elseif event=='START_TIMER' then local typ,seconds=...; if number(typ)==1 then startGate(number(seconds),'start'); render() end
    elseif event=='AREA_POIS_UPDATED' then dirty=true
    elseif event=='UPDATE_UI_WIDGET' then dirty=true; widgetEvent(...)
    else announce(...,event,false); render() end
end)
SLASH_BGINFO_TIMERS1='/bgtimers'
SlashCmdList.BGINFO_TIMERS=function(arg) if B.db then T.command(arg) end end
