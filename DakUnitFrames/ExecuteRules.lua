local _, addon = ...

-- Match learned ranks and committed talents. A threshold describes the health
-- window only; the icon on the action bar still owns cooldown/range/stance.
local rules = {
 PRIEST = {{threshold=.20,label='SW:D',spells={1309636,1309635,1309633,1309595},talent=1310076}},
 WARRIOR = {{threshold=.20,label='Execute',spells={20662,20661,20660,20658,5308}}},
 PALADIN = {{threshold=.20,label='HoW',spells={429151,24239,24274,24275}}},
 WARLOCK = {{threshold=.35,label='Decimation',spells={17924,6353,25307,11661,11660,11659,7641,1106,1088,705,695,686},talent=440870,strict=true}},
}

local function knownRank(spells)
 if not (C_SpellBook and C_SpellBook.IsSpellKnown) then return end
 for _,spell in ipairs(spells) do
  if C_SpellBook.IsSpellKnown(spell) then return spell end
 end
end

local function activeCombatConfig()
 local spec=C_SpecializationInfo
 if spec and spec.GetActiveSpecGroup and spec.GetCombatConfigIDForSpecGroup then
  local group=spec.GetActiveSpecGroup()
  if group and group>0 then
   local config=spec.GetCombatConfigIDForSpecGroup(group)
   if config and config>0 then return config end
  end
 end
 if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
  return C_ClassTalents.GetActiveConfigID()
 end
end

local function hasCommittedTalent(spell)
 if not C_Traits then return false end
 local config=activeCombatConfig()
 if not config or config<=0 then return false end
 local info=C_Traits.GetConfigInfo(config)
 if not info or not info.treeIDs then return false end

 for _,tree in ipairs(info.treeIDs) do
  for _,nodeID in ipairs(C_Traits.GetTreeNodes(tree) or {}) do
   local node=C_Traits.GetNodeInfo(config,nodeID)
   if node then
    for _,entryID in ipairs(node.entryIDsWithCommittedRanks or {}) do
     local entry=C_Traits.GetEntryInfo(config,entryID)
     local def=entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
     if def and def.spellID==spell then return true end
    end
   end
  end
 end
 return false
end

local function resolve()
 local _,class=UnitClass('player')
 for _,rule in ipairs(rules[class] or {}) do
  local spell=knownRank(rule.spells)
  if spell and (not rule.talent or hasCommittedTalent(rule.talent)) then
   return {threshold=rule.threshold,spellID=spell,label=rule.label,strict=rule.strict}
  end
 end
end

local cached, dirty=nil,true
local events=CreateFrame('Frame')
for _,event in ipairs({
 'PLAYER_LOGIN','PLAYER_ENTERING_WORLD','SPELLS_CHANGED','PLAYER_TALENT_UPDATE',
 'TRAIT_CONFIG_UPDATED','ACTIVE_TALENT_GROUP_CHANGED',
}) do
 events:RegisterEvent(event)
end
function addon.InvalidateExecuteRule() dirty=true end
events:SetScript('OnEvent',addon.InvalidateExecuteRule)

function addon.GetExecuteRule()
 if dirty then
  cached=resolve()
  dirty=false
 end
 return cached
end
