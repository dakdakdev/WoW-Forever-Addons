local _, addon = ...
local frames=setmetatable({}, {__mode='k'})
local minimum,maximum=-24,24
local depth={BACKGROUND=1,LOW=2,MEDIUM=3,HIGH=4,DIALOG=5,FULLSCREEN=6,FULLSCREEN_DIALOG=7,TOOLTIP=8}

local function readable(value)
 return not (issecretvalue and issecretvalue(value))
end

local function preferences()
 return DakUnitFramesDB and DakUnitFramesDB.layoutLayers
end

function addon.GetLayoutLayer(key)
 local layers=preferences()
 local value=layers and layers[key]
 if type(value)~='table' then return 0,false end
 local order=type(value.order)=='number' and value.order==value.order and math.floor(value.order) or 0
 return math.max(minimum,math.min(maximum,order)),value.pinned==true
end

local function usable(frame)
 return frame and frame.GetFrameStrata and frame.GetFrameLevel and frame.SetFrameStrata and frame.SetFrameLevel
  and not (frame.IsForbidden and frame:IsForbidden())
end

local function visible(frame)
 return frame and frame.IsVisible and frame:IsVisible()
end

local function apply(frame,record)
 if not usable(frame) or InCombatLockdown() then return end
 local order,pinned=addon.GetLayoutLayer(record.key)
 if order==0 and not pinned and not record.originalStrata then return end
 local strata,level=frame:GetFrameStrata(),frame:GetFrameLevel()
 if not (readable(strata) and readable(level) and depth[strata] and type(level)=='number') then return end
 if not record.originalStrata then
  record.originalStrata,record.originalLevel=strata,level
 end
 local targetStrata,targetLevel=record.originalStrata,record.originalLevel
 if (pinned or order~=0) and not (visible(GameMenuFrame) or visible(SettingsPanel)) then
  if pinned then targetStrata='FULLSCREEN'
  elseif order>0 then targetStrata=record.preview and 'FULLSCREEN' or 'DIALOG'
  else targetStrata=record.preview and 'MEDIUM' or 'BACKGROUND' end
  -- Native modal windows and their tooltips already sit above Dak's HUD.
  if not record.preview and (pinned or order>0) and depth[record.originalStrata]>depth[targetStrata] then
   targetStrata=record.originalStrata
  end
  targetLevel=(pinned and 240 or 120)+order*2+(record.preview and 52 or 0)
 end
 if targetStrata~=strata then frame:SetFrameStrata(targetStrata) end
 if targetLevel~=level then frame:SetFrameLevel(targetLevel) end
 if order==0 and not pinned then record.originalStrata,record.originalLevel=nil,nil end
end

function addon.RefreshLayoutLayering()
 if InCombatLockdown() then return end
 for frame,record in pairs(frames) do apply(frame,record) end
 local chatOrder,chatPinned=addon.GetLayoutLayer('chat')
 if (chatOrder~=0 or chatPinned) and addon.RefreshChat then addon.RefreshChat() end
end

function addon.BindLayoutLayer(key,frame,isPreview)
 if not usable(frame) or type(key)~='string' or InCombatLockdown() then return end
 local record=frames[frame]
 if not record then
  record={}
  frames[frame]=record
 end
 record.key,record.preview=key,isPreview==true
 apply(frame,record)
end

function addon.UnbindLayoutLayer(frame)
 local record=frames[frame]
 if not record or InCombatLockdown() then return end
 record.key=nil
 apply(frame,record)
 frames[frame]=nil
end

function addon.ChangeLayoutLayer(key,action)
 if not DakUnitFramesDB or type(key)~='string' or InCombatLockdown() then return end
 local order,pinned=addon.GetLayoutLayer(key)
 if action=='forward' then order=math.min(maximum,order+1)
 elseif action=='back' then order=math.max(minimum,order-1)
 elseif action=='pin' then pinned=not pinned
 elseif action=='reset' then order,pinned=0,false
 else return end
 DakUnitFramesDB.layoutLayers=DakUnitFramesDB.layoutLayers or {}
 DakUnitFramesDB.layoutLayers[key]=(order~=0 or pinned) and {order=order,pinned=pinned} or nil
 for frame,record in pairs(frames) do
  if record.key==key then apply(frame,record) end
 end
 if key=='chat' and addon.RefreshChat then addon.RefreshChat() end
end

function addon.ResetLayoutLayers()
 if not DakUnitFramesDB or InCombatLockdown() then return end
 local chatOrder,chatPinned=addon.GetLayoutLayer('chat')
 DakUnitFramesDB.layoutLayers=nil
 addon.RefreshLayoutLayering()
 if (chatOrder~=0 or chatPinned) and addon.RefreshChat then addon.RefreshChat() end
end
