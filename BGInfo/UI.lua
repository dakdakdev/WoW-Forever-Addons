local _,B=...
local C={bg={.045,.058,.078},panel={.075,.095,.122},raised={.10,.13,.17},line={.16,.20,.25},text={.91,.94,.96},muted={.57,.64,.72},accent={.40,.84,.78},win={.36,.82,.57},loss={.96,.41,.44},gold={.96,.76,.40}}
local U={page='Overview',period=2,char=1,result=1,query='',offset=1,rosterPage=1,sort='damage',descending=true,demo=false}
local periods={'Session','All time','Last 7 days','Last 30 days','Today'}
local outcomes={'All results','Win','Loss','Draw','Unknown'}
local W,H=1080,700
local function color(fs,c) fs:SetTextColor(c[1],c[2],c[3]) end
local function rect(f,c,a) local t=f:CreateTexture(nil,'BACKGROUND'); t:SetAllPoints(); t:SetColorTexture(c[1],c[2],c[3],a or 1); return t end
local function at(f,p,x,y,w,h) f:SetPoint('TOPLEFT',p,'TOPLEFT',x,-y); if w then f:SetWidth(w) end; if h then f:SetHeight(h) end; return f end
local function panel(p,x,y,w,h,c) local f=CreateFrame('Frame',nil,p); at(f,p,x,y,w,h); rect(f,c or C.panel); return f end
local function label(p,x,y,w,h,s,size,c,justify)
    local f=p:CreateFontString(nil,'OVERLAY'); at(f,p,x,y,w,h); f:SetFont(STANDARD_TEXT_FONT,size or 13,''); f:SetJustifyH(justify or 'LEFT'); f:SetJustifyV('MIDDLE'); f:SetWordWrap(false); color(f,c or C.text); f:SetText(s or ''); return f
end
local function button(p,x,y,w,h,s,fn,active)
    local b=CreateFrame('Button',nil,p); at(b,p,x,y,w,h); local bg=rect(b,active and C.raised or C.panel)
    local l=label(b,6,0,w-12,h,s,13,active and C.accent or C.text,'CENTER'); b.label=l
    b:SetScript('OnEnter',function() bg:SetColorTexture(.15,.21,.26,1) end)
    b:SetScript('OnLeave',function() local v=active and C.raised or C.panel; bg:SetColorTexture(v[1],v[2],v[3],1) end)
    b:SetScript('OnClick',fn); return b
end
local function line(p,x,y,w) return panel(p,x,y,w,1,C.line) end
local function num(v) if v==nil then return '-' end; if v>=1000000 then return ('%.2fm'):format(v/1000000) elseif v>=10000 then return ('%.1fk'):format(v/1000) end; return tostring(math.floor(v+.5)) end
local function pct(v) return v and ('%.1f%%'):format(v*100) or '-' end
local function dur(v) if not v then return '-' end; return ('%d:%02d'):format(math.floor(v/60),math.floor(v%60)) end
local function resColor(s) return s=='Win' and C.win or s=='Loss' and C.loss or s=='Draw' and C.gold or C.muted end
local function rankStr(m,k,team) local a,b=B.rank(m,k,team); return a and ('#%d / %d'):format(a,b) or '-' end
local function tooltip(f,heading,body)
    f:EnableMouse(true); f:SetScript('OnEnter',function(self) GameTooltip:SetOwner(self,'ANCHOR_CURSOR'); GameTooltip:AddLine(heading,1,1,1); GameTooltip:AddLine(body,.72,.8,.86,true); GameTooltip:Show() end); f:SetScript('OnLeave',function() GameTooltip:Hide() end)
