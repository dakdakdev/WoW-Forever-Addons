local _, addon = ...

-- Forever effects that can be missing Blizzard's defensive category tags.
-- AuraContainer applies this catalog only when the client allows spell-ID matching.
addon.PriorityAuraSpellIDs = {
 [11958]=true, -- Ice Block
 [642]=true, [1020]=true, [13874]=true, -- Divine Shield
 [1022]=true, [5599]=true, [10278]=true, [442948]=true, -- Blessing of Protection
 [498]=true, [5573]=true, [458312]=true, -- Divine Protection
 [871]=true, -- Shield Wall
 [12976]=true, -- Last Stand applied aura
 [5277]=true, -- Evasion
 [22812]=true, -- Barkskin
 [19263]=true, -- Deterrence
 [7121]=true, [19645]=true, [24021]=true, [1301635]=true, -- Anti-Magic Shield
}

-- Keep personal buffs, defenses, and offensive dispels in disjoint native
-- groups. In particular HELPFUL|RAID would find spells we can *apply*.
local helpful='HELPFUL|INCLUDE_NAME_PLATE_ONLY'
local others=helpful..'|!PLAYER'
local ordinary=others..'|!BIG_DEFENSIVE|!EXTERNAL_DEFENSIVE'
local dispellable=ordinary..'|DISPELLABLE'
local defenses=addon.PriorityAuraSpellIDs
local urgent={
 [1044]=true, -- Blessing of Freedom
 [10060]=true, -- Power Infusion
 [1326891]=true, -- Frigid Power
 [11426]=true,[13031]=true,[13032]=true,[13033]=true, -- Ice Barrier
 [17]=true,[592]=true,[600]=true,[3747]=true,[6065]=true,[6066]=true, -- Power Word: Shield
 [10898]=true,[10899]=true,[10900]=true,[10901]=true,
}
local reserved={}
for id in pairs(defenses) do reserved[id]=true end
for id in pairs(urgent) do reserved[id]=true end

addon.TargetAuraGroups={
 {key='ownBuffs',filter=helpful..'|PLAYER',byExpiration=true},
 {key='defensive',filter=others..'|BIG_DEFENSIVE',priority=true,candidates={maxDuration=math.huge}},
 {key='externalDefensive',filter=others..'|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE',priority=true,
  candidates={maxDuration=math.huge}},
 {key='knownDefensive',filter=ordinary,priority=true,
  candidates={includeSpellIDs=defenses,maxDuration=math.huge}},
 {key='importantPurge',filter=dispellable..'|IMPORTANT',purge=true,byExpiration=true},
 {key='knownPurge',filter=dispellable..'|!IMPORTANT',purge=true,byExpiration=true},
 {key='purge',filter=dispellable..'|!IMPORTANT',purge=true,byExpiration=true},
 {key='personal',filter='HARMFUL|PLAYER',newLine=true},
 {key='buffs',filter=ordinary,byExpiration=true,newLine=true,candidates={excludeSpellIDs=defenses}},
 {key='otherDispel',filter=dispellable,byExpiration=true},
}

-- Only a learned offensive ability qualifies. A Warlock's pet bank changes
-- with the summoned demon. Do not assume that a friendly cleanse can purge.
local abilities={
 PRIEST={527,988}, -- Dispel Magic
 SHAMAN={370,8012}, -- Purge
 WARLOCK={19505,19731,19734,19736,pet=true}, -- Devour Magic
 HUNTER={19801,enrage=true}, -- Tranquilizing Shot
}

local function confirmed(v)
 return not (issecretvalue and issecretvalue(v)) and v==true
end

local function ability()
 if not UnitClass then return end
 local _,class=UnitClass('player')
 if not (issecretvalue and issecretvalue(class)) then return abilities[class] end
end

function addon.TargetDispelMode()
 if not addon.OptionEnabled('targetDispelPriority') or not UnitCanAttack
  or not confirmed(UnitCanAttack('player','target')) then return end
 local spells=ability()
 if not spells or (spells.pet and not confirmed(UnitExists('pet'))) then return end
 local banks=Enum and Enum.SpellBookSpellBank
 local bank=banks and banks[spells.pet and 'Pet' or 'Player']
 for _,id in ipairs(spells) do
  local learned
  if C_SpellBook and C_SpellBook.IsSpellKnown and bank then learned=C_SpellBook.IsSpellKnown(id,bank)
  elseif IsSpellKnown then learned=IsSpellKnown(id,spells.pet or false) end
  if confirmed(learned) then
   -- Enemy dispel names may be redacted even inside candidate filters.
   -- Let the native DISPELLABLE tag select candidates then, with the exact
   -- type still driving the gold border through a client-side color curve.
   if C_Secrets and ((C_Secrets.ShouldAurasBeSecret and confirmed(C_Secrets.ShouldAurasBeSecret()))
    or (C_Secrets.ShouldUnitAurasBeSecret and confirmed(C_Secrets.ShouldUnitAurasBeSecret('target')))) then
    return 'restricted'
   end
   return spells.enrage and 'enrage' or 'magic'
  end
 end
end

local magic={Magic=true}
function addon.ConfigureTargetDispel(container,mode)
 container:SetAuraGroupFilterString('buffs',mode and ordinary..'|!DISPELLABLE' or ordinary)
 if not mode then return end
 local match,rest
 if mode=='magic' then match,rest='includeDispelTypes','excludeDispelTypes'
 elseif mode=='enrage' then match,rest='excludeDispelTypes','includeDispelTypes' end
 local function candidates(exclude,include)
  local filters={excludeSpellIDs=exclude,includeSpellIDs=include}
  if match then filters[match]=magic end
  return filters
 end
 container:SetAuraGroupCandidateFilters('importantPurge',candidates(defenses))
 container:SetAuraGroupCandidateFilters('knownPurge',candidates(nil,urgent))
 container:SetAuraGroupCandidateFilters('purge',candidates(reserved))
 if rest then container:SetAuraGroupCandidateFilters('otherDispel',{[rest]=magic,excludeSpellIDs=defenses}) end
end

local edgeOptions
function addon.BindTargetDispelEdge(button,border)
 local spells=ability()
 local style=Enum and Enum.CustomAuraButtonDispelTypeTextureStyle
 if not (spells and button.AddDispelTypeTexture and style and style.PreserveAsset
  and Enum.LuaCurveType and Enum.LuaCurveType.Step and CreateColor and C_CurveUtil and C_CurveUtil.CreateColorCurve) then return end
 if not edgeOptions then
  local id=spells.enrage and 9 or 1
  local normal=CreateColor(.04,.045,.055,1)
  local curve=C_CurveUtil.CreateColorCurve()
  curve:SetType(Enum.LuaCurveType.Step)
  curve:AddPoint(0,normal)
  curve:AddPoint(id,CreateColor(1,.76,.18,1))
  curve:AddPoint(id+1,normal)
  edgeOptions={style=style.PreserveAsset,showAlways=true,customDispelColorCurve=curve}
 end
 border:SetColorTexture(1,1,1,1)
 button:AddDispelTypeTexture(border,edgeOptions)
end
