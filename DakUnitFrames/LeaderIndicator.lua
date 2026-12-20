local _,addon=...

function addon.CreateGroupLeaderIcon(parent,size,left,top)
 local icon=parent:CreateTexture(nil,'OVERLAY')
 icon:SetAtlas('UI-HUD-UnitFrame-Player-Group-LeaderIcon',false)
 icon:SetSize(size,size)
 icon:SetPoint('TOPLEFT',parent,'TOPLEFT',left,top)
 icon:Hide()
 return icon
end

function addon.RefreshGroupLeaderIcon(icon,unit)
 local leader=unit and UnitIsGroupLeader and IsInGroup() and UnitIsGroupLeader(unit)
 if issecretvalue and issecretvalue(leader) then
  -- Reserve room for the icon while the client renders its opaque state.
  icon:SetAlphaFromBoolean(leader,1,0)
  icon:Show()
  return true
 end
 icon:SetAlpha(1)
 icon:SetShown(leader==true)
 return leader==true
end
