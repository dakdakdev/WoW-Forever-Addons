local addon,B=...
local F=CreateFrame('Frame')
local A, pending, generation, announced = nil,false,0,false
local P=C_PvP or {}
local function log(message)
    if not B.db then return end
    local l=B.db.log; l[#l+1]=date('%m/%d %H:%M:%S')..' '..message
    while #l>100 do table.remove(l,1) end
end
B.log=log
local function say(s) print('|cff65d7c8BG Info|r '..s) end
B.say=say
local function context()
    local name,kind,_,_,_,_,_,id=B.call(GetInstanceInfo)
    name,kind,id=B.str(name),B.str(kind),B.num(id)
    if kind=='pvp' or kind=='arena' then return name or 'Unknown',kind,id end
end
local function state() return B.num(B.call(P.GetActiveMatchState)) end
local function complete() return state()==(Enum and Enum.PvPMatchState and Enum.PvPMatchState.Complete or 5) end
local function side()
    local n=B.num(B.call(GetBattlefieldArenaFaction)); if n==0 or n==1 then return n end
    local f=B.str(B.call(UnitFactionGroup,'player')); return f=='Alliance' and 1 or f=='Horde' and 0 or nil
end
local unassigned={}
local function identify()
    if B.char then return true end
    local full=B.character()
    if not full then return false end
    B.char=full
    -- Only rows created during this login can be attributed safely. Never
    -- load an "Unknown" timer or an active match belonging to another player.
    for _,m in ipairs(unassigned) do m.character=full end
    unassigned={}
    if A then B.db.active[full]=A end
    if B.timers and B.timers.save then B.timers.save() end
    if B.refresh then B.refresh() end
    return true
end
local function begin(force)
    local map,kind,id=context(); if not map then return end
    identify()
    if A and A.map==map and A.mapID==id and not force then return end
    generation=generation+1; pending=false; announced=false
    local prior=B.char and B.db.active[B.char]
    if not force and prior and prior.map==map and prior.mapID==id and (not prior.recordID or complete()) and B.now()-(prior.started or 0)<14400 then A=prior; announced=not not A.recordID
    else
        A={map=map,mapID=id,kind=kind,started=B.now(),side=side(),session=B.sessionID}
        if B.char then B.db.active[B.char]=A end
    end
    log('Entered '..map..' state='..tostring(state()))
end
local fieldMap={kb='killingBlows',hk='honorableKills',deaths='deaths',honor='honorGained',damage='damageDone',healing='healingDone'}
local function normalize(raw)
    raw=B.tbl(raw); if not raw then return nil end
    local name=B.str(raw.name); if not name or name=='' then return nil end
    local r={name=name,class=B.str(raw.classToken),faction=B.num(raw.faction),rankRaw=B.num(raw.honorLevel),guid=B.str(raw.guid),objectives={}}
    for k,field in pairs(fieldMap) do r[k]=B.num(raw[field]) end
    local stats=B.tbl(raw.stats)
    if stats then for _,v in ipairs(stats) do
        if B.tbl(v) then local val=B.num(v.pvpStatValue); if val~=nil then
            local id=B.num(v.pvpStatID); local col=id and B.tbl(B.call(P.GetMatchPVPStatColumn,id)); local name=B.str(v.name) or (col and B.str(col.name)) or ('Stat '..tostring(id or '?'))
            r.objectives[#r.objectives+1]={id=id,name=name,value=val}
        end end
    end end
    return r
end
local function sameName(a,b)
    if not (a and b) then return false end
    return a:lower()==b:lower()
end
local function captureImpl()
    if not A or not pending or not context() then return end
    identify()
    local winner=A.winner or B.num(B.call(P.GetActiveMatchWinner)) or B.num(B.call(GetBattlefieldWinner))
    if winner~=0 and winner~=1 and winner~=255 then winner=A.winner end
    local duration=B.num(B.call(P.GetActiveMatchDuration)); if not duration or duration<=0 then duration=A.duration end
    if duration and duration<=0 then duration=nil end
    -- Ensure both factions are available, if the client retains this legacy selector.
    local count=B.num(B.call(GetNumBattlefieldScores)) or 0; count=math.max(0,math.min(200,math.floor(count)))
    local roster,me={},nil
    local playerGUID=B.str(B.call(UnitGUID,'player'))
    local own=playerGUID and normalize(B.call(P.GetScoreInfoByPlayerGuid,playerGUID)) or nil
    for i=1,count do
        local r=normalize(B.call(P.GetScoreInfo,i))
        if not r and type(GetBattlefieldScore)=='function' then
            -- Deprecated API only as a fallback when the modern API is absent, not to bypass secrets.
            if type(P.GetScoreInfo)~='function' then
                local n,k,h,d,o,f,_,cl=B.call(GetBattlefieldScore,i)
                if B.str(n) then r={name=B.str(n),kb=B.num(k),hk=B.num(h),deaths=B.num(d),honor=B.num(o),faction=B.num(f),class=B.str(cl),objectives={}} end
            end
        end
        if r then
            roster[#roster+1]=r
            if playerGUID and r.guid==playerGUID then me=r end
        end
    end
    if not me then
        -- Use only a public name *now* for a fallback match. Saved display
        -- names can be stale or masked. A different known GUID always wins.
        local full=own and own.name or B.character()
        local alternate=full and full:gsub(' ','-',1)
        local candidate
        if full then for _,r in ipairs(roster) do
            if (not playerGUID or not r.guid) and (not own or r.faction==own.faction)
                and (sameName(r.name,full) or sameName(r.name,alternate)) then
                if candidate then candidate=nil; break end
                candidate=r
            end
        end end
        me=candidate or own
    end
    -- Some scoreboard fields are secret until the match is over. Persist only ordinary scalars.
    local playerSide=(me and me.faction) or A.side or side()
    local quality=#roster*10
    for _,r in ipairs(roster) do for _,k in ipairs(B.metrics) do if r[k]~=nil then quality=quality+1 end end end
    if me then quality=quality+10000; for _,k in ipairs(B.metrics) do if me[k]~=nil then quality=quality+1000 end end end
    local m
    if A.recordID then for i=#B.db.matches,1,-1 do if B.db.matches[i].id==A.recordID then m=B.db.matches[i]; break end end end
    local isNew=not m
    if isNew then
        B.db.nextID=B.db.nextID+1; A.recordID=B.db.nextID
        m={id=A.recordID,character=B.char or 'Unknown',map=A.map,mapID=A.mapID,kind=A.kind,ended=A.ended or B.now(),session=A.session,roster={},quality=-1}
        if not B.char then unassigned[#unassigned+1]=m end
        B.db.matches[#B.db.matches+1]=m
    end
    m.winner=winner or m.winner; m.side=playerSide or m.side; m.result=B.result(m.winner,m.side); m.duration=duration or m.duration; m.expected=math.max(m.expected or 0,count)
    if quality>=(m.quality or -1) then m.roster=roster; m.me=me; m.quality=quality end
    if isNew or quality>(A.lastQuality or -1) then log('Saved #'..m.id..' '..m.result..' rows='..#m.roster..'/'..m.expected..' self='..tostring(not not m.me)) end
    A.lastQuality=math.max(quality,A.lastQuality or -1)
    if B.refresh then B.refresh() end
    if not announced and m.me and (m.me.kb~=nil or m.me.damage~=nil or m.me.honor~=nil) then
        announced=true
        if B.db.settings.summary then say(m.result..' - '..m.map..' | KB '..(m.me.kb or '-')..' | HK '..(m.me.hk or '-')..' | Honor '..(m.me.honor or '-')) end
    end
end
local capturing=false
local function capture()
    if capturing then return end; capturing=true
    local ok,err=pcall(captureImpl); capturing=false
    if not ok then log('Capture error: '..(B.str(err) or 'unavailable')) end
end
local function finish(winner,duration)
    if not A then begin(false) end; if not A then return end
    A.winner=B.num(winner) or A.winner; A.duration=B.num(duration) or A.duration; A.ended=A.ended or B.now()
    if pending then capture(); return end
    pending=true; local g=generation
    B.call(SetBattlefieldScoreFaction,-1)
    capture(); B.call(RequestBattlefieldScoreData)
    for _,delay in ipairs({0.3,1,2.5,5,9}) do C_Timer.After(delay,function() if generation==g and pending then capture() end end) end
end
local function world()
    identify()
    if context() then begin(false); if complete() then finish() end
    else
        if pending and not announced then say('Match recorded; personal scoreboard data was unavailable. /bginfo debug for details.') end
        A=nil; pending=false; generation=generation+1
        if B.char then B.db.active[B.char]=nil end
    end
end
-- Weekly honor is a separate cumulative snapshot; never infer it from scoreboard bonus honor.
local function honorSnapshot()
    if not B.db or not identify() then return end
    local hk=B.num(B.call(GetPVPSessionStats))
    local lifetime,maxRank=B.call(GetPVPLifetimeStats); lifetime,maxRank=B.num(lifetime),B.num(maxRank)
    local rank=B.num(B.call(UnitHonorLevel,'player'))
    local balance,rp,cap
    local c=C_CurrencyInfo or {}
    local info=B.tbl(B.call(c.GetCurrencyInfo,1792))
    if info and B.str(info.name)=='Honor' then balance=B.num(info.quantity) end
    local n=B.num(B.call(c.GetCurrencyListSize)) or 0
    for i=1,math.min(n,500) do local item=B.tbl(B.call(c.GetCurrencyListInfo,i)); if item then
        local name=B.str(item.name); if name=='Honor' then balance=B.num(item.quantity) or balance elseif name=='Rank Points' then rp=B.num(item.quantity); cap=B.num(item.maxQuantity) end
    end end
    if hk==nil and balance==nil and lifetime==nil and rank==nil and rp==nil and maxRank==nil then return end
    local list=B.db.honor[B.char] or {}; B.db.honor[B.char]=list
    local t=B.now(); local old=list[#list]
    if old and old.hk==hk and old.balance==balance and old.lifetime==lifetime and old.rank==rank and old.rp==rp and old.cap==cap and old.maxRank==maxRank and t-old.t<3600 then return end
    list[#list+1]={t=t,hk=hk,balance=balance,lifetime=lifetime,rank=rank,rp=rp,cap=cap,maxRank=maxRank}
    if #list>10000 then table.remove(list,1) end
    if B.refresh then B.refresh() end
end
local function register(event) local ok=pcall(F.RegisterEvent,F,event); if not ok and B.db then log('Unsupported event: '..event) end end
register('ADDON_LOADED')
F:SetScript('OnEvent',function(_,event,...)
    if event=='ADDON_LOADED' then
        if ...~=addon then return end
        B.init(); F:UnregisterEvent('ADDON_LOADED')
        for _,e in ipairs({'PLAYER_LOGIN','PLAYER_ENTERING_WORLD','PLAYER_JOINED_PVP_MATCH','PVP_MATCH_ACTIVE','PVP_MATCH_COMPLETE','PVP_MATCH_STATE_CHANGED','UPDATE_BATTLEFIELD_SCORE','HONOR_LEVEL_UPDATE','CURRENCY_DISPLAY_UPDATE','PLAYER_PVP_KILLS_CHANGED','PLAYER_PVP_RANK_CHANGED','PLAYER_LOGOUT'}) do register(e) end
    elseif not B.db then return
    elseif event=='PLAYER_LOGIN' then
        if not identify() and F.RegisterUnitEvent then pcall(F.RegisterUnitEvent,F,'UNIT_NAME_UPDATE','player') end
        if B.setup then B.setup() end; world(); honorSnapshot(); C_Timer.After(5,honorSnapshot)
    elseif event=='UNIT_NAME_UPDATE' then
        if identify() then F:UnregisterEvent('UNIT_NAME_UPDATE'); honorSnapshot() end
    elseif event=='PLAYER_ENTERING_WORLD' then world(); C_Timer.After(2,honorSnapshot)
    elseif event=='PLAYER_JOINED_PVP_MATCH' or event=='PVP_MATCH_ACTIVE' then
        if A and A.recordID and not complete() then begin(true) else begin(false) end
    elseif event=='PVP_MATCH_COMPLETE' then finish(...); C_Timer.After(3,honorSnapshot)
    elseif event=='PVP_MATCH_STATE_CHANGED' then if complete() then finish() end
    elseif event=='UPDATE_BATTLEFIELD_SCORE' then if pending then capture() elseif complete() then finish() end
    elseif event=='PLAYER_LOGOUT' then if pending then capture() end; honorSnapshot()
    else honorSnapshot() end
end)
function B.recover()
    if context() and complete() then finish(); say('Requested current completed scoreboard.') else say('No completed battleground scoreboard is open.') end
end
