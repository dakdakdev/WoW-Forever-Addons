local _, addon = ...

local separators = Constants and Constants.CharacterNameSeparatorConsts
local separator = separators and separators.CHARACTERNAME_SURNAME_SEPARATOR or ' '
local fullNameFormat = '%s' .. separator .. '%s'

local function secret(value)
 return issecretvalue and issecretvalue(value)
end

function addon.SetUnitDisplayName(label, unit)
 local first, surname = UnitName(unit)
 local hiddenFirst = secret(first)
 if (hiddenFirst or type(first)=='string') and UnitIsPlayer(unit)
  and (not RegionalUniqueNamesEnabled or RegionalUniqueNamesEnabled()) then
  -- Some display names already include both parts in the first return value.
  local split = not hiddenFirst and first~=UNKNOWNOBJECT and first:find(separator,1,true)
  if addon.OptionValue and addon.OptionValue('showPlayerSurnames')==false then
   if split then first=first:sub(1,split-1) end
  elseif not split and (secret(surname) or (type(surname)=='string' and surname~='')) then
   -- The native font string can render opaque names directly in combat.
   label:SetFormattedText(fullNameFormat,first,surname)
   return
  end
 end
 label:SetText(first)
end
