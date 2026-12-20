local _,addon=...

-- Keep the dungeon ledger outside shared profiles. Only the current segment
-- needs an inventory snapshot. Closed receipts contain totals and timestamps.
local limit=10
local transfers={BANKFRAME_OPENED='bank',MAIL_SHOW='mail',TRADE_SHOW='trade',AUCTION_HOUSE_SHOW='auction house'}
local events={'PLAYER_ENTERING_WORLD','PLAYER_LEAVING_WORLD','PLAYER_LOGOUT'}
for event in pairs(transfers) do events[#events+1]=event end

local function plain(v)
 return not (issecretvalue and issecretvalue(v))
end

local function dungeon()
 local name,kind,_,_,_,_,_,id=GetInstanceInfo()
 if not plain(kind) or kind~='party' or not plain(name) or type(name)~='string' or name=='' then return end
 return plain(id) and type(id)=='number' and id>0 and tostring(id) or name,name
end

local function ledger()
 local guid=UnitGUID('player')
 if not plain(guid) or type(guid)~='string' or guid=='' then return end
 local db=DakUnitFramesDB
 if type(db.dungeonReceipts)~='table' then db.dungeonReceipts={} end
 local data=db.dungeonReceipts[guid]
 if type(data)~='table' or type(data.recent)~='table' then
  data={recent={}}
  db.dungeonReceipts[guid]=data
 end
 return data
end

local function elapsed(seconds)
 return ('%d:%02d:%02d'):format(math.floor(seconds/3600),math.floor(seconds/60)%60,seconds%60)
end

function addon.CreateDungeonReceipts(parent,button,scan,delta,formatCoin)
 local driver=CreateFrame('Frame')
 local data,zone,title,dialog
 local selected=0
 local waiting,unavailable=false,false
 local api={}

 local function label(owner,size,gold)
  local template=gold and 'GameFontNormal' or 'GameFontHighlight'
  local text=addon.NewUIFontString and addon.NewUIFontString(owner,'OVERLAY',template,size)
   or owner:CreateFontString(nil,'OVERLAY',template)
  text:SetJustifyH('LEFT')
  return text
 end

 local function control(owner,width,caption,x,y,click)
  local b=CreateFrame('Button',nil,owner,'UIPanelButtonTemplate')
  b:SetSize(width,22)
  b:SetPoint('TOPLEFT',x,y)
  b:SetText(caption)
  if addon.SetUIFont and b.GetFontString then addon.SetUIFont(b:GetFontString(),12) end
  b:SetScript('OnClick',click)
  return b
 end

 local function totals(run)
  local s=run.segment
  local seconds=run.seconds
  if s then seconds=seconds+math.max(0,GetServerTime()-s.start) end
  return seconds,run.cash+(s and s.cash or 0),run.vendor+(s and s.vendor or 0)
 end

 local function render()
  local active=data and data.current
  local status=waiting and 'Waiting' or active and (active.segment and 'Live' or 'Paused') or 'Recent'
  button:SetText('Dungeon runs  ·  '..status)
  if not dialog or not dialog:IsShown() then return end
  local recent=data and data.recent or {}
  local first=active and 0 or 1
  selected=math.max(first,math.min(selected,#recent))
  local run=selected==0 and active or recent[selected]
  local live=active and active.segment
  local current=run and run==active
  dialog.newer:SetEnabled(selected>first)
  dialog.older:SetEnabled(selected<#recent)
  dialog.page:SetText(current and status or run and ('Saved %d / %d'):format(selected,#recent) or 'No saved runs')
  dialog.toggle:SetText(live and 'Pause' or active and 'Resume' or 'Start')
  dialog.toggle:SetEnabled(current and (live~=nil or zone==active.id) or not active and zone~=nil)
  dialog.finish:SetEnabled(current==true)
  dialog.name:SetText(run and run.name or title or 'Enter a five-player dungeon')
  local values={'—','—','—','—','—'}
  local notes={}
  if run then
   local seconds,cash,vendor=totals(run)
   local partial=run.partial or run.segment and (run.segment.partial or unavailable)
   local prefix=partial and '≈ ' or ''
   values={elapsed(seconds),formatCoin(cash),prefix..formatCoin(vendor),prefix..formatCoin(cash+vendor),
    seconds>=5 and prefix..formatCoin((cash+vendor)*3600/seconds) or '—'}
   if partial then notes[#notes+1]='Incomplete bag or price data.' end
   if run.transfer then notes[#notes+1]='Check transfers. Opened '..run.transfer..'.' end
   if run.recovered then notes[#notes+1]='Resumed from the last saved sample.' end
  end
  if current and not live and not waiting then notes[#notes+1]='Return to this dungeon to resume, or finish the run.' end
  if waiting and (current or not active) then notes[#notes+1]='Waiting for readable bags and coin.' end
  for i,text in ipairs(dialog.values) do text:SetText(values[i]) end
  dialog.note:SetText(#notes>0 and table.concat(notes,' ') or 'Net includes cash and the vendor value change in carried bags. Equipping, consuming or moving items can change it.')
  dialog.when:SetText(run and date('%b %d  %H:%M',run.started) or '')
 end

 local function pause(manual,recovering)
  waiting=false
  local run=data and data.current
  if not run then return end
  local s=run.segment
  if s then
   -- A disconnected client may never send logout. Never bill offline time.
   local stop=recovering and s.last or GetServerTime()
   run.seconds=run.seconds+math.max(0,stop-s.start)
   run.cash,run.vendor=run.cash+s.cash,run.vendor+s.vendor
   run.partial=run.partial or s.partial or unavailable
   run.recovered=run.recovered or recovering
   run.segment=nil
  end
  if manual then run.manual=true end
 end

 local function finish()
  pause()
  if not (data and data.current) then return end
  data.current.finished=GetServerTime()
  table.insert(data.recent,1,data.current)
  data.recent[limit+1]=nil
  data.current=nil
  selected=1
 end

 function api.Sample(stock,cash,quote)
  if not data then return end
  local run=data.current
  if not waiting and not (run and run.segment) then return end
  unavailable=not stock or cash==nil
  if unavailable then render(); return end
  local now=GetServerTime()
  if waiting then
   if not run then
    run={name=title,id=zone,started=now,cash=0,vendor=0,seconds=0}
    data.current=run
   end
   run.manual=nil
   run.segment={stock=stock,opening=cash,start=now}
   waiting=false
   selected=0
  end
  local s=run.segment
  local sample=delta(s.stock,stock,cash-s.opening,quote)
  s.last,s.cash,s.vendor,s.partial=now,cash-s.opening,sample.vendor,sample.vendorIncomplete
  render()
 end

 local function enter()
  local current=ledger()
  if data~=current then
   data=current
   if not data then return end
   pause(false,true)
  end
  zone,title=dungeon()
  if data.stopped~=zone then data.stopped=nil end
  local run=data.current
  if run and run.id~=zone then
   pause()
   if zone then finish();run=nil end
  end
  waiting=zone~=nil and data.stopped~=zone and not (run and (run.manual or run.segment))
  if waiting then scan() end
  render()
 end

 driver:SetScript('OnEvent',function(_,event)
  if event=='PLAYER_ENTERING_WORLD' then enter();return end
  local run=data and data.current
  if transfers[event] then
   if run and run.segment then run.transfer=transfers[event];render() end
   return
  end
  if run and run.segment then scan() end
  pause()
  zone,title=nil,nil
  render()
 end)

 local function createDialog()
  local f=CreateFrame('Frame','DakUIDungeonRuns',parent,'BackdropTemplate')
  f:SetSize(342,341)
  f:SetPoint('CENTER',UIParent,'CENTER')
  f:SetFrameStrata('DIALOG')
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag('LeftButton')
  f:SetScript('OnDragStart',function(self) self:StartMoving() end)
  f:SetScript('OnDragStop',function(self) self:StopMovingOrSizing() end)
  local white='Interface\\Buttons\\WHITE8X8'
  f:SetBackdrop({bgFile=white,edgeFile=white,edgeSize=1})
  f:SetBackdropColor(.067,.094,.133,.99)
  f:SetBackdropBorderColor(.43,.54,.65,1)
  local heading=label(f,16,true)
  heading:SetPoint('TOPLEFT',15,-14)
  heading:SetText('Dungeon runs')
  control(f,58,'Close',270,-9,function() f:Hide() end)
  f.newer=control(f,68,'Newer',14,-42,function() selected=selected-1;render() end)
  f.older=control(f,68,'Older',260,-42,function() selected=selected+1;render() end)
  f.page=label(f,12)
  f.page:SetPoint('TOP',0,-47)
  f.name=label(f,14,true)
  f.name:SetPoint('TOPLEFT',15,-77)
  f.name:SetWidth(201)
  f.name:SetWordWrap(false)
  f.when=label(f,12)
  f.when:SetPoint('TOPRIGHT',-15,-78)
  f.values={}
  for i,name in ipairs({'Time in run','Cash change','Bag vendor change','Net','Net per hour'}) do
   local text=label(f,13,i==4)
   text:SetPoint('TOPLEFT',15,-82-i*22)
   text:SetText(name)
   local value=label(f,13,i==4)
   value:SetPoint('TOPRIGHT',-15,-82-i*22)
   f.values[i]=value
  end
  f.note=label(f,12)
  f.note:SetPoint('TOPLEFT',15,-220)
  f.note:SetWidth(312)
  f.note:SetWordWrap(true)
  f.toggle=control(f,146,'Start',15,-283,function()
   if not data then return end
   local run=data.current
   if run and run.segment then scan();pause(true)
   elseif zone and (not run or run.id==zone) then
    data.stopped=nil
    waiting=true
    scan()
   end
   render()
  end)
  f.finish=control(f,146,'Finish',181,-283,function()
   if not (data and data.current) then return end
   if data.current.segment then scan() end
   data.stopped=zone
   finish()
   render()
  end)
  local hint=label(f,11)
  hint:SetPoint('BOTTOMLEFT',15,12)
  hint:SetText('Finish before resetting the same dungeon.')
  f:SetScript('OnShow',render)
  f:Hide()
  return f
 end
 button:SetScript('OnClick',function()
  if not dialog then dialog=createDialog() end
  dialog:SetShown(not dialog:IsShown())
  render()
 end)

 function api.Enable(enabled)
  if api.enabled==enabled then return end
  api.enabled=enabled
  if enabled then
   for _,event in ipairs(events) do driver:RegisterEvent(event) end
   enter()
  else
   driver:UnregisterAllEvents()
   pause()
   if dialog then dialog:Hide() end
   data,zone,title=nil,nil,nil
  end
 end
 function api.Refresh() if dialog and dialog:IsVisible() then render() end end
 function api.Close() if dialog then dialog:Hide() end end
 return api
end
