local _, B = ...
B.version = '0.2.2'
B.metrics = {'kb','hk','deaths','honor','damage','healing'}
B.labels = {kb='Killing blows', hk='Honorable kills', deaths='Deaths', honor='Scoreboard honor', damage='Damage', healing='Healing'}
function B.secret(v)
    return type(issecretvalue)=='function' and issecretvalue(v)
end
function B.plain(v, typ)
    if B.secret(v) then return nil end
    if type(v)==typ then return v end
    return nil
end
function B.call(fn, ...)
    if type(fn)~='function' then return nil end
    local ok,a,b,c,d,e,f,g,h = pcall(fn,...)
    if ok then return a,b,c,d,e,f,g,h end
end
function B.num(v) return B.plain(v,'number') end
function B.str(v) return B.plain(v,'string') end
function B.tbl(v) return B.plain(v,'table') end
function B.now() return (GetServerTime and GetServerTime()) or time() end
local function validName(name)
    return name and name~='' and name~=UNKNOWNOBJECT and name~=UNKNOWN and name~=PLAYER_NAME_UNKNOWN
end
function B.character()
    -- On Forever the second return is a surname. A protected surname is
    -- different from an absent one, and a partial name cannot key history.
    -- Mirrors Camelot NameUtil.FormatUnitNameForDisplay, with both values
    -- checked before any branch or concatenation.
    local first,last=B.call(UnitName or UnitFullName or GetUnitName,'player')
    if B.secret(first) or B.secret(last) then return nil end
    first,last=B.str(first),B.str(last)
    if not validName(first) then return nil end
    if not last or last=='' or first:find(' ',1,true) then return first end
    local separators=Constants and Constants.CharacterNameSeparatorConsts
    if validName(last) then return first..(separators and separators.CHARACTERNAME_SURNAME_SEPARATOR or ' ')..last end
    return nil
end
function B.init()
    if type(BGInfoDB)~='table' then BGInfoDB={} end
    local db=BGInfoDB
    db.schema=1; db.matches=db.matches or {}; db.honor=db.honor or {}; db.settings=db.settings or {}; db.active=db.active or {}; db.log=db.log or {}; db.nextID=db.nextID or 0
    if db.settings.summary==nil then db.settings.summary=true end
    if db.settings.minimap==nil then db.settings.minimap=true end
    B.db=db; B.session=B.now(); B.sessionID=tostring(B.session)..':'..tostring({})
end
function B.result(winner,side)
    if winner==255 then return 'Draw' end
    if (winner==0 or winner==1) and (side==0 or side==1) then return winner==side and 'Win' or 'Loss' end
    return 'Unknown'
end
function B.aggregate(matches)
    local a={n=0,wins=0,losses=0,draws=0,unknown=0,duration=0, durationN=0, counts={}, best={}, durationBy={}, rateTotal={}}
    for _,k in ipairs(B.metrics) do a[k]=0; a.counts[k]=0; a.durationBy[k]=0; a.rateTotal[k]=0 end
    for _,m in ipairs(matches) do
        a.n=a.n+1
        if m.result=='Win' then a.wins=a.wins+1 elseif m.result=='Loss' then a.losses=a.losses+1 elseif m.result=='Draw' then a.draws=a.draws+1 else a.unknown=a.unknown+1 end
        if m.duration and m.duration>0 then a.duration=a.duration+m.duration; a.durationN=a.durationN+1 end
        for _,k in ipairs(B.metrics) do
            local v=m.me and m.me[k]
            if v~=nil then
                a[k]=a[k]+v; a.counts[k]=a.counts[k]+1
                if not a.best[k] or v>a.best[k].me[k] then a.best[k]=m end
                if m.duration and m.duration>0 then a.durationBy[k]=a.durationBy[k]+m.duration; a.rateTotal[k]=a.rateTotal[k]+v end
            end
        end
    end
    local decided=a.wins+a.losses+a.draws
    a.wr=decided>0 and a.wins/decided or nil
    a.hph=a.durationBy.honor>0 and a.rateTotal.honor*3600/a.durationBy.honor or nil
    return a
