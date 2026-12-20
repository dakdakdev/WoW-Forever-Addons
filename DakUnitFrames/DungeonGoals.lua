local _,addon=...
local white='Interface\\Buttons\\WHITE8X8'
local types={'Upgrade','Attunement','Class set'}
local function setLabel()
 if UnitClass then
  local _,class=UnitClass('player')
  if not (issecretvalue and issecretvalue(class)) and class=='PRIEST' then return 'Virtuous' end
 end
 return 'Class set'
end
-- These are optional planning prompts, never inferred quest progress or loot tables.
local starters={
 ['Blackrock Depths']={{2,'Check your current attunement objective before leaving.'},{1,'Compare the weapon drops with your equipped setup.'}},
 ['Lower Blackrock Spire']={{1,'Agree on a boss route for missing upgrades.'},{3,'Check missing class set pieces before the run.'}},
 ['Upper Blackrock Spire']={{2,'Check the remaining steps in your Onyxia attunement.'},{3,'Check which pieces you need for your set upgrade.'}},
 ['Scholomance']={{1,'Compare shoulder and trinket drops with equipped gear.'},{3,'Check your set before rolling on a piece.'}},
 ['Stratholme (Live)']={{1,'Compare cloak drops with your equipped cloak.'},{3,'Bring any items needed for the current set quest.'}},
 ['Stratholme (Undead)']={{3,'Check whether the current set step needs a timed run.'},{1,'Compare boot drops with your equipped boots.'}},
}
local routes={
 ['Stratholme']={'Stratholme (Live)','Stratholme (Undead)'},
 ['Blackrock Spire']={'Lower Blackrock Spire','Upper Blackrock Spire'},
}
local aliases={
 ['strat live']='Stratholme (Live)',['stratholme live']='Stratholme (Live)',
 ['strat ud']='Stratholme (Undead)',['stratholme undead']='Stratholme (Undead)',
 brd='Blackrock Depths',lbrs='Lower Blackrock Spire',ubrs='Upper Blackrock Spire',scholo='Scholomance',
}
local panel,editor,handles,preview
local page=1
local pageSize=4
local draw,editList