end
local function chars()
    if U.demo then return {'All characters','Sample Priest'} end
    local list,seen={'All characters'},{}
    if B.char then list[2]=B.char; seen[B.char]=true end
    for _,m in ipairs(B.db.matches) do if not seen[m.character] then list[#list+1]=m.character; seen[m.character]=true end end
    return list
end
local function data()
    local list=chars(); local d=({[3]=7,[4]=30})[U.period]; local source=U.demo and B.demo() or B.db.matches
    local f={character=list[U.char~=1 and U.char or 0],days=d,session=U.period==1 and (U.demo and 'demo' or B.sessionID) or nil,result=outcomes[U.result~=1 and U.result or 0],query=U.query}
    local matches=B.filter(source,f,B.now())
    if U.period==5 then local today=date('%Y-%m-%d',B.now()); for i=#matches,1,-1 do if date('%Y-%m-%d',matches[i].ended)~=today then table.remove(matches,i) end end end
    return matches
end
local function setPage(p) U.page=p; U.offset=1; B.refresh(true) end
local function selectMatch(m) U.selected=m; U.rosterPage=1; U.team=1; U.page='Detail'; B.refresh(true) end
local function card(p,x,y,w,h,title,value,sub,col)
    local f=panel(p,x,y,w,h); panel(f,0,0,3,h,col or C.accent); label(f,13,8,w-26,17,title,12,C.muted); label(f,13,25,w-26,37,value,27,col or C.text); label(f,13,h-24,w-26,17,sub or '',11,C.muted); return f
end
local function empty(p,heading,sub,y)
    label(p,20,y or 180,844,30,heading,22,C.text,'CENTER'); label(p,20,(y or 180)+34,844,24,sub,13,C.muted,'CENTER')
end
local function header(p,heads,widths,x,y,fn)
    local off=x
    for i,s in ipairs(heads) do
        if fn then local ii=i; button(p,off,y,widths[i]-2,26,s,function() fn(ii) end) else label(p,off+4,y,widths[i]-8,26,s,11,C.muted,i==1 and 'LEFT' or 'CENTER') end
        off=off+widths[i]
    end
end
local function row(p,vals,widths,x,y,h,click,highlight,cols)
    local f=B.uiFrame(click and 'Button' or 'Frame',nil,p); at(f,p,x,y,870-x,h); local bg=rect(f,highlight and C.raised or C.panel)
    if click then f:SetScript('OnClick',click); f:SetScript('OnEnter',function() bg:SetColorTexture(.13,.19,.24,1) end); f:SetScript('OnLeave',function() local c=highlight and C.raised or C.panel; bg:SetColorTexture(c[1],c[2],c[3],1) end) end
    local off=0
    for i,v in ipairs(vals) do label(f,off+5,0,widths[i]-10,h,tostring(v),12,cols and cols[i] or C.text,i==1 and 'LEFT' or 'CENTER'); off=off+widths[i] end
    return f
end
local function pageNav(p,total,per,index,cb,y)
    local max=math.max(1,math.ceil(total/per)); index=math.min(max,math.max(1,index));
    label(p,0,y,420,28,('%d records  /  Page %d of %d'):format(total,index,max),12,C.muted)
    button(p,650,y,100,28,'< Previous',function() cb(math.max(1,index-1)) end)
    button(p,756,y,114,28,'Next >',function() cb(math.min(max,index+1)) end)
    return index
end
local function overview(p,matches)
    local a=B.aggregate(matches); local w=207
    card(p,0,0,w,98,'WIN RATE',pct(a.wr),a.wins..'W  /  '..a.losses..'L  /  '..a.draws..'D',C.accent)
    card(p,221,0,w,98,'MATCHES',tostring(a.n),a.unknown..' unknown result(s)')
    card(p,442,0,w,98,'SCOREBOARD HONOR',a.counts.honor>0 and num(a.honor) or '-',a.hph and num(a.hph)..' / match hour' or 'No rate available',C.gold)
    card(p,663,0,w,98,'KILLING BLOWS',a.counts.kb>0 and num(a.kb) or '-',a.counts.deaths>0 and num(a.deaths)..' deaths recorded' or 'No death data')
    local recent=panel(p,0,111,870,100); label(recent,14,8,840,22,'Recent form',16); local n=math.min(#matches,24)
    if n==0 then label(recent,14,43,840,30,'Your completed battlegrounds will appear here.',13,C.muted) end
    for i=1,n do local m=matches[n-i+1]; local b=button(recent,14+(i-1)*35,41,30,35,m.result=='Win' and 'W' or m.result=='Loss' and 'L' or m.result=='Draw' and 'D' or '?',function() selectMatch(m) end); color(b.label,resColor(m.result)) end
    local left=panel(p,0,224,427,244); local right=panel(p,441,224,429,244)
    label(left,14,10,397,24,'Battleground breakdown',16); label(right,14,10,399,24,'Personal records',16)
    local groups=B.groups(matches)
    for i=1,math.min(4,#groups) do local g=groups[i]; local y=45+(i-1)*45; label(left,14,y,245,19,g.name,13); label(left,268,y,144,19,pct(g.wr)..'  /  '..g.n..' games',12,C.accent,'RIGHT'); panel(left,14,y+24,398,5,C.line); if g.wr and g.wr>0 then panel(left,14,y+24,398*g.wr,5,C.accent) end end
    if #groups==0 then label(left,14,53,397,26,'No map data yet.',13,C.muted) end
    for i,k in ipairs({'damage','healing','kb','honor'}) do local m=a.best[k]; local y=44+(i-1)*45; label(right,14,y,190,19,B.labels[k],12,C.muted); label(right,222,y,191,20,m and num(m.me[k]) or '-',19,C.text,'RIGHT'); if m then local b=button(right,14,y+21,220,19,m.map,function() selectMatch(m) end); color(b.label,C.accent) end end
    label(p,0,478,870,22,'All totals cover recorded matches only. Missing scoreboard values are excluded.',12,C.muted)
    if #matches==0 then button(p,0,508,230,28,'Explore sample dashboard',function() U.demo=true; U.char=1; U.period=2; U.result=1; U.query=''; U.search:SetText(''); B.refresh(true) end) end
end
local function history(p,matches)
    local widths={120,172,64,69,57,57,57,82,95,93}; local heads={'Completed','Battleground','Result','Time','KB','HK','Deaths','Honor','Damage','Healing'}
    header(p,heads,widths,0,0)
    local per=13; local idx=pageNav(p,#matches,per,U.offset,function(i) U.offset=i; B.refresh(true) end,494); U.offset=idx
    for i=1,per do local m=matches[(idx-1)*per+i]; if not m then break end; local r=m.me or {}; row(p,{date('%m/%d  %H:%M',m.ended),m.map,m.result,dur(m.duration),num(r.kb),num(r.hk),num(r.deaths),num(r.honor),num(r.damage),num(r.healing)},widths,0,29+(i-1)*35,32,function() selectMatch(m) end,i%2==0,{[3]=resColor(m.result)}) end
    if #matches==0 then empty(p,'No matches in this view','Change the filters, or finish a battleground.') end
end
local function maps(p,matches)
    local a=B.groups(matches); local widths={210,64,63,63,80,82,103,103,102}; header(p,{'Battleground','Games','Wins','Losses','Win rate','Avg time','Avg damage','Avg healing','Honor / hr'},widths,0,0)
    for i,g in ipairs(a) do if i>13 then break end; row(p,{g.name,g.n,g.wins,g.losses,pct(g.wr),dur(g.durationN>0 and g.duration/g.durationN or nil),num(g.counts.damage>0 and g.damage/g.counts.damage or nil),num(g.counts.healing>0 and g.healing/g.counts.healing or nil),num(g.hph)},widths,0,30+(i-1)*36,33,function() U.query=g.name; U.search:SetText(g.name); setPage('History') end,i%2==0,{[5]=C.accent}) end
    if #a==0 then empty(p,'No map statistics yet','Finish your first match to start tracking map performance.') end
    label(p,0,500,870,26,'Honor/hour is scoreboard honor per recorded match hour, not total weekly honor or queue time.',12,C.muted)
end
local function detail(p,m)
    if not m then setPage('History'); return end
    local r=m.me or {}; button(p,0,0,105,27,'< History',function() setPage('History') end); label(p,118,0,570,27,m.map..'  /  '..m.result..'  /  '..dur(m.duration),19,resColor(m.result)); label(p,680,0,190,27,date('%b %d  %H:%M',m.ended),12,C.muted,'RIGHT')
    local stat={{'DAMAGE','damage'},{'HEALING','healing'},{'KILLING BLOWS','kb'},{'HONOR','honor'}}
    for i,t in ipairs(stat) do local k=t[2]; card(p,(i-1)*221,37,207,83,t[1],num(r[k]),'Team rank '..rankStr(m,k,true),i==4 and C.gold or C.accent) end
    local obj={}; for _,o in ipairs(r.objectives or {}) do obj[#obj+1]=o.name..': '..num(o.value) end
    local text='HK '..num(r.hk)..'  /  Deaths '..num(r.deaths)..'  /  '..(#obj>0 and table.concat(obj,'  |  ') or 'No objective counters available')
    local objLabel=label(p,0,125,870,24,text,12,C.muted); objLabel:SetWordWrap(false)
    local objHover=B.uiFrame('Frame',nil,p); at(objHover,p,0,125,870,24); tooltip(objHover,'Personal objectives',text)
    local roster={}; local filters={'Everyone','My team','Enemy team'}
    for _,v in ipairs(m.roster or {}) do if U.team==1 or (m.side~=nil and v.faction~=nil and ((U.team==2 and v.faction==m.side) or (U.team==3 and v.faction~=m.side))) then roster[#roster+1]=v end end
    local k=U.sort; table.sort(roster,function(a,b) local av,bv=a[k],b[k]; if av==bv then return a.name<b.name end; if av==nil then return false elseif bv==nil then return true end; if U.descending then return av>bv else return av<bv end end)
    for i,s in ipairs(filters) do local ii=i; button(p,(i-1)*106,157,100,27,s,function() U.team=ii; U.rosterPage=1; B.refresh(true) end,U.team==i) end
    label(p,330,157,540,27,'Scoreboard: '..#(m.roster or {})..' / '..(m.expected or '?')..' rows  |  Click a header to sort',12,C.muted,'RIGHT')
    local widths={206,69,64,64,68,83,110,110,96}; local fields={'name','faction','kb','hk','deaths','honor','damage','healing','rankRaw'}; local heads={'Player','Faction','KB','HK','Deaths','Honor','Damage','Healing','Rank (raw)'}
    header(p,heads,widths,0,194,function(i) if U.sort==fields[i] then U.descending=not U.descending else U.sort=fields[i]; U.descending=fields[i]~='name' end; U.rosterPage=1; B.refresh(true) end)
    local per=9; U.rosterPage=pageNav(p,#roster,per,U.rosterPage,function(i) U.rosterPage=i; B.refresh(true) end,494)
    for i=1,per do local v=roster[(U.rosterPage-1)*per+i]; if not v then break end; local cc=RAID_CLASS_COLORS and RAID_CLASS_COLORS[v.class]; local self=(v==m.me or (m.me and v.guid and v.guid==m.me.guid)); local rf=row(p,{v.name..(self and ' (You)' or ''),v.faction==1 and 'Alliance' or v.faction==0 and 'Horde' or '-',num(v.kb),num(v.hk),num(v.deaths),num(v.honor),num(v.damage),num(v.healing),num(v.rankRaw)},widths,0,223+(i-1)*29,26,nil,self or i%2==0,{[1]=cc and {cc.r,cc.g,cc.b} or C.text,[2]=v.faction==1 and {.45,.68,1} or v.faction==0 and C.loss or C.muted})
        local o={}; for _,s in ipairs(v.objectives or {}) do o[#o+1]=s.name..': '..num(s.value) end; tooltip(rf,v.name,#o>0 and table.concat(o,'\n') or 'No objective counters available')
    end
    if #roster==0 then label(p,0,260,870,30,'No readable scoreboard rows were available.',14,C.muted,'CENTER') end
end
local function honor(p,matches)
    local a=B.aggregate(matches); card(p,0,0,280,94,'SCOREBOARD HONOR',a.counts.honor>0 and num(a.honor) or '-',a.counts.honor..' matches with honor',C.gold); card(p,295,0,280,94,'HONOR / MATCH HOUR',num(a.hph),'Excludes queue time',C.accent); card(p,590,0,280,94,'HONORABLE KILLS',a.counts.hk>0 and num(a.hk) or '-',a.counts.hk..' matches with HK')
    label(p,0,108,870,28,'Character honor snapshots',18); label(p,0,138,870,23,'Currency balances and rank progress are separate from scoreboard honor. Missing values stay blank.',12,C.muted)
    local rows={}; local names=chars(); local chosen=U.char~=1 and names[U.char] or nil
    if not U.demo then for name,list in pairs(B.db.honor) do if not chosen or name==chosen then for _,s in ipairs(list) do rows[#rows+1]={char=name,s=s} end end end end
    table.sort(rows,function(a,b) return a.s.t>b.s.t end)
    local widths={130,222,120,120,120,78,80}; header(p,{'Captured','Character','Honor balance','Rank points','Lifetime HK','Rank (raw)','Max rank ID'},widths,0,170)
    local per=9; U.offset=pageNav(p,#rows,per,U.offset,function(i) U.offset=i; B.refresh(true) end,494)
    for i=1,per do local v=rows[(U.offset-1)*per+i]; if not v then break end; local s=v.s; row(p,{date('%m/%d  %H:%M',s.t),v.char,num(s.balance),num(s.rp),num(s.lifetime),num(s.rank),num(s.maxRank)},widths,0,198+(i-1)*31,28,nil,i%2==0) end
    if #rows==0 then label(p,0,230,870,32,'No honor snapshots available yet.',15,C.muted,'CENTER') end
end
local function copyWindow(text,title)
    if not U.export then
        local f=CreateFrame('Frame','BGInfoExportFrame',UIParent); f:SetSize(740,430); f:SetPoint('CENTER'); f:SetFrameStrata('DIALOG'); f:SetClampedToScreen(true); rect(f,C.bg); label(f,15,8,680,28,'Copy data with Ctrl+C',18); button(f,682,8,43,28,'X',function() f:Hide() end); local scroll=CreateFrame('ScrollFrame',nil,f,'UIPanelScrollFrameTemplate'); at(scroll,f,15,44,680,365); local edit=CreateFrame('EditBox',nil,scroll); edit:SetMultiLine(true); edit:SetAutoFocus(false); edit:SetFontObject(ChatFontNormal); edit:SetWidth(675); edit:SetHeight(365); edit:SetScript('OnEscapePressed',function() f:Hide() end); edit:SetScript('OnTextChanged',function(self) local _,n=self:GetText():gsub('\n',''); self:SetHeight(math.max(365,(n+2)*16)) end); scroll:SetScrollChild(edit); f.edit=edit; U.export=f; table.insert(UISpecialFrames,'BGInfoExportFrame')
    end
    U.export:Show(); U.export.edit:SetText(text); U.export.edit:SetFocus(); U.export.edit:HighlightText()
end
local function settings(p,matches)
    label(p,0,0,870,30,'Preferences & tools',22); label(p,0,34,870,22,'History is stored locally in SavedVariables and never sent to other players.',13,C.muted)
    button(p,0,72,235,34,'Post-match chat recap: '..(B.db.settings.summary and 'ON' or 'OFF'),function() B.db.settings.summary=not B.db.settings.summary; B.refresh(true) end)
    button(p,250,72,210,34,'Minimap button: '..(B.db.settings.minimap and 'ON' or 'OFF'),function() B.db.settings.minimap=not B.db.settings.minimap; if U.mini then U.mini:SetShown(B.db.settings.minimap) end; B.refresh(true) end)
    button(p,0,120,235,34,'Export filtered history (CSV)',function() copyWindow(B.csv(matches)) end)
    button(p,250,120,210,34,'Copy diagnostics',function() copyWindow(B.diagnostics()) end)
    button(p,0,168,235,34,U.demo and 'Return to real history' or 'Preview sample data',function() U.demo=not U.demo; U.char=1; U.period=2; U.result=1; U.query=''; U.search:SetText(''); setPage('Overview') end)
    button(p,250,168,210,34,'Recover open scoreboard',function() B.recover() end)
    if B.timers then
        label(p,488,72,382,25,'Battleground timers',17,C.gold)
        button(p,488,105,222,32,'Auto-show: '..(B.db.settings.timerEnabled~=false and 'ON' or 'OFF'),function() B.timers.command(B.db.settings.timerEnabled~=false and 'off' or 'on') end)
        button(p,720,105,150,32,B.db.settings.timerLocked and 'Unlock window' or 'Lock window',function() B.timers.command(B.db.settings.timerLocked and 'unlock' or 'lock') end)
        button(p,488,146,222,32,'Show timers in this BG',function() B.timers.command('show') end)
        button(p,720,146,150,32,'Reset position',function() B.timers.command('reset') end)
        label(p,488,184,382,20,'Shift-click a timer to share it with your team.',12,C.muted)
    end
    label(p,0,220,870,26,'Commands',17); for i,s in ipairs({'/bginfo  -  Toggle the window','/bginfo demo  -  Toggle isolated sample data','/bginfo debug  -  Copy client / recorder diagnostics','/bginfo recover  -  Retry a completed match scoreboard','/bginfo export  -  Copy filtered history as CSV','/bgtimers  -  Toggle objective timers in your current BG'}) do label(p,0,252+(i-1)*27,870,23,s,13,C.muted) end
    local _,_,_,toc=B.call(GetBuildInfo)
    label(p,0,426,870,28,'Build '..B.version..'  /  Forever interface '..tostring(B.num(toc) or '?')..'  /  '..#B.db.matches..' saved matches',13,C.accent)
end
function B.diagnostics()
    local v,build,_,toc=GetBuildInfo(); local lines={'BG Info '..B.version,'Client: '..tostring(v)..' build '..tostring(build)..' interface '..tostring(toc),'Saved matches: '..#B.db.matches,'Character: '..(B.char or 'unavailable'),'API C_PvP.GetScoreInfo: '..type(C_PvP and C_PvP.GetScoreInfo),'API C_PvP.GetActiveMatchState: '..type(C_PvP and C_PvP.GetActiveMatchState),'API GetPVPLifetimeStats: '..type(GetPVPLifetimeStats)..' / UnitHonorLevel: '..type(UnitHonorLevel),'API GetNumBattlefieldScores: '..type(GetNumBattlefieldScores),'--- Recent recorder events ---'}
    for _,s in ipairs(B.db.log) do lines[#lines+1]=s end; if B.timers then lines[#lines+1]=B.timers.diagnostics() end; return table.concat(lines,'\n')
end
-- Pool dynamic region by reusing complete screen layouts on each refresh rather than creating permanent hidden frames.
-- WoW frames cannot be destroyed: recycle all generated widgets by type on refresh.
local rawCreate=CreateFrame
local pools={}; local active={}; local drawing=false
local function acquire(kind,parent)
    local pool=pools[kind] or {}; pools[kind]=pool; local f=table.remove(pool)
    if f then f:SetParent(parent); f:SetFrameLevel(parent:GetFrameLevel()+1); f:ClearAllPoints(); f:Show() else f=rawCreate(kind,nil,parent) end
    active[#active+1]={f=f,kind=kind}; f._biTextures=f._biTextures or {}; f._biFonts=f._biFonts or {}; f._biT=0; f._biF=0; return f
end
-- Wrap the builders so repeated filtering reuses frames, font strings and textures.
local function release()
    GameTooltip:Hide()
    for i=#active,1,-1 do local t=active[i]; local f=t.f; f:Hide(); f:ClearAllPoints(); f:SetScript('OnEnter',nil); f:SetScript('OnLeave',nil); if t.kind=='Button' then f:SetScript('OnClick',nil) end; f:EnableMouse(t.kind=='Button'); for _,r in ipairs(f._biTextures or {}) do r:Hide() end; for _,r in ipairs(f._biFonts or {}) do r:Hide() end; pools[t.kind][#pools[t.kind]+1]=f end
    active={}
    if U.body then for _,r in ipairs(U.body._biTextures or {}) do r:Hide() end; for _,r in ipairs(U.body._biFonts or {}) do r:Hide() end; U.body._biT=0; U.body._biF=0 end
end
-- Rebind helper functions with pooled equivalents. Keep export and root creation outside the pool.
local function region(p,key,create)
    local arr=p[key] or {}; p[key]=arr; local ix=key=='_biFonts' and '_biF' or '_biT'; p[ix]=(p[ix] or 0)+1; local r=arr[p[ix]]; if not r then r=create(); arr[p[ix]]=r end; r:ClearAllPoints(); r:Show(); return r
end
rect=function(f,c,a) local t=region(f,'_biTextures',function() return f:CreateTexture(nil,'BACKGROUND') end); t:SetAllPoints(); t:SetColorTexture(c[1],c[2],c[3],a or 1); return t end
label=function(p,x,y,w,h,s,size,c,justify) local f=region(p,'_biFonts',function() return p:CreateFontString(nil,'OVERLAY') end); at(f,p,x,y,w,h); f:SetFont(STANDARD_TEXT_FONT,size or 13,''); f:SetJustifyH(justify or 'LEFT'); f:SetJustifyV('MIDDLE'); f:SetWordWrap(false); color(f,c or C.text); f:SetText(s or ''); return f end
panel=function(p,x,y,w,h,c) local f=drawing and acquire('Frame',p) or rawCreate('Frame',nil,p); at(f,p,x,y,w,h); rect(f,c or C.panel); return f end
button=function(p,x,y,w,h,s,fn,activeFlag) local b=drawing and acquire('Button',p) or rawCreate('Button',nil,p); at(b,p,x,y,w,h); local bg=rect(b,activeFlag and C.raised or C.panel); local l=label(b,6,0,w-12,h,s,13,activeFlag and C.accent or C.text,'CENTER'); b.label=l; b:SetScript('OnEnter',function() bg:SetColorTexture(.15,.21,.26,1) end); b:SetScript('OnLeave',function() local v=activeFlag and C.raised or C.panel; bg:SetColorTexture(v[1],v[2],v[3],1) end); b:SetScript('OnClick',fn); return b end
-- Rows and objective hover frames use the same pools; local factory is used only during drawing.
local function dynamicFrame(kind,name,parent,template) if drawing and not name and not template then return acquire(kind,parent) end; return rawCreate(kind,name,parent,template) end
-- Lua lexical binding for CreateFrame was declared at file scope below via environment-free replacement in row/detail.
B.uiFrame=dynamicFrame
function B.refresh(force)
    if not U.root or not U.root:IsShown() then return end
    if U.rendering then return end; U.rendering=true
    release(); local matches=data(); local list=chars(); U.char=math.min(U.char,#list); U.characterButton.label:SetText(list[U.char] or 'All characters'); U.periodButton.label:SetText(periods[U.period]); U.resultButton.label:SetText(outcomes[U.result]); U.badge:SetText(U.demo and 'SAMPLE DATA  /  NOT SAVED' or 'FOREVER  /  LOCAL HISTORY'); color(U.badge,U.demo and C.gold or C.accent)
    for name,b in pairs(U.nav) do color(b.label,(U.page==name or U.page=='Detail' and name=='History') and C.accent or C.muted) end
    U.heading:SetText(U.page=='Detail' and 'Match report' or U.page); U.count:SetText(#matches..' matching record(s)')
    drawing=true
    local ok,err=pcall(function() if U.page=='Overview' then overview(U.body,matches) elseif U.page=='History' then history(U.body,matches) elseif U.page=='Maps' then maps(U.body,matches) elseif U.page=='Honor' then honor(U.body,matches) elseif U.page=='Detail' then detail(U.body,U.selected) else settings(U.body,matches) end end)
    drawing=false; U.rendering=false
    if not ok then B.log('UI: '..tostring(err)); B.say('UI error: '..tostring(err)) end
end
local function toggle() if U.root:IsShown() then U.root:Hide() else U.root:Show(); B.refresh(true) end end
function B.setup()
    if U.root then return end
    local f=rawCreate('Frame','BGInfoMainFrame',UIParent); U.root=f; f:SetSize(W,H); f:SetPoint('CENTER'); f:SetFrameStrata('HIGH'); f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true); rect(f,C.bg); panel(f,0,0,W,3,C.accent); f:SetScale(math.min(1,(UIParent:GetWidth()-20)/W,(UIParent:GetHeight()-20)/H))
    local drag=panel(f,0,3,W,59,C.bg); drag:EnableMouse(true); drag:RegisterForDrag('LeftButton'); drag:SetScript('OnDragStart',function() f:StartMoving() end); drag:SetScript('OnDragStop',function() f:StopMovingOrSizing() end)
    label(drag,20,5,500,34,'BG INFO',28,C.text); U.badge=label(drag,22,36,600,17,'FOREVER  /  LOCAL HISTORY',11,C.accent); label(drag,680,13,340,28,'BATTLEGROUND HISTORIAN',13,C.muted,'RIGHT'); local close=button(f,1034,16,32,30,'X',function() f:Hide() end); close:SetFrameLevel(drag:GetFrameLevel()+2)
    line(f,0,63,W); panel(f,0,64,177,636,C.panel); label(f,20,85,140,18,'ANALYTICS',11,C.muted); U.nav={}
    for i,name in ipairs({'Overview','History','Maps','Honor','Settings'}) do local s=name; U.nav[s]=button(f,14,111+(i-1)*46,149,39,s,function() setPage(s) end) end
    label(f,20,630,140,19,'BG INFO  /  '..B.version,11,C.muted); label(f,20,650,140,19,'/bginfo',12,C.accent)
    U.heading=label(f,193,72,410,35,'Overview',23,C.text); U.count=label(f,720,77,343,28,'',12,C.muted,'RIGHT')
    U.characterButton=button(f,193,115,215,31,'All characters',function() local a=chars(); U.char=U.char%#a+1; U.offset=1; B.refresh(true) end)
    U.periodButton=button(f,417,115,145,31,'All time',function() U.period=U.period%#periods+1; U.offset=1; B.refresh(true) end)
    U.resultButton=button(f,571,115,132,31,'All results',function() U.result=U.result%#outcomes+1; U.offset=1; B.refresh(true) end)
    local sb=panel(f,712,115,351,31,C.panel); local edit=rawCreate('EditBox',nil,sb); at(edit,sb,8,2,335,27); edit:SetFontObject(ChatFontNormal); edit:SetAutoFocus(false); edit:SetTextInsets(2,2,0,0); edit:SetMaxLetters(100); edit:SetScript('OnEscapePressed',function(self) self:ClearFocus() end); edit:SetScript('OnEnterPressed',function(self) self:ClearFocus() end)
    local hint=label(sb,10,0,335,31,'Search map, character, result...',12,C.muted); edit:SetScript('OnTextChanged',function(self) local text=self:GetText(); hint:SetShown(text==''); U.query=text; U.offset=1; B.refresh(true) end); U.search=edit
    U.body=rawCreate('Frame',nil,f); at(U.body,f,193,160,870,530)
    table.insert(UISpecialFrames,'BGInfoMainFrame'); f:Hide()
    if Minimap then
        local b=rawCreate('Button','BGInfoMinimapButton',Minimap)
        U.mini=b; b:SetSize(31,31); b:SetFrameStrata('MEDIUM'); b:SetFrameLevel(Minimap:GetFrameLevel()+8)
        -- The stock tracking border has its circular artwork in the upper-left
        -- of a larger transparent texture. Align all layers to the same origin.
        local bg=b:CreateTexture(nil,'BACKGROUND')
        bg:SetSize(20,20); bg:SetPoint('TOPLEFT',b,'TOPLEFT',7,-5)
        bg:SetTexture('Interface\\Minimap\\UI-Minimap-Background')
        local icon=b:CreateTexture(nil,'ARTWORK')
        icon:SetSize(20,20); icon:SetPoint('TOPLEFT',b,'TOPLEFT',7,-5)
        icon:SetTexture('Interface\\Icons\\INV_BannerPVP_02'); icon:SetTexCoord(.05,.95,.05,.95)
        local ring=b:CreateTexture(nil,'OVERLAY')
        ring:SetSize(53,53); ring:SetPoint('TOPLEFT',b,'TOPLEFT',0,0)
        ring:SetTexture('Interface\\Minimap\\MiniMap-TrackingBorder')
        b:SetHighlightTexture('Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight')
        b:RegisterForClicks('LeftButtonUp','RightButtonUp'); b:RegisterForDrag('LeftButton')
        local function pos()
            local angle=tonumber(B.db.settings.angle) or 225
            local r=math.rad(angle)
            local rx,ry=Minimap:GetWidth()/2+5,Minimap:GetHeight()/2+5
            b:ClearAllPoints(); b:SetPoint('CENTER',Minimap,'CENTER',math.cos(r)*rx,math.sin(r)*ry)
        end
        pos(); Minimap:HookScript('OnSizeChanged',pos); b:HookScript('OnShow',pos)
        b:SetScript('OnDragStart',function(self)
            GameTooltip:Hide(); self:LockHighlight()
            self:SetScript('OnUpdate',function()
                local x,y=GetCursorPosition(); local scale=Minimap:GetEffectiveScale(); local mx,my=Minimap:GetCenter()
                if not mx or not my or not scale or scale<=0 then return end
                x,y=x/scale-mx,y/scale-my
                if x==0 and y==0 then return end
                local angle
                if math.atan2 then angle=math.atan2(y,x)
                elseif x==0 then angle=y>0 and math.pi/2 or -math.pi/2
                else angle=math.atan(y/x); if x<0 then angle=angle+math.pi end end
                B.db.settings.angle=math.deg(angle)%360; pos()
            end)
        end)
        local function stopDrag(self) self:SetScript('OnUpdate',nil); self:UnlockHighlight() end
        b:SetScript('OnDragStop',stopDrag); b:HookScript('OnHide',stopDrag)
        b:SetScript('OnClick',function(_,key) if key=='RightButton' then U.page='Settings'; f:Show(); B.refresh(true) else toggle() end end); tooltip(b,'BG Info','Left-click: open historian\nRight-click: settings\nDrag: move around minimap'); b:SetShown(B.db.settings.minimap)
    end
    SLASH_BGINFO1='/bginfo'; SLASH_BGINFO2='/bgi'; SlashCmdList.BGINFO=function(msg) msg=(msg or ''):lower():match('^%s*(.-)%s*$'); if B.timers and (msg=='timers' or msg:match('^timers%s+')) then B.timers.command(msg:sub(7)); return end; if msg=='demo' then U.demo=not U.demo; U.char=1; U.period=2; U.result=1; U.query=''; U.search:SetText(''); U.page='Overview'; f:Show(); B.refresh(true) elseif msg=='debug' then copyWindow(B.diagnostics()) elseif msg=='export' then copyWindow(B.csv(data())) elseif msg=='recover' then B.recover() else toggle() end end
end
