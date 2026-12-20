local _, addon = ...
local spacing = 16
local majorEvery = 4
local grid = CreateFrame('Frame','DakUFAlignmentGrid',UIParent)
grid:SetAllPoints(UIParent)
grid:SetFrameStrata('LOW')
grid:EnableMouse(false)
grid:Hide()

local columns, rows = {}, {}

local function drawLines(lines,vertical,span,thickness)
 local halfCount=math.floor(span/(2*spacing))
 for step=-halfCount,halfCount do
  local index=step+halfCount+1
  local line=lines[index]
  if not line then
   line=grid:CreateTexture(nil,'ARTWORK')
   lines[index]=line
  end

  local offset=step*spacing
  line:ClearAllPoints()
  if vertical then
   line:SetWidth(thickness)
   line:SetPoint('TOP',grid,'TOP',offset,0)
   line:SetPoint('BOTTOM',grid,'BOTTOM',offset,0)
  else
   line:SetHeight(thickness)
   line:SetPoint('LEFT',grid,'LEFT',0,offset)
   line:SetPoint('RIGHT',grid,'RIGHT',0,offset)
  end

  if step==0 then
   line:SetColorTexture(1,.81,.26,.42)
  elseif step%majorEvery==0 then
   line:SetColorTexture(.56,.77,1,.29)
  else
   line:SetColorTexture(.56,.77,1,.13)
  end
  line:Show()
 end

 for index=2*halfCount+2,#lines do lines[index]:Hide() end
end

local function drawGrid()
 local thickness=1/grid:GetEffectiveScale()
 drawLines(columns,true,grid:GetWidth(),thickness)
 drawLines(rows,false,grid:GetHeight(),thickness)
end

grid:SetScript('OnSizeChanged',function(self)
 if self:IsShown() then drawGrid() end
end)

local function snapCoordinate(offset)
 return math.floor(offset/spacing+.5)*spacing
end

function addon.SnapToGrid(left,top)
 return snapCoordinate(left),snapCoordinate(top)
end

function addon.ShowAlignmentGrid()
 grid:Show()
 drawGrid()
end

function addon.HideAlignmentGrid()
 grid:Hide()
end