local validated
local function data()
 if type(DakDungeonGoalsDB)~='table' then DakDungeonGoalsDB={} end
 local db=DakDungeonGoalsDB
 if type(db.lists)~='table' then db.lists={} end
 if type(db.routes)~='table' then db.routes={} end
 if validated~=db.lists then
  -- Keep usable goals if a saved row is malformed.
  if type(db.last)~='string' then db.last=nil end
  for name,list in pairs(db.lists) do
   if type(name)~='string' or type(list)~='table' then
    db.lists[name]=nil
   else
    local kept={}
    for _,goal in ipairs(list) do
     if type(goal)=='table' and type(goal.text)=='string' and goal.text~='' then
      if not types[goal.kind] then goal.kind=1 end
      kept[#kept+1]=goal
     end
    end
    db.lists[name]=kept
   end
  end
  validated=db.lists
 end
 types[3]=setLabel()
 return db
end

local function clean(text)
 if (issecretvalue and issecretvalue(text)) or type(text)~='string' then return '' end
 -- Keep pasted item names as plain text, including when copied from a chat link.
 return (text:gsub('|H.-|h(.-)|h','%1'):gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')
  :gsub('|',''):gsub('%s+',' '):match('^%s*(.-)%s*$'))
end

local function canonical(name)
 local key=name:lower()
 if aliases[key] then return aliases[key] end
 for title in pairs(routes) do if title:lower()==key then return title end end
 for title in pairs(starters) do if title:lower()==key then return title end end
 for title in pairs(data().lists) do if title:lower()==key then return title end end
 return name
end

local function selection(name)
 local pair=routes[name]
 if not pair then return name end
 return data().routes[name]==pair[2] and pair[2] or pair[1]
end

local function instance()
 local name,kind=GetInstanceInfo()
 if (issecretvalue and issecretvalue(kind)) or kind~='party' then return end
 name=clean(name)
 if name~='' then return canonical(name) end
end

local function saveRoute(name)
 for shared,pair in pairs(routes) do
  if name==pair[1] or name==pair[2] then data().routes[shared]=name end
 end
end

local function newFrame(name,strata)
 local f=CreateFrame('Frame',name,UIParent,'BackdropTemplate')
 f:Hide()
 f:SetFrameStrata(strata)
 f:SetClampedToScreen(true)
 f:SetBackdrop({bgFile=white,edgeFile=white,edgeSize=1})
 f:SetBackdropColor(.067,.094,.133,.96)
 f:SetBackdropBorderColor(.43,.54,.65,.95)
 return f
end

local function label(parent,x,y,w,height,gold)
 local fs=addon.NewUIFontString(parent,'OVERLAY',gold and 'GameFontNormal' or 'GameFontHighlight',12)
 fs:SetPoint('TOPLEFT',x,-y)
 fs:SetSize(w,height)
 fs:SetJustifyH('LEFT')
 if height>23 then fs:SetJustifyV('TOP') end
 fs:SetWordWrap(height>23)
 if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(true) end
 return fs
end

local function button(parent,x,y,w,caption,click)
 local b=CreateFrame('Button',nil,parent,'UIPanelButtonTemplate')
 b:SetSize(w,22)
 b:SetPoint('TOPLEFT',x,-y)
 b:SetText(caption)
 addon.SetUIFont(b:GetFontString(),11)
 b:SetScript('OnClick',click)
 return b
end

local function field(parent,x,y,w,limit)
 local f=CreateFrame('EditBox',nil,parent,'InputBoxTemplate')
 f:SetPoint('TOPLEFT',x,-y)
 f:SetSize(w,24)
 f:SetMaxLetters(limit)
 f:SetAutoFocus(false)
 f:SetScript('OnEscapePressed',function(self) self:ClearFocus() end)
 return f
end

local function position()
 local p=DakUnitFramesDB.dungeonGoalsLayout or {}
 panel:ClearAllPoints()
 panel:SetPoint('TOPLEFT',UIParent,'CENTER',p.x or UIParent:GetWidth()*.17,p.y or 100)
end

local function pageCount(list)
 return math.max(1,math.ceil(#list/pageSize))
end

local function progress(list)
 local done=0
 for _,goal in ipairs(list) do if goal.done then done=done+1 end end
 return done..'/'..#list
end

local function goalText(goal)
 return (goal.done and '|cff90d5a0Done|r  ' or '')..'|cffffd566'..types[goal.kind]..'|r  '..goal.text
end

local function createPanel()
 panel=newFrame('DakUIDungeonGoals','LOW')
 panel.title=label(panel,10,4,193,22,true)
 panel.route=button(panel,204,4,61,'Route',function()
  local zone=instance()
  local pair=routes[zone]
  if not pair then return end
  saveRoute(selection(zone)==pair[1] and pair[2] or pair[1])
  draw()
 end)
 panel.edit=button(panel,268,4,48,'Edit',function() addon.OpenDungeonGoals() end)
 panel.info=label(panel,10,29,200,22)
 panel.prev=button(panel,219,29,45,'Prev',function() page=page-1;draw() end)
 panel.next=button(panel,268,29,48,'Next',function() page=page+1;draw() end)
 panel.rows={}
 for i=1,pageSize do
  local row=CreateFrame('CheckButton',nil,panel,'UICheckButtonTemplate')
  row:SetSize(23,23)
  row:SetPoint('TOPLEFT',8,-55-(i-1)*45)
  row.caption=label(row,28,4,278,41)
  row:SetScript('OnClick',function(self)
   if preview or not self.goal then return end
   self.goal.done=not self.goal.done
   draw()
   if editor and editor:IsShown() then editor.refresh() end
  end)
  panel.rows[i]=row
 end
 panel:SetScript('OnEvent',function() draw() end)
 position()
 addon.BindLayoutLayer('dungeonGoals',panel)
end

draw=function()
 if not panel then return end
 local zone=instance()
 if not preview and (not zone or not addon.OptionValue('dungeonGoals')) then panel:Hide();return end
 local title=selection(zone or 'Blackrock Depths')
 if panel.current~=title then page=1;panel.current=title end
 local list=data().lists[title] or {}
 if preview and #list==0 then list={{kind=1,text='Example gear goal'},{kind=2,text='Example quest goal'}} end
 local pair=routes[zone]
 if #list==0 and not preview and (not pair or (#(data().lists[pair[1]] or {})==0 and #(data().lists[pair[2]] or {})==0)) then
  panel:Hide()
  return
 end
 -- Only the editor shows finished goals, so an accidental check can be undone there.
 local pending={}
 for _,goal in ipairs(list) do if not goal.done then pending[#pending+1]=goal end end
 page=math.min(pageCount(pending),math.max(1,page))
 panel.title:SetText(title)
 panel.route:SetShown(routes[zone]~=nil)
 panel.info:SetText(#list==0 and 'Choose Edit to add goals.' or progress(list)..' complete'
  ..(#pending>pageSize and '     '..page..' / '..pageCount(pending) or ''))
 panel.prev:SetShown(page>1)
 panel.next:SetShown(page<pageCount(pending))
 local count=0
 for i,row in ipairs(panel.rows) do
  local goal=pending[(page-1)*pageSize+i]
  row.goal=goal
  row:SetShown(goal~=nil)
  if goal then
   count=count+1
   row:SetChecked(goal.done==true)
   row.caption:SetText(goalText(goal))
  end
 end
 panel:SetSize(325,56+count*45)
 panel:Show()
end

local function destinations()
 local names={}
 for name in pairs(starters) do names[#names+1]=name end
 for name in pairs(data().lists) do if not starters[name] then names[#names+1]=name end end
 table.sort(names)
 return names
end

local function createEditor()
 local e=newFrame('DakUIDungeonGoalEditor','DIALOG')
 editor=e
 e:SetSize(486,455)
 e:SetPoint('CENTER')
 e:EnableMouse(true)
 e:SetMovable(true)
 e:RegisterForDrag('LeftButton')
 e:SetScript('OnDragStart',function(self) self:StartMoving() end)
 e:SetScript('OnDragStop',function(self) self:StopMovingOrSizing() end)
 if UISpecialFrames then table.insert(UISpecialFrames,'DakUIDungeonGoalEditor') end
 label(e,14,7,370,22,true):SetText('Dungeon goals   /   This character')
 button(e,409,7,64,'Close',function() e:Hide() end)
 label(e,14,34,458,22):SetText('Browse or type the instance name. Pick a route for shared entrances.')
 e.name=field(e,21,61,265,90)
 local function open()
  local name=clean(e.name:GetText())
  if name=='' then e.note:SetText('Enter a dungeon name.');return end
  editList(selection(canonical(name)))
 end
 e.name:SetScript('OnEnterPressed',open)
 button(e,294,62,65,'Open',open)
 local function step(delta)
  local names=destinations()
  for i,name in ipairs(names) do
   if name==e.current then editList(names[(i-1+delta)%#names+1]);return end
  end
 end
 button(e,365,62,50,'Prev',function() step(-1) end)
 button(e,419,62,54,'Next',function() step(1) end)
 e.title=label(e,14,93,303,20,true)
 e.starter=button(e,323,92,150,'Add starter goals',function()
  local list=data().lists[e.current]
  if #list~=0 or not starters[e.current] then return end
  for _,sample in ipairs(starters[e.current]) do list[#list+1]={kind=sample[1],text=sample[2]} end
  e.refresh()
 end)
 e.rows={}
 local function clearEdit()
  e.index=nil
  e.text:SetText('')
  e.text:ClearFocus()
  e.kind=1
 end
 for i=1,pageSize do
  local y=120+(i-1)*47
  local row=CreateFrame('CheckButton',nil,e,'UICheckButtonTemplate')
  row:SetPoint('TOPLEFT',12,-y)
  row:SetSize(24,24)
  row.caption=label(e,42,y+4,304,42)
  row:SetScript('OnClick',function(self)
   local goal=data().lists[e.current][self.index]
   goal.done=not goal.done
   e.refresh()
  end)
  row.edit=button(e,351,y,50,'Edit',function()
   local goal=data().lists[e.current][row.index]
   e.index,e.kind=row.index,goal.kind
   e.text:SetText(goal.text)
   e.text:SetFocus()
   e.refresh()
  end)
  row.delete=button(e,404,y,69,'Delete',function(self)
   if self:GetText()~='Sure?' then e.refresh();self:SetText('Sure?');return end
   table.remove(data().lists[e.current],row.index)
   clearEdit()
   e.refresh()
  end)
  e.rows[i]=row
 end
 e.reset=button(e,14,312,130,'Reset checks',function(self)
  if self:GetText()~='Confirm reset' then e.refresh();self:SetText('Confirm reset');return end
  for _,goal in ipairs(data().lists[e.current]) do goal.done=false end
  e.refresh()
 end)
 e.count=label(e,153,312,196,22)
 e.prev=button(e,351,312,58,'Prev',function() e.page=e.page-1;e.refresh() end)
 e.next=button(e,414,312,59,'Next',function() e.page=e.page+1;e.refresh() end)
 e.text=field(e,21,348,447,80)
 e.category=button(e,14,379,130,'',function() e.kind=e.kind%#types+1;e.refresh() end)
 local function save()
  local text=clean(e.text:GetText())
  if text=='' then e.note:SetText('Type a goal, then choose Add or Save.');return end
  local list=data().lists[e.current]
  local index=e.index or #list+1
  list[index]={kind=e.kind,text=text,done=list[index] and list[index].done or false}
  e.page=math.ceil(index/pageSize)
  clearEdit()
  e.refresh()
 end
 e.text:SetScript('OnEnterPressed',save)
 e.save=button(e,153,379,84,'Add',save)
 button(e,246,379,84,'Cancel',function() clearEdit();e.refresh() end)
 e.note=label(e,14,404,458,44)
 e.clear=clearEdit
 function e.refresh()
  local list=data().lists[e.current]
  e.page=math.max(1,math.min(e.page,pageCount(list)))
  e.title:SetText(e.current)
  e.starter:SetShown(starters[e.current]~=nil and #list==0)
  for i,row in ipairs(e.rows) do
   row.index=(e.page-1)*pageSize+i
   local goal=list[row.index]
   row:SetShown(goal~=nil)
   row.edit:SetShown(goal~=nil)
   row.delete:SetShown(goal~=nil)
   row.delete:SetText('Delete')
   row.caption:SetText(goal and goalText(goal) or '')
   row:SetChecked(goal and goal.done==true or false)
  end
  e.reset:SetText('Reset checks')
  e.reset:SetEnabled(#list>0)
  e.count:SetText(progress(list)..' complete     '..e.page..' / '..pageCount(list))
  e.prev:SetEnabled(e.page>1)
  e.next:SetEnabled(e.page<pageCount(list))
  e.category:SetText(types[e.kind])
  e.save:SetText(e.index and 'Save' or 'Add')
  e.note:SetText('Type up to 80 characters. Click the category to cycle through Upgrade, Attunement and '..types[3]..'. Checks are manual.')
  draw()
 end
end

editList=function(name)
 local db=data()
 db.lists[name]=db.lists[name] or {}
 db.last=name
 saveRoute(name)
 editor.current,editor.page=name,1
 editor.name:SetText(name)
 editor.name:ClearFocus()
 editor.clear()
 editor.refresh()
end

function addon.OpenDungeonGoals()
 if not editor then createEditor() end
 editList(selection(instance() or data().last or 'Blackrock Depths'))
 editor:Show()
 editor:Raise()
end

function addon.ResetDungeonGoalsLayout()
 if InCombatLockdown() then return end
 DakUnitFramesDB.dungeonGoalsLayout=nil
 if panel then position() end
end

function addon.HideDungeonGoalsLayout()
 preview=false
 if handles then handles:Hide() end
 if panel then
  addon.ClearLayoutSelection(panel)
  draw()
 end
end

function addon.ShowDungeonGoalsLayout()
 if not panel or not addon.OptionValue('dungeonGoals') or InCombatLockdown() then return end
 preview=true
 draw()
 if handles then handles:Show();return end
 handles=addon.AttachLayoutHandles({
  region=panel,name='Dungeon goals',page='Dungeon Goals',layerKey='dungeonGoals',
  reset=addon.ResetDungeonGoalsLayout,
  setPosition=function(x,y)
   if InCombatLockdown() then return end
   DakUnitFramesDB.dungeonGoalsLayout={x=x,y=y}
   position()
  end,
 })
end

function addon.RefreshDungeonGoals()
 if not addon.OptionValue('dungeonGoals') then
  if panel then panel:UnregisterAllEvents();addon.HideDungeonGoalsLayout() end
  return
 end
 if not panel then createPanel() end
 panel:RegisterEvent('PLAYER_ENTERING_WORLD')
 panel:RegisterEvent('ZONE_CHANGED_NEW_AREA')
 draw()
end
addon.InitializeDungeonGoals=addon.RefreshDungeonGoals
