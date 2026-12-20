local _, addon = ...

function addon.GetUnitClassColor(unit)
 local _,class=UnitClass(unit)
 if issecretvalue and issecretvalue(class) then
  -- The native lookup accepts protected class tokens without Lua indexing.
  return C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class)
 end
 return class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
end
