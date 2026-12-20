local _, addon = ...

-- Keep scouting and pre-pull pacifies out of the combat range indicator.
local ignoredSpells = {
 [2096]=true, [10909]=true, -- Mind Vision
 [453]=true, [8192]=true, [10953]=true, -- Mind Soothe
 [2908]=true, [8955]=true, [9901]=true, -- Soothe Animal
 [1130]=true, [14323]=true, [14324]=true, [14325]=true, -- Hunter's Mark
}
local spellLists

local function plain(value)
 return not (issecretvalue and issecretvalue(value))
end

local function number(value)
 return plain(value) and type(value)=='number' and value==value
  and value>=0 and value<math.huge
end

local function flag(value)
 return plain(value) and value==true
end

local function addSpell(spells,seen,item,bank)
 if not item or item.itemType~=Enum.SpellBookItemType.Spell or item.isPassive or item.isOffSpec then return end
 local id,base=item.spellID,item.actionID
 if not number(id) or id==0 or seen[id] or ignoredSpells[id] or (number(base) and ignoredSpells[base]) then return end
 local known=C_SpellBook.IsSpellKnown
 if known and not flag(known(id,bank)) and not (number(base) and flag(known(base,bank))) then return end
 seen[id]=true
 local harmful=flag(C_Spell.IsSpellHarmful(id))
 local helpful=flag(C_Spell.IsSpellHelpful(id))
 if not harmful and not helpful then return end
 local info=C_Spell.GetSpellInfo(id)
 local minimum=info and info.minRange
 local maximum=info and info.maxRange
 local entry={id=id,min=number(minimum) and minimum or nil,max=number(maximum) and maximum or 0}
 -- Some melee attacks have a zero numeric max range. Let the native unit
 -- check decide whether they apply, while skipping zero-range friendly buffs.
 if harmful then spells.hostile[#spells.hostile+1]=entry end
 if helpful and entry.max>0 then spells.friendly[#spells.friendly+1]=entry end
end

local function collectSpells()
 local spells={hostile={},friendly={}}
 local book,spell=C_SpellBook,C_Spell
 local bank=Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
 if not (bank and Enum.SpellBookItemType and book and book.GetNumSpellBookSkillLines and book.GetSpellBookSkillLineInfo
  and book.GetSpellBookItemInfo and spell and spell.GetSpellInfo and spell.IsSpellHarmful and spell.IsSpellHelpful) then
  return spells
 end
 local seen={}
 for lineIndex=1,book.GetNumSpellBookSkillLines() do
  local line=book.GetSpellBookSkillLineInfo(lineIndex)
  if line and not line.isGuild and not line.shouldHide and number(line.itemIndexOffset) and number(line.numSpellBookItems) then
   for index=1,line.numSpellBookItems do
    addSpell(spells,seen,book.GetSpellBookItemInfo(line.itemIndexOffset+index,bank),bank)
   end
  end
 end
 for _,list in pairs(spells) do
  table.sort(list,function(a,b) return a.max>b.max end)
 end
 return spells
end

function addon.InvalidateTargetRangeSpells()
 spellLists=nil
end

function addon.IsTargetOutOfSpellRange()
 if not (C_Spell and C_Spell.IsSpellInRange and UnitExists and flag(UnitExists('target'))) then return false end
 local dead=UnitIsDeadOrGhost and UnitIsDeadOrGhost('target')
 if not plain(dead) or dead then return false end
 if UnitIsUnit and flag(UnitIsUnit('player','target')) then return false end
 local hostile=UnitCanAttack and flag(UnitCanAttack('player','target'))
 if not hostile and not (UnitCanAssist and flag(UnitCanAssist('player','target'))) then return false end
 if not spellLists then spellLists=collectSpells() end
 local list=hostile and spellLists.hostile or spellLists.friendly
 local valid,lowerBound,relevantMinimum=false,0,0
 for _,spell in ipairs(list) do
  local ok,inRange=pcall(C_Spell.IsSpellInRange,spell.id,'target')
  if not ok or not plain(inRange) or inRange==true then return false end
  if inRange==false then
   if not spell.min then return false end
   valid=true
   if spell.min==0 then lowerBound=math.max(lowerBound,spell.max)
   else relevantMinimum=math.max(relevantMinimum,spell.min) end
  end
 end
 if not valid then return false end
 if relevantMinimum<=lowerBound then return true end

 -- A ranged spell's false result can also mean the target is too close.
 -- The Follow proximity check reaches at least 25 yards on Forever races.
 if hostile and relevantMinimum<=25 and CheckInteractDistance
  and not (InCombatLockdown and InCombatLockdown())
  and UnitIsVisible and flag(UnitIsVisible('target')) then
  local checked,nearby=pcall(CheckInteractDistance,'target',4)
  return checked and plain(nearby) and nearby==false
 end
 return false
end

-- Match localized spell names against the learned spellbook so a rank-one
-- preference follows upgrades. The native check handles range talents.
local configured,bookUsed,watched
local function watchList()
 local list=addon.OptionValue('spellReachList') or ''
 if not spellLists then spellLists=collectSpells() end
 if configured==list and bookUsed==spellLists then return watched end
 configured,bookUsed,watched=list,spellLists,{}
 local used={}
 for token in list:gmatch('[^,]+') do
  token=token:match('^%s*(.-)%s*$')
  local id=tonumber(token)
  local wanted=token:lower()
  if id and id>0 and id<2147483648 and id==math.floor(id) then
   local ok,info=pcall(C_Spell.GetSpellInfo,id)
   if ok and plain(info) and info and plain(info.name) and type(info.name)=='string' then wanted=info.name:lower() end
  end
  for _,entry in ipairs(spellLists.hostile) do
   local info=C_Spell.GetSpellInfo(entry.id)
   if plain(info) and info and plain(info.name) and type(info.name)=='string' then
    local name=info.name:lower()
    if not used[name] and (entry.id==id or name==wanted) then
     watched[#watched+1]={id=entry.id,icon=plain(info.iconID) and info.iconID or 134400}
     used[name]=true
     break
    end
   end
  end
  if #watched==3 then break end
 end
 return watched
end

local function newBadge(frame,index)
 local badge=CreateFrame('Frame',nil,frame)
 badge:SetSize(17,17)
 badge:EnableMouse(false)
 badge.icon=badge:CreateTexture(nil,'ARTWORK')
 badge.icon:SetAllPoints()
 badge.icon:SetTexCoord(.08,.92,.08,.92)
 badge.mark=addon.NewUIFontString(badge,'OVERLAY',nil,15)
 badge.mark:SetPoint('CENTER')
 frame.reach[index]=badge
 return badge
end

function addon.RefreshSpellReach(frame,preview)
 local count=0
 if addon.OptionEnabled('spellReach') and C_Spell and C_Spell.GetSpellInfo and C_Spell.IsSpellInRange
  and (preview or (flag(UnitCanAttack('player','target')) and not flag(UnitIsDeadOrGhost('target')))) then
  local always=addon.OptionEnabled('spellReachAlways')
  local positions=DakUnitFramesDB.castPositions
  local attached=not (positions and positions.target) and not addon.OptionEnabled('hideCastBars')
  local height=addon.OptionValue('targetCastHeight') or 0
  local offset=attached and (height>0 and height or frame.cast.defaultHeight or 12)+6 or 3
  frame.reach=frame.reach or {}
  for _,spell in ipairs(watchList()) do
   local ok,result=pcall(C_Spell.IsSpellInRange,spell.id,'target')
   local state='?'
   if preview then state='X'
   elseif ok and plain(result) then
    if result==false then state='X' elseif result==true then state='' end
   end
   if always or state=='X' then
    count=count+1
    local badge=frame.reach[count] or newBadge(frame,count)
    if badge.offset~=offset then
     badge:SetPoint('TOPLEFT',frame,'BOTTOMLEFT',(count-1)*20,-offset)
     badge.offset=offset
    end
    if badge.spellID~=spell.id or badge.state~=state then
     badge.spellID,badge.state=spell.id,state
     badge.icon:SetTexture(spell.icon)
     badge.icon:SetAlpha(state=='' and 1 or .6)
     badge.mark:SetText(state)
     if state=='X' then badge.mark:SetTextColor(1,.32,.25)
     else badge.mark:SetTextColor(.9,.93,1) end
    end
    if not badge:IsShown() then badge:Show() end
   end
  end
 end
 if frame.reach then
  for i=count+1,#frame.reach do
   if frame.reach[i]:IsShown() then frame.reach[i]:Hide() end
  end
 end
end