end
function B.rank(m,key,teamOnly)
    if not (m.me and m.me[key]~=nil) then return nil end
    if teamOnly and m.side==nil then return nil end
    local n,above,found,nameMatches=0,0,false,0
    for _,r in ipairs(m.roster or {}) do
        if (not teamOnly or r.faction==m.side) and r[key]~=nil then
            n=n+1; if r[key]>m.me[key] then above=above+1 end
            if r==m.me or (m.me.guid and r.guid==m.me.guid) then found=true
            elseif not (r.guid and m.me.guid) and r.name==m.me.name and r.faction==m.me.faction then nameMatches=nameMatches+1 end
        end
    end
    if n==0 or (not found and nameMatches~=1) then return nil end
    return above+1,n
end
function B.filter(source, f, now)
    local out={}; local q=(f.query or ''):lower()
    local cut=f.days and now-f.days*86400 or nil
    for _,m in ipairs(source) do
        if (not f.character or f.character==m.character) and (not cut or m.ended>=cut)
        and (not f.session or m.session==f.session) and (not f.result or m.result==f.result)
        and (q=='' or ((m.map or '')..' '..(m.character or '')..' '..(m.result or '')):lower():find(q,1,true)) then out[#out+1]=m end
    end
    table.sort(out,function(a,b) if a.ended==b.ended then return (a.id or 0)>(b.id or 0) end return a.ended>b.ended end)
    return out
end
function B.groups(matches)
    local buckets,out={},{}
    for _,m in ipairs(matches) do local k=m.map or 'Unknown'; buckets[k]=buckets[k] or {}; table.insert(buckets[k],m) end
    for name,rows in pairs(buckets) do local a=B.aggregate(rows); a.name=name; out[#out+1]=a end
    table.sort(out,function(a,b) if a.n==b.n then return a.name<b.name end return a.n>b.n end)
    return out
end
function B.csv(matches)
    local function cell(v)
        if v==nil then return '' end
        local s=tostring(v); if type(v)=='string' and s:match('^[=+%-@]') then s="'"..s end
        return '"'..s:gsub('"','""')..'"'
    end
    local lines={'date,character,map,result,seconds,killing_blows,honorable_kills,deaths,scoreboard_honor,damage,healing,scoreboard_rows,expected_rows'}
    for _,m in ipairs(matches) do
        local r=m.me or {}; local vals={date('%Y-%m-%d %H:%M:%S',m.ended),m.character,m.map,m.result,m.duration,r.kb,r.hk,r.deaths,r.honor,r.damage,r.healing,#(m.roster or {}),m.expected}
        local line={}; for i=1,13 do line[i]=cell(vals[i]) end; lines[#lines+1]=table.concat(line,',')
    end
    return table.concat(lines,'\n')
end
function B.demo()
    local out={}; local maps={'Warsong Gulch','Arathi Basin','Darkspear Islands','Alterac Valley'}
    local classes={'PRIEST','WARRIOR','MAGE','ROGUE','WARLOCK','PALADIN','DRUID','HUNTER','SHAMAN'}
    local names={'Aster','Bram','Cinder','Dusk','Ember','Fable','Gale','Harrow','Iris','Jade','Kestrel','Lumen','Mirth','Nettle','Onyx','Pike','Quill','Rune','Sable','Thorn'}
    for i=1,18 do
        local m={id=-i,ended=B.now()-i*2400,character='Sample Priest',map=maps[(i-1)%4+1],result=(i%5==0 or i%3==0) and 'Loss' or 'Win',duration=720+i*43,side=1,roster={},expected=20,session='demo'}
        for j=1,20 do
            local r={name=names[j],class=classes[(j-1)%#classes+1],faction=j<=10 and 1 or 0,kb=(i*3+j*5)%17,hk=12+(i+j*2)%39,deaths=(i+j*3)%11,honor=230+(i*j*37)%1600,damage=10000+(i*j*3451)%68000,healing=(i*j*631)%34000,objectives={{name='Objectives (sample)',value=(i+j)%4}}}
            if j==1 then r.name='Sample Priest'; m.me=r end; m.roster[j]=r
        end
        out[#out+1]=m
    end
    return out
end
